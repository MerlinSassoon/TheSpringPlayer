// models/Character.ets
import { CommandResult } from './Command'

export interface CharacterTemplate {
  id: string
  name: string
  basePersonality: string // 基本性格大类
  selfTitle: string // 自称
  speechPattern: string // 口癖
  profession: string // 职业系统
  traits: string[] // 词条系统
  baseStats: CharacterStats
  resistances: ResistanceStats
}

export interface CharacterStats {
  energy: number // 精力值
  obedience: number // 服从度
  mentalState: number // 心智体完整度 0-100
  fatigue: number // 疲劳度
  trust: number // 信任度
  fear: number // 恐惧度
}

export interface ResistanceStats {
  physicalResistance: number
  mentalResistance: number
  emotionalResistance: number
  professionResistance: number
  traitResistance: number
}

export interface CharacterInstance extends CharacterTemplate {
  instanceId: string
  currentStats: CharacterStats
  interrogationHistory: InterrogationRecord[]
  currentPhase: number // 当前拷问阶段
  dialogueState: DialogueState
  activeCommands: ActiveCommand[]
  lustProfile: LustProfile // 人物数值系统（情欲/敏感度/词条/欢愉）
}

// 人体部位敏感度（基础/同调两属性，与指令基础/同调对应）
export interface BodySensitivity {
  base: number // 基础敏感度
  sync: number // 同调敏感度
}

/**
 * 人物数值系统上下文。
 * 容纳 欢愉值公式 中属于人物固有属性/动态状态的部分：
 *   欢愉值 = 情欲专精基础数值
 *          * (1 + [指令]基础倍率 + [同调指令]同调倍率 + 词条增伤)
 *          * (1 + [部位]敏感度倍率 + 词条增伤)
 *          * (1 + 欢愉倍率)
 * 其中 指令基础/同调倍率 来自指令系统(lust_stats.json)；
 * 本对象存放 情欲专精基础数值、部位敏感度、词条增伤、欢愉倍率。
 */
export interface LustProfile {
  lustBaseValue: number // 情欲专精基础数值（人物固有，占位）
  bodySensitivity: Record<string, BodySensitivity> // 20 部位敏感度（base/sync，人物固有，占位）
  traitCommandBonus: number // 指令类词条增伤（词条系统占位）
  traitBodyBonus: number // 部位类词条增伤（词条系统占位）
  pleasureBar: number // 欢愉条当前值（0-上限，动态）
  pleasureBarCap: number // 欢愉条上限
  lustMultiplier: number // 当前欢愉倍率
}


export interface InterrogationRecord {
  commandId: string
  timestamp: number
  result: CommandResult
  dialogue: string
}

export interface ActiveCommand {
  commandId: string
  remainingRounds: number
  startTime: number
  multiplier: number
}

export interface DialogueState {
  fearLevel: number
  cooperationLevel: number
  personalityShift: number // 性格变化程度
  currentEmotion: string
}