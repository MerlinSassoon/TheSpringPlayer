// models/Character.ets
// 人物系统：异界旅客。
// 属性收敛为三个状态条：欢愉值 / 精力值 / 体力值
//   - 欢愉值：性交内循环（打满 → 乘区 +0.1 → 归零重来），每次从 0 开始；
//     - 情欲专精（lustLevel 1~3 + lustBaseValue）为全局独立属性，不受内循环影响。
//   - 精力值 / 体力值：本轮仅作状态展示，不参与结算。
// 抗性层、自称、口癖、六大属性 已被移除。

// 三状态条（三个独立实时值）
export interface VitalStats {
  // 欢愉值（性交内循环）
  pleasureBar: number   // 当前值（每次从 0 开始）
  pleasureBarCap: number // 上限
  // 精力值（仅展示）
  energy: number
  energyCap: number
  // 体力值（仅展示）
  stamina: number
  staminaCap: number
}

export interface CharacterTemplate {
  id: string
  name: string
  personality: string // 性格（原"基本性格大类"，仅作标签展示）
  profession: string  // 职业（保留，为职业系统预留）
  traits: string[]    // 词条标签（参与数值，由 TraitResolver.sumTraits 聚合）
  // 情欲专精（全局独立属性）：等级 + 基础值
  lustLevel: number   // 情欲专精等级 1~3
  lustLevelCap: number // 上限 = 3
  lustBaseValue: number // 情欲基础值（按等级取占位值）
  baseVitals: VitalStats // 三状态条初始值
}

// 20 部位敏感度（基础/同调两属性，与指令基础/同调对应）
export interface BodySensitivity {
  base: number // 基础敏感度
  sync: number // 同调敏感度
}

/**
 * 词条聚合增益（由 TraitResolver.sumTraits 计算后写入 LustProfile）。
 * 覆盖指令增伤（亲吻/爱抚/按体位）、身体按部位增伤、精力/体位体力/射精体力。
 */
export interface TraitGains {
  kissBonus: number // 亲吻增伤（指令乘区）
  strokeBonus: number // 爱抚增伤（指令乘区）
  postureBonuses: Record<string, number> // 体位增伤，key=完整体位名（10 种）
  bodyBonuses: Record<string, number> // 身体增伤，key=20 部位名
  energyBonus: number // 精力增伤（独立乘区，射精进度）
  staminaBonus: number // 体位行动扣体力（一次行动）
  sexBonus: number // 射精扣体力（一次射精）
}

// 各维度增伤的「来源词条名」清单，供数值日志回显每个数值是由哪些词条贡献。
// 与 TraitGains 同构（单值维度为 name 数组，Record 维度为 name 数组表）。
export interface TraitSource {
  kiss: string[] // 亲吻增伤来源词条
  stroke: string[] // 爱抚增伤来源词条
  energy: string[] // 精力增伤来源词条
  stamina: string[] // 体位扣体来源词条
  sex: string[] // 射精扣体来源词条
  postures: Record<string, string[]> // 体位增伤来源，key=完整体位名
  bodies: Record<string, string[]> // 身体增伤来源，key=20 部位名
}

/**
 * 情欲数值上下文（供指令引擎 PersonaProvider 消费）。
 * 指令引擎经 LustProfileProvider 读取：lustBaseValue / bodySensitivity /
 * traits / pleasureBar / pleasureBarCap / lustMultiplier。
 * CharacterInstance 以嵌套字段 lustProfile 持有。
 *
 * 词条系统与人物系统解耦：本 context 只持词条「名称」(traits)，
 * 结算/计算时由 PersonaProvider 按当前工作注册表向词条系统索要数值聚合（sumTraits），
 * 不固化聚合结果，因此词条定义编辑、新建即时生效。
 *
 * traitGains / traitSource 为「结算瞬时缓存」：仅由 BattleEngine.buildProfile 在每次结算
 * 按键前按当前定义算一次填入本次快照，供本结算内多次 get*Bonus / 日志复用；不会写入持久角色对象。
 */
export interface LustProfile {
  lustBaseValue: number // 情欲专精基础值（全局独立属性，按等级取值）
  bodySensitivity: Record<string, BodySensitivity> // 20 部位敏感度
  traits: string[] // 词条名称列表（人物系统只持有名称，数值由词条系统即时解析）
  traitGains?: TraitGains // 结算瞬时缓存（可选；buildProfile 按当前定义填充，非固化）
  traitSource?: TraitSource // 结算瞬时来源（可选；供数值日志回显词条来源）
  pleasureBar: number // 欢愉条当前值（性交内循环）
  pleasureBarCap: number // 欢愉条上限
  lustMultiplier: number // 当前欢愉倍率（性交内循环，与专精独立）
}

// 异界旅客实例：模板数据 + 三状态条实时值 + 情欲上下文
export interface CharacterInstance extends CharacterTemplate {
  instanceId: string
  currentPhase: number // 当前拷问阶段（保留）
  lustProfile: LustProfile // 情欲上下文（含欢愉条实时值）
  vitals: VitalStats // 三状态条实时值（与 lustProfile.pleasureBar 同步）
  ejacCools: number // 射精后的冷却：剩余禁体位指令数（0~EJAC_COOL_DURATION）
  dateCount?: number // 进局累计次数（情欲专精升级计数，缺省 0；见 LUST_LEVEL_SYSTEM.md §4.2）
}
