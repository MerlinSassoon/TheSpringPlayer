// models/CommandTypes.ets
// [REVIEW 双类型统一] 指令状态「单类型真源」。
// 先前 `CommandState`（managers/CommandSystem）与 `TravelerCommandState`（models/TravelerAutomation）
// 逐字段复制、双份漂移；统一到这里（models 层纯类型、零业务 import，符合 ARCHITECTURE.md §0），
// 由 managers/CommandSystem import + 重导出（消费方 `from './CommandSystem'` 不变），
// models/TravelerAutomation 的 `ScenePresetAction.state`/`SceneInvite.travelerState` 亦改用本文件类型。

// 指令形态判别
export type CommandKind =
  | 'none'       // 空状态（未押单）
  | 'normal'     // 常规：体位 + 动作段
  | 'withdraw'   // 拔出
  | 'ejaculate'  // 射精

// 单个动作段：亲吻X / 亲吻X到Y / 爱抚X / 爱抚X到Y
export interface LustSegment {
  action: string // 亲吻 | 爱抚
  start: string  // 起点部位
  end: string    // 终点部位（'' 表示单目标无延伸）
}

// 复合状态：指令形态 + 体位 + 动作段列表（亲吻/爱抚各最多一个）
// 真源由「结构化字段」承载，不再依赖字符串序列化；
// 字符串仅在需要文本查键/日志时才经 renderState() 瞬时生成。
export interface CommandState {
  kind: CommandKind // 指令形态判别
  posture: string // 体位名（含标记）或 ''（无体位）；体位转换形如 'A到B'
  segments: LustSegment[] // 0-2 段（亲吻/爱抚各最多一个）
}
