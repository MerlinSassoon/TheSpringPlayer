// configs/CommandKeys.ets
// [REVIEW S1] 指令系统共享关键词常量（魔法串收敛的单一真源）。
// 原为 CommandSystem.ets 模块级 const（仅单文件内可见），在 S1 聚簇拆分（派生/文本/数值）时
// 需被多个 managers 文件共享引用，故下沉到 configs 纯叶节点（不 import 上层，符合 ARCHITECTURE.md §0）。
// 与 utils/TextLibrary 的 MARK/TO 语义对齐；本文件为指令系统内部「中文关键词」的集中定义。

export const KISS = '亲吻';
export const STROKE = '爱抚';
// 发起方接触器官（R1 §5.1 双主体逆转）：亲吻用嘴唇、爱抚用手指
export const KISS_ORGAN = '嘴唇';
export const STROKE_ORGAN = '手指';
// [REVIEW Low 魔法串收敛] 共享关键词常量，避免在派生/数值/文本逻辑里散落字面量。
export const TO_MARK = '到';
export const WITHDRAW = '拔出';
export const EJACULATE = '射精';
export const ACTIVE_MARK = '（主动）';
export const SEX_CAT = '操干';
