// configs/GameConfig.ets
// 集中数值配置（当前用静态常量；后续如需 JSON 化，仅改本模块取数来源，不影响调用方）。
// 目的：收敛跨文件散落 magic number，便于统一调参与扩展。
//
// ⚠️ 重要：本模块大部分数值是「尚未实现的系统」的占位，并非真实平衡设计。
//    归属辨析见 docs/PROJECT_STATUS.md 的「占位清单」。
//    请勿把「调整占位值」当作「推进系统」；推进系统的标志是让对应系统从占位变成真实逻辑。

// ===== 性交/射精 =====
// 射精后体位冷却：需经过的指令(非体位)条数
export const EJAC_COOL_DURATION = 5
// 注：体位行动扣体 / 射精扣体的词条增益已改由词条系统推导（TraitConfig），此处不再有对应常量。

// ===== 情欲专精（全局独立属性） =====
export const DEFAULT_LUST_LEVEL_CAP = 3
// 情欲专精基础值按等级取值（数值先固定占位，合理性当前不讨论）
export const LUST_BASE_BY_LEVEL: Record<number, number> = {
  1: 10,
  2: 15,
  3: 20
}
export const DEFAULT_LUST_LEVEL = 3
// 情欲专精基础值默认（无 profile 兜底）
export const DEFAULT_LUST_BASE_VALUE = 10
// 情欲专精升级进局阈值（占位口径）：升 Lv2 需进局 100 次，升 Lv3 需进局 500 次（见 LUST_LEVEL_SYSTEM.md §4.1）
export const LUST_MASTERY_UPGRADE_ROUNDS: number[] = [100, 500]

// ===== 三状态条默认值 =====
export const DEFAULT_PLEASURE_BAR_CAP = 100
export const DEFAULT_ENERGY_CAP = 10
export const DEFAULT_STAMINA_CAP = 300

// ===== 20 部位敏感度默认值（base/sync） =====
export const DEFAULT_BODY_SENSITIVITY = 0.05

// ===== 性交内循环 =====
// 欢愉条每打满一次提升的欢愉倍率
export const LUST_MULTIPLIER_PER_FILL = 0.1

// ===== 词条系统 =====
// 角色可选词条上限
export const MAX_TRAIT_COUNT = 6
// 无词条/无增益时的兜底增伤（词条系统降级默认值，见 TraitResolver.sumTraits）
export const DEFAULT_TRAIT_COMMAND_BONUS = 0.03
export const DEFAULT_TRAIT_BODY_BONUS = 0.03

// ===== 旅客自动化系统（TRAVELER_AUTOMATION.md / TRAVELER_AUTOMATION_IMPL.md）=====
// 拒绝机制（设计稿 §5）：
//  - 拒绝造成 欢愉/精力 小额衰减（数值进配置便于调参，见 IMPL §9 阶段 A4）
//  - 拒绝统计阈值占位 5 次（设计稿 Q5），提前结束概率可调（§5.4）
//  - 旅客生成器轮换抑制因子（§7.1），避免连续重复同一动作
//  - 旅客反搭讪触发参数（场景内多久触发一次，IMPL 阶段 C2）
export const REFUSAL_PLEASURE_PENALTY = 5
export const REFUSAL_ENERGY_PENALTY = 2
export const REFUSAL_THRESHOLD_COUNT = 5
export const EARLY_EXIT_PROBABILITY = 0.5
export const TRAVELER_ROTATION_SUPPRESSION = 0.6
export const TRAVELER_ANTI_PICKUP_DELAY_MS = 300000
// [M2 会话态] 每次涉及身体接触的指令对暴露度的提升量（§6.1 衣物/暴露占位）
export const TRAVELER_EXPOSURE_STEP = 1
// [DUAL_ACTOR_COMMAND §19 第五轮第二批] 旅客「体位指令冷却」：旅客自主发起一次体位指令并**生效**（玩家配合）后，
//   接下来的该回合数内不再主动选体位指令（只选单段亲吻/爱抚，由状态机派生），避免旅客持续抛体位转换令。
export const TRAVELER_POSTURE_COOLDOWN_ROUNDS = 20

// ===== [M3 占位] 坚持规则参数（设计稿 §9）=====
// 软拒绝可经坚持成功；硬拒绝（如 攻受不符）坚持无效。
// 每次坚持尝试消耗精力；设有上限防无限重复。（初版占位，数值待词条/性格/职业设计后落）
export const PERSISTENCE_ENERGY_COST = 2
export const PERSISTENCE_MAX_ATTEMPTS = 3

// ===== 日志开关（统一收敛于 DebugLog 门面）=====
// 通过 utils/DebugLog.ets 集中控制；这里只定义开关值。
//  - LOG_NUMERIC_DETAIL：数值系统结算细节日志（欢愉/精力/体力/射精 的乘区拆分、敏感度、词条来源回显）。默认 false（隐藏）。
//  - LOG_TRAVELER_TRACE：旅客自动化行为跟踪（玩家/旅客指令、配合/拒绝、指令权重与偏好来源）。默认 true（开启，便于真机验证）。
//  - LOG_DETAIL_WARN：告警日志门面（[REVIEW A5] 合法但无文本/非法输入告警走 DebugLog.warnLog，而非裸 console.warn）。默认 true。
// 真机调试/验证时把对应开关置 true 即可恢复全部日志，无需改业务代码。
// 各日志标签说明见 docs/current/LOG_GUIDE.md。
export const LOG_NUMERIC_DETAIL = false
export const LOG_TRAVELER_TRACE = true
export const LOG_DETAIL_WARN = true
