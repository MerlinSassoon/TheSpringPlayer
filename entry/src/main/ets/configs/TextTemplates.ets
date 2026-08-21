// configs/TextTemplates.ets
// 文本组合模板常量池（纯静态数据，零 import）。
// 供 CommandSystem 按「口/手身体工具」双轨生成复合段（双段）文本时选用。
// 占位符约定：
//   {kiss}   亲吻段（口系）动作句（已去句首"你"）
//   {stroke} 爱抚段（手系）动作句（已去句首"你"）
//   {posture} 体位持续前缀句（可选，存在时拼接在最前）
// 使用方（CommandSystem.composeDualTrack）以这些占位符做整串替换，不做词级提炼。
// 变奏 2–3 条，运行时随机取一，降低重复感。

// 口/手双轨连接模板（占位符版本，供 {kiss}/{stroke} 填充）
export const DUAL_TRACK_TEMPLATES: string[] = [
  '你一边{kiss}，一边{stroke}',
  '你{kiss}的同时，手上{stroke}',
  '你身前{kiss}，身后手上{stroke}',
]

// 体位前缀拼接模板（posture 存在时包裹在双段句首）
export const DUAL_TRACK_POSTURE_PREFIX = '{posture}，'
