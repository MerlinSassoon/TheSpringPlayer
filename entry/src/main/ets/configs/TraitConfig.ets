// configs/TraitConfig.ets
// 词条系统定义层：词条定义表 + 聚合函数。
// 词条是「数据驱动的标签」，不再只是展示用字符串；每个词条声明它对数值各维度的影响。
// 聚合规则：角色 traits[]（上限 MAX_TRAIT_COUNT=6）→ 逐词条把各维度数值相加成「最终增益」，
//           写入 LustProfile，供 PersonaProvider 在结算时查询。
//
// 词条影响维度（由数值公式乘区决定，见 docs/PROJECT_STATUS.md）：
//   - kissBonus / strokeBonus   ：指令乘区，亲吻 / 爱抚 两种情况分别的增伤（单值）
//   - postureBonuses            ：指令乘区，按 10 种体位分别增伤（key=完整体位名）
//   - bodyBonuses               ：身体乘区，按 20 个部位分别增伤（key=部位名）
//   - energyBonus               ：精力独立乘区（射精进度），单值
//   - staminaBonus              ：体位行动扣体力（一次行动），单值
//   - sexBonus                  ：射精扣体力（一次射精），单值
//
// ⚠️ 情欲专精带来的 lustBaseValue 不在词条影响范围（属情欲专精系统）。

import { TraitGains, TraitSource, CharacterInstance } from '../models/Character'

// 词条定义：每个可选维度只声明「本词条生效的项」；未出现即视为 0。
export interface TraitDef {
  id: string
  name: string
  kissBonus?: number        // 亲吻增伤（指令乘区）
  strokeBonus?: number      // 爱抚增伤（指令乘区）
  postureBonuses?: Record<string, number> // 体位增伤，key=完整体位名（如"骑乘位（主动）"）
  bodyBonuses?: Record<string, number>    // 身体增伤，key=20 部位名之一
  energyBonus?: number      // 精力增伤（独立乘区，射精进度）
  staminaBonus?: number     // 体位行动扣体力（一次行动）
  sexBonus?: number         // 射精扣体力（一次射精）
}

// 聚合结果（增益 + 来源），供 sumTraitsDetail 返回
export interface TraitAggregateResult {
  gains: TraitGains
  source: TraitSource
}

// 聚合后的最终增益（沿用 Character.TraitGains，作为 sumTraits 的返回类型；不再固存于 LustProfile）

// 20 部位名（集中于此，作为 bodyBonuses 的合法 key 集合）
export const BODY_PART_NAMES: string[] = [
  '乳粒', '卵蛋', '后穴', '嘴唇', '小腿', '手指', '手臂', '耳廓',
  '背脊', '胸肌', '脖颈', '脚掌', '脚趾', '脚踝', '脸颊', '腹肌',
  '臀部', '额头', '鸡巴', '鼻梁'
]

// 10 体位名（与 rawfile/lust_stats.json 的 postures keys 一致）
export const POSTURE_NAMES: string[] = [
  '传教士位（主动）', '侧躺插入（主动）', '背后抱操（主动）', '骑乘位（主动）', '火车便当（主动）',
  '传教士位（被动）', '侧躺插入（被动）', '背后抱操（被动）', '骑乘位（被动）', '火车便当（被动）'
]

// 词条定义表：当前仅做增益型（不做负面效果）。
// 语义：
//   - 强项词条倾向单维度高值
//   - 泛用词条可少量多维度
// 数值均为「增量」，聚合时同名维度相加。
// ===== 词条定义注册表 =====
// 默认定义 = 全局不变的静态基线（TRAIT_DEFINITIONS）；
// 工作注册表 = 默认定义 + 用户经 TraitDefinitionManager 运行时新增/编辑的覆盖。
// 所有查询与聚合都读「工作注册表」，保证编辑即时生效。
const DEFAULT_TRAITS: TraitDef[] = [
  {
    id: 'kiss_expert',
    name: '吻技高超',
    kissBonus: 0.08
  },
  {
    id: 'caress_expert',
    name: '抚触精通',
    strokeBonus: 0.08
  },
  {
    id: 'posture_master',
    name: '体位大师',
    postureBonuses: {
      '骑乘位（主动）': 0.10, '骑乘位（被动）': 0.10,
      '火车便当（主动）': 0.10, '火车便当（被动）': 0.10
    }
  },
  {
    id: 'passive_specialist',
    name: '被动达人',
    postureBonuses: {
      '传教士位（被动）': 0.12, '侧躺插入（被动）': 0.12, '背后抱操（被动）': 0.12,
      '骑乘位（被动）': 0.12, '火车便当（被动）': 0.12
    }
  },
  {
    id: 'sensual_body',
    name: '敏感体质',
    bodyBonuses: {
      '乳粒': 0.06, '后穴': 0.06, '鸡巴': 0.06, '嘴唇': 0.06
    }
  },
  {
    id: 'lust_channel',
    name: '情欲贯通',
    energyBonus: 0.10
  },
  {
    id: 'sturdy_endurance',
    name: '体力充沛',
    staminaBonus: -0.06
  },
  {
    id: 'explosive_finish',
    name: '激烈冲刺',
    sexBonus: 0.05
  }
]

// 工作注册表（默认 = 静态基线；运行时可由 TraitDefinitionManager 覆盖/新增）
let _workingTraits: TraitDef[] = [...DEFAULT_TRAITS]

// 取默认定义（静态基线，供管理器合并覆盖）
export function getDefaultTraits(): TraitDef[] {
  return DEFAULT_TRAITS
}

// 设置工作注册表（管理器已合并默认+覆盖后调用）
export function setWorkingTraits(all: TraitDef[]): void {
  _workingTraits = all
}

// 按词条 id 查定义（找不到返回 undefined）
export function getTraitById(id: string): TraitDef | undefined {
  for (const t of _workingTraits) {
    if (t.id === id) return t
  }
  return undefined
}

// 按词条名查定义（创建页用 name 挑选；找不到返回 undefined）
export function getTraitByName(name: string): TraitDef | undefined {
  for (const t of _workingTraits) {
    if (t.name === name) return t
  }
  return undefined
}

// 全部词条定义（供创建页词条选项展示/筛选）
export function getAllTraits(): TraitDef[] {
  return _workingTraits
}

// 是否合法可见词条（用于创建页从自定义/历史词条中过滤：仅已注册的词条参与数值）
export function isKnownTrait(name: string): boolean {
  return getTraitByName(name) !== undefined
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
    const def = getTraitByName(t) ?? getTraitById(t)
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
