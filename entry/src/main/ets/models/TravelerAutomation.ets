// models/TravelerAutomation.ets
// 旅客自动化系统「纯类型」集中定义（见 TRAVELER_AUTOMATION_IMPL.md §3）。
// 前缀 TRAVELER_ 避免混淆；全部新增，不动现有类型。
// 仅承载类型定义，零业务逻辑、零业务 import，符合 models 层「零业务依赖」铁律。
// [REVIEW 双类型统一] 场景预设动作/旅客动作的指令状态统一用 `models/CommandTypes.ets` 的
// `CommandState` 单类型真源（不再复制 `TravelerCommandState`），避免与 managers/CommandSystem 的
// CommandState 双份漂移。models 层内部同层 import（CommandTypes 亦为纯类型）不违反 §0。

import { CommandState } from './CommandTypes'

// 回合持有者 / 阶段
export type TurnOwner = 'player' | 'traveler'
export type SessionPhase = 'pregame' | 'in_round' | 'ended'

// 场景预设动作库条目（D5 / D9）
export interface ScenePresetAction {
  key: string               // 稳定 id，如 'kiss_lips'
  label: string             // UI 显示，如 亲吻嘴唇
  description: string       // 场合文案（可走文本库）
  state?: CommandState      // 预设直接映射的指令状态（接受后复账）
}

// 搭讪请求 / 场景互动结果
export interface SceneInvite {
  initiator: 'player' | 'traveler'
  presetKey?: string        // 玩家发起的预设动作 key
  travelerState?: CommandState  // 旅客反搭讪时，生成器产出的动作
}

export interface SceneInviteResult {
  accepted: boolean
  phase: SessionPhase       // pregame→接受→in_round / 拒绝→ended
  reason?: RefusalReason
  text: string              // 演绎文本（配合→开场文本 / 拒绝→拒绝文本）
}

// 玩家侧响应（弹窗占位，D7）
export type PlayerResponse = 'accept' | 'refuse'

// 拒绝原因标签（初版占位，见设计稿 §5.3 / Q8）
export type RefusalReason =
  | 'posture_conflict'
  | 'part_shame'
  | 'oral_concern'
  | 'orientation_mismatch'
  | 'state_exhausted'

// 拒绝统计（设计稿 §5.4）
export interface TravelerRefusalStats {
  consecutive: number
  total: number
}

// 旅客偏好（由词条推导，§7）
export interface TravelerPreference {
  postureWeights: Record<string, number>
  bodyWeights: Record<string, number>
  // [REVIEW S2] 动作大类系数（kiss/stroke/sex）独立成字段，取代塞进 bodyWeights 的魔法键 '__action_*__'，
  //   避免破坏「bodyWeights 只含 20 部位」的不变式，也让生成器读动作系数不再依赖魔法字面量。
  actionWeights?: TravelerActionWeights
}

// [REVIEW S2] 动作大类（亲吻/爱抚/操干性交）的权重；数值来自词条动作增伤 + 性格/职业占位层。
export interface TravelerActionWeights {
  kiss?: number
  stroke?: number
  sex?: number
}

// [REVIEW S1/TravelerAutomationManager 拆分] 旅客对指令的配合/拒绝判定结果（接口，供响应决策器返回）。
export interface TravelerResponseDecision {
  accepted: boolean
  reason?: RefusalReason
}
