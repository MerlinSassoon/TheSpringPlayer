// managers/ValueCalculator.ets
import { CharacterInstance, ActiveCommand } from '../models/Character'
import { CommandTemplate, CommandResult } from '../models/Command'

export class ValueCalculator {
  // 精力值计算公式
  static calculateEnergyIncrease(
    command: CommandTemplate,
    character: CharacterInstance
  ): number {
    const baseValue = command.baseEnergyIncrease
    const personalityMultiplier = ValueCalculator.getPersonalityMultiplier(character.basePersonality)
    const experienceBonus = ValueCalculator.getExperienceBonus(character)
    const techniqueBonus = ValueCalculator.getTechniqueBonus(command.category)
    const inertiaPenalty = ValueCalculator.getInertiaPenalty(character)

    const result = baseValue * personalityMultiplier *
      (1 + experienceBonus + techniqueBonus) *
      (1 - inertiaPenalty)

    return Math.round(result * 100) / 100
  }

  // 安全阈值计算
  static calculateSafetyThreshold(
    command: CommandTemplate,
    character: CharacterInstance
  ): number {
    const baseValue = command.baseMentalDamage
    const professionMultiplier = ValueCalculator.getProfessionMultiplier(character.profession)
    const traitBonus = ValueCalculator.getTraitBonus(character.traits)

    return baseValue * (1 - professionMultiplier) * (1 + traitBonus)
  }

  // 性格大类倍率
  static getPersonalityMultiplier(personality: string): number {
    const multipliers: Record<string, number> = {
      '清冷禁欲': 0.8,
      '热情开朗': 1.2,
      '懦弱胆小': 1.5,
      '坚韧不屈': 0.6,
      '狡猾多变': 1.1,
      '理性冷静': 0.9,
      '感性冲动': 1.3,
      '傲慢自负': 1.4
    }
    return multipliers[personality] || 1.0
  }

  // 经验乘区计算
  static getExperienceBonus(character: CharacterInstance): number {
    const totalInterrogations = character.interrogationHistory.length
    return Math.min(totalInterrogations * 0.02, 0.5) // 最多50%加成
  }

  // 技巧乘区计算
  static getTechniqueBonus(category: string): number {
    // 基于玩家技能等级
    return 0.1 // 基础10%技巧加成
  }

  // 惰性乘区计算
  static getInertiaPenalty(character: CharacterInstance): number {
    const fatigue = character.currentStats.fatigue
    return Math.min(fatigue / 200, 0.8) // 最大80%惩罚
  }

  // 职业乘区
  static getProfessionMultiplier(profession: string): number {
    const multipliers: Record<string, number> = {
      '教令院学者': 0.7,
      '月海亭秘书': 0.6,
      '骑士': 0.3,
      '商人': 0.5,
      '艺术家': 0.8,
      '医生': 0.65
    }
    return multipliers[profession] || 0.5
  }

  // 词条加成
  static getTraitBonus(traits: string[]): number {
    let bonus = 0
    for (const trait of traits) {
      if (trait.includes('坚韧')) bonus += 0.1
      if (trait.includes('脆弱')) bonus -= 0.1
      if (trait.includes('精神强韧')) bonus += 0.15
    }
    return bonus
  }

  // 检查安全阈值
  static checkSafety(
    energyIncrease: number,
    threshold: number,
    character: CharacterInstance
  ): boolean {
    return (character.currentStats.energy + energyIncrease) <= threshold
  }

  // 心智体完整性检查
  static checkMentalIntegrity(character: CharacterInstance): string {
    const mentalState = character.currentStats.mentalState
    if (mentalState > 80) return '完整'
    if (mentalState > 60) return '轻微损伤'
    if (mentalState > 40) return '中度损伤'
    if (mentalState > 20) return '严重损伤'
    return '濒临崩溃'
  }
}