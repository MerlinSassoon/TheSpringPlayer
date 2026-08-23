// models/TravelerAutomation.ets
// 旅客自动化系统「纯类型」集中定义（见 TRAVELER_AUTOMATION_IMPL.md §3）。
// 前缀 TRAVELER_ 避免混淆；全部新增，不动现有类型。
// 仅承载类型定义，零业务逻辑、零业务 import，符合 models 层「零业务依赖」铁律。
// 场景预设动作/旅客动作的 command 状态用本文件自包含的结构化形状
// `TravelerCommandState` 表达（与 CommandSystem 的 CommandState 结构对齐，逐字段兼容，
// 由 managers 层在两者间转换），避免 models 反向依赖 managers。

// 单个动作段（对齐 CommandSystem.LustSegment 结构）
export interface TravelerLustSegment {
  action: string // 亲吻 | 爱抚
  start: string  // 起点部位
  end: string    // 终点部位（'' 表示单目标无延伸）
}

// 指令形态判别（对齐 CommandSystem.CommandKind）
export type TravelerCommandKind =
  | 'none'
  | 'normal'
  | 'withdraw'
  | 'ejaculate'

// 复合状态：指令形态 + 体位 + 动作段列表（结构与 CommandState 逐字段一致）
export interface TravelerCommandState {
  kind: TravelerCommandKind
  posture: string
  segments: TravelerLustSegment[]
}

// 回合持有者 / 阶段
export type TurnOwner = 'player' | 'traveler'
export type SessionPhase = 'pregame' | 'in_round' | 'ended'

// 候选（复用于 局内自主发起 + 场景反搭讪）
export interface TravelerCandidate {
  action: string            // 亲昵动作类别，如 亲吻 / 爱抚 / 操干
  target: string            // 部位 / 体位名（对齐 optionParts）
  weight: number            // 词条偏好权重
  nextState: TravelerCommandState   // 合法指令状态
}

// 场景预设动作库条目（D5 / D9）
export interface ScenePresetAction {
  key: string               // 稳定 id，如 'kiss_lips'
  label: string             // UI 显示，如 亲吻嘴唇
  description: string       // 场合文案（可走文本库）
  state?: TravelerCommandState   // 预设直接映射的指令状态（接受后复账）
}

// 搭讪请求 / 场景互动结果
export interface SceneInvite {
  initiator: 'player' | 'traveler'
  presetKey?: string        // 玩家发起的预设动作 key
  travelerState?: TravelerCommandState   // 旅客反搭讪时，生成器产出的动作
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
}
