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
import { EJAC_COOL_DURATION } from '../configs/GameConfig'
import { CommandState, emptyCommandState } from './CommandSystem'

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

  private constructor(
    partner: CharacterInstance,
    player: CharacterInstance,
    tameDataManager: TameDataManager
  ) {
    this.partner = partner
    this.player = player
    this.tameDataManager = tameDataManager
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
    console.log(`[DateSession][约会对象] 欢愉：+${gain.toFixed(4)}, 条=${r.bar.toFixed(2)}/${lp.pleasureBarCap}, 倍率=${r.multiplier.toFixed(2)}`)
  }

  // 约会对象精力累计（打满→射精：额外扣体力、精力归零、进入体位冷却）
  private handlePartnerEnergyGain(gain: number): void {
    if (gain <= 0) return
    const r = BattleEngine.settleEnergy(this.partner.vitals.energy, this.partner.vitals.energyCap, gain, true)
    this.partner.vitals.energy = r.energy
    if (r.ejac) {
      this.handleEjac()
    }
    console.log(`[DateSession][约会对象] 精力 +${gain} → ${r.energy}/${this.partner.vitals.energyCap}`)
  }

  // 玩家欢愉内循环
  private handlePlayerLustGain(gain: number): void {
    if (gain <= 0) return
    const lp = this.player.lustProfile
    const r = BattleEngine.settleLustBar(lp.pleasureBar, lp.pleasureBarCap, lp.lustMultiplier, gain)
    lp.pleasureBar = r.bar
    lp.lustMultiplier = r.multiplier
    this.player.vitals.pleasureBar = r.bar
    console.log(`[DateSession][玩家] 欢愉：+${gain.toFixed(4)}, 条=${r.bar.toFixed(2)}/${lp.pleasureBarCap}, 倍率=${r.multiplier.toFixed(2)}`)
  }

  // 玩家精力累计（封顶到 cap，不射精）
  private handlePlayerEnergyGain(gain: number): void {
    if (gain <= 0) return
    const r = BattleEngine.settleEnergy(this.player.vitals.energy, this.player.vitals.energyCap, gain, false)
    this.player.vitals.energy = r.energy
    console.log(`[DateSession][玩家] 精力 +${gain} → ${r.energy}/${this.player.vitals.energyCap}`)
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
    console.log(`[DateSession] 射精触发！进入 ${EJAC_COOL_DURATION} 条体位冷却`)
  }

  // 扣除约会对象体力
  private deductPartnerStamina(cost: number, label: string): void {
    const r = BattleEngine.settleStamina(this.partner.vitals.stamina, cost)
    this.partner.vitals.stamina = r.stamina
    console.log(`[DateSession][体力] ${label} -${cost.toFixed(2)} → ${r.stamina.toFixed(2)}/${this.partner.vitals.staminaCap}`)
  }

  // 扣除玩家体力
  private deductPlayerStamina(cost: number, label: string): void {
    const r = BattleEngine.settleStamina(this.player.vitals.stamina, cost)
    this.player.vitals.stamina = r.stamina
    console.log(`[DateSession][玩家体力] ${label} -${cost.toFixed(2)} → ${r.stamina.toFixed(2)}/${this.player.vitals.staminaCap}`)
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
      staminaExhausted: p.vitals.stamina <= 0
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
