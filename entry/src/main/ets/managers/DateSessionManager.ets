// managers/DateSessionManager.ets
// 约会会话管理器：把约会场景的「双主体结算编排」从 GameMain 抽离到 Manager 层。
// 职责：
//   - 持有约会对象(partner) + 玩家(player) 的局内工作副本
//   - 统一执行指令：一次 executeCommand(cmd) 完成「体力/冷却 → 约会对象欢愉/精力 → 玩家欢愉/精力」
//   - 管理射精冷却、体力耗尽检测
//   - 暴露状态快照供 UI 层消费（GameMain 只做「调一次、拿结果、刷 @State」）
// 设计原则：
//   - 本模块不 import 任何 UI 组件 / 页面
//   - 依赖方向：managers → models/configs/utils（符合 ARCHITECTURE.md 分层铁律）
import { BattleEngine } from './BattleEngine'
import { CharacterManager } from './CharacterManager'
import { TameDataManager } from './TameDataManager'
import { TraitDefinitionManager } from './TraitDefinitionManager'
import { GameStateManager } from './GameStateManager'
import { CharacterInstance, LustProfile } from '../models/Character'
import { EJAC_COOL_DURATION, REFUSAL_PLEASURE_PENALTY, REFUSAL_ENERGY_PENALTY, TRAVELER_EXPOSURE_STEP, REFUSAL_THRESHOLD_COUNT, TRAVELER_POSTURE_COOLDOWN_ROUNDS } from '../configs/GameConfig'
import { CommandState, emptyCommandState, CommandCandidate, LustSegment, CalcTarget } from './CommandSystem'
import { AND_TRACK_TEMPLATES } from '../configs/TextTemplates'
import { DEFAULT_DUAL_REACH, dualReachableParts, oppositePosture } from '../configs/DualReach'
import { sumTraits, sumTraitsToPreference, ActionCoefficients } from './TraitResolver'
import { TravelerAutomationManager, TravelerResponseDecision } from './TravelerAutomationManager'
import { polishResult, PolishedResult } from '../utils/TextPolisher'
import {
  TurnOwner, SessionPhase, TravelerRefusalStats, TravelerPreference,
  SceneInvite, SceneInviteResult, RefusalReason
} from '../models/TravelerAutomation'
import { numericLog, travelerTrace } from '../utils/DebugLog'

/**
 * 双主体状态快照（供 UI 层一次性读取并刷新 @State）
 */
export interface DateSessionSnapshot {
  // 约会对象
  partnerName: string
  partnerPleasureBar: number
  partnerPleasureBarCap: number
  partnerLustMultiplier: number
  partnerEnergy: number
  partnerEnergyCap: number
  partnerStamina: number
  partnerStaminaCap: number
  partnerEjacCools: number
  // 玩家
  playerName: string
  playerPleasureBar: number
  playerPleasureBarCap: number
  playerLustMultiplier: number
  playerEnergy: number
  playerEnergyCap: number
  playerStamina: number
  playerStaminaCap: number
  // 事件
  ejacTriggered: boolean
  staminaExhausted: boolean
  // [DUAL_ACTOR_COMMAND §7] 最近一次动作演绎文本（旅客配合/拒绝、双指令拼贴等的衔接文本）。
  // 由会话层实现产文本 → 快照承载 → UI 统一刷新（可选，未提供时不刷新）。
  lastActionText?: string
  // 双指令拼贴文本（玩家句「且」旅客句，见 §4/§5.3）
  dualText?: string
  // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span] 前台分槽展示的两段（不覆盖历史 merged 通道）：
  //   playerText  玩家段文本（最新玩家动作，去 result）
  //   travelerText 旅客段文本（最新已揭示旅客动作；拍1 不覆盖，拍2 配合后更新）
  playerText?: string
  travelerText?: string
  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 双 Span 展示用的连接词：取自 AND_TRACK_TEMPLATES 随机一条的连接符，
  //   替换展示层硬编码的「且」，使分槽展示与合并句共用同一套连接模板与标点口径（前段去尾句号 / 后段收尾）。
  dualConnector?: string
  // 旅客自动化：回合持有者 / 阶段（供 UI 驱动回合循环）
  turn: TurnOwner
  sessionPhase: SessionPhase
  refusalConsecutive: number
  refusalTotal: number
}

// 玩家执行指令的结果（快照 + 是否被旅客配合 + 拒绝原因）
export interface PlayerExecuteResult {
  snapshot: DateSessionSnapshot
  accepted: boolean
  reason?: RefusalReason
}

/**
 * 双主体双指令拼贴的持有结构（DUAL_ACTOR_COMMAND.md §4）。
 * 「局内一次生效指令」= 玩家单指令「且」旅客单指令：两条各自独立、互不合并。
 *   - playerCmd     玩家单指令（玩家主体，发起作用）
 *   - travelerCmd   旅客单指令（旅客主体，发起作用）
 * 拼贴连接词用「且」（§1，与同指令内双段「并」严格区分）；各自算数值、各自产文本后以 AND_TRACK_TEMPLATE 拼贴。
 * 会话层持有（DateSessionManager.currentDual），非单一 CommandState。
 */
export interface DualCommand {
  playerCmd: CommandState
  travelerCmd: CommandState
}

// 双指令拼贴结果（供 UI/日志展示与后续入流水）
export interface DualCommandText {
  text: string           // 拼贴后的生效文本（「玩家句 且 旅客句」）
  playerText: string     // 玩家单指令文本（未拼贴）
  travelerText: string   // 旅客单指令文本（未拼贴）
}

/**
 * 约会会话管理器
 *
 * 典型用法：
 *   const session = await DateSessionManager.create(context, characterId)
 *   const result = session.executeCommand(cmd)   // 一次完成双主体结算
 *   // 用 result 刷新 UI
 */
export class DateSessionManager {
  private readonly tameDataManager: TameDataManager
  private partner: CharacterInstance
  private player: CharacterInstance
  private lastState: CommandState = emptyCommandState()
  private ejacTriggered: boolean = false

  // ===== 旅客自动化：回合调度状态（TRAVELER_AUTOMATION_IMPL.md §6.1） =====
  private travelerAutomation: TravelerAutomationManager
  private turnOwner: TurnOwner = 'player'
  private phase: SessionPhase = 'pregame'
  private history: CommandState[] = []
  private refusalStats: TravelerRefusalStats = { consecutive: 0, total: 0 }
  private travelerState: CommandState | null = null
  private travelerPreference: TravelerPreference = { postureWeights: {}, bodyWeights: {} }
  // [M2 会话态预留] 已解锁部位 / 衣物暴露状态（设计稿 §6.1）：局内随动作累积，属会话态（不跨局持久）。
  private unlockedParts: string[] = []
  private exposureLevel: number = 0 // 0=初始 / 随动作解锁递增（占位）
  // [M3 占位] 坚持规则状态（设计稿 §9）：记录针对当前拒绝的坚持尝试次数。
  private lastRefusalReason: RefusalReason | undefined = undefined
  private persistenceAttempts: number = 0

  // [DUAL_ACTOR_COMMAND §4] 双主体双指令拼贴持有结构：
  // 局内一次生效指令 = 玩家单指令「且」旅客单指令（各自独立，不合并）。
  // ⚠️ 本轮为**增量落地**：仅提供持有结构与拼贴文本工具，尚未替换现有严格交替回合流的执行路径
  //    （§4 阶段 B 再接入 executeCommand / beginTravelerTurn）。
  private currentDual: DualCommand | null = null

  // [DUAL_ACTOR_COMMAND §7] 本次快照要携带的衔接文本（由会话层实现产出，经 getSnapshot 一次性携带给 UI）。
  //    — lastActionText：最近一次动作演绎文本（旅客配合/拒绝、双指令拼贴等）。
  //    — pendingDualText：本次双指令拼贴文本（§4/§5.3）。
  private pendingActionText: string = ''
  private pendingDualText: string = ''

  // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span分槽] 前台分槽展示的两段持久态：
  //   displayPlayerText    玩家段文本（最新玩家动作句，去 result，见 §17.2）
  //   displayTravelerText  旅客段文本（最新已揭示旅客动作句；拍1 玩家更新时不覆盖，拍2 配合后更新）
  // 目的：解决「拍1 玩家输入新指令时，上一条已揭示的旅客段被丢弃」——两段各自更新、独立保留；
  //   历史栈 textList 与小说导出 NovelExporter 仍由 merged（dualText/lastActionText）合成一句（§17.4 耦合确认）。
  private displayPlayerText: string = ''
  private displayTravelerText: string = ''
  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 双 Span 展示连接词（AND_TRACK_TEMPLATES 随机连接符），
  //   旅客段揭示时取一次，随快照 dualConnector 携带；替换展示层硬编码「且」。
  private displayConnector: string = ''

  // [DUAL_ACTOR_COMMAND §13 第二轮修正] 双指令两拍回合的局内状态：
  //   dualBase           —— X：上一对已定动作的「玩家单令基准」（首回合=局外带入令；每回合确认后更新）。
  //   dualRoundActive    —— 本回合双指令处于「拍1已结算玩家侧动作、待拍2接受/拒绝旅客动作」的状态。
  //   dualRoundPlayerText —— 拍1 玩家侧动作完成句（X/A 语料），供拍2接受时拼接 XA+B。
  //   dualRoundTravelerText —— 拍2 旅客侧动作完成句（B 语料），供拍2接受时拼接 XA+B。
  private dualBase: CommandState | null = null
  private dualRoundActive: boolean = false
  private dualRoundPlayerText: string = ''
  private dualRoundTravelerText: string = ''

  // [DUAL_ACTOR_COMMAND §17.5 问题④] 旅客「对偶体位已承载」的基准记录：
  //   玩家体位指令触发时旅客只对偶**一次**（§3.1），此后该体位基座上旅客后续自主回合不再强索对偶，
  //   改按候选池权重自由挑（含换体位/亲吻/爱抚，§17.5）。记录上次承载对偶的玩家体位名，
  //   相等即视为「已在此对偶体位基准上」；玩家改选不同体位 / 旅客拒绝时重置以便重新触发。
  private lastOppositeCarriedPosture: string = ''

  // [DUAL_ACTOR_COMMAND §19 第五轮第二批 问题三] 旅客「体位指令冷却」：旅客主动选的一次纯体位指令**生效**
  //   （玩家配合）后，计 TRAVELER_POSTURE_COOLDOWN_ROUNDS 回合；冷却期间（>0）旅客候选池不主动选体位指令，
  //   只选单段亲吻/爱抚。每个玩家回合（executeDualCommand）递减，直至 0 恢复体位选择。
  private travelerPostureCooldown: number = 0

  private constructor(
    partner: CharacterInstance,
    player: CharacterInstance,
    tameDataManager: TameDataManager
  ) {
    this.partner = partner
    this.player = player
    this.tameDataManager = tameDataManager
    this.travelerAutomation = new TravelerAutomationManager()
    this.travelerPreference = this.buildPreference()
  }

  /**
   * 创建约会会话。
   * @param context      宿主 Context（用于初始化 TameDataManager / TraitDefinitionManager）
   * @param characterId  约会对象 id（用于解析角色）
   * @param lookupCharacter 角色查找函数（注入 CharacterManager 查询能力，避免本模块硬依赖）
   */
  static async create(
    context: Context,
    characterId: string,
    lookupCharacter: (id: string) => CharacterInstance | undefined
  ): Promise<DateSessionManager> {
    const tameDataManager = await TameDataManager.getInstance(context)
    // 每局开始重置指令状态，避免跨页面残留
    tameDataManager.resetCommandState()

    // 初始化词条定义（默认+运行时覆盖），保证结算时按当前定义解析词条数值
    try {
      await TraitDefinitionManager.getInstance(context)
    } catch (e) {
      console.error('[DateSessionManager] 初始化词条定义失败:', e)
    }

    const cm = CharacterManager.getInstance()
    const stateManager = GameStateManager.getInstance()

    // 解析约会对象（查找回退链：内存表 → 当前约会对象 → dateList）
    let src: CharacterInstance | undefined = undefined
    if (characterId) {
      src = stateManager.resolveDateCharacter(characterId, lookupCharacter)
      console.log('[DateSessionManager] 角色实例获取结果:', src ? `成功，角色名: ${src.name}` : '失败，未找到角色')
    } else {
      src = stateManager.getState().currentCharacter ?? undefined
      if (!src) {
        console.warn('[DateSessionManager] 未获取到有效的characterId参数，且无当前约会对象')
      }
    }
    if (!src) {
      // 创建默认角色
      src = cm.createCharacter('scholar_001')
    }

    // 封闭局内状态：复制工作副本，局内结算写副本，离开即丢弃
    const partner = cm.cloneCharacter(src)

    // 玩家：取全局玩家数据（若无则创建默认玩家），复制局内副本
    const pSrc = stateManager.getPlayer()
    // V2 情欲专精升级计数（范围 B，占位口径，见 LUST_LEVEL_SYSTEM.md §4）：
    // 以「指令发出者（玩家）」为升级主体，进入一次约会会话计一次进局；达阈值直接改源玩家实例升级（不经注册表，
    // 避免存档加载的玩家未注册到 CharacterManager 导致升级失败）。随后用（可能已升级的）源玩家复制工作副本，
    // 使局内指令降级档反映最新 lustLevel。
    let playerUpgraded = false
    if (pSrc) {
      playerUpgraded = cm.recordDateSession(pSrc)
      if (playerUpgraded) {
        console.log(`[DateSession] 情欲专精升级！玩家现为 Lv${pSrc.lustLevel}（lustBaseValue=${pSrc.lustBaseValue}）`)
      }
    }
    const player = pSrc ? cm.cloneCharacter(pSrc) : cm.createCharacter('scholar_001')

    return new DateSessionManager(partner, player, tameDataManager)
  }

  // ===== 访问器 =====

  getPartner(): CharacterInstance {
    return this.partner
  }

  getPlayer(): CharacterInstance {
    return this.player
  }

  getTameDataManager(): TameDataManager {
    return this.tameDataManager
  }

  // ===== 旅客自动化：回合调度 / 状态访问器 =====
  getTurn(): TurnOwner {
    return this.turnOwner
  }
  getSessionPhase(): SessionPhase {
    return this.phase
  }
  getRefusalStats(): TravelerRefusalStats {
    return { consecutive: this.refusalStats.consecutive, total: this.refusalStats.total }
  }
  getTravelerState(): CommandState | null {
    return this.travelerState
  }
  // [DUAL_ACTOR_COMMAND §4] 双指令持有结构访问器
  getCurrentDual(): DualCommand | null {
    return this.currentDual
  }
  // 设置当次双指令（各自独立的玩家/旅客单指令）。替换式持有，供 §4 阶段 B 接入回合流后使用。
  setCurrentDual(playerCmd: CommandState, travelerCmd: CommandState): void {
    this.currentDual = { playerCmd: playerCmd, travelerCmd: travelerCmd }
  }
  clearCurrentDual(): void {
    this.currentDual = null
  }
  // [M2 会话态] 已解锁部位（按遭遇顺序）
  getUnlockedParts(): string[] {
    return this.unlockedParts
  }
  getExposureLevel(): number {
    return this.exposureLevel
  }
  // [M3] 坚持规则访问器
  getPersistenceAttempts(): number {
    return this.persistenceAttempts
  }
  getLastRefusalReason(): RefusalReason | undefined {
    return this.lastRefusalReason
  }
  // 是否可继续坚持（软拒绝 + 未达上限 + 有精力）：接入坚持判定用
  canPursuePersistence(): boolean {
    return this.travelerAutomation.persistenceAllowed(
      this.lastRefusalReason,
      this.persistenceAttempts,
      this.partner.vitals.energy
    )
  }
  // 发起一次坚持尝试：返回是否成功；失败则消耗精力并计入次数（占位，见 §9）
  attemptPersistence(): DateSessionSnapshot {
    const scored = this.travelerAutomation.persistSucceeds(
      this.lastRefusalReason,
      this.persistenceAttempts,
      this.partner.vitals.energy,
      this.partner.vitals.stamina
    )
    if (!scored) {
      const cost = this.travelerAutomation.persistenceCost()
      this.partner.vitals.energy = Math.max(0, this.partner.vitals.energy - cost)
      this.persistenceAttempts += 1
      console.log(`[DateSession] 坚持失败（第 ${this.persistenceAttempts} 次），精力 -${cost}`)
    } else {
      // 坚持突破：视为配合成功，连续拒绝归零、清空拒绝语境
      this.persistenceAttempts = 0
      this.lastRefusalReason = undefined
      this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, false)
      console.log('[DateSession] 坚持成功，拒绝被突破')
    }
    return this.getSnapshot()
  }
  // 暂存一个待玩家响应的旅客动作（场景反搭讪被配合后进入回合的前导）
  setTravelerPending(state: CommandState): void {
    this.travelerState = this.cloneState(state)
  }
  // 进局标志（场景互动配合→建立回合）后置 in_round。仅内部/外部统一扭转子。
  setPhaseInRound(): void {
    this.phase = 'in_round'
    this.turnOwner = 'player'
  }
  setPhaseEnded(): void {
    this.phase = 'ended'
  }
  // [DUAL_ACTOR_COMMAND §11.3 问题③] 回合引擎回退严格交替：玩家回合合并句处置后，由 UI 显式翻 turn→traveler，
  // 使 GameMain.refreshTurnState 触发 beginTravelerTurn 弹窗（配合/拒绝）。语义=「下一轮归旅客自主发起」。
  setTurnOwnerForRound(owner: TurnOwner): void {
    this.turnOwner = owner
  }

  // [DUAL_ACTOR_COMMAND §13.5] 双指令「玩家单令基准」X 的持有/读取。
  // X = 上一对已定动作的玩家单令（首回合由局外带入令暂存），供首回合双指令按 §13.4 时序展示 X+A。
  setDualBase(state: CommandState | null): void {
    this.dualBase = state ? this.cloneState(state) : null
  }
  getDualBase(): CommandState | null {
    return this.dualBase
  }
  // 是否处于「双指令两拍回合」的待接受阶段（拍1玩家侧已结算、拍2旅客侧待接）。
  // 供 acceptAsPlayer/refuseAsPlayer 区分「双指令拍2确认」与「严格交替旅客主动回合」。
  isDualRoundActive(): boolean {
    return this.dualRoundActive
  }

  // [DUAL_ACTOR_COMMAND §13.3 问题②] 局外带入的受邀约动作 X（玩家发起搭讪场景进局）。
  // 不再由调用方经 playerExecuteCommand 单独复账落文本（§13 口径），改为：
  //   把 X 暂存为双指令「玩家单令基准」dualBase，以便首回合按 §13.4 展示 X+A；
  //   数值照 playerExecuteCommand 复账（保留动作发生语义），并把 X 首句经快照 lastActionText 带入对话流。
  stageSceneActionX(state: CommandState): DateSessionSnapshot {
    this.dualBase = this.cloneState(state)
    // [DUAL_ACTOR_COMMAND §16.2 问题①] 把带入令一次性写入 CommandSystem.currentState，
    // 使玩家面板派生（getCurrentCommand/canDerive）与旅客候选派生（enumCommandCandidates、beginTravelerTurnDual）
    // 的状态机基准都从 X 延续——带入「爱抚胸肌」后选「乳粒」→ 连贯派生「爱抚胸肌到乳粒」，旅客首令也从中连贯派生。
    this.tameDataManager.setCurrentCommand(state)
    // 数值复账（玩家发起动作，保留跨回合数值）；executeCommand 内已含体力/冷却/射精守卫
    this.executeCommand(state, 'player')
    this.history.push(this.cloneState(state))
    this.recordExposure(state)
    // X 首句进对话流（§13.2 问题②：此前「亲吻嘴唇」文本根本没入对话流）
    this.pendingActionText = this.tameDataManager.renderParagraphFor(state, '你', this.partner.name)
    this.pendingDualText = ''
    // [DUAL_ACTOR_COMMAND §17.4 双Span] 玩家段展示为 X 的去 result 句（作首个双指令前段 {a}，§17.2）；
    //   旅客段尚未揭示（待首回合接受），保持空。
    // [DUAL_ACTOR_COMMAND §19] 展示前段做尾句号归一（stripTrailingSentence），保证分槽展示与合并句标点口径一致。
    this.displayPlayerText = this.stripTrailingSentence((this.tameDataManager.renderParagraphFor(state, '你', this.partner.name, { withoutResult: true })).trim())
    this.displayTravelerText = ''
    // 回到玩家回合，让玩家在面板选出首个局内动作 A（随后 handleCommandExecute 生成旅客 B）
    this.turnOwner = 'player'
    return this.getSnapshot()
  }

  // [DUAL_ACTOR_COMMAND §15.2 问题①] 进局首回合的旅客「拒绝/接受 B」弹窗。
  // §14 落地后问题①：stageSceneActionX 把带入令 X 暂存为 dualBase、数值复账、X 首句入对话流后 turn='player'，
  // 不生成旅客 B、不弹窗——须玩家在面板再选新动作才触发。修复：进局带入 A 后**立即**执行该首回合的
  // 「旅客生成 B + 弹窗」——以带入 A 为玩家动作 base，beginTravelerTurnDual(A) 生成 B → setTurnOwnerForRound('traveler')
  // → 弹「旅客想 B」配合/拒绝。玩家配合后补首个 X+A / XA+B 展示。
  // 仅做「旅客令生成 + 两拍暂存 + 翻回合」：X 的数值已由 stageSceneActionX 复账，本处不重复结算/不入 history。
  beginEntryTravelerTurn(x: CommandState): DateSessionSnapshot {
    // 以带入令 X 为空间占用基座生成旅客首个 B（空间兼容 / 体位对偶 / §2.3 降级为重复玩家令）
    const b = this.beginTravelerTurnDual(x)
    const bState: CommandState = b ? b : x
    this.currentDual = { playerCmd: this.cloneState(x), travelerCmd: this.cloneState(bState) }
    // 两拍暂存（供拍2配合时拼 XA+B）：X 句（玩家视角）+ B 句（旅客视角）
    // [DUAL_ACTOR_COMMAND §17.2 问题②] X 句作为双指令拼贴**前段 {a}**，渲染时去 result；B 句（后段）保留 result 作整句收尾。
    this.dualRoundPlayerText = (this.tameDataManager.renderParagraphFor(x, '你', this.partner.name, { withoutResult: true })).trim()
    this.dualRoundTravelerText = (this.tameDataManager.renderParagraphFor(bState, this.partner.name, '你')).trim()
    this.dualRoundActive = true
    // 翻回合 → 弹「旅客想 B」（配合/拒绝走 acceptAsPlayer/refuseAsPlayer 双指令拍2分支）
    this.turnOwner = 'traveler'
    travelerTrace(`[双指令/进局首回合] 旅客首个令（待玩家接受）：${this.tameDataManager.renderState(bState)}`)
    return this.getSnapshot()
  }

  // ===== 旅客自动化：场景互动入口（IMPL §4）=====
  // openScene 接受玩家发起或旅客发起的搭讪请求，返回配合/拒绝结果。
  //   玩家发起：由 resolveTravelerResponse 判旅客配合 → accepted → 置 in_round + 开场文本；拒绝 → 停留场景。
  //   旅客发起（反搭讪）：默认视为旅客主动，玩家响应由弹窗处理——本处仅建会话上下文，配合与否由 acceptAsPlayer/refuseAsPlayer 落账。
  openScene(invite: SceneInvite): SceneInviteResult {
    if (invite.initiator === 'traveler') {
      // 旅客反搭讪：暂存旅客动作，等待玩家弹窗响应（配合→acceptAsPlayer 进局）
      const tState: CommandState | null = invite.travelerState
        ? { kind: invite.travelerState.kind, posture: invite.travelerState.posture,
            segments: invite.travelerState.segments.map((s): LustSegment => ({ action: s.action, start: s.start, end: s.end })) }
        : null
      this.travelerState = tState
      const label = tState ? this.stateLabel(tState) : ''
      return {
        accepted: true,
        phase: 'in_round',
        text: `${this.partner.name}想${label}，你意下如何？`
      }
    }
    // 玩家发起：仅建构会话（预设动作入账在场景 UI 处经 executeCommand 触发），此处判断旅客是否配合
    const decision = this.travelerAutomation.resolveTravelerResponse(this.partner.vitals.stamina)
    if (decision.accepted) {
      this.phase = 'in_round'
      this.turnOwner = 'player'
      return {
        accepted: true,
        phase: 'in_round',
        text: `${this.partner.name}接受了你的邀约。`
      }
    }
    return {
      accepted: false,
      phase: 'ended',
      reason: decision.reason,
      text: `${this.partner.name}婉拒了你的邀约。`
    }
  }

  // 旅客对玩家指令的配合/拒绝判定（玩家 executeCommand 前由规则判定，见 IMPL §7.3）
  resolveTravelerResponse(state: CommandState): TravelerResponseDecision {
    return this.travelerAutomation.resolveTravelerResponse(this.partner.vitals.stamina)
  }

  // 旅客自主发起：从枚举候选池按词条偏好加权挑一条合法指令，暂存 travelerState 供玩家响应。
  // 返回挑选出的候选；无候选返回 null。
  beginTravelerTurn(): CommandCandidate | null {
    if (this.player) {
      const level = (this.player.lustLevel && this.player.lustLevel > 0) ? this.player.lustLevel : 1
      const candidates = this.tameDataManager.enumCommandCandidates(level)
      if (candidates.length === 0) {
        travelerTrace(`[旅客指令] ${this.partner.name} 无可派生指令（候选池为空），回合空闲`)
        this.travelerState = null
        return null
      }
      const lastKey = this.history.length > 0 ? this.stateKey(this.history[this.history.length - 1]) : ''
      const weights: number[] = []
      for (const c of candidates) {
        weights.push(this.travelerAutomation.weightCandidate(c, this.travelerPreference, lastKey, (cc) => this.stateKey(cc.nextState)))
      }
      // 旅客指令来源：词条 + 性格/职业（buildPreference 已合并）
      const traitNames = (this.partner.traits || []).join(',')
      travelerTrace(`[旅客指令] ${this.partner.name} 偏好来源：词条=[${traitNames}] 性格=[${this.partner.personality || '无'}] 职业=[${this.partner.profession || '无'}]`)
      travelerTrace(`[旅客指令] 偏好 postureWeights=${JSON.stringify(this.travelerPreference.postureWeights)} bodyWeights=${JSON.stringify(this.travelerPreference.bodyWeights)}`)
      travelerTrace(`[旅客指令] 候选池=${candidates.length} 条，权重合计=${weights.reduce((a, b) => a + b, 0).toFixed(3)}`)
      const picked = this.travelerAutomation.pickWeighted(candidates, weights)
      if (!picked) {
        this.travelerState = null
        return null
      }
      // 找出选中候选的权重（供验证）
      let pickedWeight = -1
      for (let i = 0; i < candidates.length; i++) {
        if (candidates[i] === picked) {
          pickedWeight = weights[i]
          break
        }
      }
      this.travelerState = this.cloneState(picked.nextState)
      travelerTrace(`[旅客指令] ${this.partner.name} 发起：${this.tameDataManager.renderState(picked.nextState)}（权重=${pickedWeight >= 0 ? pickedWeight.toFixed(3) : '未知'}）`)
      return picked
    }
    this.travelerState = null
    return null
  }

  // [DUAL_ACTOR_COMMAND §2.2/§2.3/§3.1] 双指令拼贴下的旅客单指令生成器（增量，additive，不替换 beginTravelerTurn）。
  // 以「本回合玩家指令 playerCmd 的空间占用」为前置，限定旅客候选（空间兼容双向约束 + 体位对偶）：
  //   1) 玩家为体位指令 → 旅客取 oppositePosture(玩家体位) 作为「对偶体位」（配合=站到被动/主动位接应，§3.1）。
  //   2) 玩家为动作段（亲吻/爱抚某部位）→ 对旅客候选按 dualReachableParts 做空间兼容前置过滤，
  //      仅保留旅客起点部位在对方可达集内（§2.2）；若无可达候选 → 降级为「重复当前指令」= 复用玩家指令形态（§2.3）。
  // 返回挑选出的候选（或对偶体位态）；返回 playerCmd 表示「重复当前指令」。无候选/空返回 null。
  // 调用方（UI 回合驱动，阶段 B）用它替代 beginTravelerTurn，与 executeDualCommand 配对驱动双指令回合。
  beginTravelerTurnDual(playerCmd: CommandState): CommandState | null {
    // 体位指令：旅客取对偶体位（§3.1 主动⇄被动）。
    // [DUAL_ACTOR_COMMAND §17.5 问题④] 仅玩家「本轮新发体位且旅客尚未在该体位基座上承载过对偶」时对偶**一次**；
    //   一旦该玩家体位已承载过一次对偶（lastOppositeCarriedPosture===playerCmd.posture），旅客后续不再强索对偶，
    //   走下方候选池权重自由挑（含换体位/亲吻/爱抚；对偶数值仍按 oppositePosture 执行不变，§17.4.1 仅放开「后续选择」）。
    if (playerCmd.kind === 'normal' && playerCmd.posture && playerCmd.segments.length === 0) {
      const pair = oppositePosture(playerCmd.posture)
      const notYetCarried = this.lastOppositeCarriedPosture !== playerCmd.posture
      if (notYetCarried && pair !== playerCmd.posture && this.isValidPosture(pair)) {
        this.lastOppositeCarriedPosture = playerCmd.posture
        this.travelerState = { kind: 'normal', posture: pair, segments: [] }
        travelerTrace(`[旅客指令/对偶] ${this.partner.name} 配合体位：${playerCmd.posture} → ${pair}（本体位基座首次承载，后续放开选择）`)
        return this.cloneState(this.travelerState)
      }
      // 已在此体位基座上承载过对偶 → 走候选池权重自由挑后续动作（换体位/亲吻/爱抚）
      travelerTrace(`[旅客指令/对偶] ${this.partner.name} 已在「${playerCmd.posture}」体位基座上，后续按候选池权重自由选择`)
    }
    if (!this.player) {
      this.travelerState = null
      return null
    }
    const level = (this.player.lustLevel && this.player.lustLevel > 0) ? this.player.lustLevel : 1
    const candidates = this.tameDataManager.enumCommandCandidates(level)
    if (candidates.length === 0) {
      travelerTrace(`[旅客指令/双] ${this.partner.name} 无可派生指令（候选池为空）`)
      this.travelerState = null
      return null
    }
    // 玩家动作段占用空间：(myAction, myPart) = 玩家段动作 + 起点部位
    const mySeg = playerCmd.segments && playerCmd.segments.length > 0 ? playerCmd.segments[0] : null
    const myAction = mySeg ? mySeg.action : ''
    const myPart = mySeg ? mySeg.start : ''
    // [DUAL_ACTOR_COMMAND §19 第五轮第二批 问题三] 旅客候选池重组：
    //   - **单段动作**（亲吻/爱抚，无延伸）仍是主项——交状态机继续派生；
    //   - **纯体位指令**（单体位名、无「A到B」转换）放开放入池，但受**体位冷却**门控
    //     （travelerPostureCooldown>0 时不主动选体位；生效一轮后计 20 回合冷却，见 TRAVELER_POSTURE_COOLDOWN_ROUNDS）；
    //   - **禁止**做法：任一「A到B」体位转换令（如 火车便当（主动）到火车便当（被动））不再进入旅客候选池——
    //     违反「旅客只提单段、交状态机派生」，由玩家体位 / 体位回写机制承担体位变化。
    const inPostureCooldown = this.travelerPostureCooldown > 0
    // 空间兼容前置过滤 + 问题②「旅客只提单段动作」：
    //   旅客候选只接受**单段**（亲吻/爱抚某部位，无延伸）——过滤掉带动作延伸（segments[*].end!==''）
    //   的「X到Y」复合令（如「爱抚胸肌到鸡巴」）。延伸交后续回合状态机自然累进（§16.3 P5），
    //   避免生成机直接产出突兀的长延伸复合动作。
    const filtered: CommandCandidate[] = []
    for (const c of candidates) {
      const act = c.categoryIndex === 0 ? '亲吻' : (c.categoryIndex === 1 ? '爱抚' : '操干')
      const segs = c.nextState.segments && c.nextState.segments.length > 0 ? c.nextState.segments : []
      if (act === '操干') {
        // 体位候选：仅接受**纯体位**（kind normal、posture 非空且**不含『到』转换**）；受体位冷却门控。
        const nextPosture = c.nextState.posture
        if (c.nextState.kind !== 'normal' || !nextPosture || nextPosture.indexOf('到') >= 0) {
          continue // 转换态（A到B）不进入旅客候选池
        }
        if (inPostureCooldown) {
          continue // 体位冷却期：旅客不主动选体位
        }
        filtered.push(c)
        continue
      }
      if (segs.length === 0 || segs[0].end !== '') {
        // 无动作段（纯体位）或带动作延伸（X到Y 复合令）→ 不作为旅客单段候选（问题②）
        continue
      }
      if (myAction === '') {
        // 玩家无动作段（纯体位但非空）→ 不施加空间过滤
        filtered.push(c)
        continue
      }
      const start = segs[0].start
      if (start !== '' && dualReachableParts(DEFAULT_DUAL_REACH, myAction, myPart, act).indexOf(start) >= 0) {
        filtered.push(c)
      }
    }
    // §2.3 无可达候选 → 降级为「重复当前指令」（复用玩家指令形态）
    if (filtered.length === 0) {
      travelerTrace(`[旅客指令/双] ${this.partner.name} 在玩家占位下无空间可达动作，降级为「重复当前指令」`)
      const repeat = this.cloneState(playerCmd)
      this.travelerState = repeat
      return repeat
    }
    // 从过滤后的候选按偏好加权挑一条
    const lastKey = this.history.length > 0 ? this.stateKey(this.history[this.history.length - 1]) : ''
    const weights: number[] = []
    for (const c of filtered) {
      weights.push(this.travelerAutomation.weightCandidate(c, this.travelerPreference, lastKey, (cc) => this.stateKey(cc.nextState)))
    }
    const picked = this.travelerAutomation.pickWeighted(filtered, weights)
    if (!picked) {
      this.travelerState = null
      return null
    }
    this.travelerState = this.cloneState(picked.nextState)
    travelerTrace(`[旅客指令/双] ${this.partner.name} 发起：${this.tameDataManager.renderState(picked.nextState)}（空间兼容过滤后=${filtered.length}/${candidates.length}）`)
    return this.cloneState(picked.nextState)
  }

  // 校验该体位名是否为合法体位（option_parts 顶层键之一，含（主动）/（被动）标记）。转换态取末段体位判合法。
  private isValidPosture(posture: string): boolean {
    if (!posture) return false
    const stay = posture.lastIndexOf('到')
    const base = stay >= 0 ? posture.substring(stay + 1) : posture
    const table = this.tameDataManager.getOptionPartsData()
    for (const key of Object.keys(table)) {
      if (key !== '' && key === base) {
        return true
      }
    }
    return false
  }

  // [DUAL_ACTOR_COMMAND §19 第五轮第二批 问题四] 旅客体位指令被玩家配合后，把体位的「落点」回写为双主体共享体位基准：
  //   体位是双主体共享状态（两人处于同一体位）。旅客换体位被接受后，应让玩家下一次派生也基于该体位延续——
  //   即更新玩家的 currentState.posture / sustainPosture（经 CommandSystem.setCurrentCommand → afterCommit 同步），
  //   并同步更新 dualBase（下一轮的玩家单令基准）。旅客为动作段（无体位）时无需回写。仅在本局内副本地生效，
  //   距拍摄的「体位是共享状态」语义一致（§3.1：配合侧自动取对偶体位，体位归属侧会随旅客主动体位变化）。
  private hasPostureBase(state: CommandState): boolean {
    return !!(state && state.kind === 'normal' && state.posture !== '')
  }
  private postureDestination(state: CommandState): string {
    const posture = state.posture
    const stay = posture.lastIndexOf('到')
    return stay >= 0 ? posture.substring(stay + 1) : posture
  }
  private applySharedPosture(bState: CommandState): void {
    if (!this.hasPostureBase(bState)) return
    const newPosture = this.postureDestination(bState)
    if (!newPosture) return
    // [DUAL_ACTOR_COMMAND §19 问题三] 旅客体位指令本次**生效** → 启动 20 回合体位冷却。
    this.travelerPostureCooldown = TRAVELER_POSTURE_COOLDOWN_ROUNDS
    // 基于玩家当前结构化状态，仅替换体位为共享落点，保留玩家已有动作段，回写 currentState（同步 sustainPosture）。
    const tdm = this.tameDataManager
    const cur = tdm.currentCommand
    const curSegs = cur && cur.kind === 'normal' ? cur.segments : []
    tdm.setCurrentCommand({ kind: 'normal', posture: newPosture, segments: curSegs })
    this.dualBase = tdm.currentCommand
    travelerTrace(`[旅客体位/回写] 旅客体位「${bState.posture}」配合后生效 → 玩家共享体位基准=${newPosture}，体位冷却=${TRAVELER_POSTURE_COOLDOWN_ROUNDS} 回合`)
  }

  // 玩家配合旅客指令：走 executeCommand 复账（含射精/冷却），turn→player，history 追加。
  // [DUAL_ACTOR_COMMAND §13.4 两拍] 双指令回合的「拍2接受」分支：拍1已结算玩家侧动作并展示 X+A，
  //   此处把旅客侧 B 实际结算（initiator='partner'）+ 拼接成 XA+B 完整句入对话流。
  //   严格交替（beginTravelerTurn 触发的旅客主动回合并无拍1）走原有 executeCommand 复账路径。
  acceptAsPlayer(): DateSessionSnapshot {
    // —— 双指令两拍：拍2接受旅客 B ——
    if (this.dualRoundActive && this.travelerState) {
      const bState = this.cloneState(this.travelerState)
      travelerTrace(`[玩家判定] ${this.player.name} 配合旅客的 「${this.tameDataManager.renderState(bState)}」（双指令拍2确认）`)
      // 旅客侧动作实际结算（发起方=partner，主动位鸡巴归旅客）
      this.history.push(bState)
      this.recordExposure(bState)
      this.executeCommand(bState, 'partner')
      // [DUAL_ACTOR_COMMAND §19 第五轮第二批 问题四] 旅客体位指令被玩家配合后 → 回写为「双主体共享体位基准」：
      //   体位是双主体共享状态（两人处同一体位）。旅客换体位被接受后，应把该体位的落点写回玩家 currentState/sustainPosture，
      //   使玩家面板下一次派生从旅客配合后的体位延续（而非旅客体位只影响旅客自己）。旅客为动作段（无体位）时不回写。
      this.applySharedPosture(bState)
      // XA+B 完整句：「拍1玩家句 且 拍2旅客句」以 AND_TRACK 模板拼贴（§13.4 ⑥）。
      // [DUAL_ACTOR_COMMAND §15.3 问题②] 体位只渲染一次（取前主体=玩家命令的体位，按实际主动/被动角色），
      //   旅客为「纯体位」时其体位句不再渲染（该体位是对偶复制/重复）；其若为亲吻/爱抚动作段则并入第二段。
      if (this.dualRoundPlayerText || this.dualRoundTravelerText) {
        const merged = this.buildDualMergedText()
        this.pendingDualText = merged.text
        this.pendingActionText = merged.text
        // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span] 旅客段更新为本次合并实际采用的旅客尾段（merged.travelerText，
        //   体位轮次为剥离体位后的动作段句；拍1 期间保持上一条旅客段不被覆盖）。
        this.displayTravelerText = merged.travelerText
        // [DUAL_ACTOR_COMMAND §19] 旅客段揭示时取一次 AND_TRACK 连接词，随快照 dualConnector 携带给分槽展示。
        this.displayConnector = this.pickAndConnector()
        travelerTrace(`[双指令/拍2] 拼贴生效文本：「${merged.text}」`)
      }
      // 配合使连续拒绝归零
      this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, false)
      // 下一轮 X = 本回合玩家令（基准更新）；清空两拍暂存
      this.dualBase = this.currentDual ? this.cloneState(this.currentDual.playerCmd) : null
      this.dualRoundActive = false
      this.dualRoundPlayerText = ''
      this.dualRoundTravelerText = ''
      this.turnOwner = 'player'
      this.travelerState = null
      return this.getSnapshot()
    }
    // —— 原（严格交替 / 旅客主动回合）路径 ——
    if (this.travelerState) {
      const label = this.tameDataManager.renderState(this.travelerState)
      travelerTrace(`[玩家判定] ${this.player.name} 配合了旅客的「${label}」`)
      this.history.push(this.cloneState(this.travelerState))
      this.recordExposure(this.travelerState)
      this.executeCommand(this.travelerState)
      // [§11.3 问题③/④] 配合侧衔接文本：以旅客令为发声主体渲染完成句（口径 A：origin=旅客名、target=你）
      // 作为「旅客发起→玩家配合」回合的合并句入对话流（lastActionText）。
      this.pendingActionText = this.tameDataManager.renderParagraphFor(this.travelerState, this.partner.name, '你')
      this.pendingDualText = ''
    }
    // 配合使连续拒绝归零
    this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, false)
    // [双指令两拍] 非旅客主动回合的配合也刷新 X 基准（当前玩家已定动作）
    if (this.currentDual) {
      this.dualBase = this.cloneState(this.currentDual.playerCmd)
    }
    this.turnOwner = 'player'
    this.travelerState = null
    return this.getSnapshot()
  }

  // 玩家拒绝旅客指令：清空指令 + 拒绝惩罚（欢愉/精力/体力），turn→player，拒绝统计累计。
  // [DUAL_ACTOR_COMMAND §13.4 ⑤⑥] 双指令两拍「拒绝」分支：不结算旅客 B（拍1已展示玩家 X+A），仅惩罚 + 统计。
  refuseAsPlayer(): DateSessionSnapshot {
    // —— 双指令两拍：拒绝旅客 B（不并 B，§13.4 ⑥「拒绝 → 惩罚，不并 B」）——
    if (this.dualRoundActive && this.travelerState) {
      const label = this.tameDataManager.renderState(this.travelerState)
      this.tameDataManager.resetCommandState()
      // 拒绝惩罚：欢愉/精力各扣（数值进 GameConfig）
      const r = BattleEngine.settleRefusalPenalty(
        this.partner.vitals.pleasureBar,
        this.partner.vitals.energy,
        this.partner.vitals.stamina,
        REFUSAL_PLEASURE_PENALTY,
        REFUSAL_ENERGY_PENALTY,
        0
      )
      this.partner.vitals.pleasureBar = r.pleasureBar
      this.partner.vitals.energy = r.energy
      this.partner.vitals.stamina = r.stamina
      this.partner.lustProfile.pleasureBar = r.pleasureBar
      // 拒绝统计
      this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, true)
      // 清两拍暂存；X 基准不变（本次玩家动作已发生，仍可续）
      // [DUAL_ACTOR_COMMAND §17.5 问题④] 旅客拒绝该对偶体位 → 未承载；重置以便下一回本体位重新触发对偶。
      this.lastOppositeCarriedPosture = ''
      this.dualRoundActive = false
      this.dualRoundPlayerText = ''
      this.dualRoundTravelerText = ''
      this.pendingActionText = `你轻轻推开了${this.partner.name}，暂时失去兴致。`
      this.pendingDualText = ''
      this.turnOwner = 'player'
      this.travelerState = null
      travelerTrace(`[玩家判定] ${this.player.name} 拒绝了旅客的「${label}」（双指令拍2拒绝，不并B）；拒绝计数 连续=${this.refusalStats.consecutive} 累计=${this.refusalStats.total}`)
      return this.getSnapshot()
    }
    const label = this.travelerState ? this.tameDataManager.renderState(this.travelerState) : ''
    // 拒绝打断当前指令：清空结构化指令状态（对齐 TameDataManager.resetCommandState）
    this.tameDataManager.resetCommandState()
    // 拒绝惩罚：欢愉/精力/体力各扣（数值进 GameConfig）
    const r = BattleEngine.settleRefusalPenalty(
      this.partner.vitals.pleasureBar,
      this.partner.vitals.energy,
      this.partner.vitals.stamina,
      REFUSAL_PLEASURE_PENALTY,
      REFUSAL_ENERGY_PENALTY,
      0
    )
    this.partner.vitals.pleasureBar = r.pleasureBar
    this.partner.vitals.energy = r.energy
    this.partner.vitals.stamina = r.stamina
    this.partner.lustProfile.pleasureBar = r.pleasureBar
    // 拒绝统计
    this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, true)
    this.turnOwner = 'player'
    this.travelerState = null
    // [§11.3 问题③/§6] 拒绝衔接文本（先占位）：拒绝侧产一条通用拒绝句入对话流（数值/统计照旧）。
    this.pendingActionText = `你轻轻推开了${this.partner.name}，暂时失去兴致。`
    this.pendingDualText = ''
    travelerTrace(`[玩家判定] ${this.player.name} 拒绝了旅客的「${label}」；拒绝计数 连续=${this.refusalStats.consecutive} 累计=${this.refusalStats.total}`)
    return this.getSnapshot()
  }

  // 局内玩家发起的指令：统一入口（复账 + 记录 + turn→traveler）
  // 由 GameMain.handleCommandExecute 调用；返回是否被旅客配合（false=旅客拒绝该指令）。
  playerExecuteCommand(state: CommandState): PlayerExecuteResult {
    const cmdText = this.tameDataManager.renderState(state)
    travelerTrace(`[玩家指令] ${this.player.name} 发起了：${cmdText}`)
    const decision = this.resolveTravelerResponse(state)
    this.history.push(this.cloneState(state))
    if (decision.accepted) {
      travelerTrace(`[旅客判定] ${this.partner.name} 配合了玩家的「${cmdText}」`)
      const snap = this.executeCommand(state)
      this.recordExposure(state)
      this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, false)
      this.turnOwner = 'traveler'
      return { snapshot: snap, accepted: true }
    }
    // 旅客拒绝玩家指令：清空 + 惩罚 + 拒绝统计（turn 仍→traveler，旅客仍可自主发起）
    travelerTrace(`[旅客判定] ${this.partner.name} 拒绝了玩家的「${cmdText}」（${this.reasonName(decision.reason)}）`)
    this.tameDataManager.resetCommandState()
    const r = BattleEngine.settleRefusalPenalty(
      this.partner.vitals.pleasureBar,
      this.partner.vitals.energy,
      this.partner.vitals.stamina,
      REFUSAL_PLEASURE_PENALTY,
      REFUSAL_ENERGY_PENALTY,
      0
    )
    this.partner.vitals.pleasureBar = r.pleasureBar
    this.partner.vitals.energy = r.energy
    this.partner.vitals.stamina = r.stamina
    this.partner.lustProfile.pleasureBar = r.pleasureBar
    this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, true)
    this.lastRefusalReason = decision.reason   // [M3] 供坚持判定
    this.turnOwner = 'traveler'
    travelerTrace(`[旅客判定/计数] 拒绝计数 连续=${this.refusalStats.consecutive} 累计=${this.refusalStats.total}`)
    return {
      snapshot: this.getSnapshot(),
      accepted: false,
      reason: decision.reason
    }
  }

  // [M3] AI 润色入口（§8.2）：把结构化的响应/结算结果转自然语言；初版恒走模板兜底。
  polishResponse(r: PolishedResult): string {
    return polishResult(r)
  }

  // [DUAL_ACTOR_COMMAND §5.3] 双主体双指令「且」拼贴文本。
  // 输入两条各自独立产出的单指令句子（各已含 §5.2 主体注入后的完整句），
  // 以 AND_TRACK_TEMPLATES 随机一条做「且」连接（与同指令双段「并」区分）。
  // 纯函数：不依赖会话状态，返回可展示/可入对话流的拼贴文本。缺省空句时退化为另一条。
  composeDualText(playerText: string, travelerText: string): DualCommandText {
    let a = (playerText || '').trim()
    const b = (travelerText || '').trim()
    // [DUAL_ACTOR_COMMAND §17.1 问题① 方案A] 前段 {a} 尾句号归一：去掉末尾句号 + 尾随空白，
    //   并防御性清理「。，」/「。；」这类句号后接逗号/分号的标点异常；由 AND_TRACK_TEMPLATES 的连接词
    //   负责标点，整句以后段 {b} 的句号收尾。`organizeParagraph`/`renderParagraphFor` 不动（单条独立预览仍带句号）。
    a = this.stripTrailingSentence(a)
    let text = ''
    if (a && b) {
      const tpl = AND_TRACK_TEMPLATES[Math.floor(Math.random() * AND_TRACK_TEMPLATES.length)]
      text = tpl.replace(/{a}/g, a).replace(/{b}/g, b)
    } else if (a) {
      text = a
    } else {
      text = b
    }
    return { text: text, playerText: a, travelerText: b }
  }

  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 从 AND_TRACK_TEMPLATES 随机取一条，返回其「连接词」子串
  //   （`{a}` 与 `{b}` 之间的连接符），供双 Span 分槽展示作为衔接（替换硬编码「且」）。
  private pickAndConnector(): string {
    if (AND_TRACK_TEMPLATES.length === 0) return '，'
    const tpl = AND_TRACK_TEMPLATES[Math.floor(Math.random() * AND_TRACK_TEMPLATES.length)]
    const ai = tpl.indexOf('{a}')
    const bi = tpl.indexOf('{b}')
    if (ai < 0 || bi < 0 || bi <= ai + 3) return '，'
    return tpl.substring(ai + 3, bi)
  }

  // [DUAL_ACTOR_COMMAND §17.1 问题①] 去掉句子末尾的句号与尾随空白，并防御性清理「。，」「。；」
  //   （若前段文本里存在「句号后接逗号/分号」的碎点，一并归一），使连接词接管标点。
  private stripTrailingSentence(s: string): string {
    if (!s) return s
    let out = s.replace(/[。]+[\s]*$/, '')        // 末尾句号 + 尾随空白
    out = out.replace(/。[\s]*[，;；]/, '，')       // 「。，」/「。；」碎点 → 「，」
    return out.trim()
  }

  // [DUAL_ACTOR_COMMAND §15.3 问题②] 双指令拼贴的「体位唯一」合并文本。
  // 前主体（发起侧=玩家）自身的体位句只渲染一次（按该体位实际主动/被动角色，见 §15.1 N2 / N4）；
  // 体位只由「玩家令（前主体）」承载，**旅客侧不再渲染体位**——只需取其亲吻/爱抚动作段作为合并句第二段。
  // 数值层不动（§15.1 N1：体位取值对偶 + initiator 器官推导保持现状）——本方法仅收敛文本层。
  private buildDualMergedText(): DualCommandText {
    const playerText = (this.dualRoundPlayerText || '').trim()
    const travelerText = (this.dualRoundTravelerText || '').trim()
    const pCmd = this.currentDual ? this.currentDual.playerCmd : null
    const tCmd = this.currentDual ? this.currentDual.travelerCmd : null
    // 本回合若涉及体位（玩家令带 posture）→ 体位句由玩家令渲染一次，旅客侧剥离体位、仅取动作段
    const roundHasPosture = !!pCmd && pCmd.kind === 'normal' && pCmd.posture !== ''
    if (roundHasPosture && tCmd) {
      // 旅客动作段：吻/抚（如有）作为第二段并入；无动作段（纯体位/对偶位）则不再产旅客句
      const travelerClause = (tCmd.segments.length > 0)
        ? (this.tameDataManager.renderParagraphFor(this.withoutPosture(tCmd), this.partner.name, '你')).trim()
        : ''
      // 体位句只保留玩家前主体版（playerText 已承载一次）；旅客侧动作段经 AND_TRACK 并入（空则退化为玩家句）
      return this.composeDualText(playerText, travelerClause)
    }
    // 无体位（纯亲吻/爱抚动作令）→ 正常「且」拼贴
    return this.composeDualText(playerText, travelerText)
  }

  // 剥离去掉 posture（保留动作段）的 CommandState：供「体位只渲染一次」时渲染另一侧动作段句。
  private withoutPosture(cmd: CommandState): CommandState {
    return { kind: 'normal', posture: '', segments: cmd.segments.map((s): LustSegment => ({ action: s.action, start: s.start, end: s.end })) }
  }

  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 「旅客此刻已定占位」的动作段（配合方当前待接受存量动作）。
  //   玩家面板派生新动作段时的玩家侧空间兼容过滤，以该段为「my」占位、查 peer_kiss/peer_stroke 对玩家候选过滤。
  //   无旅客带动作段的占位（travelerState 为空/纯体位）→ 返回 null（不加玩家侧约束，防死锁见 §16.4 注意事项）。
  private getTravelerOccupiedSegment(): LustSegment | null {
    const t = this.travelerState
    if (t && t.kind === 'normal' && t.segments.length > 0) {
      return t.segments[0]
    }
    return null
  }

  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 玩家面板某选项 (category,item,optionParts) 派生后，其首段目标部位
  //   在「旅客此刻占位」下是否空间可达（对称 cross-actor 的玩家侧过滤）。不可达返回 false（置灰）。
  //   无旅客占位 / 玩家候选非法 / 操干体位类别 → 不加空间约束（恒 true，交由原 canDerive 决定）。
  isPlayerCandidateSpatiallyAllowed(categoryIndex: number, categoryItem: string, optionParts: string): boolean {
    const tSeg = this.getTravelerOccupiedSegment()
    if (!tSeg) return true
    const level = (this.player && this.player.lustLevel && this.player.lustLevel > 0) ? this.player.lustLevel : 1
    const cand = this.tameDataManager.deriveCandidateState(categoryIndex, categoryItem, optionParts, level)
    if (!cand || cand.kind !== 'normal' || cand.segments.length === 0) return true
    const pSeg = cand.segments[0]
    const playerAction = pSeg.action === '爱抚' ? '爱抚' : '亲吻'
    const allowed = dualReachableParts(DEFAULT_DUAL_REACH, tSeg.action, tSeg.start, playerAction)
    // 玩家接触部位取「新引入目标」（延伸取 end、单段取 start）
    const contact = pSeg.end !== '' ? pSeg.end : pSeg.start
    return allowed.indexOf(contact) >= 0
  }

  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 玩家新动作段的空间兼容过滤（执行路径，GameMain.handleCommandExecute 调用）。
  //   若玩家已派生命令 playerCmd 与「旅客此刻占位」空间冲突（§2.2 前置拦截），则按 §2.3 降级为「重复当前指令」
  //   （复用玩家命令形态，语义：空间不可达→本回合玩家不产新动作，仅延续旅客占位），避免事后报非法。
  //   无旅客占位或玩家命令无动作段 → 原样返回 playerCmd（不加约束）。
  applyPlayerDualReach(playerCmd: CommandState): CommandState {
    const tSeg = this.getTravelerOccupiedSegment()
    if (!tSeg) return playerCmd
    if (!playerCmd || playerCmd.kind !== 'normal' || playerCmd.segments.length === 0) return playerCmd
    const pSeg = playerCmd.segments[0]
    const playerAction = pSeg.action === '爱抚' ? '爱抚' : '亲吻'
    const allowed = dualReachableParts(DEFAULT_DUAL_REACH, tSeg.action, tSeg.start, playerAction)
    const contact = pSeg.end !== '' ? pSeg.end : pSeg.start
    if (allowed.indexOf(contact) >= 0) {
      return playerCmd
    }
    travelerTrace(`[双指令/玩家侧空间兼容] ${this.player ? this.player.name : '玩家'}的「${this.tameDataManager.renderState(playerCmd)}」与旅客占位冲突，降级为重复当前玩家指令`)
    return this.cloneState(playerCmd)
  }

  // 是否应提前结束（拒绝连续达阈值 + 概率命中）
  shouldEarlyEnd(): boolean {
    const early = this.travelerAutomation.shouldEarlyEnd(this.refusalStats)
    if (early) {
      travelerTrace(`[旅客自动化] 提前结束判定命中：连续拒绝=${this.refusalStats.consecutive}（阈值=${REFUSAL_THRESHOLD_COUNT}）`)
    }
    return early
  }

  // ===== 旅客自动化：内部辅助 =====

  // 由约会对象 traits + 性格/职业 聚合出旅客偏好（§7.2 词条层 + [M3] 性格/职业占位层）
  private buildPreference(): TravelerPreference {
    const gains = sumTraits(this.partner && this.partner.traits ? this.partner.traits : [])
    const actionCoeff: ActionCoefficients = {
      kiss: gains.kissBonus,
      stroke: gains.strokeBonus,
      sex: gains.sexBonus
    }
    const pref = sumTraitsToPreference(gains, actionCoeff)
    // 性格/职业层（priority: 词条 > 性格 > 职业）；仅叠加动作系数，不覆写词条已给的部位/体位
    const pp = TravelerAutomationManager.personalityWeights(
      this.partner && this.partner.personality ? this.partner.personality : '',
      this.partner && this.partner.profession ? this.partner.profession : ''
    )
    if (pp && pref && pref.bodyWeights) {
      for (const k of Object.keys(pp)) {
        pref.bodyWeights[k] = (pref.bodyWeights[k] ?? 0) + pp[k]
      }
    }
    return pref
  }

  // 结构化状态 → 可比较的唯一 key（轮换抑制用，不依赖 renderState）
  private stateKey(state: CommandState): string {
    let seg = ''
    for (const s of state.segments) {
      seg += `${s.action}|${s.start}|${s.end};`
    }
    return `${state.kind}|${state.posture}|${seg}`
  }

  // 结构化状态 → 简短动作标签（用于文本展示，如「亲吻嘴唇」「操干」）
  private stateLabel(state: CommandState): string {
    if (state.kind === 'withdraw') return '拔出'
    if (state.kind === 'ejaculate') return '射精'
    if (state.segments.length > 0) {
      const s = state.segments[0]
      return `${s.action}${s.start}${s.end !== '' ? '到' + s.end : ''}`
    }
    if (state.posture) return state.posture
    return '调教'
  }

  private cloneState(state: CommandState): CommandState {
    return {
      kind: state.kind,
      posture: state.posture,
      segments: state.segments.map((s): LustSegment => ({ action: s.action, start: s.start, end: s.end }))
    }
  }

  // [M2 会话态] 记录一条已执行指令涉及部位到已解锁表 + 递增暴露度（去重；体位本身不算「部位」）
  private recordExposure(state: CommandState): void {
    if (!state) return
    for (const s of state.segments) {
      const parts = [s.start, s.end].filter(p => p !== '')
      for (const p of parts) {
        if (this.unlockedParts.indexOf(p) < 0) {
          this.unlockedParts.push(p)
        }
      }
    }
    // 有动作段（涉及身体接触）即提升暴露度（占位口径，数值进配置可后续调）
    if (state.segments.length > 0) {
      this.exposureLevel += TRAVELER_EXPOSURE_STEP
    }
  }

  private reasonName(reason?: RefusalReason): string {
    if (!reason) return '未知'
    const map: Record<string, string> = {
      'posture_conflict': '体位冲突',
      'part_shame': '部位羞耻',
      'oral_concern': '口唇顾虑',
      'orientation_mismatch': '攻受不符',
      'state_exhausted': '精力低下'
    }
    return map[reason] ?? reason
  }

  // ===== 核心：统一执行指令 =====

  /**
   * 执行一条指令，完成双主体完整结算链：
   *   体力/冷却 → 约会对象欢愉/精力 → 玩家欢愉/精力
   * @returns 结算后的状态快照（供 UI 刷新）
   */
  // 执行一条指令，完成双主体完整结算链：
  //   体力/冷却 → 约会对象欢愉/精力 → 玩家欢愉/精力
  // @param initiator 本条单指令的发起方（默认'player'；旅客发起单指令传'partner'，见 §5.1）
  //                 影响体位主动/被动器官分配（resolveLustBody/resolveEnergyOrgan 的 initiator）。
  // @returns 结算后的状态快照（供 UI 刷新）
  executeCommand(state: CommandState, initiator: CalcTarget = 'player'): DateSessionSnapshot {
    this.lastState = state
    this.ejacTriggered = false

    // 数据流日志：单指令执行入口（严格交替回退路径）记录指令与发起方，供串联玩家/旅客动作序列。
    travelerTrace(`[单指令执行] ${this.tameDataManager.renderState(state)}（发起方=${initiator}）`)
    this.handleStatsSettle(state)

    // 约会对象数值
    const effProfile = this.effProfile()
    const lustGain = this.tameDataManager.calculateLustValueFor('partner', state, effProfile, initiator)
    this.handlePartnerLustGain(lustGain)

    const energyGain = this.tameDataManager.calculateEnergyValueFor('partner', state, effProfile, initiator)
    this.handlePartnerEnergyGain(energyGain)

    // 玩家数值
    const pEff = this.playerEffProfile()
    const pLust = this.tameDataManager.calculateLustValueFor('player', state, pEff, initiator)
    this.handlePlayerLustGain(pLust)

    const pEnergy = this.tameDataManager.calculateEnergyValueFor('player', state, pEff, initiator)
    this.handlePlayerEnergyGain(pEnergy)

    return this.getSnapshot()
  }

  // [DUAL_ACTOR_COMMAND §4/§5] 双主体双指令拼贴执行（增量能力，additive，不替换现有单指令 executeCommand）。
  // 局内一次生效指令 = playerCmd(玩家发起，「且」连接) + travelerCmd(旅客发起)。
  // §13.4 两拍时序（第二轮修正）：
  //   拍1（本方法）：玩家在面板选出 A(本回合同创 / 或经由首回合 X+A)，旅客后台配合；
  //       只结算「玩家侧动作」（playerCmd，initiator='player'），并把玩家句存入暂存，供拍2接受时拼接 XA+B —
  //       §13.4 「③ 旅客判定配合后展示 X+A」「④ 旅客后台生成 B」「⑥ 配合后才展示 XA+B 并结算旅客侧」。
  //   拍2（acceptAsPlayer 双指令分支）：旅客 B 实际结算（initiator='partner'）+ 拼接展示。
  //   ⇒ 旅客动作 B 只在玩家接受那一步结算；拒绝则不并 B（§13.4 ⑤⑥）。
  //   - 玩家主动位鸡巴归旅玩家（§5.1 显式化）。
  //   - 文本：拍1 只展示玩家侧句（X+A 首拍，不含旅客 B 预览）；拍2 接受后以 AND_TRACK 拼贴成 XA+B 完整句。
  //   - 体位体力/冷却：本条生效指令作为一个物理动作，cool 递减与体位扣体力只结算一次（主令=playerCmd），避免双扣。
  //   - 会话态：history/exposure 玩家侧动作在拍1 记录，旅客侧在拍2（acceptAsPlayer）记录。
  // @returns 结算快照（含拍1玩家句文本，供 GameMain.applySnapshot 刷新）
  executeDualCommand(playerCmd: CommandState, travelerCmd: CommandState, playerText: string, travelerText: string): DateSessionSnapshot {
    this.currentDual = { playerCmd: playerCmd, travelerCmd: travelerCmd }
    this.ejacTriggered = false
    this.lastState = playerCmd
    // [DUAL_ACTOR_COMMAND §19 问题三] 每个玩家回合递减一次旅客体位冷却（各回合=一次双指令拍1），至 0 恢复体位选择。
    if (this.travelerPostureCooldown > 0) {
      this.travelerPostureCooldown -= 1
    }

    // 暂存两令单句文本，供拍2接受时拼接 XA+B（§13.4 ⑥）；并打拍1 状态
    this.dualRoundPlayerText = (playerText || '').trim()
    this.dualRoundTravelerText = (travelerText || '').trim()
    this.dualRoundActive = true

    // 拍1：只展示玩家侧动作句（X+A 的第一拍）；旅客 B 并入留在拍2接受后（避免「拒绝却已展示/结算 B」）
    this.pendingDualText = this.dualRoundPlayerText
    this.pendingActionText = this.dualRoundPlayerText
    // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span] 玩家段更新为最新玩家动作句（去 result）；
    //   旅客段**不覆盖**（沿用上一令已揭示的旅客动作），两段独立保留展示。
    // [DUAL_ACTOR_COMMAND §19] 展示前段做尾句号归一，确保分槽展示在连接词前不残留句号。
    this.displayPlayerText = this.stripTrailingSentence(this.dualRoundPlayerText)
    // 数据流日志：双指令两拍的拍1（玩家动作已发生，旅客动作待接受）
    travelerTrace(`[双指令/拍1] 玩家令：${this.tameDataManager.renderState(playerCmd)} → 玩家句「${this.dualRoundPlayerText}」`)
    travelerTrace(`[双指令/拍1] 旅客令（待接受，拍2结算）：${this.tameDataManager.renderState(travelerCmd)} → 旅客句「${this.dualRoundTravelerText}」`)

    // 物理动作结算一次（cool 递减 + 体位扣体力），以玩家主令为准
    this.handleStatsSettle(playerCmd)

    // 拍1：只结算玩家侧动作（A）；旅客 B 留待拍2接受（§13.4 拒绝则不并B）
    this.settleDualCommand(playerCmd, 'player')

    // 会话态：玩家侧动作入历史与暴露；旅客侧在拍2接受后记录
    this.history.push(this.cloneState(playerCmd))
    this.recordExposure(playerCmd)

    return this.getSnapshot()
  }

  // 对一条单指令做双主体欢愉/精力结算（由 executeDualCommand 内部使用）。
  private settleDualCommand(state: CommandState, initiator: CalcTarget): void {
    travelerTrace(`[双指令/结算] 结算令：${this.tameDataManager.renderState(state)}（发起方=${initiator}）`)
    const eff = this.effProfile()
    this.handlePartnerLustGain(this.tameDataManager.calculateLustValueFor('partner', state, eff, initiator))
    this.handlePartnerEnergyGain(this.tameDataManager.calculateEnergyValueFor('partner', state, eff, initiator))
    const pEff = this.playerEffProfile()
    this.handlePlayerLustGain(this.tameDataManager.calculateLustValueFor('player', state, pEff, initiator))
    this.handlePlayerEnergyGain(this.tameDataManager.calculateEnergyValueFor('player', state, pEff, initiator))
  }

  // ===== 双主体结算内部实现 =====

  // 每次指令统一结算：体位扣体力、冷却递减、体力耗尽退出
  private handleStatsSettle(state: CommandState): void {
    const isPosture = this.tameDataManager.isPostureCommand(state)
    // 记录指令开始时的冷却（决定本次体位是否被允许）
    const wasPostureAllowed = this.partner.ejacCools <= 0
    // 冷却递减（每确认一条指令减 1）
    this.partner.ejacCools = BattleEngine.settleCooldown(this.partner.ejacCools)

    // 体位指令扣体力（非冷却期才扣除；冷却期体位已被 UI 置灰，这里是防御）
    if (isPosture && wasPostureAllowed) {
      const cost = this.tameDataManager.calculateStaminaCostByPosture(state, this.effProfile())
      this.deductPartnerStamina(cost, '体位')
      // 玩家体力同扣（用玩家数据）
      const pCost = this.tameDataManager.calculateStaminaCostByPosture(state, this.playerEffProfile())
      this.deductPlayerStamina(pCost, '体位')
    }
  }

  // 约会对象欢愉内循环
  private handlePartnerLustGain(gain: number): void {
    if (gain <= 0) return
    const lp = this.partner.lustProfile
    const r = BattleEngine.settleLustBar(lp.pleasureBar, lp.pleasureBarCap, lp.lustMultiplier, gain)
    lp.pleasureBar = r.bar
    lp.lustMultiplier = r.multiplier
    this.partner.vitals.pleasureBar = r.bar
    this.partner.vitals.pleasureBarCap = lp.pleasureBarCap
    numericLog(`[DateSession][约会对象] 欢愉：+${gain.toFixed(4)}, 条=${r.bar.toFixed(2)}/${lp.pleasureBarCap}, 倍率=${r.multiplier.toFixed(2)}`)
  }

  // 约会对象精力累计（打满→射精：额外扣体力、精力归零、进入体位冷却）
  private handlePartnerEnergyGain(gain: number): void {
    if (gain <= 0) return
    const r = BattleEngine.settleEnergy(this.partner.vitals.energy, this.partner.vitals.energyCap, gain, true)
    this.partner.vitals.energy = r.energy
    if (r.ejac) {
      this.handleEjac()
    }
    numericLog(`[DateSession][约会对象] 精力 +${gain} → ${r.energy}/${this.partner.vitals.energyCap}`)
  }

  // 玩家欢愉内循环
  private handlePlayerLustGain(gain: number): void {
    if (gain <= 0) return
    const lp = this.player.lustProfile
    const r = BattleEngine.settleLustBar(lp.pleasureBar, lp.pleasureBarCap, lp.lustMultiplier, gain)
    lp.pleasureBar = r.bar
    lp.lustMultiplier = r.multiplier
    this.player.vitals.pleasureBar = r.bar
    numericLog(`[DateSession][玩家] 欢愉：+${gain.toFixed(4)}, 条=${r.bar.toFixed(2)}/${lp.pleasureBarCap}, 倍率=${r.multiplier.toFixed(2)}`)
  }

  // 玩家精力累计（封顶到 cap，不射精）
  private handlePlayerEnergyGain(gain: number): void {
    if (gain <= 0) return
    const r = BattleEngine.settleEnergy(this.player.vitals.energy, this.player.vitals.energyCap, gain, false)
    this.player.vitals.energy = r.energy
    numericLog(`[DateSession][玩家] 精力 +${gain} → ${r.energy}/${this.player.vitals.energyCap}`)
  }

  // 射精事件：额外扣体力 + 进入体位冷却
  private handleEjac(): void {
    const cost = this.tameDataManager.calculateEjacStaminaCostFor('partner', this.lastState, this.effProfile())
    this.deductPartnerStamina(cost, '射精')
    // 玩家体力同扣
    const pCost = this.tameDataManager.calculateEjacStaminaCostFor('player', this.lastState, this.playerEffProfile())
    this.deductPlayerStamina(pCost, '射精')
    this.partner.ejacCools = EJAC_COOL_DURATION
    this.ejacTriggered = true
    numericLog(`[DateSession] 射精触发！进入 ${EJAC_COOL_DURATION} 条体位冷却`)
  }

  // 扣除约会对象体力
  private deductPartnerStamina(cost: number, label: string): void {
    const r = BattleEngine.settleStamina(this.partner.vitals.stamina, cost)
    this.partner.vitals.stamina = r.stamina
    numericLog(`[DateSession][体力] ${label} -${cost.toFixed(2)} → ${r.stamina.toFixed(2)}/${this.partner.vitals.staminaCap}`)
  }

  // 扣除玩家体力
  private deductPlayerStamina(cost: number, label: string): void {
    const r = BattleEngine.settleStamina(this.player.vitals.stamina, cost)
    this.player.vitals.stamina = r.stamina
    numericLog(`[DateSession][玩家体力] ${label} -${cost.toFixed(2)} → ${r.stamina.toFixed(2)}/${this.player.vitals.staminaCap}`)
  }

  // ===== 快照与状态查询 =====

  /**
   * 获取当前完整状态快照（供 UI 一次性刷新 @State）
   */
  getSnapshot(): DateSessionSnapshot {
    const p = this.partner
    const pl = this.player
    return {
      // 约会对象
      partnerName: p.name,
      partnerPleasureBar: p.lustProfile.pleasureBar,
      partnerPleasureBarCap: p.lustProfile.pleasureBarCap,
      partnerLustMultiplier: p.lustProfile.lustMultiplier,
      partnerEnergy: p.vitals.energy,
      partnerEnergyCap: p.vitals.energyCap,
      partnerStamina: p.vitals.stamina,
      partnerStaminaCap: p.vitals.staminaCap,
      partnerEjacCools: p.ejacCools,
      // 玩家
      playerName: pl.name,
      playerPleasureBar: pl.lustProfile.pleasureBar,
      playerPleasureBarCap: pl.lustProfile.pleasureBarCap,
      playerLustMultiplier: pl.lustProfile.lustMultiplier,
      playerEnergy: pl.vitals.energy,
      playerEnergyCap: pl.vitals.energyCap,
      playerStamina: pl.vitals.stamina,
      playerStaminaCap: pl.vitals.staminaCap,
      // 事件
      ejacTriggered: this.ejacTriggered,
      staminaExhausted: p.vitals.stamina <= 0,
      // [§7] 衔接文本（存在才携带，供 UI 统一刷新）
      lastActionText: this.pendingActionText.length > 0 ? this.pendingActionText : undefined,
      dualText: this.pendingDualText.length > 0 ? this.pendingDualText : undefined,
      // [§17.4 双Span] 前台两段分槽展示文本（各自存在才携带）
      playerText: this.displayPlayerText.length > 0 ? this.displayPlayerText : undefined,
      travelerText: this.displayTravelerText.length > 0 ? this.displayTravelerText : undefined,
      // [§19] 分槽展示连接词（AND_TRACK 随机连接符；旅客段存在时携带）
      dualConnector: this.displayTravelerText.length > 0 && this.displayConnector.length > 0 ? this.displayConnector : undefined,
      // 旅客自动化
      turn: this.turnOwner,
      sessionPhase: this.phase,
      refusalConsecutive: this.refusalStats.consecutive,
      refusalTotal: this.refusalStats.total
    }
  }

  /**
   * 检查约会对象体力是否耗尽
   */
  isPartnerExhausted(): boolean {
    return this.partner.vitals.stamina <= 0
  }

  // ===== 内部辅助 =====

  // 构造约会对象结算用 LustProfile 快照
  private effProfile(): LustProfile {
    const lp = this.partner.lustProfile
    return BattleEngine.buildProfile(lp, { lustMultiplier: lp.lustMultiplier })
  }

  // 构造玩家结算用 LustProfile 快照
  private playerEffProfile(): LustProfile {
    const p = this.player.lustProfile
    return BattleEngine.buildProfile(p, { lustMultiplier: p.lustMultiplier })
  }
}
