// configs/RefusalTexts.ets
// 拒绝原因标签 → 中文展示文案（REVIEW A1：把 TextPolisher 内嵌的 reason→中文映射迁出 utils，
//   utils 层保持「跨层通用、无领域知识」，领域文案作纯数据收敛到 configs）。
// 仅依赖 RefusalReason 类型（configs 层「仅 models 类型」白名单）。
import { RefusalReason } from '../models/TravelerAutomation'

// 拒绝原因 → 中文文案映射（缺失回落空串）
export const REFUSAL_REASON_TEXTS: Record<RefusalReason, string> = {
  'posture_conflict': '体位冲突',
  'part_shame': '部位羞耻',
  'oral_concern': '口唇顾虑',
  'orientation_mismatch': '攻受不符',
  'state_exhausted': '体力不支'
}

// 取某拒绝原因的中文文案；未知原因返回空串
export function refusalReasonText(reason?: RefusalReason): string {
  if (!reason) return ''
  return REFUSAL_REASON_TEXTS[reason] ?? ''
}
