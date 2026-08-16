// models/Command.ets
export interface CommandTemplate {
  id: string
  name: string
  category: CommandCategory
  baseEnergyIncrease: number
  baseMentalDamage: number
  durationRounds: number
  requiredStats: RequiredStats
  modifiers: CommandModifier[]
  parentCommand?: string
  childCommands: string[]
}

export enum CommandCategory {
  PHYSICAL = 'physical', // 物理拷问
  PSYCHOLOGICAL = 'psychological', // 心理拷问
  ENVIRONMENTAL = 'environmental', // 环境拷问
  SOCIAL = 'social', // 社交拷问
  SPECIAL = 'special' // 特殊拷问
}

export interface RequiredStats {
  minEnergy?: number
  minMentalState?: number
  maxFatigue?: number
}

export interface CommandModifier {
  type: ModifierType
  value: number
  condition: string
}

export enum ModifierType {
  EXPERIENCE = 'experience', // 经验乘区
  TECHNIQUE = 'technique', // 技巧乘区
  INERTIA = 'inertia', // 惰性乘区
  PROFESSION = 'profession', // 职业乘区
  TRAIT = 'trait' // 词条乘区
}

export interface CommandResult {
  success: boolean
  energyChange: number
  mentalDamage: number
  obedienceChange: number
  dialogue: string
  scenarioId: string
  sideEffects: string[]
}