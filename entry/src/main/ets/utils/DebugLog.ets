// utils/DebugLog.ets
// 统一日志门面：集中控制「数值系统日志」与「旅客自动化跟踪日志」的开关，
// 避免在业务代码里散落 if(开关) 判断，同时保留日志语句（隐藏而非删除）。
//
// 设计：
//   - 数值系统日志（结算乘区拆分、敏感度、词条来源回显）由 LOG_NUMERIC_DETAIL 控制，默认关闭（隐藏）。
//   - 旅客自动化跟踪日志（玩家/旅客指令、配合/拒绝、指令权重及来源、提前结束）由 LOG_TRAVELER_TRACE 控制，默认开启。
//   - 关键事件日志（升级、坚持、场景/会话阶段）直接走 console.log，不属于细节类别。
//
// 调试/真机验证时，把 configs/GameConfig.ets 中对应开关置 true 即可恢复全部日志，无需改业务代码。
import { LOG_NUMERIC_DETAIL, LOG_TRAVELER_TRACE, LOG_DETAIL_WARN } from '../configs/GameConfig'

/**
 * 数值系统结算细节日志（默认隐藏）。
 * 入参 message 为已构造字符串；为便于关闭时零副作用地沿用模板插值，未启用时直接丢弃。
 */
export function numericLog(message: string): void {
  if (LOG_NUMERIC_DETAIL) {
    console.log(message)
  }
}

/**
 * 旅客自动化行为跟踪日志（默认开启）。
 * 用于真机验证：指令流向、配合/拒绝判定、旅客指令权重与偏好来源、提前结束。
 */
export function travelerTrace(message: string): void {
  if (LOG_TRAVELER_TRACE) {
    console.log(message)
  }
}

/**
 * 告警日志门面（[REVIEW A5] 供 afterCommit 等「合法但无文本/非法输入」告警走统一日志层，
 * 而非业务代码散落裸 console.warn；受独立开关 LOG_DETAIL_WARN 控制）。
 */
export function warnLog(message: string): void {
  if (LOG_DETAIL_WARN) {
    console.warn(message)
  }
}
