// managers/TravelerRefusalTracker.ets
// [REVIEW S1/TravelerAutomationManager 拆分] 从 TravelerAutomationManager 拆出「拒绝统计 + 提前结束判定」件。
// 纯函数（无实例状态）：拒绝统计（连续/累计，recordRefusal）+ 提前结束判定（shouldEarlyEnd，阈值/概率配置化）。
// 依赖方向：managers → models/configs，无 UI、无实例状态。
import { TravelerRefusalStats } from '../models/TravelerAutomation'
import { EARLY_EXIT_PROBABILITY, REFUSAL_THRESHOLD_COUNT } from '../configs/GameConfig'

export class TravelerRefusalTracker {
  // 累计一次拒绝：consecutive +1、total +1；配合则 consecutive 归零。
  recordRefusal(stats: TravelerRefusalStats, refused: boolean): TravelerRefusalStats {
    const consecutive = refused ? stats.consecutive + 1 : 0
    const total = stats.total + (refused ? 1 : 0)
    return { consecutive, total }
  }

  // 是否应提前结束：拒绝连续次数 >= 阈值 且 概率命中。
  shouldEarlyEnd(stats: TravelerRefusalStats): boolean {
    if (stats.consecutive < REFUSAL_THRESHOLD_COUNT) {
      return false
    }
    return Math.random() < EARLY_EXIT_PROBABILITY
  }
}
