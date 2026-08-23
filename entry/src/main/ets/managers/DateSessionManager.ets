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
import { EJAC_COOL_DURATION, REFUSAL_PLEASURE_PENALTY, REFUSAL_ENERGY_PENALTY, TRAVELER_EXPOSURE_STEP, REFUSAL_THRESHOLD_COUNT } from '../configs/GameConfig'
import { CommandState, emptyCommandState, CommandCandidate, LustSegment } from './CommandSystem'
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

  // 玩家配合旅客指令：走 executeCommand 复账（含射精/冷却），turn→player，history 追加。
  acceptAsPlayer(): DateSessionSnapshot {
    if (this.travelerState) {
      const label = this.tameDataManager.renderState(this.travelerState)
      travelerTrace(`[玩家判定] ${this.player.name} 配合了旅客的「${label}」`)
      this.history.push(this.cloneState(this.travelerState))
      this.recordExposure(this.travelerState)
      this.executeCommand(this.travelerState)
    }
    // 配合使连续拒绝归零
    this.refusalStats = this.travelerAutomation.recordRefusal(this.refusalStats, false)
    this.turnOwner = 'player'
    this.travelerState = null
    return this.getSnapshot()
  }

  // 玩家拒绝旅客指令：清空指令 + 拒绝惩罚（欢愉/精力/体力），turn→player，拒绝统计累计。
  refuseAsPlayer(): DateSessionSnapshot {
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
  executeCommand(state: CommandState): DateSessionSnapshot {
    this.lastState = state
    this.ejacTriggered = false

    this.handleStatsSettle(state)

    // 约会对象数值
    const effProfile = this.effProfile()
    const lustGain = this.tameDataManager.calculateLustValueFor('partner', state, effProfile)
    this.handlePartnerLustGain(lustGain)

    const energyGain = this.tameDataManager.calculateEnergyValueFor('partner', state, effProfile)
    this.handlePartnerEnergyGain(energyGain)

    // 玩家数值
    const pEff = this.playerEffProfile()
    const pLust = this.tameDataManager.calculateLustValueFor('player', state, pEff)
    this.handlePlayerLustGain(pLust)

    const pEnergy = this.tameDataManager.calculateEnergyValueFor('player', state, pEff)
    this.handlePlayerEnergyGain(pEnergy)

    return this.getSnapshot()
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
