// managers/TravelerAutomationManager.ets
// 旅客自动化 · 旅客生成器 + 偏好映射 + 配合/拒绝判定 + 拒绝统计（纯 manager）。
// 职责（TRAVELER_AUTOMATION_IMPL.md §7 / §C）：
//   - 依旅客词条偏好给候选加权并挑一条合法指令（场景反搭讪与局内自主发起共用，D8）
//   - 旅客对指令的配合/拒绝判定（初版占位：默认配合，精力低下触发 state_exhausted 拒绝）
//   - 拒绝统计（连续 + 累计）与提前结束判定（阈值/概率配置化）
// 依赖方向：managers → models/configs，不 import 任何 UI。
import { CommandCandidate } from './CommandSystem'
import { TravelerPreference, RefusalReason, TravelerRefusalStats } from '../models/TravelerAutomation'
import {
  TRAVELER_ROTATION_SUPPRESSION, EARLY_EXIT_PROBABILITY, REFUSAL_THRESHOLD_COUNT,
  PERSISTENCE_ENERGY_COST, PERSISTENCE_MAX_ATTEMPTS
} from '../configs/GameConfig'

// 配合/拒绝判定结果
export interface TravelerResponseDecision {
  accepted: boolean
  reason?: RefusalReason
}

export class TravelerAutomationManager {
  // ===== 旅客偏好加权 =====
  // 对每条合法候选打分 = 动作系数 + 部位/体位偏好。
  //   - 亲吻候选 → preference 的 kiss 动作系数 + bodyWeights[目标部位]
  //   - 爱抚候选 → stroke 动作系数 + bodyWeights[目标部位]
  //   - 操干候选 → postureWeights[完整体位名]；缺失时退回 sex 动作系数
  // 轮换抑制：候选的渲染串与末条指令相同时乘抑制因子，降低连续重复。
  weightCandidate(c: CommandCandidate, pref: TravelerPreference, lastRender: string, render: (c: CommandCandidate) => string): number {
    let catWeight = 0
    const cat = c.categoryIndex
    if (cat === 0) {
      catWeight = this.coeff(pref, '__action_kiss__') + (pref.bodyWeights[c.optionParts] ?? 0)
    } else if (cat === 1) {
      catWeight = this.coeff(pref, '__action_stroke__') + (pref.bodyWeights[c.optionParts] ?? 0)
    } else {
      // 操干：完整体位名 = optionParts（categoryItem），对齐 postureWeights key
      const fullPosture = `${c.optionParts}（${c.categoryItem}）`
      catWeight = (pref.postureWeights[fullPosture] ?? 0) !== 0
        ? pref.postureWeights[fullPosture]
        : this.coeff(pref, '__action_sex__')
    }
    // 基础保底权重，避免全 0 时退化为均匀（也保证每个候选非负）
    let w = catWeight + 0.5
    if (lastRender && render(c) === lastRender) {
      w *= TRAVELER_ROTATION_SUPPRESSION
    }
    return w < 0 ? 0 : w
  }

  private coeff(pref: TravelerPreference, key: string): number {
    return (pref && pref.bodyWeights && pref.bodyWeights[key]) ?? 0
  }

  // ===== [M3 分层占位] 性格/职业 → 动作倾向权重（§7.1，初版只铺少量静态标签）=====
  // 分层优先级：性癖词条 > 性格 > 职业。本函数产出「性格/职业」层的动作系数，
  // 由上层把 词条层(sumTraitsToPreference) + 本层 合并成最终 TravelerPreference。
  // 返回的键与 sumTraitsToPreference 约定一致（'__action_kiss__' 等 + 部位/体位偏好）。
  static personalityWeights(personality: string, profession: string): Record<string, number> {
    const w: Record<string, number> = {}
    const p = personality ? personality.trim() : ''
    const f = profession ? profession.trim() : ''
    // 性格 → 倾向（主动/被动/亲吻/爱抚 系数）
    if (p.includes('清冷')) { w['__action_stroke__'] = (w['__action_stroke__'] ?? 0) + 0.2 }
    if (p.includes('开放') || p.includes('外向')) { w['__action_sex__'] = (w['__action_sex__'] ?? 0) + 0.2 }
    if (p.includes('害羞') || p.includes('懦弱')) { w['__action_stroke__'] = (w['__action_stroke__'] ?? 0) + 0.1 }
    if (p.includes('热情')) { w['__action_kiss__'] = (w['__action_kiss__'] ?? 0) + 0.15 }
    // 职业 → 少量标签影响（仅某几类职业给动作系数）
    if (f.includes('仆') || f.includes('侍')) { w['__action_kiss__'] = (w['__action_kiss__'] ?? 0) + 0.1 }
    if (f.includes('医') || f.includes('师')) { w['__action_stroke__'] = (w['__action_stroke__'] ?? 0) + 0.1 }
    return w
  }

  // 按权重随机挑一条候选（均匀采样于加权池）
  pickWeighted(candidates: CommandCandidate[], weights: number[]): CommandCandidate | null {
    if (candidates.length === 0) {
      return null
    }
    let total = 0
    for (const w of weights) {
      total += w
    }
    if (total <= 0) {
      // 权重全 0 → 等价均匀
      return candidates[Math.floor(Math.random() * candidates.length)]
    }
    let r = Math.random() * total
    for (let i = 0; i < candidates.length; i++) {
      r -= weights[i]
      if (r <= 0) {
        return candidates[i]
      }
    }
    return candidates[candidates.length - 1]
  }

  // ===== 旅客配合/拒绝判定 =====
  // 初版占位（TRAVELER_AUTOMATION_IMPL.md §7.3 / 设计稿 Q8）：
  //   默认配合（§5.1）；仅当约会对象体力耗尽（stamina<=0）触发 state_exhausted 拒绝。
  // 拒绝原因表最终来源 = 词条/性格/职业设计后的底层规则，初版只留占位。
  resolveTravelerResponse(partnerStamina: number): TravelerResponseDecision {
    if (partnerStamina <= 0) {
      return { accepted: false, reason: 'state_exhausted' }
    }
    return { accepted: true }
  }

  // ===== 拒绝统计与提前结束 =====
  // 累计一次拒绝：consecutive +1、total +1；配合则 consecutive 归零。
  recordRefusal(stats: TravelerRefusalStats, refused: boolean): TravelerRefusalStats {
    const consecutive = refused ? stats.consecutive + 1 : 0
    const total = stats.total + (refused ? 1 : 0)
    return { consecutive, total }
  }

  // 是否应提前结束：拒绝连续次数 >= 阈值 且 概率命中。
  shouldEarlyEnd(stats: TravelerRefusalStats): boolean {
    if (stats.consecutive < REFUSAL_THRESHOLD_COUNT) {
      return false
    }
    return Math.random() < EARLY_EXIT_PROBABILITY
  }

  // ===== [M3 占位] 坚持规则（设计稿 §9）=====
  // 软/硬拒绝划分（§9 冻结待词条/性格/职业设计后按底层规则定义）：
  //  - 硬拒绝（orientation_mismatch 等）坚持无效；
  //  - 其余（羞耻/顾虑/体位/体力）视为软拒绝，可经坚持突破。
  isHardRefusal(reason?: RefusalReason): boolean {
    return reason === 'orientation_mismatch'
  }

  // 是否允许继续坚持：软拒绝 + 未达最大尝试次数 + 有精力可消耗。
  persistenceAllowed(reason: RefusalReason | undefined, attempts: number, currentEnergy: number): boolean {
    if (this.isHardRefusal(reason)) {
      return false
    }
    if (attempts >= PERSISTENCE_MAX_ATTEMPTS) {
      return false
    }
    if (currentEnergy <= 0) {
      return false
    }
    return true
  }

  // 每次坚持消耗的精力（占位：固定值，进 config）。
  persistenceCost(): number {
    return PERSISTENCE_ENERGY_COST
  }

  // 坚持成功判定（占位）：依当前欢愉/精力 + 是否软拒绝；数值与概率暂占位。
  // 返回 true = 坚持成功（拒绝被突破，指令可执行）。
  persistSucceeds(reason: RefusalReason | undefined, attempts: number, currentEnergy: number, currentStamina: number): boolean {
    if (!this.persistenceAllowed(reason, attempts, currentEnergy)) {
      return false
    }
    // 占位概率：基础成功率高，越靠后越低（数值待调）；体力/精力越低越难。
    let p = 0.7 - 0.1 * attempts
    if (currentEnergy <= PERSISTENCE_ENERGY_COST) {
      p -= 0.2
    }
    if (currentStamina <= 0) {
      p = 0
    }
    if (p <= 0) {
      return false
    }
    return Math.random() < p
  }
}
