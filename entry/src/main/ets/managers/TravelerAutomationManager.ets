// managers/TravelerAutomationManager.ets
// [REVIEW S1/TravelerAutomationManager 拆分] 旅客自动化「管理门面」（组合三件，保留既有对外 API）。
// 逻辑已拆至三件：偏好挑选 `TravelerPreferencePicker` · 响应判定 `TravelerResponseResolver` · 拒绝统计 `TravelerRefusalTracker`。
// 本文件作为门面持有三者实例并转发，使既有消费方（DateSessionManager/GameRelax）的 import/方法调用零改动。
// 依赖方向：managers → models/configs，不 import 任何 UI。
import { CommandCandidate } from './CommandSystem'
import { TravelerPreference, TravelerActionWeights, RefusalReason, TravelerRefusalStats, TravelerResponseDecision } from '../models/TravelerAutomation'
import { TravelerPreferencePicker } from './TravelerPreferencePicker'
import { TravelerResponseResolver } from './TravelerResponseResolver'
import { TravelerRefusalTracker } from './TravelerRefusalTracker'

// [REVIEW S1] 回应判定结果类型已迁至 models/TravelerAutomation，此处重导出保持既有 import 零改动。
export { TravelerResponseDecision }

export class TravelerAutomationManager {
  private readonly picker: TravelerPreferencePicker
  private readonly resolver: TravelerResponseResolver
  private readonly tracker: TravelerRefusalTracker

  constructor() {
    this.picker = new TravelerPreferencePicker()
    this.resolver = new TravelerResponseResolver()
    this.tracker = new TravelerRefusalTracker()
  }

  // ===== 偏好加权 / 挑选（委托 TravelerPreferencePicker）=====
  weightCandidate(c: CommandCandidate, pref: TravelerPreference, lastRender: string, render: (c: CommandCandidate) => string): number {
    return this.picker.weightCandidate(c, pref, lastRender, render);
  }

  pickWeighted(candidates: CommandCandidate[], weights: number[]): CommandCandidate | null {
    return this.picker.pickWeighted(candidates, weights);
  }

  // [M3 分层占位] 性格/职业 → 动作大类权重（委托 TravelerPreferencePicker）。
  static personalityWeights(personality: string, profession: string): TravelerActionWeights {
    return TravelerPreferencePicker.personalityWeights(personality, profession);
  }

  // ===== 配合/拒绝判定（委托 TravelerResponseResolver）=====
  resolveTravelerResponse(partnerStamina: number): TravelerResponseDecision {
    return this.resolver.resolveTravelerResponse(partnerStamina);
  }

  isHardRefusal(reason?: RefusalReason): boolean {
    return this.resolver.isHardRefusal(reason);
  }

  persistenceAllowed(reason: RefusalReason | undefined, attempts: number, currentEnergy: number): boolean {
    return this.resolver.persistenceAllowed(reason, attempts, currentEnergy);
  }

  persistenceCost(): number {
    return this.resolver.persistenceCost();
  }

  persistSucceeds(reason: RefusalReason | undefined, attempts: number, currentEnergy: number, currentStamina: number): boolean {
    return this.resolver.persistSucceeds(reason, attempts, currentEnergy, currentStamina);
  }

  // ===== 拒绝统计 / 提前结束（委托 TravelerRefusalTracker）=====
  recordRefusal(stats: TravelerRefusalStats, refused: boolean): TravelerRefusalStats {
    return this.tracker.recordRefusal(stats, refused);
  }

  shouldEarlyEnd(stats: TravelerRefusalStats): boolean {
    return this.tracker.shouldEarlyEnd(stats);
  }
}
