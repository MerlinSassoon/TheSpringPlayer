// managers/TravelerResponseResolver.ets
// [REVIEW S1/TravelerAutomationManager 拆分] 从 TravelerAutomationManager 拆出「配合/拒绝判定 + 坚持规则」件。
// 纯函数（无实例状态）：旅客对指令的配合/拒绝判定（resolveTravelerResponse，初版占位）+
//   坚持规则占位（isHardRefusal/persistenceAllowed/persistenceCost/persistSucceeds，设计稿 §9）。
// 依赖方向：managers → models/configs，无 UI、无实例状态。
import { RefusalReason, TravelerResponseDecision } from '../models/TravelerAutomation'
import { PERSISTENCE_ENERGY_COST, PERSISTENCE_MAX_ATTEMPTS } from '../configs/GameConfig'

export class TravelerResponseResolver {
  // ===== 旅客配合/拒绝判定 =====
  // 初版占位（TRAVELER_AUTOMATION_IMPL.md §7.3 / 设计稿 Q8）：
  //   默认配合（§5.1）；仅当约会对象体力耗尽（stamina<=0）触发 state_exhausted 拒绝。
  resolveTravelerResponse(partnerStamina: number): TravelerResponseDecision {
    if (partnerStamina <= 0) {
      return { accepted: false, reason: 'state_exhausted' }
    }
    return { accepted: true }
  }

  // ===== [M3 占位] 坚持规则（设计稿 §9）=====
  // 软/硬拒绝划分（§9 冻结待词条/性格/职业设计后按底层规则定义）：
  //  - 硬拒绝（orientation_mismatch 等）坚持无效；其余视为软拒绝，可经坚持突破。
  isHardRefusal(reason?: RefusalReason): boolean {
    return reason === 'orientation_mismatch'
  }

  // 是否允许继续坚持：软拒绝 + 未达最大尝试次数 + 有精力可消耗。
  persistenceAllowed(reason: RefusalReason | undefined, attempts: number, currentEnergy: number): boolean {
    if (this.isHardRefusal(reason)) {
      return false
    }
    if (attempts >= PERSISTENCE_MAX_ATTEMPTS) {
      return false
    }
    if (currentEnergy <= 0) {
      return false
    }
    return true
  }

  // 每次坚持消耗的精力（占位：固定值，进 config）。
  persistenceCost(): number {
    return PERSISTENCE_ENERGY_COST
  }

  // 坚持成功判定（占位）：依当前欢愉/精力 + 是否软拒绝；数值与概率暂占位。
  persistSucceeds(reason: RefusalReason | undefined, attempts: number, currentEnergy: number, currentStamina: number): boolean {
    if (!this.persistenceAllowed(reason, attempts, currentEnergy)) {
      return false
    }
    let p = 0.7 - 0.1 * attempts
    if (currentEnergy <= PERSISTENCE_ENERGY_COST) {
      p -= 0.2
    }
    if (currentStamina <= 0) {
      p = 0
    }
    if (p <= 0) {
      return false
    }
    return Math.random() < p
  }
}
