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
  traits: string[]    // 词条（本轮硬编码占位，不参与数值）
  // 情欲专精（全局独立属性）：等级 + 基础值
  lustLevel: number   // 情欲专精等级 1~3
  lustLevelCap: number // 上限 = 3
  lustBaseValue: number // 情欲基础值（按等级取占位值）
  baseVitals: VitalStats // 三状态条初始值
  // 词条增伤（本轮硬编码占位常量）
  traitCommandBonus: number
  traitBodyBonus: number
}

// 20 部位敏感度（基础/同调两属性，与指令基础/同调对应）
export interface BodySensitivity {
  base: number // 基础敏感度
  sync: number // 同调敏感度
}

/**
 * 情欲数值上下文（供指令引擎 PersonaProvider 消费）。
 * 指令引擎经 LustProfileProvider 读取：lustBaseValue / bodySensitivity /
 * traitCommandBonus / traitBodyBonus / pleasureBar / pleasureBarCap / lustMultiplier。
 * CharacterInstance 以嵌套字段 lustProfile 持有。
 */
export interface LustProfile {
  lustBaseValue: number // 情欲专精基础值（全局独立属性，按等级取值）
  bodySensitivity: Record<string, BodySensitivity> // 20 部位敏感度
  traitCommandBonus: number // 指令类词条增伤（本轮占位）
  traitBodyBonus: number // 部位类词条增伤（本轮占位）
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
}
