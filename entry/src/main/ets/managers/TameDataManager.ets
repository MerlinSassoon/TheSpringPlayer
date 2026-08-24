// managers/TameDataManager.ets
// 指令/数值系统门面：持有 CommandSystem，向上层(CommandPanel/GameMain)暴露统一接口。
// 职责：组装并持有 CommandSystem；转发指令派生/数值查询/文本生成。
// 数据加载已分离到 GameDataLoader（只负责 rawfile → CommandSystemContext）。
// 对上层保持既有接口不变。
import {
  CommandSystem, CommandSystemContext, CommandParseResult, CommandState, CalcTarget,
  StringListDict, PersonaProvider, LustProfileProvider, CommandCandidate, RenderOptions
} from './CommandSystem';
import { loadCommandSystemContext } from './GameDataLoader'
import { LustProfile } from '../models/Character'

let instance: TameDataManager | null = null;
let initPromise: Promise<TameDataManager> | null = null;

export class TameDataManager {
  // 合并的指令+数值系统
  private cs: CommandSystem

  private constructor(cs: CommandSystem) {
    this.cs = cs;
  }

  static getInstance(context: Context): Promise<TameDataManager> {
    if (instance) return Promise.resolve(instance);
    if (initPromise) return initPromise;

    initPromise = (async () => {
      const ctx: CommandSystemContext = await loadCommandSystemContext(context);
      const cs = new CommandSystem(ctx);
      instance = new TameDataManager(cs);
      return instance;
    })();

    return initPromise;
  }

  // ===== 人物/词条接入点 =====
  setPersona(persona: PersonaProvider): void {
    this.cs.setPersona(persona);
  }

  // ===== 指令状态 =====
  // [REVIEW A5] currentCommand 改「复制只读」（copy-on-read）：返回 currentState 的结构化副本，
  //   外部读取方（GameMain/DateSessionManager 等）不得通过引用改写内部状态；写回一律经 getCurrentCommand/setCurrentCommand。
  get currentCommand(): CommandState {
    return this.cs.copyCurrentCommand();
  }
  get sustainPosture(): string {
    return this.cs.sustainPosture;
  }

  // ===== UI 数据 =====
  getCategoryList(): string[] {
    return this.cs.getCategoryList();
  }
  getCategoryParts(): string[][] {
    return this.cs.getCategoryParts();
  }
  getOptionPartsData(): Record<string, StringListDict[]> {
    return this.cs.getOptionPartsData();
  }

  // ===== 指令系统 =====
  // V2 情欲专精：level = 指令发出者（玩家）lustLevel（见 LUST_LEVEL_SYSTEM.md §2.3），默认 1（最低档降级）。
  getCurrentCommand(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): void {
    this.cs.getCurrentCommand(categoryIndex, categoryItem, optionParts, level);
  }
  // 供 UI 预判当前部位按键可否派生出合法指令（V2 仅反映基础可达/合法，等级受限经降级派生仍可点）
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): boolean {
    return this.cs.canDerive(categoryIndex, categoryItem, optionParts, level);
  }
  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 派生但不 commit（返回完整候选态，供双主体空间兼容「玩家侧」过滤）。
  deriveCandidateState(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): CommandState | null {
    return this.cs.deriveCandidateState(categoryIndex, categoryItem, optionParts, level);
  }
  // 【旅客自动化】枚举当前全部合法候选（透传，供旅客生成器挑权重）
  enumCommandCandidates(level: number = 1): CommandCandidate[] {
    return this.cs.enumCommandCandidates(level);
  }
  organizeLanguage(currentCategoryIndex: number, replaceText: string, originName?: string): string {
    return this.cs.organizeLanguage(currentCategoryIndex, replaceText, originName);
  }
  // [DUAL_ACTOR_COMMAND §4/§5 + §11 口径 A] 对任意 CommandState 产文本并注入主体（供双指令拼贴渲染各令完成句）。
  // 视角参数（口径 A）：originValue = 发声主动者（玩家令传「你」、旅客令传旅客名）；targetValue = 接收者（反之）。
  renderParagraphFor(state: CommandState, originValue: string, targetValue?: string, opts?: RenderOptions): string {
    return this.cs.renderParagraphFor(state, originValue, targetValue, opts);
  }
  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    return this.cs.parseInstantCommand(instantCommand);
  }
  // 重置指令状态（每局开始调用，避免跨页面残留）
  resetCommandState(): void {
    this.cs.resetCommandState();
  }
  // [DUAL_ACTOR_COMMAND §16.2 问题① + REVIEW R4] 直接将给定结构化指令设为当前指令状态（供局外带入令 X 进局写入，
  // 使玩家/旅客派生状态机基准从 X 延续；透传 CommandSystem.setCurrentCommand）。
  // bypassValidation=true 仅供「双主体共享体位回写」（DateSessionManager.applySharedPosture）使用；其余路径默认 false 做轻量合法性守卫。
  setCurrentCommand(state: CommandState, bypassValidation: boolean = false): void {
    this.cs.setCurrentCommand(state, bypassValidation);
  }
  // 结构化状态 → 渲染串（供日志/验证用）
  renderState(state: CommandState): string {
    return this.cs.renderState(state);
  }
  // [REVIEW S3] 结构化状态 → 简短动作标签（供文本展示；收敛各处重复的 stateLabel/sceneLabel）。
  stateLabel(state: CommandState): string {
    return this.cs.stateLabel(state);
  }
  // [REVIEW S3] 体位落点/合法性单一真源（收敛 DateSessionManager 的重复实现）。
  postureStay(posture: string): string {
    return this.cs.postureStay(posture);
  }
  isValidPosture(posture: string): boolean {
    return this.cs.isValidPosture(posture);
  }

  // ===== 体位体力（体位通用，不区分 target；传入各自身份的 LustProfile） =====
  isPostureCommand(state: CommandState): boolean {
    return this.cs.isPostureCommand(state);
  }
  intakePostureRate(state: CommandState): number {
    return this.cs.postureRateOf(state);
  }
  calculateStaminaCostByPosture(state: CommandState, lustProfile: LustProfile): number {
    const provider = new LustProfileProvider(lustProfile);
    return this.cs.staminaCostByPosture(state, provider);
  }

  // ===== 双主体（partner/player）计算，各自传入对应 LustProfile =====
  // initiator：本条单指令发起方（默认'player'；旅客发起单指令传'partner'，见 §5.1）
  calculateLustValueFor(target: CalcTarget, state: CommandState, lustProfile: LustProfile, initiator: CalcTarget = 'player'): number {
    return this.cs.calculateLustValueFor(target, state, new LustProfileProvider(lustProfile), initiator);
  }
  calculateEnergyValueFor(target: CalcTarget, state: CommandState, lustProfile: LustProfile, initiator: CalcTarget = 'player'): number {
    return this.cs.calculateEnergyValueFor(target, state, new LustProfileProvider(lustProfile), initiator);
  }
  calculateEjacStaminaCostFor(target: CalcTarget, state: CommandState, lustProfile: LustProfile, initiator: CalcTarget = 'player'): number {
    return this.cs.ejacStaminaCostFor(target, state, new LustProfileProvider(lustProfile), initiator);
  }
}
