// managers/TraitResolver.ets
// 词条领域业务（纯函数）：聚合与清理。
// 与 configs/TraitConfig 分离：config 只留「词条静态数据/定义」，本模块承载
// 「把 traits[] 聚合为最终增益」「按注册表清理非法词条」等业务逻辑。
// 依赖方向：manager → configs（读工作注册表）+ models（类型）。
import { TraitGains, TraitSource, CharacterInstance } from '../models/Character'
import { TraitDef, getTraitById, getTraitByName } from '../configs/TraitConfig'
import { TravelerPreference, TravelerActionWeights } from '../models/TravelerAutomation'

// 聚合结果（增益 + 来源），供 sumTraitsDetailed 返回
export interface TraitAggregateResult {
  gains: TraitGains
  source: TraitSource
}

// 动作大类系数（kiss/stroke/sex），用于给动作大类加权
export interface ActionCoefficients {
  kiss?: number
  stroke?: number
  sex?: number
}

/**
 * 【旅客自动化】聚合词条增益 → 旅客偏好权重（TRAVELER_AUTOMATION_IMPL.md §7.2）。
 * 复用 TraitDef 既有维度，不新增字段：
 *   - postureWeights[位] = postureBonuses[位]
 *   - bodyWeights[部]    = bodyBonuses[部]
 *   - 动作系数经 params 额外传入（kiss/stroke/sex），用于给动作大类加权。
 * 纯映射，供 TravelerAutomationManager 消费；无词条 → 全 0（不塞默认值）。
 */
export function sumTraitsToPreference(
  gains: TraitGains,
  actionCoeff?: ActionCoefficients
): TravelerPreference {
  const postureWeights: Record<string, number> = {}
  const bodyWeights: Record<string, number> = {}
  if (gains) {
    const postureMap: Record<string, number> = gains.postureBonuses ?? {}
    for (const k of Object.keys(postureMap)) {
      postureWeights[k] = postureMap[k]
    }
    const bodyMap: Record<string, number> = gains.bodyBonuses ?? {}
    for (const k of Object.keys(bodyMap)) {
      bodyWeights[k] = bodyMap[k]
    }
  }
  // 动作大类系数以「词条动作增伤」为权重（缺失为 0）
  const a: ActionCoefficients = actionCoeff ?? {}
  const base: TravelerPreference = {
    postureWeights,
    bodyWeights
  }
  // [REVIEW S2] 动作大类系数独立为 actionWeights 字段，不再把 '__action_kiss__' 等魔法键塞进 bodyWeights
  //   （避免破坏「bodyWeights 只含 20 部位」不变式）。生成器/性格职业层改从 actionWeights 读写。
  if (a.kiss !== undefined || a.stroke !== undefined || a.sex !== undefined) {
    const aw: TravelerActionWeights = {}
    if (a.kiss !== undefined) aw.kiss = a.kiss
    if (a.stroke !== undefined) aw.stroke = a.stroke
    if (a.sex !== undefined) aw.sex = a.sex
    base.actionWeights = aw
  }
  return base
}

/**
 * 聚合：角色 traits[]（词条 id 或词条名均可）→ 最终增益。
 * 未识别词条 / 未声明维度 = 0（不参与数值但保留为标签展示）。
 * 返回一个无欠引用的 TraitGains（不携带来源；如需来源用 sumTraitsDetailed）。
 */
export function sumTraits(traits: string[]): TraitGains {
  return sumTraitsDetailed(traits).gains
}

// 追加来源词条名到某维度清单
function pushSource(list: string[], name: string): string[] {
  list.push(name)
  return list
}

/**
 * 聚合（含来源）：返回增益 + 各维度来源词条名清单，供数值日志回显。
 */
export function sumTraitsDetailed(traits: string[]): TraitAggregateResult {
  const agg: TraitGains = {
    kissBonus: 0,
    strokeBonus: 0,
    postureBonuses: {},
    bodyBonuses: {},
    energyBonus: 0,
    staminaBonus: 0,
    sexBonus: 0
  }
  const src: TraitSource = {
    kiss: [],
    stroke: [],
    energy: [],
    stamina: [],
    sex: [],
    postures: {},
    bodies: {}
  }
  if (!traits) {
    const emptyRes: TraitAggregateResult = { gains: agg, source: src }
    return emptyRes
  }
  for (const t of traits) {
    const def: TraitDef | undefined = getTraitByName(t) ?? getTraitById(t)
    if (!def) {
      continue // 未注册词条仅作标签，不参与数值
    }
    if (def.kissBonus) { agg.kissBonus += def.kissBonus; pushSource(src.kiss, def.name) }
    if (def.strokeBonus) { agg.strokeBonus += def.strokeBonus; pushSource(src.stroke, def.name) }
    if (def.energyBonus) { agg.energyBonus += def.energyBonus; pushSource(src.energy, def.name) }
    if (def.staminaBonus) { agg.staminaBonus += def.staminaBonus; pushSource(src.stamina, def.name) }
    if (def.sexBonus) { agg.sexBonus += def.sexBonus; pushSource(src.sex, def.name) }
    if (def.postureBonuses) {
      for (const k of Object.keys(def.postureBonuses)) {
        agg.postureBonuses[k] = (agg.postureBonuses[k] ?? 0) + def.postureBonuses[k]
        if (!src.postures[k]) {
          src.postures[k] = []
        }
        src.postures[k].push(def.name)
      }
    }
    if (def.bodyBonuses) {
      for (const k of Object.keys(def.bodyBonuses)) {
        agg.bodyBonuses[k] = (agg.bodyBonuses[k] ?? 0) + def.bodyBonuses[k]
        if (!src.bodies[k]) {
          src.bodies[k] = []
        }
        src.bodies[k].push(def.name)
      }
    }
  }
  // 无词条 / 未命中任何维度 = 0 增量（不塞默认值），保证「无词条即无加成」语义
  const res: TraitAggregateResult = { gains: agg, source: src }
  return res
}

// 词条清理结果
export interface TraitCleanResult {
  cleaned: string[]
  removedCount: number
}

// 清理一条角色 traits：移除不在当前词条注册表中的非法词条名。
// 返回 TraitCleanResult；cleaned 为筛选后的新数组（保留原顺序）。
export function cleanTraits(traits: string[]): TraitCleanResult {
  const cleaned: string[] = []
  let removedCount = 0
  if (!traits) {
    const emptyRes: TraitCleanResult = { cleaned, removedCount }
    return emptyRes
  }
  for (const t of traits) {
    if (isKnownTrait(t)) {
      cleaned.push(t)
    } else {
      removedCount++
    }
  }
  const res: TraitCleanResult = { cleaned, removedCount }
  return res
}

// 是否合法可见词条（用于创建页从自定义/历史词条中过滤：仅已注册的词条参与数值）
// [REVIEW R3] 镜像 sumTraitsDetailed 的双查找（name 或 id），保证「判定」与「聚合」对同一词条形态一致，
//   避免 traits 以 id 形态挂载时被 cleanTraits/cleanCharacterTraits 误删（此前只查名）。
export function isKnownTrait(t: string): boolean {
  return getTraitByName(t) !== undefined || getTraitById(t) !== undefined
}

// 清理一个角色的词条（同步顶层 traits 与 lustProfile.traits），返回「被移除的非法词条名」数量（去重）。
export function cleanCharacterTraits(c: CharacterInstance): number {
  if (!c) {
    return 0
  }
  // 以某个有效来源清洗顶层；先求应保留集合
  const keptSet: Set<string> = new Set()
  const removedNames: Set<string> = new Set()
  const top = c.traits ? c.traits : []
  for (const t of top) {
    if (isKnownTrait(t)) {
      keptSet.add(t)
    } else {
      removedNames.add(t)
    }
  }
  // lustProfile 也纳入：凡是非法名（顶层与 lustProfile 各自判定）都计入，但去重
  if (c.lustProfile && c.lustProfile.traits) {
    for (const t of c.lustProfile.traits) {
      if (isKnownTrait(t)) {
        keptSet.add(t)
      } else {
        removedNames.add(t)
      }
    }
  }
  // 用保留集合重建两份列表（保持判定一致，避免两边不一致）
  const kept: string[] = []
  for (const k of keptSet) {
    kept.push(k)
  }
  if (c.lustProfile) {
    c.lustProfile.traits = [...kept]
  }
  c.traits = [...kept]
  return removedNames.size
}
