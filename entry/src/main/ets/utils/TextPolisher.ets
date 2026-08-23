// utils/TextPolisher.ets
// AI 润色接口占位（TRAVELER_AUTOMATION.md §8/§10「AI 润色接口」）。
// 定位：接收规则引擎的结构化结果 → 输出自然语言文本；AI 不可用/未接入时一律走模板兜底（§8.2「必须有兜底」）。
// 初版：所有文本从文本库/模板抽取（§8.1 Q7），AI 润色属未来版本；本模块只预留接口 + 结构化输入约定。
//
// 使用约定：
//   const txt = polishResult({ success:true, responder:'traveler', accepted:true,
//                              valueDelta:{ pleasureGain:12.5, energyGain:1, staminaCost:3 } })   // 模板兜底文本
//   // 未来接 AI：setPolisher(new XxxAiPolisher()) 注入实现，providers 返回非空串即采用，否则回退模板。
import { RefusalReason } from '../models/TravelerAutomation'

// 结构化结果（§8.2）：规则引擎产出，AI/模板共同消费
export interface PolishedResult {
  success: boolean                 // 动作成功/失败
  responder: 'partner' | 'player'  // 响应主体（约会对象 或 玩家）
  accepted: boolean                // 配合(true) / 拒绝(false)
  reason?: RefusalReason           // 拒绝原因（accepted=false 时）
  action?: string                  // 动作简述（如 亲吻嘴唇）
  valueDelta?: ValueDelta          // 数值变化
  partnerName?: string
}

// 结算数值变化（欢愉/精力/体力）
export interface ValueDelta {
  pleasureGain: number
  energyGain: number
  staminaCost: number
}

// AI 润色提供者接口（未来接入用；初版无实现，恒走模板兜底）
export interface AiPolishProvider {
  polish(r: PolishedResult): string | null   // 返回 null 表示不可用 → 上层回退模板
}

let _provider: AiPolishProvider | null = null

// 注入 AI 润色实现（可选）
export function setPolisher(p: AiPolishProvider): void {
  _provider = p
}

/**
 * 结构化结果 → 自然语言文本。优先问 AI 提供者；null/未接入 → 模板兜底（永不空）。
 */
export function polishResult(r: PolishedResult): string {
  if (_provider) {
    try {
      const t = _provider.polish(r)
      if (t && t.length > 0) {
        return t
      }
    } catch (e) {
      console.warn('[TextPolisher] AI 润色异常，回退模板:', e)
    }
  }
  return templateFallback(r)
}

// 模板兜底（§8.2：AI 不可用/超时用文本库模板兜底，保证流程不中断）
function templateFallback(r: PolishedResult): string {
  const who = r.responder === 'player' ? '你' : (r.partnerName || '对方')
  const act = r.action ? `「${r.action}」` : ''
  if (!r.accepted) {
    const reasonText = reasonTextOf(r.reason)
    if (reasonText) {
      return `${who}拒绝了${act}（${reasonText}）。`
    }
    return `${who}拒绝了${act}。`
  }
  if (!r.success) {
    return `${act}未能顺利进行。`
  }
  const d = r.valueDelta
  const deltaText = d
    ? `欢愉 +${d.pleasureGain.toFixed(1)}, 精力 +${d.energyGain.toFixed(1)}, 体力 -${d.staminaCost.toFixed(1)}。`
    : ''
  return `${who}配合了${act}。${deltaText}`
}

function reasonTextOf(r?: RefusalReason): string {
  if (!r) return ''
  const map: Record<string, string> = {
    'posture_conflict': '体位冲突',
    'part_shame': '部位羞耻',
    'oral_concern': '口唇顾虑',
    'orientation_mismatch': '攻受不符',
    'state_exhausted': '体力不支'
  }
  return map[r] ?? ''
}
