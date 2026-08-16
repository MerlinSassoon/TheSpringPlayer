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