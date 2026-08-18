// managers/CommandSystem.ets
// 指令系统 + 数值系统 合并模块。
// 确定指令即确定数值：一条指令串可解析出 [基础动作/体位、同调动作、部位]，进而算出欢愉值。
// 指令串是唯一真源(instantCommand/sustainCommand)，派生/数值/文本用时经 parseState 解析。
// 为未来 人物系统/词条系统 预留可插拔 PersonaProvider 接口。

import util from '@ohos.util';
import resourceManager from '@ohos.resourceManager';
import { LustProfile, BodySensitivity, TraitGains, TraitSource } from '../models/Character'
import { EJAC_COOL_DURATION, DEFAULT_LUST_BASE_VALUE, DEFAULT_PLEASURE_BAR_CAP } from '../configs/GameConfig'
import { sumTraits } from '../configs/TraitConfig'

export type StringListDict = Record<string, string[]>;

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

export interface ScenarioSustain {
  type: 'sustain'
  start: ScenarioPart
  holding: ScenarioPart[]
  end: ScenarioPart
}
export interface ScenarioInstant {
  type: 'instant'
  start: ScenarioPart
}
export interface ScenarioPart {
  action: string
  body: string
  result: string
}
export type ScenarioMap = ScenarioSustain | ScenarioInstant

// 动作可达规则：键=起点目标词，值=允许延伸到的终点目标词数组
export type ReachabilityTable = Record<string, string[]>;

// 指令派生所需的三类合法词表
export interface CommandVocabulary {
  validPostures: string[];   // 合法体位，如 传教士位（主动）
  validTargets: string[];    // 合法动作目标词（亲吻/爱抚可到达的部位）
  reachability: ReachabilityTable; // 动作 X到Y 延伸可达性
}

// 单个动作段：亲吻X / 亲吻X到Y / 爱抚X / 爱抚X到Y
export interface LustSegment {
  action: string // 亲吻 | 爱抚
  start: string  // 起点部位
  end: string    // 终点部位（'' 表示单目标无延伸）
}

// 复合状态：体位 + 动作段列表（亲吻/爱抚各最多一个）
export interface CommandState {
  posture: string // 体位名（含标记）或 ''（无体位）
  segments: LustSegment[] // 0-2 段（亲吻/爱抚各最多一个）
}

// 动作类别（亲吻/爱抚）基础倍率与同调倍率
export interface CategoryRate {
  base: number
  sync: number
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
 * 人物参数提供者（可插拔接口）。
 * 词条增益按「指令类型 / 体位 / 部位」分维度查询，取值来自对 LustProfile.traits 的即时聚合。
 */
export interface PersonaProvider {
  getLustBaseValue(): number;
  getBodySensitivity(body: string): BodySensitivity;
  getKissBonus(): number; // 亲吻增伤（指令乘区）
  getStrokeBonus(): number; // 爱抚增伤（指令乘区）
  getPostureBonus(posture: string): number; // 体位增伤（按完整体位名）
  getBodyBonus(body: string): number; // 身体增伤（按 20 部位名）
  getEnergyBonus(): number; // 精力增伤（独立乘区）
  getStaminaBonus(): number; // 体位行动扣体力
  getSexBonus(): number; // 射精扣体力
  getLustMultiplier(): number;
  getPleasureBarCap(): number;
  getTraitSource(): TraitSource; // 各维度来源词条名（供数值日志回显）
}

export class LustProfileProvider implements PersonaProvider {
  private profile: LustProfile;
  private gainsCache: TraitGains | null = null;
  constructor(profile: LustProfile) {
    this.profile = profile;
  }
  getLustBaseValue(): number {
    return this.profile ? this.profile.lustBaseValue : 0;
  }
  getBodySensitivity(body: string): BodySensitivity {
    const s = this.profile && this.profile.bodySensitivity ? this.profile.bodySensitivity[body] : undefined;
    return s ? s : { base: 0, sync: 0 };
  }
  getKissBonus(): number {
    return this.gains().kissBonus;
  }
  getStrokeBonus(): number {
    return this.gains().strokeBonus;
  }
  getPostureBonus(posture: string): number {
    const g = this.gains();
    return g.postureBonuses[posture] ?? 0;
  }
  getBodyBonus(body: string): number {
    const g = this.gains();
    return g.bodyBonuses[body] ?? 0;
  }
  getEnergyBonus(): number {
    return this.gains().energyBonus;
  }
  getStaminaBonus(): number {
    return this.gains().staminaBonus;
  }
  getSexBonus(): number {
    return this.gains().sexBonus;
  }
  getLustMultiplier(): number {
    return this.profile ? this.profile.lustMultiplier : 0;
  }
  getPleasureBarCap(): number {
    return this.profile ? this.profile.pleasureBarCap : 100;
  }
  // 词条增益优先取 buildProfile 已算好的一次性缓存（profile.traitGains），
  // 缺失时懒算一次；同一 provider 实例内后续 get*Bonus 复用，避免多次重复聚合。
  private gains() {
    if (this.profile && this.profile.traitGains) {
      return this.profile.traitGains;
    }
    if (!this.gainsCache) {
      this.gainsCache = sumTraits(this.profile && this.profile.traits ? this.profile.traits : []);
    }
    return this.gainsCache;
  }

  // 各维度来源词条名（供数值日志回显）；无则回空 map
  getTraitSource(): TraitSource {
    if (this.profile && this.profile.traitSource) {
      return this.profile.traitSource;
    }
    return emptyTraitSource();
  }
}

// 空来源兜底
let _emptySource: TraitSource | null = null;
function emptyTraitSource(): TraitSource {
  if (!_emptySource) {
    _emptySource = {
      kiss: [], stroke: [], energy: [], stamina: [], sex: [],
      postures: {}, bodies: {}
    };
  }
  return _emptySource;
}

// 指令引擎外部数据上下文
export interface CommandSystemContext {
  optionPartsData: Record<string, StringListDict[]>;
  categoryList: string[];
  categoryParts: string[][];
  scenarioInteraction: Record<string, ScenarioMap>;
  reachability: ReachabilityTable;
  lustRates: LustRates;
}

const KISS = '亲吻';
const STROKE = '爱抚';
const MARK = '并';

export class CommandSystem {
  readonly optionPartsData: Record<string, StringListDict[]> = {}
  readonly categoryList: string[] = []
  readonly categoryParts: string[][] = []
  readonly scenarioInteraction: Record<string, ScenarioMap> = {}
  readonly lustRates: LustRates = { categories: {}, postures: {}, stop: {} }

  private readonly validPostures: string[] = []
  private readonly validTargets: string[] = []
  private readonly reachability: ReachabilityTable = {}

  instantCommand: string = ''
  sustainCommand: string = ''

  private persona: PersonaProvider;

  constructor(context: CommandSystemContext, persona?: PersonaProvider) {
    this.optionPartsData = context.optionPartsData;
    this.categoryList = context.categoryList;
    this.categoryParts = context.categoryParts;
    this.scenarioInteraction = context.scenarioInteraction;
    this.lustRates = context.lustRates;

    const vocab = CommandSystem.buildVocabulary(context.optionPartsData, context.reachability);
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

  private static buildVocabulary(
    optionPartsData: Record<string, StringListDict[]>,
    reachTable: ReachabilityTable
  ): CommandVocabulary {
    const postureSet: Set<string> = new Set();
    for (const key of Object.keys(optionPartsData)) {
      if (key.trim()) postureSet.add(key);
    }
    const targetSet: Set<string> = new Set();
    const categoryKeys: string[] = ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢'];
    for (const key of Object.keys(optionPartsData)) {
      const layers: StringListDict[] = optionPartsData[key];
      if (!Array.isArray(layers)) continue;
      for (const layer of layers) {
        if (!layer || typeof layer !== 'object') continue;
        for (const catKey of categoryKeys) {
          const words: string[] = layer[catKey];
          if (Array.isArray(words)) {
            for (const w of words) targetSet.add(w);
          }
        }
      }
    }
    const filteredReach: ReachabilityTable = {};
    for (const from of Object.keys(reachTable)) {
      if (targetSet.has(from)) {
        filteredReach[from] = reachTable[from].filter(w => targetSet.has(w));
      }
    }
    return {
      validPostures: Array.from(postureSet),
      validTargets: Array.from(targetSet),
      reachability: filteredReach
    };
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
  getScenarioInteraction(): Record<string, ScenarioMap> {
    return this.scenarioInteraction;
  }

  // ===== 词集访问 =====
  private postureWords(posture: string, action: string): Set<string> {
    const key = posture === '' ? '' : posture;
    const layers = this.optionPartsData[key];
    const out: Set<string> = new Set();
    if (!layers) return out;
    const layerIndex = action === KISS ? 0 : 1;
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
    return this.postureWords(posture, action).has(target);
  }

  // ===== 复合状态：解析 / 派生 / 渲染 =====
  parseState(cmd: string): CommandState {
    const state: CommandState = { posture: '', segments: [] };
    if (!cmd || cmd === '拔出' || cmd === '射精') {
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
    const segTexts: string[] = [];
    for (const s of state.segments) {
      segTexts.push(s.end !== '' ? `${s.action}${s.start}到${s.end}` : `${s.action}${s.start}`);
    }
    const body = segTexts.join(MARK);
    if (state.posture) {
      return body ? `${state.posture}你${body}` : state.posture;
    }
    return body;
  }

  // ===== 指令派生（复合状态机） =====
  getCurrentCommand(categoryIndex: number, categoryItem: string, optionParts: string): void {
    if (optionParts === '拔出') {
      this.instantCommand = '拔出';
      this.afterCommit();
      return;
    }
    if (optionParts === '射精') {
      this.instantCommand = '射精';
      this.afterCommit();
      return;
    }

    const candidate = this.deriveCandidate(categoryIndex, categoryItem, optionParts);
    if (candidate === null) {
      console.warn(`[CommandSystem] 非法指令，已拒绝: ${this.categoryList[categoryIndex]} ${categoryItem} ${optionParts}`);
      return;
    }
    this.instantCommand = candidate;
    this.afterCommit();
  }

  // 供 UI 预判（置灰不可派生/非法选项）：选中该部位可否派生出合法指令
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string): boolean {
    if (optionParts === '拔出' || optionParts === '射精') {
      return true;
    }
    return this.deriveCandidate(categoryIndex, categoryItem, optionParts) !== null;
  }

  // 统一纯函数：派生 + 校验。返回合法候选指令串，非法返回 null。
  private deriveCandidate(categoryIndex: number, categoryItem: string, optionParts: string): string | null {
    const category = this.categoryList[categoryIndex];
    const cur = this.parseState(this.instantCommand);

    let nextState: CommandState | null;
    if (category === '操干') {
      nextState = this.derivePostureState(cur, optionParts, categoryItem);
    } else if (category === KISS || category === STROKE) {
      nextState = this.deriveActionState(cur, category, optionParts);
    } else {
      console.warn('[CommandSystem] 未知指令类别:', category);
      return null;
    }
    if (nextState === null) {
      return null;
    }

    const candidate = this.renderState(nextState);
    if (!this.candidateLegal(candidate)) {
      return null;
    }
    return candidate;
  }

  private derivePostureState(state: CommandState, optionParts: string, categoryItem: string): CommandState {
    const newPosture = `${optionParts}（${categoryItem}）`;
    // 移位：体位变更重置动作段
    const next: CommandState = { posture: newPosture, segments: [] };
    if (state.posture && state.posture !== newPosture) {
      return { posture: `${state.posture}到${newPosture}`, segments: [] };
    }
    return next;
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
  private deriveActionState(state: CommandState, action: string, optionParts: string): CommandState | null {
    // 目标合法性
    if (!this.isTargetIn(state.posture, action, optionParts)) {
      console.warn(`[CommandSystem] ${action}目标不在词集内: ${optionParts}`);
      return null;
    }

    const next: CommandState = { posture: state.posture, segments: [] };
    for (const s of state.segments) {
      next.segments.push({ action: s.action, start: s.start, end: s.end });
    }

    const count = next.segments.length;
    if (count === 0) {
      next.segments.push({ action: action, start: optionParts, end: '' });
      return next;
    }

    const last = next.segments[count - 1];
    // 同动作（重点动作）：从"停留点"(末段终点 end 优先，否则起点 start) 继续延伸
    if (last.action === action) {
      const stay = last.end !== '' ? last.end : last.start;
      if (optionParts === stay) {
        return null; // 原地，无法派生新指令
      }
      if (this.canReach(stay, optionParts)) {
        // 新段 = 亲吻[停留点]到[新目标]。如 亲吻额头到耳廓 + 亲吻额头 → 亲吻耳廓到额头
        next.segments[count - 1] = { action: action, start: stay, end: optionParts };
        return next;
      }
      // 不可达 → 重置为单段新动作
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    // 异动作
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

  // 纯校验：候选指令串在硬约束下是否合法（体位/词集/延伸/部位唯一）。纯查询无副作用。
  private candidateLegal(candidate: string): boolean {
    const state = this.parseState(candidate);
    // 体位合法（转换态直接取B，纯体位需在词表）
    if (state.posture.indexOf('到') < 0 && state.posture !== '' && this.validPostures.indexOf(state.posture) < 0) {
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
    const state = this.parseState(this.instantCommand);
    this.sustainCommand = state.posture;
  }

  private afterCommit(): void {
    this.syncSustainCommand();
    // 合法指令但场景文本库暂无对应文本时提示（不否决）
    if (this.instantCommand && this.instantCommand !== '拔出' && this.instantCommand !== '射精'
      && !this.scenarioInteraction[this.instantCommand]) {
      console.warn(`[CommandSystem] 指令合法但文本库未覆盖: ${this.instantCommand}`);
    }
    console.log(`[CommandSystem] 已更新 // instant: ${this.instantCommand}  sustain: ${this.sustainCommand}`);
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
  organizeLanguage(_currentCategoryIndex: number, replaceText: string): string {
    let paragraph = ''
    if (this.instantCommand === '拔出') {
      paragraph = this.getEndParagraph(this.sustainCommand);
      this.resetCommandState();
    } else if (this.instantCommand === '射精') {
      this.resetCommandState();
      paragraph = '两人一起射精';
    } else {
      if (!this.instantCommand) {
        paragraph = `准备开始调教{target}...`;
      } else {
        const start = this.getStartParagraph(this.instantCommand);
        const holding = this.getHoldingParagraph(this.sustainCommand);
        if (start) {
          if (!holding) {
            paragraph = `${start.action}，${start.body}，${start.result}。\n`
          } else {
            paragraph = `${holding.action}，${start.action}，${start.body}，${start.result}。\n`
          }
        }
      }
    }
    return this.replaceTargetPlaceholder(paragraph, replaceText);
  }

  // 公开的指令状态重置（供每局开始调用，避免指令状态跨页面残留）
  resetCommandState(): void {
    this.sustainCommand = '';
    this.instantCommand = '';
  }

  getEndParagraph(sustainCommand: string): string {
    if (!sustainCommand) return '';
    const s = this.scenarioInteraction[sustainCommand];
    if (!s) return '';
    const end = (s as ScenarioSustain).end;
    return `${end.action}，${end.body}，${end.result}。\n`;
  }

  getStartParagraph(instantCommand: string): ScenarioPart | null {
    if (!instantCommand) return null;
    const s = this.scenarioInteraction[instantCommand];
    if (!s) return null;
    return s.start;
  }

  getHoldingParagraph(sustainCommand: string): ScenarioPart | null {
    if (!sustainCommand) return null;
    const s = this.scenarioInteraction[sustainCommand];
    if (!s) return null;
    const holding = (s as ScenarioSustain).holding;
    if (!holding || holding.length === 0) return null;
    const r = Math.floor(Math.random() * holding.length);
    return holding[r];
  }

  replaceTargetPlaceholder(text: string, replaceText: string): string {
    return text.replace(/{target}/g, replaceText);
  }

  // ===== 数值计算 =====
  parseLustInfo(cmd: string): LustCommandInfo {
    const emptyInfo: LustCommandInfo = { baseKind: '', baseRate: 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    if (!cmd) return emptyInfo

    const stopBase = this.lustRates.stop[cmd] ?? -1
    if (stopBase >= 0) {
      return { baseKind: cmd, baseRate: stopBase, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    const trans = /^(.+?)（(.+?)）到(.+?)（(.+?)）$/.exec(cmd)
    if (trans && trans.length >= 5) {
      const toP = `${trans[3]}（${trans[4]}）`
      return { baseKind: toP, baseRate: this.postureBaseRate(toP), syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    if (this.lustRates.postures[cmd] !== undefined) {
      return { baseKind: cmd, baseRate: this.postureBaseRate(cmd), syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }

    const state = this.parseState(cmd)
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
  //   亲吻：partner=目标部位，player=嘴唇
  //   爱抚：partner=目标部位，player=手指
  //   主动体位：partner=后穴，player=鸡巴
  //   被动体位：partner=鸡巴，player=后穴
  private resolveLustBody(target: CalcTarget, info: LustCommandInfo): string {
    const posture = info.baseKind
    const isPosture = this.lustRates.postures[posture] !== undefined
    if (isPosture) {
      const active = posture.includes('（主动）')
      if (target === 'player') return active ? '鸡巴' : '后穴'
      return active ? '后穴' : '鸡巴'
    }
    const action = info.baseKind // 亲吻/爱抚
    if (target === 'player') {
      return action === '爱抚' ? '手指' : '嘴唇'
    }
    return info.baseBody
  }

  // 解析某 target 的同调敏感度部位（与 syncBodies 一一对应；player 按同调段动作换器官）
  private resolveSyncBodies(target: CalcTarget, info: LustCommandInfo): string[] {
    if (target === 'partner') {
      return info.syncBodies
    }
    const out: string[] = []
    for (let i = 0; i < info.syncActions.length; i++) {
      out.push(info.syncActions[i] === '爱抚' ? '手指' : '嘴唇')
    }
    return out
  }

  // 解析某 target 的精力值性器官（亲吻/爱抚对玩家无性器官→返回''，敏感度置0计算；体位：主动/被动决定鸡巴/后穴）
  private resolveEnergyOrgan(target: CalcTarget, info: LustCommandInfo): string {
    const isPosture = this.lustRates.postures[info.baseKind] !== undefined
    if (isPosture) {
      const active = info.baseKind.includes('（主动）')
      if (target === 'player') return active ? '鸡巴' : '后穴'
      return active ? '后穴' : '鸡巴'
    }
    if (target === 'player') {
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
  calculateLustValueFor(target: CalcTarget, cmd: string, persona: PersonaProvider): number {
    const info = this.parseLustInfo(cmd)
    const tag = target === 'player' ? '玩家' : '约会对象'
    if (!info.baseKind) {
      console.log(`[数值/欢愉][${tag}] 指令无效或空，返回0 cmd=${cmd}`)
      return 0
    }
    const traitBonus = this.commandTraitBonus(info.baseKind, persona)
    const cmdTerm = 1 + info.baseRate * (1 + info.syncRate + traitBonus)
    const baseBodyNode = this.resolveLustBody(target, info)
    const syncNodes = this.resolveSyncBodies(target, info)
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
    // ===== 计算过程日志 =====
    const tsrc = persona.getTraitSource()
    const cmdSrc = this.commandTraitSource(info.baseKind, tsrc)
    console.log(`[数值/欢愉][${tag}] 指令=${cmd}`)
    console.log(`  基础类别/体位=${info.baseKind}，基础倍率baseRate=${info.baseRate.toFixed(4)}，同调倍率syncRate=${info.syncRate.toFixed(4)}，词条指令增伤=${traitBonus.toFixed(4)}，来源=[${cmdSrc}] 词条列表=[${this.srcJoined(tsrc)}]`)
    console.log(`  指令乘区 cmdTerm = 1 + baseRate*(1+syncRate+词条) = 1 + ${info.baseRate}*(1+${info.syncRate}+${traitBonus}) = ${cmdTerm.toFixed(4)}`)
    console.log(`  敏感度部位=${baseBodyNode || '(无)'}，base敏感度=${baseSens}；同调部位=${syncNodes.join(',') || '(无)'}，sync敏感度合计=${syncSens}`)
    const bodyBonusDbg = baseBodyNode ? persona.getBodyBonus(baseBodyNode) : 0
    const bodySrc = baseBodyNode ? (tsrc.bodies[baseBodyNode] ?? []) : []
    console.log(`  词条部位增伤=${bodyBonusDbg.toFixed(4)}，身体乘区 bodyTerm = 1 + baseSens*(1+syncSens+词条) = 1 + ${baseSens}*(1+${syncSens}+${bodyBonusDbg}) = ${bodyTerm.toFixed(4)}，来源=[${bodySrc.join(',')}]`)
    console.log(`  情欲基础值lustBase=${lustBase}，欢愉倍率=${persona.getLustMultiplier()}，倍率乘区 multiTerm = 1+${persona.getLustMultiplier()} = ${multiTerm.toFixed(4)}`)
    console.log(`  欢愉值 = lustBase*cmdTerm*bodyTerm*multiTerm = ${lustBase}*${cmdTerm.toFixed(4)}*${bodyTerm.toFixed(4)}*${multiTerm.toFixed(4)} = ${result.toFixed(4)}`)
    return result
  }

  // 当前指令类别对应的来源词条：体位取该体位，亲吻取 kiss，爱抚取 stroke
  private commandTraitSource(baseKind: string, src: TraitSource): string[] {
    if (this.lustRates.postures[baseKind] !== undefined) {
      return src.postures[baseKind] ?? []
    }
    if (baseKind === '亲吻') {
      return src.kiss
    }
    if (baseKind === '爱抚') {
      return src.stroke
    }
    return []
  }

  // 汇总所有来源词条名（去用于快速确认角色挂了哪些生效词条）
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
    if (baseKind === '亲吻') {
      return persona.getKissBonus()
    }
    if (baseKind === '爱抚') {
      return persona.getStrokeBonus()
    }
    return 0
  }

  // 双主体精力值：敏感度 = target 的性器官；亲吻/爱抚对玩家没有性器官 → 敏感度自然为 0（仍走完整公式，便于日志可追溯）。
  // 词条精力增伤作为「独立乘区」乘入：(1 + energyBonus)。
  calculateEnergyValueFor(target: CalcTarget, cmd: string, persona: PersonaProvider): number {
    const info = this.parseLustInfo(cmd)
    const tag = target === 'player' ? '玩家' : '约会对象'
    if (!info.baseKind) {
      return 0
    }
    const energyBonus = persona.getEnergyBonus()
    const organ = this.resolveEnergyOrgan(target, info)
    const sens = organ ? persona.getBodySensitivity(organ).base : 0
    const value = sens * (1 + info.baseRate) * (1 + persona.getLustMultiplier()) * (1 + energyBonus)
    this.energySettleCount++
    // ===== 计算过程日志 =====
    const enSrc = persona.getTraitSource().energy
    console.log(`[数值/精力][${tag}] 指令=${cmd}，精力敏感度部位=${organ || '(无)'}，性器官敏感度.base=${sens}（亲吻/爱抚无性器官→置0），词条精力增伤=${energyBonus.toFixed(4)}，来源=[${enSrc.join(',')}]`)
    console.log(`  基础倍率baseRate=${info.baseRate}（来源：${this.lustRates.postures[info.baseKind] !== undefined ? '体位[' + info.baseKind + ']' : '类别[' + info.baseKind + ']'}），欢愉倍率=${persona.getLustMultiplier()}`)
    console.log(`  精力值 = 敏感度*(1+baseRate)*(1+欢愉倍率)*(1+精力词条) = ${sens}*(1+${info.baseRate})*(1+${persona.getLustMultiplier()})*(1+${energyBonus}) = ${value.toFixed(4)}`)
    return value
  }

  // 双主体射精扣体力：性器官敏感度 × (1 + 欢愉倍率 + 射精词条)
  ejacStaminaCostFor(target: CalcTarget, cmd: string, persona: PersonaProvider): number {
    const info = this.parseLustInfo(cmd)
    const tag = target === 'player' ? '玩家' : '约会对象'
    if (!info.baseKind) return 0
    const sexBonus = persona.getSexBonus()
    const organ = this.resolveEnergyOrgan(target, info)
    const sens = organ ? persona.getBodySensitivity(organ).base : 0
    const cost = sens * (1 + persona.getLustMultiplier() + sexBonus)
    // ===== 计算过程日志 =====
    const sexSrc = persona.getTraitSource().sex
    console.log(`[数值/射精体力][${tag}] 指令=${cmd}，性器官=${organ || '(无)'}，敏感度.base=${sens}，欢愉倍率=${persona.getLustMultiplier()}，射精词条=${sexBonus}，来源=[${sexSrc.join(',')}]`)
    console.log(`  射精扣体力 = 敏感度*(1+欢愉倍率+射精词条) = ${sens}*(1+${persona.getLustMultiplier()}+${sexBonus}) = ${cost.toFixed(4)}`)
    return cost
  }

  // ===== 精力值计算 =====
  // 精力值 = 性器官基础敏感度(base) × (1 + 基础倍率) × (1 + 欢愉倍率)
  // 规则：
  //   - 有体位：主动位刺激约会对象后穴→取“后穴”敏感度；被动位刺激约会对象鸡巴→取“鸡巴”敏感度。
  //   - 无体位（亲吻/爱抚）：取指令目标部位，若为鸡巴/后穴则取之，否则非性器官敏感度为 0。
  //   - 基础倍率：有体位取体位倍率，无体位取动作类（亲吻/爱抚）基础倍率。

  // 精力值结算次数（供日志观察）
  energySettleCount: number = 0

  // ===== 体力值计算 =====
  // 是否性交体位指令（used for 体位扣体 / 冷却禁体位）
  isPostureCommand(cmd: string): boolean {
    if (!cmd) return false
    const state = this.parseState(cmd)
    const posture = state.posture
    if (!posture) return false
    // 是否为真实体位（不是“A到B”的转换态）
    if (posture.indexOf('到') >= 0) return false
    return this.lustRates.postures[posture] !== undefined
  }

  // 体位基础倍率（供体力/射精计算）
  postureRateOf(cmd: string): number {
    if (!cmd) return 0
    const state = this.parseState(cmd)
    const posture = state.posture
    if (!posture) return 0
    return this.postureBaseRate(posture)
  }

  // 有体位指令扣除体力：体位基础倍率 × (1 + 欢愉倍率 + 体位词条增益)
  staminaCostByPosture(cmd: string, persona: PersonaProvider): number {
    if (!this.isPostureCommand(cmd)) return 0
    const rate = this.postureRateOf(cmd)
    const staminaBonus = persona.getStaminaBonus()
    const cost = rate * (1 + persona.getLustMultiplier() + staminaBonus)
    const stSrc = persona.getTraitSource().stamina
    console.log(`[数值/体位体力] 指令=${cmd}，体位倍率=${rate}（来源lust_stats.postures），欢愉倍率=${persona.getLustMultiplier()}，体位词条=${staminaBonus}，来源=[${stSrc.join(',')}]`)
    console.log(`  体位扣体力 = rate*(1+欢愉倍率+体位词条) = ${rate}*(1+${persona.getLustMultiplier()}+${staminaBonus}) = ${cost.toFixed(4)}`)
    return cost
  }
}

