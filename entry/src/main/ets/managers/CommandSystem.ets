// managers/CommandSystem.ets
// 指令系统 + 数值系统 合并模块。
// 确定指令即确定数值：一条指令（结构化 CommandState/currentState 为真源）解析出
// [基础动作/体位、同调动作、部位]，进而算出欢愉值。
// currentState/sustainPosture 是结构化真源；字符串仅在被需要（文本查键/日志）时经 renderState 瞬时生成。
// parser/数值/文本均直接消费结构化状态，无「序列化→反序列化」往返。
// 为未来 人物系统/词条系统 预留可插拔 PersonaProvider 接口。

import util from '@ohos.util';
import resourceManager from '@ohos.resourceManager';
import { BodySensitivity, TraitSource } from '../models/Character'
import { EJAC_COOL_DURATION, DEFAULT_LUST_BASE_VALUE, DEFAULT_PLEASURE_BAR_CAP } from '../configs/GameConfig'
import { DUAL_TRACK_TEMPLATES, DUAL_TRACK_POSTURE_PREFIX } from '../configs/TextTemplates'
import { TextLibrary, MARK, TextSchema } from '../utils/TextLibrary'
import { numericLog, travelerTrace } from '../utils/DebugLog'
// [REVIEW S1] 人物参数提供者层（PersonaProvider/LustProfileProvider/emptyTraitSource）
import { PersonaProvider, LustProfileProvider, emptyTraitSource } from './PersonaProvider'

// [REVIEW S1] 词集/词表构建层已拆出至 `managers/CommandVocabulary.ets`（`StringListDict`/`ReachabilityTable`/`CommandVocabulary`/`buildVocabulary`）。
// 下方 import：本模块内可直接使用，且向既有 `import { StringListDict } from './CommandSystem'`（GameDataLoader 等）重导出。
// [REVIEW 双类型统一] 指令状态单类型真源迁至 `models/CommandTypes.ets`（CommandState/CommandKind/LustSegment）。
// 本模块 import：既有 `import { CommandState } from './CommandSystem'`（DateSessionManager/GameMain/CommandRouter/TameDataManager 等）保持零改动。
import { StringListDict, ReachabilityTable, CommandVocabulary, buildVocabulary } from './CommandVocabulary'
import { CommandKind, LustSegment, CommandState } from '../models/CommandTypes'
export { StringListDict, ReachabilityTable, CommandVocabulary, buildVocabulary }
export { CommandKind, LustSegment, CommandState }

// 数值结算主体：约会对象 or 玩家
export type CalcTarget = 'partner' | 'player';

export interface CommandParseResult {
  subjectMain_1?: string;
  subjectBracket_1?: string;
  subjectMain_2?: string;
  subjectBracket_2?: string;
  action?: string;
  targetA?: string;
  targetB?: string;
}

export interface ScenarioPart {
  action: string
  body: string
  result: string
}

// 文本定位器结果：按结构化 CommandState 分段取语素，供组合器 consume。
// precise: 整串精写命中（文学优先）；posturePart: 体位持续句；segParts: 各段动作语素（未命中为 null）。
export interface ScenarioLookup {
  precise?: ScenarioPart
  posturePart: ScenarioPart | null
  segParts: (ScenarioPart | null)[]
}

// [REVIEW 双类型统一] CommandState/CommandKind/LustSegment 单类型真源已迁至 `models/CommandTypes.ets`（见文件顶部 import+export）。

// 静态工厂：构造空 / 拔出 / 射精 等特殊态
export const emptyCommandState = (): CommandState => ({ kind: 'none', posture: '', segments: [] })
export const withdrawCommandState = (): CommandState => ({ kind: 'withdraw', posture: '', segments: [] })
export const ejaculateCommandState = (): CommandState => ({ kind: 'ejaculate', posture: '', segments: [] })

// 动作类别（亲吻/爱抚）基础倍率与同调倍率
export interface CategoryRate {
  base: number
  sync: number
}

// 【旅客自动化】可枚举的合法候选（TRAVELER_AUTOMATION_IMPL.md §2.1）
// 供旅客生成器从「当前全部合法可达候选」中按词条偏好挑指令。
export interface CommandCandidate {
  categoryIndex: number
  categoryItem: string
  optionParts: string
  nextState: CommandState
}

// 文本渲染可选项（DUAL_ACTOR_COMMAND §17.2 问题②）：
//   withoutResult 为 true 时各处用「去 result」渲染（不拼末置反应语素），供双指令拼贴的前段 {a} 使用。
export interface RenderOptions {
  withoutResult?: boolean
}

// 指令系统数值（来自 lust_stats.json）
export interface LustRates {
  categories: Record<string, CategoryRate>
  postures: Record<string, number>
  stop: Record<string, number>
}

// 由指令串解析出的、供欢愉值公式使用的结构化信息
export interface LustCommandInfo {
  baseKind: string
  baseRate: number
  syncRate: number
  baseBody: string
  syncBodies: string[]
  syncActions: string[] // 与 syncBodies 一一对应：各同调段的动作类型（亲吻/爱抚）
}

/**
 * [REVIEW S1] 人物参数提供者层已拆出至 `managers/PersonaProvider.ets`（`PersonaProvider`/`LustProfileProvider`/`emptyTraitSource`）。
 * 从 './CommandSystem' 消费 `LustProfileProvider` 等的既有 import 保持零改动（import 已于文件顶部，此处仅重导出）。
 */
export { PersonaProvider, LustProfileProvider, emptyTraitSource }

// 指令引擎外部数据上下文
export interface CommandSystemContext {
  optionPartsData: Record<string, StringListDict[]>;
  categoryList: string[];
  categoryParts: string[][];
  scenarioInteraction: TextSchema;
  reachability: ReachabilityTable;
  lustRates: LustRates;
}

const KISS = '亲吻';
const STROKE = '爱抚';
// 发起方接触器官（R1 §5.1 双主体逆转）：亲吻用嘴唇、爱抚用手指
const KISS_ORGAN = '嘴唇';
const STROKE_ORGAN = '手指';
// [REVIEW Low 魔法串收敛] 共享关键词常量，避免在派生/数值/文本逻辑里散落字面量。
const TO_MARK = '到';
const WITHDRAW = '拔出';
const EJACULATE = '射精';
const ACTIVE_MARK = '（主动）';
const SEX_CAT = '操干';

export class CommandSystem {
  readonly optionPartsData: Record<string, StringListDict[]> = {}
  readonly categoryList: string[] = []
  readonly categoryParts: string[][] = []
  readonly lustRates: LustRates = { categories: {}, postures: {}, stop: {} }

  // 文本库适配层（方案二）：结构化 schema 维度索引寻址（sustains/converts/action_texts），替代散落 scenarioInteraction[key] 拼接。
  private readonly textLibrary: TextLibrary

  private readonly validPostures: string[] = []
  private readonly validTargets: string[] = []
  private readonly reachability: ReachabilityTable = {}

  // 结构化真源：当前押单 / 持续体位（替代字符串真源）
  currentState: CommandState = emptyCommandState()
  sustainPosture: string = ''

  private persona: PersonaProvider;

  constructor(context: CommandSystemContext, persona?: PersonaProvider) {
    this.optionPartsData = context.optionPartsData;
    this.categoryList = context.categoryList;
    this.categoryParts = context.categoryParts;
    this.lustRates = context.lustRates;
    this.textLibrary = new TextLibrary(context.scenarioInteraction);

    const vocab = buildVocabulary(context.optionPartsData, context.reachability);
    this.validPostures = vocab.validPostures;
    this.validTargets = vocab.validTargets;
    this.reachability = vocab.reachability;

    this.persona = persona ? persona : new LustProfileProvider({
      lustBaseValue: DEFAULT_LUST_BASE_VALUE,
      bodySensitivity: {},
      traits: [],
      pleasureBar: 0,
      pleasureBarCap: DEFAULT_PLEASURE_BAR_CAP,
      lustMultiplier: 0
    });
  }

  // Persona 接入点（人物/词条系统替换）
  setPersona(persona: PersonaProvider): void {
    this.persona = persona;
  }

  getCategoryList(): string[] {
    return this.categoryList;
  }
  getCategoryParts(): string[][] {
    return this.categoryParts;
  }
  getOptionPartsData(): Record<string, StringListDict[]> {
    return this.optionPartsData;
  }

  // ===== 词集访问 =====
  // [REVIEW S3/Low] 动作 → 词集层下标（亲吻=layer0、爱抚=layer1）。收敛 postureWords / optionPartsOfCategory 的层级约定。
  private layerIndexOf(action: string): number {
    return action === KISS ? 0 : 1
  }

  private postureWords(posture: string, action: string): Set<string> {
    const key = posture === '' ? '' : posture;
    const layers = this.optionPartsData[key];
    const out: Set<string> = new Set();
    if (!layers) return out;
    const layerIndex = this.layerIndexOf(action);
    const layer = layers[layerIndex];
    if (!layer) return out;
    const cats = ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢'];
    for (const c of cats) {
      const words = layer[c];
      if (Array.isArray(words)) {
        for (const w of words) out.add(w);
      }
    }
    return out;
  }

  private canReach(from: string, to: string): boolean {
    const targets = this.reachability[from];
    return !!targets && targets.indexOf(to) >= 0;
  }

  private isTargetIn(posture: string, action: string, target: string): boolean {
    // 体位转换态（A到B）以「末段体位」为准识别目标词集（B 为落点）
    return this.postureWords(this.postureStay(posture), action).has(target);
  }

  // ===== 复合状态：解析 / 派生 / 渲染 =====
  // 兼容进口：从字符串指令还原为结构化状态（主要供旧文本库查键路径保留；新流直接持 CommandState）
  parseState(cmd: string): CommandState {
    const state: CommandState = { kind: 'normal', posture: '', segments: [] };
    if (!cmd) {
      state.kind = 'none';
      return state;
    }
    if (cmd === WITHDRAW) {
      state.kind = 'withdraw';
      return state;
    }
    if (cmd === EJACULATE) {
      state.kind = 'ejaculate';
      return state;
    }
    // 体位转换: 体位A（标记）到体位B（标记） → 用 B
    const trans = /^(.+?)（(.+?)）到(.+?)（(.+?)）$/.exec(cmd);
    if (trans && trans.length >= 5) {
      state.posture = `${trans[3]}（${trans[4]}）`;
      return state;
    }
    const youIdx = cmd.indexOf('你');
    if (youIdx < 0) {
      if (this.validPostures.indexOf(cmd) >= 0) {
        // 纯体位（无动作）
        state.posture = cmd;
      } else {
        // 无体位动作（亲吻X / 亲吻X到Y / 亲吻X并爱抚Y 等）
        state.posture = '';
        this.parseSegmentsInto(cmd, state);
      }
      return state;
    }
    state.posture = cmd.substring(0, youIdx);
    this.parseSegmentsInto(cmd.substring(youIdx + 1), state);
    return state;
  }

  private parseSegmentsInto(actionPart: string, state: CommandState): void {
    const segRe = /^(亲吻|爱抚)(.+?)(?:到(.+))?$/;
    for (const s of actionPart.split(MARK)) {
      const m = segRe.exec(s.trim());
      if (m) {
        state.segments.push({ action: m[1], start: m[2], end: m[3] ?? '' });
      }
    }
  }

  renderState(state: CommandState): string {
    if (state.kind === 'withdraw') return WITHDRAW;
    if (state.kind === 'ejaculate') return EJACULATE;
    if (state.kind === 'none') return '';
    const segKeys: string[] = [];
    for (const s of state.segments) {
      segKeys.push(this.textLibrary.segmentKey(s.action, s.start, s.end));
    }
    // 键规约集中：体位 + 段正文 组合（via TextLibrary.combineSegments / combinePostureActions）
    const bodyKey = this.textLibrary.combineSegments(segKeys);
    if (state.posture) {
      return this.textLibrary.combinePostureActions(state.posture, bodyKey);
    }
    return bodyKey;
  }

  // [REVIEW S3] 简短动作标签（供双指令/旅客提示等文本展示用，如「亲吻嘴唇」「操干」「拔出」）。
  //   单一真源，供 DateSessionManager/GameMain 等收敛重复的 stateLabel/sceneLabel。
  stateLabel(state: CommandState): string {
    if (state.kind === 'withdraw') return WITHDRAW
    if (state.kind === 'ejaculate') return EJACULATE
    if (state.kind === 'none') return ''
    if (state.segments.length > 0) {
      const s = state.segments[0]
      return `${s.action}${s.start}${s.end !== '' ? '到' + s.end : ''}`
    }
    if (state.posture) return state.posture
    return '调教'
  }

  // ===== 指令派生（复合状态机） =====
  // V2 情欲专精降级：level 为「指令发出者（玩家）」的 lustLevel（见 LUST_LEVEL_SYSTEM.md §2.3）。
  // 未取到等级时按默认 1（最低档）处理，最保守不会跑出超等级形态。
  getCurrentCommand(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): void {
    if (optionParts === WITHDRAW) {
      this.currentState = withdrawCommandState();
      this.afterCommit();
      return;
    }
    if (optionParts === EJACULATE) {
      this.currentState = ejaculateCommandState();
      this.afterCommit();
      return;
    }

    const candidate = this.deriveCandidate(categoryIndex, categoryItem, optionParts, level);
    if (candidate === null) {
      console.warn(`[CommandSystem] 非法指令，已拒绝: ${this.categoryList[categoryIndex]} ${categoryItem} ${optionParts}`);
      return;
    }
    this.currentState = candidate;
    this.afterCommit();
  }

  // 供 UI 预判（置灰不可派生/非法选项）：选中该部位可否派生出合法指令。
  // V2 语义：仅反映「基础可达/合法」（体位词集+可达+部位唯一），不再含等级闸门；
  // 等级受限目标经降级派生仍非 null → 可点，不置灰（见 LUST_LEVEL_SYSTEM.md §3）。
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): boolean {
    if (optionParts === WITHDRAW || optionParts === EJACULATE) {
      return true;
    }
    return this.deriveCandidate(categoryIndex, categoryItem, optionParts, level) !== null;
  }

  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 派生但不 commit：
  // 返回从当前 currentState 派生给定 (category,item,part) 的完整候选态（供双主体空间兼容「玩家侧」过滤用），
  // 非法返回 null。与 getCurrentCommand 共用同一 deriveCandidate，但**不写入 currentState**，纯查询无副作用。
  deriveCandidateState(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): CommandState | null {
    const category = this.categoryList[categoryIndex];
    if (category === KISS || category === STROKE || category === SEX_CAT) {
      return this.deriveCandidate(categoryIndex, categoryItem, optionParts, level);
    }
    return null;
  }

  // ===== 旅客自动化：枚举当前全部合法候选 =====
  // 一次性罗列「从当前 currentState 可派生的全部合法完整候选」（TRAVELER_AUTOMATION_IMPL.md §2.1）。
  // deriveCandidate 是纯函数（只读 currentState、返回新态、不 commit），故遍历枚举不改变状态。
  // 遍历 categoryList × 各类别可选词集，对每个 (categoryItem, optionParts) 派生并收集非 null 候选。
  // [REVIEW A6] 注释订正：本入口返回「全部合法候选」——包含动作段（亲吻/爱抚）与纯体位/「A到B」转换态，
  //   「旅客候选池只放单段动作 + 受体位冷却的门控纯体位」的细化（§19.4）在调用方 `beginTravelerTurnDual`
  //   实现，不在本枚举层。本层只负责「不产 拔出/射精」特殊态（kind 非 normal 排除）。
  enumCommandCandidates(level: number = 1): CommandCandidate[] {
    const out: CommandCandidate[] = [];
    for (let ci = 0; ci < this.categoryList.length; ci++) {
      const category = this.categoryList[ci];
      const items = this.categoryParts[ci] ?? [];
      for (const item of items) {
        // 操干类别排除「停止」（其产出 拔出/射精，旅客候选池只放动作）
        if (category === SEX_CAT && item === '停止') {
          continue;
        }
        const parts = this.optionPartsOfCategory(ci, item);
        for (const part of parts) {
          const nextState = this.deriveCandidate(ci, item, part, level);
          if (nextState === null) {
            continue;
          }
          if (nextState.kind === 'withdraw' || nextState.kind === 'ejaculate') {
            continue;
          }
          out.push({ categoryIndex: ci, categoryItem: item, optionParts: part, nextState });
        }
      }
    }
    return out;
  }

  // 取某类别下某可选项对应的「可选部位/动作词集」：
  //   亲吻/爱抚 → 全部位表（optionPartsData['']）对应动作层(layer 0/1)的词集；
  //   操干       → 全部位表 layer 2 对应主动/被动子项的体位基础名。
  // [REVIEW S3] 层下标由「类别名」推导（categoryToLayerIndex），不再直接取 categoryIndex，
  //   解耦「层级」与「categoryList 排序」——categoryList 重排/插入不再静默错配层。
  private optionPartsOfCategory(categoryIndex: number, categoryItem: string): string[] {
    const allTable = this.optionPartsData[''];
    if (!allTable) {
      return [];
    }
    const category = this.categoryList[categoryIndex];
    const layerIndex = this.categoryToLayerIndex(category);
    if (layerIndex < 0) {
      return [];
    }
    const layer = allTable[layerIndex];
    if (!layer) {
      return [];
    }
    const words = layer[categoryItem];
    return Array.isArray(words) ? words : [];
  }

  // [REVIEW S3] 类别 → 词集层下标（亲吻=0、爱抚=1、操干=2；其余类别无直接词集层，返回 -1）。
  //   与 layerIndexOf(action)（按动作名亲吻/爱抚 → 0/1）配合，统一「层」约定，消除 categoryIndex 硬编码。
  private categoryToLayerIndex(category: string): number {
    if (category === KISS) return 0
    if (category === STROKE) return 1
    if (category === SEX_CAT) return 2
    return -1
  }

  // 统一纯函数：派生 + 校验。返回合法候选状态，非法返回 null。直接消费结构化 currentState，无字符串往返。
  // V2：在各级派生内按 level 降级产出，nextState 恒为玩家当前等级可执行形态；candidateLegal 硬约束不变，仅校验降级后的形态。
  private deriveCandidate(categoryIndex: number, categoryItem: string, optionParts: string, level: number): CommandState | null {
    const category = this.categoryList[categoryIndex];
    const cur = this.currentState;

    let nextState: CommandState | null;
    if (category === SEX_CAT) {
      nextState = this.derivePostureState(cur, optionParts, categoryItem, level);
    } else if (category === KISS || category === STROKE) {
      nextState = this.deriveActionState(cur, category, optionParts, level);
    } else {
      console.warn('[CommandSystem] 未知指令类别:', category);
      return null;
    }
    if (nextState === null) {
      return null;
    }

    if (!this.candidateLegal(nextState)) {
      return null;
    }
    return nextState;
  }

  private derivePostureState(state: CommandState, optionParts: string, categoryItem: string, level: number): CommandState {
    const newPosture = `${optionParts}（${categoryItem}）`;
    // 体位变更（新体位 ≠ 当前停留体位）：从「当前停留体位」单次转换到新体位。
    // 若当前已是转换态（含"到"），只取落点作为起点，保证最多一次「A到B」转换（不无限拼接成 A到B到C…）。
    // V2 ② 体位转换降级（§2.2）：体位转换（A到B）需 Lv2；Lv1 时直接确立 B（去"到"，无转换事件）。
    // [REVIEW M1 显式弃段] 面板选体位 = 明确「重设为纯体位」动作（SEGMENTS 清空），与 setCurrentCommand
    //   「体位+段共存」的共享体位回写路径语义不同——此处**有意丢弃已有亲吻/爱抚段**（选位即清动作）。
    //   若需在换位时保留段（对齐共享体位语义），应走 setCurrentCommand/bypassValidation 路径，而非面板派生。
    if (state.posture && state.posture !== newPosture) {
      const from = this.postureStay(state.posture);
      if (from === newPosture) {
        return { kind: 'normal', posture: newPosture, segments: [] };
      }
      if (level >= 2) {
        return { kind: 'normal', posture: `${from}到${newPosture}`, segments: [] };
      }
      return { kind: 'normal', posture: newPosture, segments: [] };
    }
    return { kind: 'normal', posture: newPosture, segments: [] };
  }

  // 取体位串的「停留体位」：若已是转换态（含"到"），取最后一个"到"之后的落点；否则返回自身。
  // [REVIEW S3] public（单一真源）：供 DateSessionManager 等收敛跨文件重复实现。
  postureStay(posture: string): string {
    const idx = posture.lastIndexOf(TO_MARK);
    return idx >= 0 ? posture.substring(idx + TO_MARK.length) : posture;
  }

  // [REVIEW S3] 校验体位名是否为合法体位（validPostures 列表之一，含（主动）/（被动）标记）。
  //   转换态（A到B）取末段体位（postureStay）判合法。单一真源，供 DateSessionManager.isValidPosture 委托。
  isValidPosture(posture: string): boolean {
    if (!posture) return false
    const stay = this.postureStay(posture)
    return this.validPostures.indexOf(stay) >= 0
  }

  // 统计字符串中某子串出现次数
  // [REVIEW Low] 简化为 split().length - 1（等价的子串计数，去掉手写 while 循环）。
  private countChar(s: string, sub: string): number {
    return s.split(sub).length - 1
  }

  /**
   * 复合派生：复合指令的"重点动作"= 末段动作（最新执行的动作）。
   * 规则：
   *   - 目标须在当前体位对应动作层词集内，否则返回 null（非法）。
   *   - 无段 → 新增动作段。
   *   - 新操作 == 末段动作（重点动作）→ 延伸末段（start→optionParts，可达时）；不可达 → 重置为单段新动作。
   *   - 新操作 != 末段动作（异动作）→
   *       仅1段 → 追加为新的末段（部位不重复）。
   *       已达2段 → 顶掉非末段段（index0），新动作置末段（部位不重复 vs 保留段）。
   * 约束：最多两段；一个部位只被动作一次；仅末段可延伸（前段无延伸）。
   */
  private deriveActionState(state: CommandState, action: string, optionParts: string, level: number): CommandState | null {
    // 目标合法性
    if (!this.isTargetIn(state.posture, action, optionParts)) {
      console.warn(`[CommandSystem] ${action}目标不在词集内: ${optionParts}`);
      return null;
    }

    // 带动作的指令仅允许一段体位：若当前是转换态（A到B），追加动作段时体位落定为末段停留体位（B）
    const next: CommandState = { kind: 'normal', posture: this.postureStay(state.posture), segments: [] };
    for (const s of state.segments) {
      next.segments.push({ action: s.action, start: s.start, end: s.end });
    }

    const count = next.segments.length;
    if (count === 0) {
      next.segments.push({ action: action, start: optionParts, end: '' });
      return next;
    }

    // V2 ③ 双段防御降级（§2.2）：若当前已存在 2 段而玩家不足 Lv3（历史/加载/局内降级等），
    // 一律降为「体位 + 新动作（末段）」单段，避免产出超等级双段形态。
    if (count >= 2 && level < 3) {
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    const last = next.segments[count - 1];
    // 同动作（重点动作）：从"停留点"(末段终点 end 优先，否则起点 start) 继续延伸
    if (last.action === action) {
      const stay = last.end !== '' ? last.end : last.start;
      // DUAL_ACTOR_COMMAND §2.4 放宽「原地连续重复」：
      // 取消"连续选同一部位原地不可派生"拦截（旧版 return null）。
      // 现已允许同一主体对同一部位连续重复动作 → 重置为单段「亲吻/爱抚X」，
      // 作为 §2.3「旅客侧无动作可行 → 降级为重复当前指令」用例的直接承载。
      // ⚠️ 严格保留「双段 used 部位唯一」：本分支只产单段（非两段叠加），
      //    candidateLegal 的 used 闸门及 segmentHasPart / segmentTargetOverlaps 不放宽。
      if (optionParts === stay) {
        next.segments = [{ action: action, start: optionParts, end: '' }];
        return next; // 原地重复当前单动作
      }
      if (this.canReach(stay, optionParts)) {
        // V2 ① 延伸降级（§2.2）：亲吻X到Y 需 Lv2。Lv1 时去延伸 → 重置为单段新目标（亲吻Y），丢弃前缀。
        if (level < 2) {
          next.segments = [{ action: action, start: optionParts, end: '' }];
          return next;
        }
        // 新段 = 亲吻[停留点]到[新目标]。如 亲吻额头到耳廓 + 亲吻额头 → 亲吻耳廓到额头
        next.segments[count - 1] = { action: action, start: stay, end: optionParts };
        return next;
      }
      // 不可达 → 重置为单段新动作
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    // 异动作：双段（亲吻并爱抚）需 Lv3；V2 ③ 双段降级（§2.2）：Lv<3 只产单段「新动作（末段）」。
    if (level < 3) {
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    // 异动作（Lv3）
    if (count < 2) {
      // 追加为新末段；被前置的原段必须收敛为单目标（去延伸，取其落点）
      if (this.segmentTargetOverlaps(next.segments, optionParts)) {
        return null;
      }
      const only = next.segments[0];
      const collapsed = this.collapseToSingle(only);
      next.segments = [collapsed];
      next.segments.push({ action: action, start: optionParts, end: '' });
      return next;
    }

    // 已达 2 段：顶掉非末段段（index 0），新动作置末段
    const kept = next.segments[count - 1];
    if (this.segmentHasPart(kept, optionParts)) {
      return null;
    }
    // 保留的末段将变成前段，须收敛为单目标（去延伸，取其落点）
    const collapsedKept = this.collapseToSingle(kept);
    next.segments = [collapsedKept, { action: action, start: optionParts, end: '' }];
    return next;
  }

  // 将动作段收敛为单目标：若有延伸(亲吻X到Y)则取其落点Y作为单目标
  private collapseToSingle(seg: LustSegment): LustSegment {
    if (seg.end !== '') {
      return { action: seg.action, start: seg.end, end: '' };
    }
    return { action: seg.action, start: seg.start, end: '' };
  }

  private segmentHasPart(seg: LustSegment, part: string): boolean {
    return seg.start === part || seg.end === part;
  }

  private segmentTargetOverlaps(segs: LustSegment[], part: string): boolean {
    for (const s of segs) {
      if (this.segmentHasPart(s, part)) {
        return true;
      }
    }
    return false;
  }

  // 纯校验：候选指令状态在硬约束下是否合法（体位/词集/延伸/部位唯一）。直接消费结构化 state，纯查询无副作用。
  private candidateLegal(state: CommandState): boolean {
    if (state.kind !== 'normal') return true
    // 体位转换最多一处「A到B」：含多个"到"的多段体位链非法（防御 derivePostureState 之外的构造）
    if (this.countChar(state.posture, TO_MARK) > 1) {
      return false;
    }
    // 体位合法（转换态直接取B落点，纯体位需在词表）
    const postureStay = this.postureStay(state.posture);
    if (state.posture.indexOf(TO_MARK) < 0 && state.posture !== '' && this.validPostures.indexOf(state.posture) < 0) {
      return false;
    }
    // 转换态：落点 B 须为合法体位
    if (state.posture.indexOf(TO_MARK) >= 0 && this.validPostures.indexOf(postureStay) < 0) {
      return false;
    }
    // 各段目标合法 + 延伸可达
    for (const seg of state.segments) {
      if (!this.isTargetIn(state.posture, seg.action, seg.start)) {
        return false;
      }
      if (seg.end !== '' && (this.isTargetIn(state.posture, seg.action, seg.end) === false
        || !this.canReach(seg.start, seg.end))) {
        return false;
      }
    }
    // 一个部位只被动作一次
    const used = new Set<string>();
    for (const seg of state.segments) {
      const parts = [seg.start, seg.end].filter(p => p !== '');
      for (const p of parts) {
        if (used.has(p)) {
          return false;
        }
        used.add(p);
      }
    }
    return true;
  }

  private syncSustainCommand(): void {
    // 持续体位 = 当前（normal）指令的「停留体位」（恒为单体位，落点 B，非转换态串）；特殊态无体位
    this.sustainPosture = (this.currentState.kind === 'normal') ? this.postureStay(this.currentState.posture) : '';
  }

  private afterCommit(): void {
    this.syncSustainCommand();
    const cmdStr = this.renderState(this.currentState);
    // B5-7：合法指令但「定位后仍无任何文本」才告警（含体位/转换纯体位整串直取路径），
    // 避免对可被组合覆盖的双段/降级场景误报。
    if (this.currentState.kind === 'normal') {
      const lookup = this.lookupScenario(this.currentState)
      if (!this.hasAnyLocatedText(this.currentState, lookup)) {
        console.warn(`[CommandSystem] 指令合法但定位后仍无文本: ${cmdStr}`);
      }
    }
    // [REVIEW Low] 调试残留：状态更新 trace 走门控 numericLog（受 LOG_NUMERIC_DETAIL 控制），不再裸 console.log。
    numericLog(`[CommandSystem] 已更新 // instant: ${cmdStr}  sustain: ${this.sustainPosture}`);
  }

  // B5-7：指令是否可通过任一渲染路径产文本：
  // 有动作段 → 看 precise / 任一单段语素 / 体位持续句；
  // 无动作段（纯体位 / 体位转换）→ 看整串（renderState）是否命中文本库。
  private hasAnyLocatedText(state: CommandState, lookup: ScenarioLookup): boolean {
    if (state.segments.length === 0) {
      return this.getStartParagraph(this.renderState(state)) !== null
    }
    if (lookup.precise || lookup.posturePart) return true
    for (const sp of lookup.segParts) {
      if (sp) return true
    }
    return false
  }

  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    const commandState = this.parseState(instantCommand);
    if (commandState.posture && commandState.segments.length === 0) {
      return null;
    }
    // 兼容旧结构：返回第一段动作信息（若有）
    const seg = commandState.segments[0];
    if (!seg) {
      return null;
    }
    return {
      subjectMain_1: commandState.posture ? commandState.posture.split('（')[0] : undefined,
      subjectBracket_1: commandState.posture ? commandState.posture.split('（')[1]?.replace('）', '') : undefined,
      action: seg.action,
      targetA: seg.start,
      targetB: seg.end !== '' ? seg.end : undefined
    };
  }

  // ===== 文本生成 =====
  // organizeLanguage：玩家当前指令预览/确认文本（§11 口径 A — origin 传「你」即以你为主动者）。
  organizeLanguage(_currentCategoryIndex: number, replaceText: string, originName?: string): string {
    let paragraph = ''
    if (this.currentState.kind === 'withdraw') {
      paragraph = this.getEndParagraph(this.sustainPosture);
      this.resetCommandState();
    } else if (this.currentState.kind === 'ejaculate') {
      this.resetCommandState();
      paragraph = '两人一起射精';
    } else {
      paragraph = this.organizeParagraph(this.currentState)
    }
    return this.injectSubjects(paragraph, originName, replaceText);
  }

  // 对任意 CommandState 产出一段（不 mutate currentState；供双指令拼贴渲染旅客令等非当前状态）。
  // 与 organizeLanguage 的当前态核心逻辑一致；withdraw 的收束句按该态自身体位取 end。
  // [DUAL_ACTOR_COMMAND §17.2 问题②] 增可选 opts.withoutResult：为 true 时各处用「去 result」渲染
  //   （`{action}，{body}。\n`，不拼 result 反应语素），供双指令拼贴的**前段 {a}** 使用——
  //   「且」连接后前段末尾不应提前出现「反应收束」语义；后段 {b} 与单玩家独立预览仍保留 result。
  organizeParagraph(state: CommandState, opts?: RenderOptions): string {
    const withoutResult = !!(opts && opts.withoutResult)
    let paragraph = ''
    let branch = ''
    if (state.kind === 'withdraw') {
      branch = '拔出收束'
      paragraph = this.getEndParagraph(this.postureStay(state.posture))
    } else if (state.kind === 'ejaculate') {
      branch = EJACULATE
      paragraph = '两人一起射精'
    } else if (state.kind === 'none') {
      branch = '开场占位'
      paragraph = `准备开始调教{target}...`
    } else {
      const lookup = this.lookupScenario(state)
      if (lookup.precise) {
        // 整串精写命中：文学优先（保留原行为）[体位持续句前言?] + 精写
        const holding = lookup.posturePart
        branch = '整串精写'
        paragraph = holding
          ? `${this.clause([holding.action, lookup.precise.action, lookup.precise.body], lookup.precise.result, withoutResult)}\n`
          : `${this.clause([lookup.precise.action, lookup.precise.body], lookup.precise.result, withoutResult)}\n`
      } else if (state.segments.length === 1 && lookup.segParts[0]) {
        const seg = lookup.segParts[0]
        branch = '单段命中'
        paragraph = lookup.posturePart
          ? `${this.clause([lookup.posturePart.action, seg.action, seg.body], seg.result, withoutResult)}\n`
          : `${this.clause([seg.action, seg.body], seg.result, withoutResult)}\n`
      } else if (state.segments.length === 2 && lookup.segParts[0] && lookup.segParts[1]) {
        branch = '双段口/手双轨'
        paragraph = this.composeDualTrack(lookup, state, withoutResult)
      } else if (state.segments.length === 0) {
        const sp = this.getStartParagraph(this.renderState(state))
        branch = sp ? '纯体位/转换直取' : '通用降级'
        paragraph = sp
          ? `${this.clause([sp.action, sp.body], sp.result, withoutResult)}\n`
          : this.fallbackParagraph(state)
      } else {
        branch = '通用降级'
        paragraph = this.fallbackParagraph(state)
      }
    }
    // 文本检索数据流日志：记录该指令实际产出的文本与命中的检索分支（供真机核对「调取的文本」）。
    travelerTrace(`[文本检索] ${branch}${withoutResult ? '(去result)' : ''}：${this.renderState(state)} → ${paragraph.replace(/\n/g, '')}`)
    return paragraph
  }

  // [DUAL_ACTOR_COMMAND §17.2 问题②] 句段构造：默认 `items…，result。`；withoutResult 时 `items…。`
  //   （去 result 反应语素，供双指令拼贴**前段 {a}** 使用——「且」连接后前段不应提前出现反应收束语义）。
  //   items 为动作语素（体位前缀/动作/身体/…按分支各自拼好的段），result 为反应语素（末置）。
  private clause(items: string[], result: string, withoutResult: boolean): string {
    const head = items.join('，')
    if (!head) {
      // [REVIEW R5] withoutResult 契约：即使 head 为空也返回 ''（不泄漏 result 反应语素）。
      //   此前 `return result？...` 会无视 withoutResult 直接把 result 写出来，与 §17.2「去 result」矛盾。
      return withoutResult ? '' : (result ? `${result}。` : '')
    }
    return withoutResult ? `${head}。` : `${head}，${result}。`
  }

  // 对任意 CommandState 产出文本并注入主体（§5.2 / §11 口径 A），供双指令拼贴渲染各令（玩家/旅客）完成句。
  // 视角参数（DUAL_ACTOR_COMMAND §11.2 口径 A，全局替换）：「你」恒指玩家（应用使用者）：
  //   - 玩家令：originValue = '你'（发声主动者=玩家第二人称）、targetValue = 约会对象名。
  //   - 旅客令：originValue = 约会对象名（发声主动者）、targetValue = '你'（玩家为接收者）。
  // 原签名二参 (replaceText?=接收者名, originName?=发起者名)——为配合口径 A 更名为 originValue/targetValue。
  renderParagraphFor(state: CommandState, originValue: string, targetValue?: string, opts?: RenderOptions): string {
    const paragraph = this.organizeParagraph(state, opts)
    return this.injectSubjects(paragraph, originValue, targetValue)
  }

  // B5-4 双段组合：口/手工具双轨，零动词提炼。
  // 亲吻段=口系（复用整句 action）；爱抚段=手系（去开头"你"，重框架）。
  // 形态：[体位前缀?] + 双动作并置 + 后段(result)收束。
  // 连接模板来自常量池 configs/TextTemplates（B5-6），运行时随机取一。
  // [DUAL_ACTOR_COMMAND §17.2 问题②] 增可选 withoutResult：为 true 时去掉后段时间收束的 result 反应语素。
  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 每段 {kiss}/{stroke} 语素拼入「action + body」：
  //   此前只用 action（stripYou(part.action)），导致双段口/手句丢身体描写（前段只剩动作、无 body）。
  //   现改为 `stripYou(action)，body`（无 body 时退化为纯 action），保留「一边…一边…」并列结构且身体描写齐全。
  private composeDualTrack(lookup: ScenarioLookup, state: CommandState, withoutResult: boolean = false): string {
    const segs = lookup.segParts
    const a = segs[0] ?? { action: '', body: '', result: '' }
    const b = segs[1] ?? { action: '', body: '', result: '' }
    // 段序的 action 类型：亲吻→口系；爱抚→手系
    const kinds = state.segments.map((s) => s.action)
    const kissPart = kinds[0] === KISS ? a : b
    const strokePart = kinds[0] === KISS ? b : a
    const kissAct = this.dualTrackClause(kissPart)
    const strokeAct = this.dualTrackClause(strokePart)
    // 从常量池随机取一条连接模板并填占位符（不强拆词）
    const tpl = DUAL_TRACK_TEMPLATES[Math.floor(Math.random() * DUAL_TRACK_TEMPLATES.length)]
    const joined = tpl.replace(/{kiss}/g, kissAct).replace(/{stroke}/g, strokeAct)
    const postureText = lookup.posturePart ? DUAL_TRACK_POSTURE_PREFIX.replace(/{posture}/g, lookup.posturePart.action) : ''
    // 收束用后段（末段/最新动作）的 result 反应句
    const closing = b.result
    return withoutResult ? `${postureText}${joined}。\n` : `${postureText}${joined}，${closing}。\n`
  }

  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 双段口/手单段语素：`stripYou(action)，body`（去句首「你」；
  //   有 body 时以「，body」续上，无 body 退化为纯 action）。保证双段句每段都带身体描写。
  private dualTrackClause(part: ScenarioPart): string {
    const act = this.stripYou(part.action)
    if (part.body && part.body.length > 0) {
      return `${act}，${part.body}`
    }
    return act
  }

  // 窄幅处理：去句首"你"，避免「你一边你…」式重复主语；不强拆词、不破坏自然度
  // [REVIEW M5 说明] 因文本库主语已统一为 {origin} 占位（§5.2/§11.1，944 处「你」→{origin}），
  //   本方法对当前库文本已是「空操作」（无字面「你」可去）；保留作为对「极少数未 {origin} 化的遗留文本」的防御性兜底。
  //   主体首现语义（{origin} 左起首个=发起者）在 §11–§14 已由真人核验口径 A 正确，不作行为改动。
  private stripYou(sentence: string): string {
    if (!sentence) return sentence
    return sentence.startsWith('你') ? sentence.substring(1) : sentence
  }

  // B5-2 通用降级句：按指定指令的动作类型生成一句兜底文本，杜绝空串
  private fallbackParagraph(state: CommandState): string {
    const seg = state.segments[state.segments.length - 1]
    const verb = seg ? (seg.action === '爱抚' ? '爱抚' : '亲吻') : '爱抚'
    return `你继续对{target}的${verb}。\n`
  }

  // 公开的指令状态重置（供每局开始调用，避免指令状态跨页面残留）
  resetCommandState(): void {
    this.sustainPosture = '';
    this.currentState = emptyCommandState();
  }

  // [DUAL_ACTOR_COMMAND §16.2 问题① + REVIEW R4] 直接把给定结构化指令设为 currentState（不经面板参数派生）。
  // 用途：局外带入的玩家初始指令 X 进局时写入 currentState，使玩家面板派生与
  //   旅客候选派生（getCurrentCommand / canDerive / enumCommandCandidates）的状态机基准都从 X 延续，
  //   避免带入令未设入 currentState 导致「选乳粒 → 独立爱抚乳粒」而非「爱抚胸肌到乳粒」的派生断连。
  // 与 getCurrentCommand 一致地回调 afterCommit（同步 sustainPosture / 文本告警 / 日志）。
  //
  // [R4 修复] 增加显式 bypassValidation 守卫：
  //   - 默认（bypassValidation=false）：做轻量合法性检查（normal 态的体位须为已知真实体位，
  //     且不含「A到B」转换态），非法时拒绝安装（保持与 getCurrentCommand「拒绝非法」一致），
  //     避免安装到「体位词集与动作段不匹配」导致后续 deriveCandidate→candidateLegal 全 null（面板整屏置灰）。
  //   - bypassValidation=true：仅「双主体共享体位回写」路径（DateSessionManager.applySharedPosture）使用，
  //     该语义本就是「强制应用对偶/落点体位并保留玩家既有段」，旧段对新体位词集可能不匹配是**有意为之**（§19），
  //     故显式放行并注释，避免误拦共享体位。**非该路径不得传 true**。
  setCurrentCommand(state: CommandState, bypassValidation: boolean = false): void {
    if (!state || state.kind !== 'normal') {
      this.currentState = state ? {
        kind: state.kind,
        posture: state.posture,
        segments: state.segments.map((s): LustSegment => ({ action: s.action, start: s.start, end: s.end }))
      } : emptyCommandState();
      this.afterCommit();
      return;
    }
    if (!bypassValidation) {
      // 轻量合法性守卫：体位若是真实体位（非转换态）则必须为已知体位，否则拒绝安装（对齐 getCurrentCommand 拒绝非法）。
      const posture = state.posture
      if (posture) {
        const isConversion = posture.indexOf(TO_MARK) >= 0
        const known = this.lustRates.postures[posture] !== undefined
        if (!isConversion && !known) {
          console.warn(`[CommandSystem] setCurrentCommand 拒绝安装非法体位：「${posture}」`)
          return
        }
      }
    }
    this.currentState = {
      kind: state.kind,
      posture: state.posture,
      segments: state.segments.map((s): LustSegment => ({ action: s.action, start: s.start, end: s.end }))
    };
    this.afterCommit();
  }

  getEndParagraph(sustainCommand: string): string {
    return this.textLibrary.endParagraph(sustainCommand);
  }

  getStartParagraph(instantCommand: string): ScenarioPart | null {
    return this.textLibrary.getStart(instantCommand);
  }

  getHoldingParagraph(sustainCommand: string): ScenarioPart | null {
    return this.textLibrary.getHoldingRandom(sustainCommand);
  }

  // ===== 文本定位器（B5-1：结构化定位骨架）=====
  // 按结构化 CommandState 分段定位语素，取代「整串打表」。
  // 查找顺序：整体钥命中的精写 prioritized → 未命中则逐段定位 → 组合器兜底。
  lookupScenario(state: CommandState): ScenarioLookup {
    const result: ScenarioLookup = { posturePart: null, segParts: [] }
    // 整串精写命中（文学优先）：normal 态且有动作段才尝试整串
    if (state.kind === 'normal' && state.segments.length > 0) {
      const full = this.renderState(state)
      const precise = this.getStartParagraph(full)
      result.precise = precise !== null ? precise : undefined
    }
    // 体位持续句：normal 态体位本体（sustainPosture 或当前 posture）
    result.posturePart = this.posturePartOf(state)
    // 逐段动作语素（体位内 → 无体位降级）
    result.segParts = state.segments.map((seg) => this.lookupSegment(state, seg))
    return result
  }

  // 体位持续句：取体位键的 holding[]（随机）或 start 作前缀句；无则 null
  private posturePartOf(state: CommandState): ScenarioPart | null {
    if (state.kind !== 'normal') return null
    const posture = state.posture
    if (!posture || posture.indexOf(TO_MARK) >= 0) return null
    return this.textLibrary.getHoldingRandom(posture) ?? this.textLibrary.getStart(posture)
  }

  // 单段动作语素定位：优先「体位+段」精确，否则降级到「无体位段」文本。
  // 候选键（via TextLibrary.actionCandidates）：体位你亲吻X到Y → 亲吻X到Y；单目标 → 亲吻X
  // kind==='normal' 守卫：体位+段 候选仅对常规态开放（与旧行为一致；actionCandidates 内部已校验体位非转换态）。
  private lookupSegment(state: CommandState, seg: LustSegment): ScenarioPart | null {
    const segKey = this.textLibrary.segmentKey(seg.action, seg.start, seg.end)
    const posture = state.kind === 'normal' ? state.posture : ''
    const keys = this.textLibrary.actionCandidates(posture, segKey)
    for (const k of keys) {
      const sp = this.textLibrary.getStart(k)
      if (sp !== null) return sp
    }
    return null
  }

  // 主体代词注入（DUAL_ACTOR_COMMAND §5.2 + §11 口径 A）。
  // 文本库已把主语占位统一为 {origin}（指令发声主动者） / {target}（指令接收者），两者语义互斥。
  // 替换规则（在组合文本完成后统一执行，粒度=整条指令串内成立；口径 A 全局替换）：
  //   {origin}（发声者）：
  // 第一个出现 → 替换为 originValue
  // 后续出现 → 如果 originValue 是「你」（玩家），用「你」；如果是旅客名，用「他」
  //   {target}（接收者）：
  // 第一个出现 → 替换为 targetValue
  // 后续出现 → 如果 targetValue 是「你」（玩家），用「你」；如果是旅客名，用「他」
  // 历史兼容：过去 {target} 全量替换为对象名、{origin} 填发起者名；现按口径 A「你/旅客名·其余他」收敛。
  injectSubjects(text: string, originValue?: string, targetValue?: string): string {
    // 如果文本为空，直接返回空字符串，无需处理
    if (!text) return text

    // 处理 {origin} 占位符（发声主动者视角）
    // originValue 为空或未传时，默认使用「你」
    const origin = (originValue && originValue.length > 0) ? originValue : '你'

    // 确定 {origin} 后续出现时的替代词
    // 如果 origin 是「你」（玩家），后续也用「你」
    // 如果 origin 是旅客名，后续用「他」
    const originSubsequent = (origin === '你') ? '你' : '他'

    // 检查文本中是否存在 {origin} 占位符
    if (text.indexOf('{origin}') >= 0) {
      // 用特殊逻辑替换 {origin}：
      // - 第一个出现的 {origin} 替换为 origin 值
      // - 后续出现的 {origin} 根据身份替换为「你」或「他」
      let originUsed = false  // 标记是否已经替换过第一个 {origin}
      text = text.replace(/{origin}/g, () => {
        // 如果是第一个 {origin}，使用 origin 值
        // 否则根据身份使用「你」或「他」
        const v = originUsed ? originSubsequent : origin
        originUsed = true  // 标记已处理过第一个
        return v
      })
    }

    // 处理 {target} 占位符（接收者视角）
    // targetValue 为空或未传时，默认使用「他」
    const target = (targetValue && targetValue.length > 0) ? targetValue : '他'

    // 确定 {target} 后续出现时的替代词
    // 如果 target 是「你」（玩家），后续也用「你」
    // 如果 target 是旅客名，后续用「他」
    const targetSubsequent = (target === '你') ? '你' : '他'

    // 检查文本中是否存在 {target} 占位符
    if (text.indexOf('{target}') >= 0) {
      // 用特殊逻辑替换 {target}：
      // - 第一个出现的 {target} 替换为 target 值
      // - 后续出现的 {target} 根据身份替换为「你」或「他」
      let targetUsed = false  // 标记是否已经替换过第一个 {target}
      text = text.replace(/{target}/g, () => {
        // 如果是第一个 {target}，使用 target 值
        // 否则根据身份使用「你」或「他」
        const v = targetUsed ? targetSubsequent : target
        targetUsed = true  // 标记已处理过第一个
        return v
      })
    }

    // 返回处理后的文本
    return text
  }

  // ===== 数值计算 =====
  // 结构化解析：输入 CommandState → LustCommandInfo（数值公式的结构化输入）
  parseLustInfo(state: CommandState): LustCommandInfo {
    const emptyInfo: LustCommandInfo = { baseKind: '', baseRate: 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    if (state.kind === 'none') return emptyInfo

    // 停止类（拔出/射精）：取 stop 表倍率
    if (state.kind === 'withdraw') {
      return { baseKind: WITHDRAW, baseRate: this.lustRates.stop[WITHDRAW] ?? 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    if (state.kind === 'ejaculate') {
      return { baseKind: EJACULATE, baseRate: this.lustRates.stop[EJACULATE] ?? 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }

    // 体位转换态：posture='A到B'，取 B 的体位倍率
    const trans = /^(.+?)（(.+?)）到(.+?)（(.+?)）$/.exec(state.posture)
    if (trans && trans.length >= 5) {
      const toP = `${trans[3]}（${trans[4]}）`
      return { baseKind: toP, baseRate: this.postureBaseRate(toP), syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    // 纯体位（无动作段）
    if (state.posture !== '' && this.lustRates.postures[state.posture] !== undefined) {
      return { baseKind: state.posture, baseRate: this.postureBaseRate(state.posture), syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    if (state.segments.length === 0) return emptyInfo

    // 基础动作/体位
    const hasPosture = state.posture !== '' && this.lustRates.postures[state.posture] !== undefined
    let baseKind: string, baseRate: number
    if (hasPosture) {
      baseKind = state.posture
      baseRate = this.postureBaseRate(state.posture)
    } else {
      baseKind = state.segments[0].action
      baseRate = this.categoryBaseRate(baseKind)
    }

    // 同调倍率：段1之后的动作的同调之和
    let syncRate = 0
    let baseBody = ''
    const syncBodies: string[] = []
    const syncActions: string[] = []
    baseBody = state.segments[0].start
    if (state.segments.length >= 2) {
      syncRate += this.categorySyncRate(state.segments[1].action)
      syncActions.push(state.segments[1].action)
      if (state.segments[1].start) syncBodies.push(state.segments[1].start)
      if (state.segments[1].end) syncBodies.push(state.segments[1].end)
    } else if (state.segments[0].end !== '') {
      syncRate += this.categorySyncRate(state.segments[0].action)
      syncActions.push(state.segments[0].action)
      syncBodies.push(state.segments[0].end)
    }

    return { baseKind, baseRate, syncRate, baseBody, syncBodies, syncActions }
  }

  private categoryBaseRate(action: string): number {
    const c = this.lustRates.categories[action]
    return c ? c.base : 0
  }
  private categorySyncRate(action: string): number {
    const c = this.lustRates.categories[action]
    return c ? c.sync : 0
  }
  private postureBaseRate(posture: string): number {
    const v = this.lustRates.postures[posture]
    return v !== undefined ? v : 0
  }

  // ===== 双主体（约会对象 partner / 玩家 player）解析与计算 =====
  // 双方共用指令基础倍率(lust_stats)，但敏感度部位与 LustProfile 数据各自独立。

  // 解析某 target 的"敏感度部位"（欢愉值主体器官）：
  //   [R1 修复] 双主体方向逆转（DUAL_ACTOR_COMMAND §5.1「主体与作用方向显式化」）下，
  //   initiator 须穿透到「动作分支」：
  //     - 该 target 是「指令发起方」(target===initiator) 时，发起方用自己的接触器官（亲吻=嘴唇、爱抚=手指）；
  //     - 该 target 是「被作用方」(target!==initiator) 时，用 baseBody（指令段 start 的部位）。
  //   默认 initiator='player'（玩家发起）时 `target===initiator` ⟺ `target==='player'`，保持现有语义零变化；
  //   旅客发起单指令传 'partner' 时动作分支随之翻转（修正此前「旅客亲吻脸颊→partner 算脸颊、player 算嘴唇」的反向错误）。
  //   体位：主动/被动决定鸡巴/后穴。DUAL_ACTOR_COMMAND §5.1：
  //       主动位（鸡巴）归「指令发起方」activeActor（initiator），被动位（后穴）归相对方。
  //       统一式：organ = ((target===activeActor) === postureActive) ? '鸡巴' : '后穴'
  private resolveLustBody(target: CalcTarget, info: LustCommandInfo, initiator: CalcTarget = 'player'): string {
    const posture = info.baseKind
    const isPosture = this.lustRates.postures[posture] !== undefined
    if (isPosture) {
      const active = posture.includes(ACTIVE_MARK)
      const result = (target === initiator) === active ? '鸡巴' : '后穴'
      return result
    }
    const action = info.baseKind // 亲吻/爱抚
    if (target === initiator) {
      // 发起方自己接触器官
      return action === STROKE ? STROKE_ORGAN : KISS_ORGAN
    }
    // 被作用方接收 baseBody
    return info.baseBody
  }

  // 解析某 target 的同调敏感度部位（与 syncBodies 一一对应；发起方按同调段动作换器官）。
  // [R1 修复] 增 initiator 参数：target===initiator 的一方按同调段动作取自己接触器官（亲吻=嘴唇/爱抚=手指），
  //   相对方取 info.syncBodies（目标部位）。默认 'player' 语义不变。
  private resolveSyncBodies(target: CalcTarget, info: LustCommandInfo, initiator: CalcTarget = 'player'): string[] {
    if (target !== initiator) {
      return info.syncBodies
    }
    const out: string[] = []
    for (let i = 0; i < info.syncActions.length; i++) {
      out.push(info.syncActions[i] === STROKE ? STROKE_ORGAN : KISS_ORGAN)
    }
    return out
  }

  // 解析某 target 的精力值性器官（亲吻/爱抚对「发起方」自己无性器官→返回''；
  //   被作用方若 baseBody 恰为鸡巴/后穴则取之。体位：主动/被动决定鸡巴/后穴，主动位归 initiator（§5.1）。
  // [R1 修复] 动作分支以 `target===initiator` 判定「发起方自己」，穿透 initiator 使旅客发起时方向逆转。
  private resolveEnergyOrgan(target: CalcTarget, info: LustCommandInfo, initiator: CalcTarget = 'player'): string {
    const isPosture = this.lustRates.postures[info.baseKind] !== undefined
    if (isPosture) {
      const active = info.baseKind.includes(ACTIVE_MARK)
      const result = (target === initiator) === active ? '鸡巴' : '后穴'
      return result
    }
    if (target === initiator) {
      // 发起方自己亲吻/爱抚，无性器官被刺激 → ''
      return ''
    }
    const body = info.baseBody
    if (body === '鸡巴' || body === '后穴') {
      return body
    }
    return ''
  }

  // 双主体欢愉值：公式同 calc，但敏感度部位按 target 解析，且各自用各自 persona。
  // 词条指令增伤按指令类型取：体位指令取体位增伤、亲吻取亲吻增伤、爱抚取爱抚增伤。
  // initiator：本条单指令的发起方（默认'player'；旅客发起单指令时传'partner'，见 §5.1）。
  calculateLustValueFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    const cmd = this.renderState(state)
    const info = this.parseLustInfo(state)
    const tag = target === 'player' ? '玩家' : '约会对象'
    if (!info.baseKind) {
      numericLog(`[数值/欢愉][${tag}] 指令无效或空，返回0 cmd=${cmd}`)
      return 0
    }
    const traitBonus = this.commandTraitBonus(info.baseKind, persona)
    const cmdTerm = 1 + info.baseRate * (1 + info.syncRate + traitBonus)
    const baseBodyNode = this.resolveLustBody(target, info, initiator)
    const syncNodes = this.resolveSyncBodies(target, info, initiator)
    let bodyTerm = 1
    let baseSens = 0
    let syncSens = 0
    if (baseBodyNode || syncNodes.length > 0) {
      baseSens = baseBodyNode ? persona.getBodySensitivity(baseBodyNode).base : 0
      for (const b of syncNodes) {
        syncSens += persona.getBodySensitivity(b).sync
      }
      const bodyBonus = baseBodyNode ? persona.getBodyBonus(baseBodyNode) : 0
      bodyTerm = 1 + baseSens * (1 + syncSens + bodyBonus)
    }
    const multiTerm = 1 + persona.getLustMultiplier()
    const lustBase = persona.getLustBaseValue()
    const result = lustBase * cmdTerm * bodyTerm * multiTerm
    // ===== 计算过程日志（受 LOG_NUMERIC_DETAIL 控制，见 DebugLog / LOG_GUIDE.md）=====
    const tsrc = persona.getTraitSource()
    const cmdSrc = this.commandTraitSource(info.baseKind, tsrc)
    numericLog(`[数值/欢愉][${tag}] 指令=${cmd}`)
    numericLog(`  基础类别/体位=${info.baseKind}，基础倍率baseRate=${info.baseRate.toFixed(4)}，同调倍率syncRate=${info.syncRate.toFixed(4)}，词条指令增伤=${traitBonus.toFixed(4)}，来源=[${cmdSrc}] 词条列表=[${this.srcJoined(tsrc)}]`)
    numericLog(`  指令乘区 cmdTerm = 1 + baseRate*(1+syncRate+词条) = 1 + ${info.baseRate}*(1+${info.syncRate}+${traitBonus}) = ${cmdTerm.toFixed(4)}`)
    numericLog(`  敏感度部位=${baseBodyNode || '(无)'}，base敏感度=${baseSens}；同调部位=${syncNodes.join(',') || '(无)'}，sync敏感度合计=${syncSens}`)
    const bodyBonusDbg = baseBodyNode ? persona.getBodyBonus(baseBodyNode) : 0
    const bodySrc = baseBodyNode ? (tsrc.bodies[baseBodyNode] ?? []) : []
    numericLog(`  词条部位增伤=${bodyBonusDbg.toFixed(4)}，身体乘区 bodyTerm = 1 + baseSens*(1+syncSens+词条) = 1 + ${baseSens}*(1+${syncSens}+${bodyBonusDbg}) = ${bodyTerm.toFixed(4)}，来源=[${bodySrc.join(',')}]`)
    numericLog(`  情欲基础值lustBase=${lustBase}，欢愉倍率=${persona.getLustMultiplier()}，倍率乘区 multiTerm = 1+${persona.getLustMultiplier()} = ${multiTerm.toFixed(4)}`)
    numericLog(`  欢愉值 = lustBase*cmdTerm*bodyTerm*multiTerm = ${lustBase}*${cmdTerm.toFixed(4)}*${bodyTerm.toFixed(4)}*${multiTerm.toFixed(4)} = ${result.toFixed(4)}`)
    return result
  }

  // 当前指令类别对应的来源词条：体位取该体位，亲吻取 kiss，爱抚取 stroke
  private commandTraitSource(baseKind: string, src: TraitSource): string[] {
    if (this.lustRates.postures[baseKind] !== undefined) {
      return src.postures[baseKind] ?? []
    }
    if (baseKind === KISS) {
      return src.kiss
    }
    if (baseKind === STROKE) {
      return src.stroke
    }
    return []
  }

  // 汇总所有来源词条名（去重，供确认角色挂了哪些生效词条）
  private srcJoined(src: TraitSource): string {
    const all: string[] = []
    for (const n of src.kiss) if (all.indexOf(n) < 0) all.push(n)
    for (const n of src.stroke) if (all.indexOf(n) < 0) all.push(n)
    for (const n of src.energy) if (all.indexOf(n) < 0) all.push(n)
    for (const n of src.stamina) if (all.indexOf(n) < 0) all.push(n)
    for (const n of src.sex) if (all.indexOf(n) < 0) all.push(n)
    for (const k of Object.keys(src.postures)) {
      for (const n of src.postures[k]) if (all.indexOf(n) < 0) all.push(n)
    }
    for (const k of Object.keys(src.bodies)) {
      for (const n of src.bodies[k]) if (all.indexOf(n) < 0) all.push(n)
    }
    return all.join(',')
  }

  // 指令词条增伤：体位指令取 getPostureBonus，亲吻取 getKissBonus，爱抚取 getStrokeBonus
  private commandTraitBonus(baseKind: string, persona: PersonaProvider): number {
    if (this.lustRates.postures[baseKind] !== undefined) {
      return persona.getPostureBonus(baseKind)
    }
    if (baseKind === KISS) {
      return persona.getKissBonus()
    }
    if (baseKind === STROKE) {
      return persona.getStrokeBonus()
    }
    return 0
  }

  // 双主体精力值：敏感度 = target 的性器官；亲吻/爱抚对玩家没有性器官 → 敏感度自然为 0（仍走完整公式）。
  // 词条精力增伤作为「独立乘区」乘入：(1 + energyBonus)。
  // initiator：本条单指令发起方（默认'player'，见 §5.1）。
  calculateEnergyValueFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    const cmd = this.renderState(state)
    const info = this.parseLustInfo(state)
    const tag = target === 'player' ? '玩家' : '约会对象'
    if (!info.baseKind) {
      return 0
    }
    const energyBonus = persona.getEnergyBonus()
    const organ = this.resolveEnergyOrgan(target, info, initiator)
    const sens = organ ? persona.getBodySensitivity(organ).base : 0
    const value = sens * (1 + info.baseRate) * (1 + persona.getLustMultiplier()) * (1 + energyBonus)
    // ===== 计算过程日志（受 LOG_NUMERIC_DETAIL 控制）=====
    const enSrc = persona.getTraitSource().energy
    numericLog(`[数值/精力][${tag}] 指令=${cmd}，精力敏感度部位=${organ || '(无)'}，性器官敏感度.base=${sens}（亲吻/爱抚无性器官→置0），词条精力增伤=${energyBonus.toFixed(4)}，来源=[${enSrc.join(',')}]`)
    numericLog(`  基础倍率baseRate=${info.baseRate}（来源：${this.lustRates.postures[info.baseKind] !== undefined ? '体位[' + info.baseKind + ']' : '类别[' + info.baseKind + ']'}），欢愉倍率=${persona.getLustMultiplier()}`)
    numericLog(`  精力值 = 敏感度*(1+baseRate)*(1+欢愉倍率)*(1+精力词条) = ${sens}*(1+${info.baseRate})*(1+${persona.getLustMultiplier()})*(1+${energyBonus}) = ${value.toFixed(4)}`)
    return value
  }

  // 双主体射精扣体力：性器官敏感度 × (1 + 欢愉倍率 + 射精词条)
  // initiator：本条单指令发起方（默认'player'，见 §5.1）。
  ejacStaminaCostFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    const cmd = this.renderState(state)
    const info = this.parseLustInfo(state)
    const tag = target === 'player' ? '玩家' : '约会对象'
    if (!info.baseKind) return 0
    const sexBonus = persona.getSexBonus()
    const organ = this.resolveEnergyOrgan(target, info, initiator)
    const sens = organ ? persona.getBodySensitivity(organ).base : 0
    const cost = sens * (1 + persona.getLustMultiplier() + sexBonus)
    // ===== 计算过程日志（受 LOG_NUMERIC_DETAIL 控制）=====
    const sexSrc = persona.getTraitSource().sex
    numericLog(`[数值/射精体力][${tag}] 指令=${cmd}，性器官=${organ || '(无)'}，敏感度.base=${sens}，欢愉倍率=${persona.getLustMultiplier()}，射精词条=${sexBonus}，来源=[${sexSrc.join(',')}]`)
    numericLog(`  射精扣体力 = 敏感度*(1+欢愉倍率+射精词条) = ${sens}*(1+${persona.getLustMultiplier()}+${sexBonus}) = ${cost.toFixed(4)}`)
    return cost
  }

  // ===== 精力值计算 =====
  // 精力值 = 性器官基础敏感度(base) × (1 + 基础倍率) × (1 + 欢愉倍率)
  // 规则：
  //   - 有体位：主动位刺激约会对象后穴→取“后穴”敏感度；被动位刺激约会对象鸡巴→取“鸡巴”敏感度。
  //   - 无体位（亲吻/爱抚）：取指令目标部位，若为鸡巴/后穴则取之，否则非性器官敏感度为 0。
  //   - 基础倍率：有体位取体位倍率，无体位取动作类（亲吻/爱抚）基础倍率。

  // ===== 体力值计算 =====
  // 是否性交体位指令（used for 体位扣体 / 冷却禁体位）
  isPostureCommand(state: CommandState): boolean {
    if (state.kind !== 'normal') return false
    const posture = state.posture
    if (!posture) return false
    // 是否为真实体位（不是“A到B”的转换态）
    if (posture.indexOf(TO_MARK) >= 0) return false
    return this.lustRates.postures[posture] !== undefined
  }

  // 体位基础倍率（供体力/射精计算）
  postureRateOf(state: CommandState): number {
    if (state.kind !== 'normal') return 0
    const posture = state.posture
    if (!posture) return 0
    return this.postureBaseRate(posture)
  }

  // 有体位指令扣除体力：体位基础倍率 × (1 + 欢愉倍率 + 体位词条增益)
  staminaCostByPosture(state: CommandState, persona: PersonaProvider): number {
    if (!this.isPostureCommand(state)) return 0
    const cmd = this.renderState(state)
    const rate = this.postureRateOf(state)
    const staminaBonus = persona.getStaminaBonus()
    const cost = rate * (1 + persona.getLustMultiplier() + staminaBonus)
    // ===== 计算过程日志（受 LOG_NUMERIC_DETAIL 控制）=====
    const stSrc = persona.getTraitSource().stamina
    numericLog(`[数值/体位体力] 指令=${cmd}，体位倍率=${rate}（来源lust_stats.postures），欢愉倍率=${persona.getLustMultiplier()}，体位词条=${staminaBonus}，来源=[${stSrc.join(',')}]`)
    numericLog(`  体位扣体力 = rate*(1+欢愉倍率+体位词条) = ${rate}*(1+${persona.getLustMultiplier()}+${staminaBonus}) = ${cost.toFixed(4)}`)
    return cost
  }
}

