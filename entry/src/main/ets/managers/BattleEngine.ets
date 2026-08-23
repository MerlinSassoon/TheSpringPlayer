// managers/BattleEngine.ets
// 结算引擎（纯函数层，无 UI、无状态提交）。
// 目标：把原先散落在 GameMain 各 handler 里的数值变更/判定逻辑收敛为可复用的纯函数，
//       让 UI 组件(GameMain)只负责“调一次、拿结果、刷 @State”。
//
// 约定：
//   - 本模块不持有任何可变状态，不直接改 CharacterInstance。
//   - 所有函数接收“当前快照 + 增量”，返回“新值 + 判定”，由上层决定是否提交。
//   - 数值口径与 GameMain 现有 handler 完全一致，保证重构零行为变化。

import { LustProfile, BodySensitivity } from '../models/Character'
import {
  DEFAULT_LUST_BASE_VALUE, DEFAULT_PLEASURE_BAR_CAP, LUST_MULTIPLIER_PER_FILL
} from '../configs/GameConfig'
import { sumTraitsDetailed } from './TraitResolver'

export interface ProfileOverrides {
  lustBaseValue?: number
  bodySensitivity?: Record<string, BodySensitivity>
  traits?: string[] // 词条名称（人物系统只持有名称）
  pleasureBar?: number
  pleasureBarCap?: number
  lustMultiplier?: number
}

export interface BustSettle {
  bar: number // 新欢愉条值（打满归零后的余量）
  multiplier: number // 新欢愉倍率（总量，= 传入的当前倍率 + 0.1×打满次数）
  timesFilled: number // 本次打满次数
}

export interface EnergySettle {
  energy: number
  ejac: boolean
}

export interface StaminaSettle {
  stamina: number
  exhausted: boolean
}

// 拒绝惩罚结算结果（旅客自动化，见 TRAVELER_AUTOMATION.md §5.3）
export interface RefusalPenaltySettle {
  pleasureBar: number
  energy: number
  stamina: number
}

/**
 * 构造结算用 LustProfile。
 * 传入基准 profile 与需要覆盖的高频标量（如最新 lustMultiplier），
 * 消除 UI 层传整个对象时的深层不同步问题。
 */
export class BattleEngine {
  /**
   * 基于基准 LustProfile + 覆盖项生成结算快照。
   * 即使基准为 null/undefined，也返回字段齐全的默认快照，避免调用方判空。
   * 词条聚合按当前工作注册表算一次填入 traitGains（结算瞬时缓存），本结算内复用；
   * 每次结算按键都重算 → 定义编辑/新建即时生效，且「一次结算 = 一次 sumTraits」。
   */
  static buildProfile(base: LustProfile | undefined, overrides?: ProfileOverrides): LustProfile {
    const lp = base
    const traits = overrides?.traits ?? (lp && lp.traits ? lp.traits : [])
    const detailed = sumTraitsDetailed(traits)
    return {
      lustBaseValue: overrides?.lustBaseValue ?? (lp ? lp.lustBaseValue : DEFAULT_LUST_BASE_VALUE),
      bodySensitivity: overrides?.bodySensitivity ?? (lp ? lp.bodySensitivity : {}),
      traits,
      traitGains: detailed.gains,
      traitSource: detailed.source,
      pleasureBar: overrides?.pleasureBar ?? (lp ? lp.pleasureBar : 0),
      pleasureBarCap: overrides?.pleasureBarCap ?? (lp ? lp.pleasureBarCap : DEFAULT_PLEASURE_BAR_CAP),
      lustMultiplier: overrides?.lustMultiplier ?? (lp ? lp.lustMultiplier : 0)
    }
  }

  /**
   * 性交内循环：欢愉条累加 gain，打满则倍率 +0.1 并归零（可多次打满）。
   * 统一“返回新值”口径：传入当前条值与当前倍率，返回新条值、新倍率（总量）、打满次数。
   * 调用方直接整体赋值，避免在调用处自行累加倍率而遗漏。
   */
  static settleLustBar(currentBar: number, cap: number, currentMultiplier: number, gain: number): BustSettle {
    let bar = currentBar + gain
    let timesFilled = 0
    if (cap > 0) {
      while (bar >= cap) {
        bar -= cap
        timesFilled++
      }
    }
    const multiplier = currentMultiplier + LUST_MULTIPLIER_PER_FILL * timesFilled
    return { bar, multiplier, timesFilled }
  }

  /**
   * 精力值累计。
   * ejacOnFull=true  （约会对象）：达到/超过 cap → 触发射精并归零。
   * ejacOnFull=false （玩家）：封顶到 cap，不射精。
   */
  static settleEnergy(current: number, cap: number, gain: number, ejacOnFull: boolean): EnergySettle {
    let energy = current + gain
    if (energy >= cap) {
      if (ejacOnFull) {
        return { energy: 0, ejac: true }
      }
      return { energy: cap, ejac: false }
    }
    return { energy, ejac: false }
  }

  /**
   * 体力扣除：result = current - cost，下限 0；为 0 视为体力耗尽。
   */
  static settleStamina(current: number, cost: number): StaminaSettle {
    let stamina = current - cost
    if (stamina < 0) {
      stamina = 0
    }
    return { stamina, exhausted: stamina <= 0 }
  }

  /**
   * 射精冷却递减：每确认一条指令减 1，下限 0。
   */
  static settleCooldown(current: number): number {
    let c = current - 1
    if (c < 0) {
      c = 0
    }
    return c
  }

  /**
   * 拒绝惩罚（旅客自动化 §5.3）：明确拒绝后，把 欢愉/精力/体力 各减一个惩罚值（下限 0）。
   * 纯函数：不直接改角色，返回新值由上层提交。
   * 惩罚值由调用方从 GameConfig 读取传入（REFUSAL_PLEASURE_PENALTY / REFUSAL_ENERGY_PENALTY）。
   */
  static settleRefusalPenalty(
    pleasureBar: number,
    energy: number,
    stamina: number,
    pleasurePenalty: number,
    energyPenalty: number,
    staminaPenalty: number
  ): RefusalPenaltySettle {
    const clamp = (v: number): number => (v < 0 ? 0 : v)
    return {
      pleasureBar: clamp(pleasureBar - pleasurePenalty),
      energy: clamp(energy - energyPenalty),
      stamina: clamp(stamina - staminaPenalty)
    }
  }
}
