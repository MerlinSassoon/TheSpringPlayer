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

import {
  DEFAULT_TRAIT_COMMAND_BONUS, DEFAULT_TRAIT_BODY_BONUS
} from './GameConfig'
import { TraitGains } from '../models/Character'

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

// 聚合后的最终增益（沿用 Character.TraitGains，作为 LustProfile 的字段类型）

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
const TRAIT_DEFINITIONS: TraitDef[] = [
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

const TRAIT_MAP: Map<string, TraitDef> = new Map()
for (const t of TRAIT_DEFINITIONS) {
  TRAIT_MAP.set(t.id, t)
}

// 按词条 id 查定义（找不到返回 undefined）
export function getTraitById(id: string): TraitDef | undefined {
  return TRAIT_MAP.get(id)
}

// 按词条名查定义（创建页用 name 挑选；找不到返回 undefined）
export function getTraitByName(name: string): TraitDef | undefined {
  for (const t of TRAIT_DEFINITIONS) {
    if (t.name === name) return t
  }
  return undefined
}

// 全部词条定义（供创建页词条选项展示/筛选）
export function getAllTraits(): TraitDef[] {
  return TRAIT_DEFINITIONS
}

// 是否合法可见词条（用于创建页从自定义/历史词条中过滤：仅已注册的词条参与数值）
export function isKnownTrait(name: string): boolean {
  return getTraitByName(name) !== undefined
}

/**
 * 聚合：角色 traits[]（词条 id 或词条名均可）→ 最终增益。
 * 未识别词条 / 未声明维度 = 0（不参与数值但保留为标签展示）。
 * 返回一个无欠引用的 TraitGains。
 */
export function sumTraits(traits: string[]): TraitGains {
  const agg: TraitGains = {
    kissBonus: 0,
    strokeBonus: 0,
    postureBonuses: {},
    bodyBonuses: {},
    energyBonus: 0,
    staminaBonus: 0,
    sexBonus: 0
  }
  if (!traits) {
    return agg
  }
  for (const t of traits) {
    const def = getTraitByName(t) ?? getTraitById(t)
    if (!def) {
      continue // 未注册词条仅作标签，不参与数值
    }
    if (def.kissBonus) agg.kissBonus += def.kissBonus
    if (def.strokeBonus) agg.strokeBonus += def.strokeBonus
    if (def.energyBonus) agg.energyBonus += def.energyBonus
    if (def.staminaBonus) agg.staminaBonus += def.staminaBonus
    if (def.sexBonus) agg.sexBonus += def.sexBonus
    if (def.postureBonuses) {
      for (const k of Object.keys(def.postureBonuses)) {
        agg.postureBonuses[k] = (agg.postureBonuses[k] ?? 0) + def.postureBonuses[k]
      }
    }
    if (def.bodyBonuses) {
      for (const k of Object.keys(def.bodyBonuses)) {
        agg.bodyBonuses[k] = (agg.bodyBonuses[k] ?? 0) + def.bodyBonuses[k]
      }
    }
  }
  // 兜底默认值：无任何维度增益时维持旧行为（DEFAULT 占位）
  if (agg.kissBonus + agg.strokeBonus === 0 && Object.keys(agg.postureBonuses).length === 0) {
    agg.kissBonus = DEFAULT_TRAIT_COMMAND_BONUS
    agg.strokeBonus = DEFAULT_TRAIT_COMMAND_BONUS
  }
  if (Object.keys(agg.bodyBonuses).length === 0) {
    agg.bodyBonuses = defaultBodyBonuses(DEFAULT_TRAIT_BODY_BONUS)
  }
  return agg
}

// 为空表时给出统一默认部位增伤（保持旧 bodyTerm 兜底行为）
export function defaultBodyBonuses(value: number): Record<string, number> {
  const out: Record<string, number> = {}
  for (const p of BODY_PART_NAMES) {
    out[p] = value
  }
  return out
}

// 无词条时的兜底聚合（= sumTraits([])），供 LustProfile 缺失 traitGains 时使用，
// 保证「退化/旧存档」与「空词条新角色」数值一致。
export function emptyAggregate(): TraitGains {
  return sumTraits([])
}
