// managers/LustCalculator.ets
// [REVIEW S1] 从 CommandSystem 拆出「数值引擎」聚簇（第三聚簇）。
// 纯计算：结构化 CommandState → LustCommandInfo → 双主体欢愉/精力/射精体力等值。
// 不持有 CommandSystem 实例状态，仅依赖注入的 LustCalcContext（lustRates 数据 + renderState 日志回调），
// 依赖方向 managers → models/configs/utils/PersonaProvider，无反向依赖。
import { PersonaProvider } from './PersonaProvider'
import { TraitSource } from '../models/Character'
import { CommandState, CalcTarget, CategoryRate, LustRates, LustCommandInfo } from '../models/CommandTypes'
import { KISS, STROKE, KISS_ORGAN, STROKE_ORGAN, TO_MARK, WITHDRAW, EJACULATE, ACTIVE_MARK } from '../configs/CommandKeys'
import { numericLog } from '../utils/DebugLog'

// 数值引擎所需的外部数据/能力（由 CommandSystem 在构造时注入，避免本类 import CommandSystem 造成循环）。
export interface LustCalcContext {
  // 指令数值表（来自 lust_stats.json）
  lustRates: LustRates
  // 结构化状态 → 渲染串（仅用于计算过程日志回显）
  renderState: (state: CommandState) => string
}

export class LustCalculator {
  private readonly ctx: LustCalcContext

  constructor(ctx: LustCalcContext) {
    this.ctx = ctx
  }

  // ===== 数值计算 =====
  // 结构化解析：输入 CommandState → LustCommandInfo（数值公式的结构化输入）
  parseLustInfo(state: CommandState): LustCommandInfo {
    const emptyInfo: LustCommandInfo = { baseKind: '', baseRate: 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    if (state.kind === 'none') return emptyInfo

    // 停止类（拔出/射精）：取 stop 表倍率
    if (state.kind === 'withdraw') {
      return { baseKind: WITHDRAW, baseRate: this.ctx.lustRates.stop[WITHDRAW] ?? 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    if (state.kind === 'ejaculate') {
      return { baseKind: EJACULATE, baseRate: this.ctx.lustRates.stop[EJACULATE] ?? 0, syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }

    // 体位转换态：posture='A到B'，取 B 的体位倍率
    const trans = /^(.+?)（(.+?)）到(.+?)（(.+?)）$/.exec(state.posture)
    if (trans && trans.length >= 5) {
      const toP = `${trans[3]}（${trans[4]}）`
      return { baseKind: toP, baseRate: this.postureBaseRate(toP), syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    // 纯体位（无动作段）
    if (state.posture !== '' && this.ctx.lustRates.postures[state.posture] !== undefined) {
      return { baseKind: state.posture, baseRate: this.postureBaseRate(state.posture), syncRate: 0, baseBody: '', syncBodies: [], syncActions: [] }
    }
    if (state.segments.length === 0) return emptyInfo

    // 基础动作/体位
    const hasPosture = state.posture !== '' && this.ctx.lustRates.postures[state.posture] !== undefined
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
    const c: CategoryRate | undefined = this.ctx.lustRates.categories[action]
    return c ? c.base : 0
  }
  private categorySyncRate(action: string): number {
    const c: CategoryRate | undefined = this.ctx.lustRates.categories[action]
    return c ? c.sync : 0
  }
  private postureBaseRate(posture: string): number {
    const v = this.ctx.lustRates.postures[posture]
    return v !== undefined ? v : 0
  }

  // ===== 双主体（约会对象 partner / 玩家 player）解析与计算 =====
  // 双方共用指令基础倍率(lust_stats)，但敏感度部位与 LustProfile 数据各自独立。

  // 解析某 target 的"敏感度部位"（欢愉值主体器官）：
  //   [R1 修复] 双主体方向逆转（DUAL_ACTOR_COMMAND §5.1「主体与作用方向显式化」）下，
  //   initiator 须穿透到「动作分支」：
  //     - 该 target 是「指令发起方」(target===initiator) 时，发起方用自己的接触器官（亲吻=嘴唇、爱抚=手指）；
  //     - 该 target 是「被作用方」(target!==initiator) 时，用 baseBody（指令段 start 的部位）。
  //   默认 initiator='player'（玩家发起）时 `target===initiator` ⟺ `target==='player'`，保持现有语义零变化。
  private resolveLustBody(target: CalcTarget, info: LustCommandInfo, initiator: CalcTarget = 'player'): string {
    const posture = info.baseKind
    const isPosture = this.ctx.lustRates.postures[posture] !== undefined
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
    const isPosture = this.ctx.lustRates.postures[info.baseKind] !== undefined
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
    const cmd = this.ctx.renderState(state)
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
    if (this.ctx.lustRates.postures[baseKind] !== undefined) {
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
    if (this.ctx.lustRates.postures[baseKind] !== undefined) {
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
    const cmd = this.ctx.renderState(state)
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
    numericLog(`  基础倍率baseRate=${info.baseRate}（来源：${this.ctx.lustRates.postures[info.baseKind] !== undefined ? '体位[' + info.baseKind + ']' : '类别[' + info.baseKind + ']'}），欢愉倍率=${persona.getLustMultiplier()}`)
    numericLog(`  精力值 = 敏感度*(1+baseRate)*(1+欢愉倍率)*(1+精力词条) = ${sens}*(1+${info.baseRate})*(1+${persona.getLustMultiplier()})*(1+${energyBonus}) = ${value.toFixed(4)}`)
    return value
  }

  // 双主体射精扣体力：性器官敏感度 × (1 + 欢愉倍率 + 射精词条)
  // initiator：本条单指令发起方（默认'player'，见 §5.1）。
  ejacStaminaCostFor(target: CalcTarget, state: CommandState, persona: PersonaProvider, initiator: CalcTarget = 'player'): number {
    const cmd = this.ctx.renderState(state)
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

  // 是否性交体位指令（used for 体位扣体 / 冷却禁体位）
  isPostureCommand(state: CommandState): boolean {
    if (state.kind !== 'normal') return false
    const posture = state.posture
    if (!posture) return false
    // 是否为真实体位（不是“A到B”的转换态）
    if (posture.indexOf(TO_MARK) >= 0) return false
    return this.ctx.lustRates.postures[posture] !== undefined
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
    const cmd = this.ctx.renderState(state)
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
