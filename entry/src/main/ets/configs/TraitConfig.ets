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
// 负向/代价型以负值表达（如体力充沛 staminaBonus=-0.06）。
//
// ===== 词条定义注册表 =====
// 默认定义 = 全局不变的静态基线（TRAIT_DEFINITIONS）；
// 工作注册表 = 默认定义 + 用户经 TraitDefinitionManager 运行时新增/编辑的覆盖。
// 所有查询与聚合都读「工作注册表」，保证编辑即时生效。
//
// ⚠️ 下方词条已按 docs/current/TRAIT_LIBRARY.md（内含 eraQueenA+ 采风内化清单）扩入。
//    分组注释中的 id 与 TRAIT_LIBRARY.md 一致；「all 20 部位/all 10 体位」均已按
//    BODY_PART_NAMES / POSTURE_NAMES 展开为每个 key。
const DEFAULT_TRAITS: TraitDef[] = [
  // ===== 内置基础 8 词条 =====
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
  },

  // ===== §1.1 性向 / 性关心（TRAIT_LIBRARY id 20~28）=====
  {
    id: 'tem_sense',
    name: '性冷淡',
    energyBonus: -0.10
  },
  {
    id: 'a_pathy_sex',
    name: '无感冷淡',
    sexBonus: -0.10, energyBonus: -0.10
  },
  {
    id: 'anhedonia',
    name: '缺情乏味',
    sexBonus: -0.15, energyBonus: -0.15
  },
  {
    id: 'curious_heat',
    name: '性好奇',
    energyBonus: 0.10
  },
  {
    id: 'prudish',
    name: '性保守',
    energyBonus: -0.10, strokeBonus: -0.10
  },
  {
    id: 'optimist',
    name: '乐观',
    staminaBonus: -0.05
  },
  {
    id: 'pessimist',
    name: '悲观',
    staminaBonus: 0.10
  },
  {
    id: 'hard_line',
    name: '底线难破',
    sexBonus: -0.15, energyBonus: -0.15, strokeBonus: -0.10
  },
  {
    id: 'showy',
    name: '好出风头',
    strokeBonus: 0.10
  },

  // ===== §1.2 乙女心 / 羞耻观（TRAIT_LIBRARY id 30~37）=====
  {
    id: 'chastity_val',
    name: '贞操至上',
    sexBonus: -0.10, strokeBonus: -0.10
  },
  {
    id: 'chastity_flat',
    name: '贞操淡泊',
    energyBonus: 0.10
  },
  {
    id: 'sex_repress',
    name: '性压抑',
    sexBonus: -0.10, energyBonus: -0.10
  },
  {
    id: 'sex_open',
    name: '性开放',
    energyBonus: 0.10, strokeBonus: 0.10
  },
  {
    id: 'resist',
    name: '抗拒',
    strokeBonus: -0.10, energyBonus: -0.10
  },
  {
    id: 'shy',
    name: '害羞',
    strokeBonus: -0.10
  },
  {
    id: 'shameless',
    name: '不知羞耻',
    energyBonus: 0.10
  },
  {
    id: 'weak_point',
    name: '弱点',
    strokeBonus: 0.10
  },

  // ===== §1.3 体质 / 技术（TRAIT_LIBRARY id 40~66）=====
  {
    id: 'pain_afraid',
    name: '惧痛',
    staminaBonus: 0.05
  },
  {
    id: 'pain_endure',
    name: '耐痛',
    staminaBonus: -0.05
  },
  {
    id: 'easy_wet',
    name: '易湿',
    energyBonus: 0.10
  },
  {
    id: 'dry_hard',
    name: '涩滞',
    energyBonus: -0.10
  },
  {
    id: 'tongue_skill',
    name: '巧舌头',
    kissBonus: 0.12
  },
  {
    id: 'cat_tongue',
    name: '猫舌',
    kissBonus: -0.15
  },
  {
    id: 'finger_agile',
    name: '灵巧手',
    strokeBonus: 0.12
  },
  {
    id: 'masturbate_easy',
    name: '易自慰',
    sexBonus: 0.10
  },
  {
    id: 'scent_dull',
    name: '味觉钝感',
    kissBonus: 0.10
  },
  {
    id: 'scent_sensitive',
    name: '味觉敏感',
    kissBonus: -0.10
  },
  {
    id: 'self_devote',
    name: '自我奉献',
    strokeBonus: 0.08
  },
  {
    id: 'touch_love',
    name: '恋触',
    strokeBonus: 0.10
  },
  {
    id: 'touch_averse',
    name: '惧触',
    strokeBonus: -0.10
  },

  // ===== §1.4 正直度 / 性癖（TRAIT_LIBRARY id 70~78）=====
  {
    id: 'accept_lust',
    name: '接纳欢愉',
    energyBonus: 0.10
  },
  {
    id: 'deny_lust',
    name: '抗拒欢愉',
    energyBonus: -0.10
  },
  {
    id: 'easy_addict',
    name: '易成瘾',
    sexBonus: 0.10
  },
  {
    id: 'easy_climax',
    name: '易高潮',
    sexBonus: 0.20,
    bodyBonuses: {
      '乳粒': 0.10, '卵蛋': 0.10, '后穴': 0.10, '嘴唇': 0.10, '小腿': 0.10, '手指': 0.10,
      '手臂': 0.10, '耳廓': 0.10, '背脊': 0.10, '胸肌': 0.10, '脖颈': 0.10, '脚掌': 0.10,
      '脚趾': 0.10, '脚踝': 0.10, '脸颊': 0.10, '腹肌': 0.10, '臀部': 0.10, '额头': 0.10,
      '鸡巴': 0.10, '鼻梁': 0.10
    }
  },
  {
    id: 'masturbator',
    name: '自慰狂',
    sexBonus: 0.10,
    bodyBonuses: {
      '鸡巴': 0.08, '卵蛋': 0.08
    }
  },
  {
    id: 'cum_slut',
    name: '淫壶',
    energyBonus: 0.10
  },
  {
    id: 'anal_slut',
    name: '尻穴狂',
    bodyBonuses: {
      '后穴': 0.10
    }
  },
  {
    id: 'breast_slut',
    name: '淫乳',
    bodyBonuses: {
      '乳粒': 0.10, '胸肌': 0.10
    }
  },
  {
    id: 'sex_maniac',
    name: '性爱狂',
    postureBonuses: {
      '传教士位（主动）': 0.10, '侧躺插入（主动）': 0.10, '背后抱操（主动）': 0.10,
      '骑乘位（主动）': 0.10, '火车便当（主动）': 0.10,
      '传教士位（被动）': 0.10, '侧躺插入（被动）': 0.10, '背后抱操（被动）': 0.10,
      '骑乘位（被动）': 0.10, '火车便当（被动）': 0.10
    }
  },

  // ===== §1.5 身体特征 / 敏感度（TRAIT_LIBRARY id 100~119）=====
  {
    id: 'c_dull',
    name: '前端钝感',
    bodyBonuses: {
      '鸡巴': -0.15, '卵蛋': -0.15
    }
  },
  {
    id: 'c_sensitive',
    name: '前端敏感',
    bodyBonuses: {
      '鸡巴': 0.20, '卵蛋': 0.20
    }
  },
  {
    id: 'v_dull',
    name: '中段钝感',
    energyBonus: -0.15
  },
  {
    id: 'v_sensitive',
    name: '中段敏感',
    energyBonus: 0.20
  },
  {
    id: 'a_dull',
    name: '后穴钝感',
    bodyBonuses: {
      '后穴': -0.15
    }
  },
  {
    id: 'a_sensitive',
    name: '后穴敏感',
    bodyBonuses: {
      '后穴': 0.20
    }
  },
  {
    id: 'b_dull',
    name: '胸器钝感',
    bodyBonuses: {
      '乳粒': -0.15, '胸肌': -0.15
    }
  },
  {
    id: 'b_sensitive',
    name: '胸器敏感',
    bodyBonuses: {
      '乳粒': 0.20, '胸肌': 0.20
    }
  },
  {
    id: 'flat_chest',
    name: '贫乳',
    bodyBonuses: {
      '胸肌': -0.10
    }
  },
  {
    id: 'tall_body',
    name: '高挑体型',
    postureBonuses: {
      '传教士位（主动）': -0.10, '侧躺插入（主动）': -0.10, '背后抱操（主动）': -0.10,
      '骑乘位（主动）': -0.10, '火车便当（主动）': -0.10,
      '传教士位（被动）': -0.10, '侧躺插入（被动）': -0.10, '背后抱操（被动）': -0.10,
      '骑乘位（被动）': -0.10, '火车便当（被动）': -0.10
    }
  },
  {
    id: 'small_penis',
    name: '短小',
    energyBonus: 0.10, sexBonus: -0.10
  },

  // ===== §1.6 特殊 / 体力（TRAIT_LIBRARY id 130/131/152）=====
  {
    id: 'recover_fast',
    name: '恢复飞快',
    staminaBonus: -0.08, energyBonus: 0.10
  },
  {
    id: 'recover_slow',
    name: '恢复缓慢',
    staminaBonus: 0.15
  },
  {
    id: 'premature',
    name: '绝伦早泄',
    sexBonus: -0.15
  },

  // ===== §3.1 称号（有明确维度对应，TRAIT_LIBRARY id 900~992 字面映射）=====
  {
    id: 't_bound',
    name: '捆绑达人',
    strokeBonus: 0.10
  },
  {
    id: 't_muscle',
    name: '肌肉控',
    staminaBonus: -0.05
  },
  {
    id: 't_glasses',
    name: '眼镜控',
    kissBonus: 0.05
  },
  {
    id: 't_queen',
    name: '女王受',
    energyBonus: 0.10
  },
  {
    id: 't_sword',
    name: '可攻可受',
    postureBonuses: {
      '传教士位（主动）': 0.10, '侧躺插入（主动）': 0.10, '背后抱操（主动）': 0.10,
      '骑乘位（主动）': 0.10, '火车便当（主动）': 0.10,
      '传教士位（被动）': 0.10, '侧躺插入（被动）': 0.10, '背后抱操（被动）': 0.10,
      '骑乘位（被动）': 0.10, '火车便当（被动）': 0.10
    }
  },
  {
    id: 't_exposure',
    name: '暴露狂',
    energyBonus: 0.08
  },
  {
    id: 't_sexpress',
    name: '榨精师',
    sexBonus: 0.10
  },
  {
    id: 't_blowjob',
    name: '口交达人',
    kissBonus: 0.10
  },
  {
    id: 't_tongue',
    name: '舌尖高手',
    kissBonus: 0.08
  },
  {
    id: 't_expand',
    name: '扩张高手',
    energyBonus: 0.10
  },
  {
    id: 't_tentacle',
    name: '触手高手',
    strokeBonus: 0.10
  },
  {
    id: 't_mask',
    name: '接吻魔',
    kissBonus: 0.12
  },
  {
    id: 't_code',
    name: '反被狩猎',
    sexBonus: 0.08
  },
  {
    id: 't_dildo',
    name: '热衷假阳具',
    sexBonus: 0.08
  },
  {
    id: 't_wrapper',
    name: '包装师',
    strokeBonus: 0.05
  },
  {
    id: 't_chair',
    name: '人体椅子',
    staminaBonus: -0.05
  },
  {
    id: 't_needle',
    name: '针山',
    sexBonus: 0.05
  },
  {
    id: 't_sm_m',
    name: '究极抖M调教师',
    sexBonus: 0.08
  },
  {
    id: 't_dogmark',
    name: '像狗一样留下记号',
    bodyBonuses: {
      '乳粒': 0.05, '卵蛋': 0.05, '后穴': 0.05, '嘴唇': 0.05, '小腿': 0.05, '手指': 0.05,
      '手臂': 0.05, '耳廓': 0.05, '背脊': 0.05, '胸肌': 0.05, '脖颈': 0.05, '脚掌': 0.05,
      '脚趾': 0.05, '脚踝': 0.05, '脸颊': 0.05, '腹肌': 0.05, '臀部': 0.05, '额头': 0.05,
      '鸡巴': 0.05, '鼻梁': 0.05
    }
  },
  {
    id: 't_lolicon',
    name: '萝莉控',
    kissBonus: 0.05, strokeBonus: -0.05
  },
  {
    id: 't_breast',
    name: '胸部星人',
    bodyBonuses: {
      '乳粒': 0.10, '胸肌': 0.10
    }
  },
  {
    id: 't_masturbate',
    name: '手淫达人',
    strokeBonus: 0.10
  },
  {
    id: 't_trap',
    name: '女装癖',
    energyBonus: 0.08
  },
  {
    id: 't_bottom',
    name: '总受',
    energyBonus: 0.10
  },
  {
    id: 't_yandere',
    name: '病娇',
    energyBonus: 0.10, sexBonus: 0.05
  },
  {
    id: 't_necrom',
    name: '人外控',
    strokeBonus: 0.08
  },
  {
    id: 't_total_atk',
    name: '总攻',
    postureBonuses: {
      '传教士位（主动）': 0.10, '侧躺插入（主动）': 0.10, '背后抱操（主动）': 0.10,
      '骑乘位（主动）': 0.10, '火车便当（主动）': 0.10
    }
  },
  {
    id: 't_tradesman',
    name: '爱的传道士',
    kissBonus: 0.08
  },
  {
    id: 't_king',
    name: '酒池肉林的国王',
    postureBonuses: {
      '传教士位（主动）': 0.10, '侧躺插入（主动）': 0.10, '背后抱操（主动）': 0.10,
      '骑乘位（主动）': 0.10, '火车便当（主动）': 0.10,
      '传教士位（被动）': 0.10, '侧躺插入（被动）': 0.10, '背后抱操（被动）': 0.10,
      '骑乘位（被动）': 0.10, '火车便当（被动）': 0.10
    }
  },
  {
    id: 't_sm_queen',
    name: 'SM的女王大人',
    sexBonus: 0.10
  },
  {
    id: 't_virgin_guard',
    name: '处女守护者',
    sexBonus: -0.05
  },
  {
    id: 't_shota',
    name: '正太控',
    strokeBonus: 0.05
  },
  {
    id: 't_futa_image',
    name: '异常',
    energyBonus: 0.08
  },
  {
    id: 't_super_s',
    name: '超级抖S',
    sexBonus: 0.08, strokeBonus: 0.05
  },

  // ===== §3.2 纯趣味/梗称号（无数值，仅作可选择标签）=====
  { id: 't_corrupt_teacher', name: '腐调教师' },
  { id: 't_maidk', name: '女仆控' },
  { id: 't_flippant', name: '轻佻' },
  { id: 't_tentaclek', name: '触手控' },
  { id: 't_iron_gate', name: '铁壁的W城门' },
  { id: 't_zoo', name: '动物园园长' },
  { id: 't_brother_don', name: '兄弟丼' },
  { id: 't_semen', name: '挂满精液' },
  { id: 't_waste', name: '废物' },
  { id: 't_bare_planet', name: '光屁股星人' },
  { id: 't_milk_boy', name: '淫乳男孩' },
  { id: 't_virgin_stamp', name: '童贞集邮狂' },
  { id: 't_tapdance', name: '踢踏舞队' },
  { id: 't_family_don', name: '亲子丼' },
  { id: 't_auspicious', name: '吉时已到' },
  { id: 't_super_trainer', name: '上级调教师' }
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
