// managers/CommandSystem.ets
// 指令系统 + 数值系统 合并模块。
// 确定指令即确定数值：一条指令（结构化 CommandState/currentState 为真源）解析出
// [基础动作/体位、同调动作、部位]，进而算出欢愉值。
// currentState/sustainPosture 是结构化真源；字符串仅在被需要（文本查键/日志）时经 renderState 瞬时生成。
// parser/数值/文本均直接消费结构化状态，无「序列化→反序列化」往返。
// 为未来 人物系统/词条系统 预留可插拔 PersonaProvider 接口。

// [REVIEW S1] util/resourceManager imports 已随数值/文本/派生聚簇拆出而不再使用（各聚簇文件各自按需导入），移除。

import { BodySensitivity, TraitSource } from '../models/Character'
import { EJAC_COOL_DURATION, DEFAULT_LUST_BASE_VALUE, DEFAULT_PLEASURE_BAR_CAP } from '../configs/GameConfig'
import { TextLibrary, MARK, TextSchema } from '../utils/TextLibrary'
import { numericLog, warnLog } from '../utils/DebugLog'
// [REVIEW S1] 人物参数提供者层（PersonaProvider/LustProfileProvider/emptyTraitSource）
import { PersonaProvider, LustProfileProvider, emptyTraitSource } from './PersonaProvider'

// [REVIEW S1] 词集/词表构建层已拆出至 `managers/CommandVocabulary.ets`（`StringListDict`/`ReachabilityTable`/`CommandVocabulary`/`buildVocabulary`）。
// 下方 import：本模块内可直接使用，且向既有 `import { StringListDict } from './CommandSystem'`（GameDataLoader 等）重导出。
// [REVIEW S1] 数值引擎已拆出至 `managers/LustCalculator.ets`；文本组合已拆出至 `managers/CommandTextComposer.ets`；派生状态机已拆出至 `managers/CommandDeriver.ets`。
import { LustCalculator, LustCalcContext } from './LustCalculator'
import { CommandTextComposer, TextComposerContext } from './CommandTextComposer'
import { CommandDeriver, DeriverContext } from './CommandDeriver'
import { StringListDict, ReachabilityTable, CommandVocabulary, buildVocabulary } from './CommandVocabulary'
// [REVIEW S1] 指令系统共享关键词常量（魔法串收敛单一真源），供 S1 拆分出的派生/文本/数值聚簇文件共用。
import { KISS, STROKE, KISS_ORGAN, STROKE_ORGAN, TO_MARK, WITHDRAW, EJACULATE, ACTIVE_MARK, SEX_CAT } from '../configs/CommandKeys'
import {
  CommandKind, LustSegment, CommandState, CalcTarget, CategoryRate, LustRates, LustCommandInfo,
  ScenarioPart, ScenarioLookup, CommandParseResult, RenderOptions, CommandCandidate
} from '../models/CommandTypes'
export { LustCalculator, CommandTextComposer, CommandDeriver }
export { StringListDict, ReachabilityTable, CommandVocabulary, buildVocabulary }
export { KISS, STROKE, KISS_ORGAN, STROKE_ORGAN, TO_MARK, WITHDRAW, EJACULATE, ACTIVE_MARK, SEX_CAT }
export {
  CommandKind, LustSegment, CommandState, CalcTarget, CategoryRate, LustRates, LustCommandInfo,
  ScenarioPart, ScenarioLookup, CommandParseResult, RenderOptions, CommandCandidate
}

// [REVIEW S1] ScenarioPart/ScenarioLookup/CommandParseResult/RenderOptions/CommandCandidate 文本/候选类型单真源已迁至 `models/CommandTypes.ets`（见顶部 import+export）。

// 静态工厂：构造空 / 拔出 / 射精 等特殊态
export const emptyCommandState = (): CommandState => ({ kind: 'none', posture: '', segments: [] })
export const withdrawCommandState = (): CommandState => ({ kind: 'withdraw', posture: '', segments: [] })
export const ejaculateCommandState = (): CommandState => ({ kind: 'ejaculate', posture: '', segments: [] })

// [REVIEW S1] CalcTarget/CategoryRate/LustRates/LustCommandInfo 数值类型单真源已迁至 `models/CommandTypes.ets`（见文件顶部 import+export）。

// [REVIEW S1] RenderOptions 文本渲染选项单真源已迁至 `models/CommandTypes.ets`（见顶部 import+export）。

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

// [REVIEW S1] 指令系统共享关键词常量下沉至 configs/CommandKeys（魔法串收敛单一真源），
// 供 S1 拆分出的派生/文本/数值聚簇文件共用。import 在文件顶部，export 保持本模块内直接使用语义。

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

  // [REVIEW S1] 数值引擎委托（LustCalculator：从本类拆出的第三聚簇）。
  private readonly lustCalc: LustCalculator

  // [REVIEW S1] 文本组合委托（CommandTextComposer：从本类拆出的第四聚簇）。
  private readonly textComposer: CommandTextComposer

  // [REVIEW S1] 派生状态机委托（CommandDeriver：从本类拆出的第五聚簇；纯派生/校验，不写回状态）。
  private readonly deriver: CommandDeriver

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

    // [REVIEW S1] 派生引擎上下文：只读数据表 + currentState 只读回调（deriveCandidate 的派生基准）。
    const deriverCtx: DeriverContext = {
      categoryList: this.categoryList,
      categoryParts: this.categoryParts,
      optionPartsData: this.optionPartsData,
      validPostures: this.validPostures,
      validTargets: this.validTargets,
      reachability: this.reachability,
      currentState: (): CommandState => this.currentState
    }
    this.deriver = new CommandDeriver(deriverCtx);

    // [REVIEW S1] 数值引擎上下文：lustRates 数据 + renderState 日志回调（仅计算日志回显用，不承载状态机）。
    const calcCtx: LustCalcContext = {
      lustRates: this.lustRates,
      renderState: (s: CommandState): string => this.renderState(s)
    }
    this.lustCalc = new LustCalculator(calcCtx);

    // [REVIEW S1] 文本组合器上下文：textLibrary + 结构化姿态回调（parseState/renderState/postureStay）+
    //   当前态读取/状态重置（organizeLanguage 生成时按当前态处理）。
    const textCtx: TextComposerContext = {
      textLibrary: this.textLibrary,
      parseState: (cmd: string): CommandState => this.parseState(cmd),
      renderState: (s: CommandState): string => this.renderState(s),
      postureStay: (posture: string): string => this.postureStay(posture),
      currentState: (): CommandState => this.currentState,
      sustainPosture: (): string => this.sustainPosture,
      resetCommandState: (): void => this.resetCommandState()
    }
    this.textComposer = new CommandTextComposer(textCtx);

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

  // [REVIEW A5] 当前指令状态的「复制只读」出口（copy-on-read）：返回 currentState 的结构化副本，
  //   使外部读取方不得通过引用改写内部状态；写回一律经 getCurrentCommand/setCurrentCommand（commit 路径）。
  copyCurrentCommand(): CommandState {
    const segments = this.currentState.segments.map((s): LustSegment => ({ action: s.action, start: s.start, end: s.end }));
    return { kind: this.currentState.kind, posture: this.currentState.posture, segments };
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

  // [REVIEW S1] 词集访问方法（layerIndexOf/postureWords/canReach/isTargetIn）随派生聚簇拆出至 `managers/CommandDeriver.ets`（唯一使用者）。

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

  // ===== 指令派生（CommandDeriver 委托）=====
  // [REVIEW S1] 派生/校验逻辑已拆出至 `managers/CommandDeriver.ets`（纯派生、不写回状态）；
  //   本类保留「状态落盘 + 对外门面」：getCurrentCommand 派生出候选后写回 currentState 并 afterCommit，
  //   canDerive/deriveCandidateState/enumCommandCandidates/postureStay/isValidPosture 委托之（签名不变）。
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

    const candidate = this.deriver.deriveCandidate(categoryIndex, categoryItem, optionParts, level);
    if (candidate === null) {
      console.warn(`[CommandSystem] 非法指令，已拒绝: ${this.categoryList[categoryIndex]} ${categoryItem} ${optionParts}`);
      return;
    }
    this.currentState = candidate;
    this.afterCommit();
  }

  // 供 UI 预判（置灰不可派生/非法选项）：委托 CommandDeriver。
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): boolean {
    return this.deriver.canDerive(categoryIndex, categoryItem, optionParts, level);
  }

  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 派生但不 commit：委托 CommandDeriver。
  deriveCandidateState(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): CommandState | null {
    return this.deriver.deriveCandidateState(categoryIndex, categoryItem, optionParts, level);
  }

  // 旅客自动化：枚举当前全部合法候选：委托 CommandDeriver。
  enumCommandCandidates(level: number = 1): CommandCandidate[] {
    return this.deriver.enumCommandCandidates(level);
  }

  // 取体位串的「停留体位」：委托 CommandDeriver（单一真源，供 DateSessionManager/TameDataManager 收敛）。
  postureStay(posture: string): string {
    return this.deriver.postureStay(posture);
  }

  // 校验体位名是否为合法体位：委托 CommandDeriver（单一真源）。
  isValidPosture(posture: string): boolean {
    return this.deriver.isValidPosture(posture);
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
    // [REVIEW A5] 告警走 DebugLog.warnLog（统一日志门面 + LOG_DETAIL_WARN 开关），不再散落裸 console.warn。
    if (this.currentState.kind === 'normal') {
      const lookup = this.textComposer.lookupScenario(this.currentState)
      if (!this.textComposer.hasAnyLocatedText(this.currentState, lookup)) {
        warnLog(`[CommandSystem] 指令合法但定位后仍无文本: ${cmdStr}`);
      }
    }
    // [REVIEW Low] 调试残留：状态更新 trace 走门控 numericLog（受 LOG_NUMERIC_DETAIL 控制），不再裸 console.log。
    numericLog(`[CommandSystem] 已更新 // instant: ${cmdStr}  sustain: ${this.sustainPosture}`);
  }

  // [REVIEW S1] hasAnyLocatedText 已随文本组合聚簇拆出至 `managers/CommandTextComposer.ets`。

  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    return this.textComposer.parseInstantCommand(instantCommand);
  }

  // ===== 文本生成（CommandTextComposer 委托）=====
  // [REVIEW S1] 文本组合/定位逻辑已拆出至 `managers/CommandTextComposer.ets`，
  //   本类仅保留对外委托门面（organizeLanguage/organizeParagraph/renderParagraphFor 等），
  //   消费方（TameDataManager/GameMain/DateSessionManager）方法签名保持不变。
  organizeLanguage(_currentCategoryIndex: number, replaceText: string, originName?: string): string {
    return this.textComposer.organizeLanguage(_currentCategoryIndex, replaceText, originName);
  }

  organizeParagraph(state: CommandState, opts?: RenderOptions): string {
    return this.textComposer.organizeParagraph(state, opts);
  }

  renderParagraphFor(state: CommandState, originValue: string, targetValue?: string, opts?: RenderOptions): string {
    return this.textComposer.renderParagraphFor(state, originValue, targetValue, opts);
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

  // ===== [REVIEW S1] 数值引擎聚簇已拆出至 `managers/LustCalculator.ets` =====
  // 本类仅保留对外「委托门面」，逻辑与公式全部在 LustCalculator（注入 lustRates + renderState 日志回调），
  // 消费方（TameDataManager/DateSessionManager）对 CommandSystem 的方法签名保持不变。
  parseLustInfo(state: CommandState): LustCommandInfo {
    return this.lustCalc.parseLustInfo(state);
  }

  // 双主体欢愉值：委托 LustCalculator。
  calculateLustValueFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    return this.lustCalc.calculateLustValueFor(target, state, persona, initiator);
  }

  // 双主体精力值：委托 LustCalculator。
  calculateEnergyValueFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    return this.lustCalc.calculateEnergyValueFor(target, state, persona, initiator);
  }

  // 双主体射精扣体力：委托 LustCalculator。
  ejacStaminaCostFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    return this.lustCalc.ejacStaminaCostFor(target, state, persona, initiator);
  }

  // 是否性交体位指令（委托 LustCalculator）。
  isPostureCommand(state: CommandState): boolean {
    return this.lustCalc.isPostureCommand(state);
  }

  // 体位基础倍率（委托 LustCalculator）。
  postureRateOf(state: CommandState): number {
    return this.lustCalc.postureRateOf(state);
  }

  // 有体位指令扣除体力（委托 LustCalculator）。
  staminaCostByPosture(state: CommandState, persona: PersonaProvider): number {
    return this.lustCalc.staminaCostByPosture(state, persona);
  }

}

