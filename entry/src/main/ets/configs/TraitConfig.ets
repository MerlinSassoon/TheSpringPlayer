// configs/TraitConfig.ets
// 词条系统「纯数据层」：词条定义 + 名称表 + 工作注册表。
// 词条是「数据驱动的标签」；每个词条声明它对数值各维度的影响（见 TraitDef）。
//
// ⚠️ 本文件只承载「静态定义与注册表」数据；聚合（sumTraits/sumTraitsDetailed）
//    与清理（cleanTraits/cleanCharacterTraits）等业务逻辑已迁至
//    managers/TraitResolver.ets。本文件不依赖 models，保持 config 层纯净。
//
// 词条影响维度（由数值公式乘区决定）：
//   - kissBonus / strokeBonus ：指令乘区，亲吻 / 爱抚 增伤（单值）
//   - postureBonuses           ：指令乘区，按 10 种体位增伤（key=完整体位名）
//   - bodyBonuses              ：身体乘区，按 20 个部位增伤（key=部位名）
//   - energyBonus              ：精力独立乘区（射精进度），单值
//   - staminaBonus             ：体位行动扣体力（一次行动），单值
//   - sexBonus                 ：射精扣体力（一次射精），单值
// ⚠️ 情欲专精带来的 lustBaseValue 不在词条影响范围（属情欲专精系统）。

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

// 20 部位名（集中于此，作为 bodyBonuses 的合法 key 集合）
export const BODY_PART_NAMES: string[] = [
  '乳粒', '卵蛋', '后穴', '嘴唇', '小腿', '手指', '手臂', '耳廓',
  '背脊', '胸肌', '脖颈', '脚掌', '脚趾', '脚踝', '脸颊', '腹肌',
  '臀部', '额头', '鸡巴', '鼻梁'
]

// 部位按「面庞 / 身躯 / 手足 / 阳物」四类分组（与 option_parts.json 的亲吻层分类一致），
// 用于部位敏感度定制页的分类展示。顺序与 BODY_PART_NAMES 无关，按部位自然分组排列。
export interface BodyPartCategory {
  name: string
  parts: string[]
}

export const BODY_PART_CATEGORIES: BodyPartCategory[] = [
  {
    name: '面庞',
    parts: ['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈']
  },
  {
    name: '身躯',
    parts: ['胸肌', '乳粒', '腹肌', '背脊']
  },
  {
    name: '手足',
    parts: ['手臂', '手指', '小腿', '脚掌', '脚趾', '脚踝']
  },
  {
    name: '阳物',
    parts: ['鸡巴', '卵蛋', '臀部', '后穴']
  }
]

// 10 体位名（与 rawfile/lust_stats.json 的 postures keys 一致）
export const POSTURE_NAMES: string[] = [
  '传教士位（主动）', '侧躺插入（主动）', '背后抱操（主动）', '骑乘位（主动）', '火车便当（主动）',
  '传教士位（被动）', '侧躺插入（被动）', '背后抱操（被动）', '骑乘位（被动）', '火车便当（被动）'
]

// 10 体位名，按「主动 / 被动」两类分组。
// ⚠️ 值为完整名（含（主动）/（被动）后缀），与 POSTURE_NAMES 直接一致，便于按名查找全局下标。
export const POSTURE_CATEGORIES: Record<string, string[]> = {
  '主动': ['传教士位（主动）', '侧躺插入（主动）', '背后抱操（主动）', '骑乘位（主动）', '火车便当（主动）'],
  '被动': ['传教士位（被动）', '侧躺插入（被动）', '背后抱操（被动）', '骑乘位（被动）', '火车便当（被动）']
}

// 词条定义表：当前仅做增益型（不做负面效果）。
// 语义：
//   - 强项词条倾向单维度高值
//   - 泛用词条可少量多维度
// 数值均为「增量」，聚合时同名维度相加（聚合逻辑见 TraitResolver）。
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
