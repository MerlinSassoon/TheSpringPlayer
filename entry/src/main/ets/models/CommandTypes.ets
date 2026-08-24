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

// [REVIEW S1] 数值结算主体：约会对象 or 玩家
export type CalcTarget = 'partner' | 'player';

// [REVIEW S1] 动作类别（亲吻/爱抚）基础倍率与同调倍率
export interface CategoryRate {
  base: number
  sync: number
}

// [REVIEW S1] 指令系统数值（来自 lust_stats.json）
export interface LustRates {
  categories: Record<string, CategoryRate>
  postures: Record<string, number>
  stop: Record<string, number>
}

// [REVIEW S1] 由指令串解析出的、供欢愉值公式使用的结构化信息
export interface LustCommandInfo {
  baseKind: string
  baseRate: number
  syncRate: number
  baseBody: string
  syncBodies: string[]
  syncActions: string[] // 与 syncBodies 一一对应：各同调段的动作类型（亲吻/爱抚）
}

// [REVIEW S1] 文本语素（文本库组合的最小单元；action/body/result 与 utils/TextLibrary.ScenarioPart 结构一致）
export interface ScenarioPart {
  action: string
  body: string
  result: string
}

// [REVIEW S1] 文本定位器结果：按结构化 CommandState 分段取语素，供组合器 consume。
// precise: 整串精写命中（文学优先）；posturePart: 体位持续句；segParts: 各段动作语素（未命中为 null）。
export interface ScenarioLookup {
  precise?: ScenarioPart
  posturePart: ScenarioPart | null
  segParts: (ScenarioPart | null)[]
}

// [REVIEW S1] 旧结构向结构化过渡的解析结果（兼容入口）
export interface CommandParseResult {
  subjectMain_1?: string;
  subjectBracket_1?: string;
  subjectMain_2?: string;
  subjectBracket_2?: string;
  action?: string;
  targetA?: string;
  targetB?: string;
}

// [REVIEW S1] 文本渲染可选项（DUAL_ACTOR_COMMAND §17.2 问题②）：
//   withoutResult 为 true 时各处用「去 result」渲染（不拼末置反应语素），供双指令拼贴的前段 {a} 使用。
export interface RenderOptions {
  withoutResult?: boolean
}

// [REVIEW S1] 【旅客自动化】可枚举的合法候选（TRAVELER_AUTOMATION_IMPL.md §2.1）
// 供旅客生成器从「当前全部合法可达候选」中按词条偏好挑指令。
export interface CommandCandidate {
  categoryIndex: number
  categoryItem: string
  optionParts: string
  nextState: CommandState
}
