// configs/TextTemplates.ets
// 文本组合模板常量池（纯静态数据，零 import）。
// 供 CommandSystem 按「口/手身体工具」双轨生成复合段（双段）文本时选用。
// 占位符约定：
//   {kiss}   亲吻段（口系）动作句（已去句首"你"）
//   {stroke} 爱抚段（手系）动作句（已去句首"你"）
//   {posture} 体位持续前缀句（可选，存在时拼接在最前）
// 使用方（CommandSystem.composeDualTrack）以这些占位符做整串替换，不做词级提炼。
// 变奏 2–3 条，运行时随机取一，降低重复感。
//
// 双主体双指令拼贴（DUAL_ACTOR_COMMAND.md §5.3）：
//   把「玩家单指令」与「旅客单指令」两条各自产出的句子以「且」连接拼贴为一条生效指令。
//   与「并」（同主体同指令内双段复合，existing DUAL_TRACK_TEMPLATES）严格区分：
//   「且」连接的是两条不同主体的独立指令（如「你亲吻脸颊 且 旅客爱抚胸肌」）。
//   使用方（CommandSystem 双指令拼贴层）以 {a}/{b} 填两条单指令各自产出的句子，运行时随机取一。
//   占位符说明见 docs/current/DUAL_ACTOR_COMMAND.md §5.3。

// 口/手双轨连接模板（占位符版本，供 {kiss}/{stroke} 填充）
export const DUAL_TRACK_TEMPLATES: string[] = [
  '你一边{kiss}，一边{stroke}',
  '你{kiss}的同时，手上{stroke}',
  '你身前{kiss}，身后手上{stroke}',
]

// 体位前缀拼接模板（posture 存在时包裹在双段句首）
export const DUAL_TRACK_POSTURE_PREFIX = '{posture}，'

// 双主体双指令「且」连接模板（DUAL_ACTOR_COMMAND.md §5.3 + §11.3 问题④）
// {a}/{b} 为两条各自独立产出的单指令句子（如 玩家「亲吻脸颊」句 且 旅客「爱抚胸肌」句）。
// 与 DUAL_TRACK_TEMPLATES（同指令内双段「并」）并列，语义互为补充。
// §11.3 问题④ 收紧：合并成「一句连贯文本」（视角统一 + 连接词），主用例用「同时」；运行时随机取一。
export const AND_TRACK_TEMPLATES: string[] = [
  '{a}，同时{b}',
  '{a}，与此同时{b}',
  '{a}；{b}',
  '{a}，{b}',
]
