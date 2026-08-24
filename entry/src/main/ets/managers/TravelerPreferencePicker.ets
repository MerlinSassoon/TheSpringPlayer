// managers/TravelerPreferencePicker.ets
// [REVIEW S1/TravelerAutomationManager 拆分] 从 TravelerAutomationManager 拆出「旅客偏好加权 + 挑选」件。
// 纯函数：按旅客词条偏好给候选打分（weightCandidate）、按权重随机挑取（pickWeighted）、
//   性格/职业 → 动作大类权重映射（personalityWeights，M3 占位层）。
// 依赖方向：managers → models/configs，无 UI、无实例状态（静态/纯函数）。
import { CommandCandidate } from './CommandSystem'
import { TravelerPreference, TravelerActionWeights } from '../models/TravelerAutomation'
import { TRAVELER_ROTATION_SUPPRESSION } from '../configs/GameConfig'

export class TravelerPreferencePicker {
  // ===== 旅客偏好加权 =====
  // 对每条合法候选打分 = 动作系数 + 部位/体位偏好。
  //   - 亲吻候选 → actionWeights.kiss + bodyWeights[目标部位]
  //   - 爱抚候选 → actionWeights.stroke + bodyWeights[目标部位]
  //   - 操干候选 → postureWeights[完整体位名]；缺失时退回 actionWeights.sex
  // 轮换抑制：候选的渲染串与末条指令相同时乘抑制因子，降低连续重复。
  weightCandidate(c: CommandCandidate, pref: TravelerPreference, lastRender: string, render: (c: CommandCandidate) => string): number {
    let catWeight = 0
    // [REVIEW S4] 动作类型从结构化候选 `nextState.segments[0].action` 取（亲吻→kiss、爱抚→stroke；无动作段→纯体位）。
    // [REVIEW S2] 动作系数从 pref.actionWeights 读，不再用 '__action_*__' 魔法键。
    const seg0 = c.nextState.segments && c.nextState.segments.length > 0 ? c.nextState.segments[0] : null
    const action = seg0 ? seg0.action : ''
    if (action === '亲吻') {
      catWeight = this.actionCoeff(pref, 'kiss') + (pref.bodyWeights[c.optionParts] ?? 0)
    } else if (action === '爱抚') {
      catWeight = this.actionCoeff(pref, 'stroke') + (pref.bodyWeights[c.optionParts] ?? 0)
    } else {
      // 纯体位（无动作段）：完整体位名 = optionParts（categoryItem），对齐 postureWeights key
      const fullPosture = `${c.optionParts}（${c.categoryItem}）`
      catWeight = (pref.postureWeights[fullPosture] ?? 0) !== 0
        ? pref.postureWeights[fullPosture]
        : this.actionCoeff(pref, 'sex')
    }
    // 基础保底权重，避免全 0 时退化为均匀（也保证每个候选非负）
    let w = catWeight + 0.5
    if (lastRender && render(c) === lastRender) {
      w *= TRAVELER_ROTATION_SUPPRESSION
    }
    return w < 0 ? 0 : w
  }

  // [REVIEW S2] 读动作大类权重（kiss/stroke/sex），缺失为 0。
  private actionCoeff(pref: TravelerPreference, key: 'kiss' | 'stroke' | 'sex'): number {
    const aw = pref ? pref.actionWeights : undefined
    if (!aw) {
      return 0
    }
    if (key === 'kiss') {
      return aw.kiss ?? 0
    }
    if (key === 'stroke') {
      return aw.stroke ?? 0
    }
    return aw.sex ?? 0
  }

  // ===== [M3 分层占位] 性格/职业 → 动作倾向权重（§7.1，初版只铺少量静态标签）=====
  // 分层优先级：性癖词条 > 性格 > 职业。本方法产出「性格/职业」层的动作系数，
  // 由上层把 词条层(sumTraitsToPreference 的 actionWeights) + 本层 合并成最终 TravelerPreference。
  // [REVIEW S2] 返回动作大类权重（kiss/stroke/sex），不再返回 '__action_*__' 魔法键。
  static personalityWeights(personality: string, profession: string): TravelerActionWeights {
    const w: TravelerActionWeights = {}
    const p = personality ? personality.trim() : ''
    const f = profession ? profession.trim() : ''
    if (p.includes('清冷')) { w.stroke = (w.stroke ?? 0) + 0.2 }
    if (p.includes('开放') || p.includes('外向')) { w.sex = (w.sex ?? 0) + 0.2 }
    if (p.includes('害羞') || p.includes('懦弱')) { w.stroke = (w.stroke ?? 0) + 0.1 }
    if (p.includes('热情')) { w.kiss = (w.kiss ?? 0) + 0.15 }
    // 职业 → 少量标签影响（仅某几类职业给动作系数）
    if (f.includes('仆') || f.includes('侍')) { w.kiss = (w.kiss ?? 0) + 0.1 }
    if (f.includes('医') || f.includes('师')) { w.stroke = (w.stroke ?? 0) + 0.1 }
    return w
  }

  // 按权重随机挑一条候选（均匀采样于加权池）。
  // [REVIEW M6] 权重与候选数量未对齐、或含非有限/负值权重时，退化为「均匀随机」挑取（杜绝 NaN 静默错）。
  pickWeighted(candidates: CommandCandidate[], weights: number[]): CommandCandidate | null {
    if (candidates.length === 0) {
      return null
    }
    if (!weights || weights.length !== candidates.length) {
      return candidates[Math.floor(Math.random() * candidates.length)]
    }
    const safe: number[] = []
    let total = 0
    for (let i = 0; i < candidates.length; i++) {
      const w = weights[i]
      const v = (typeof w === 'number' && w === w && w > 0) ? w : 0
      safe.push(v)
      total += v
    }
    if (total <= 0) {
      return candidates[Math.floor(Math.random() * candidates.length)]
    }
    let r = Math.random() * total
    for (let i = 0; i < candidates.length; i++) {
      r -= safe[i]
      if (r <= 0) {
        return candidates[i]
      }
    }
    return candidates[candidates.length - 1]
  }
}
