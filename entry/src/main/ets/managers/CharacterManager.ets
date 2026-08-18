// managers/CharacterManager.ets
// 人物系统：异界旅客管理器（单例）。
// 职责：模板注册、创建实例、情欲专精升级、三状态条更新。

import {
  CharacterInstance, CharacterTemplate, BodySensitivity, VitalStats, LustProfile, TraitGains
} from '../models/Character'
import {
  DEFAULT_LUST_LEVEL_CAP, LUST_BASE_BY_LEVEL, DEFAULT_LUST_LEVEL, DEFAULT_LUST_BASE_VALUE,
  DEFAULT_PLEASURE_BAR_CAP, DEFAULT_ENERGY_CAP, DEFAULT_STAMINA_CAP,
  DEFAULT_BODY_SENSITIVITY
} from '../configs/GameConfig'
import { sumTraits, BODY_PART_NAMES } from '../configs/TraitConfig'

export class CharacterManager {
  private static instance: CharacterManager
  private characters: Map<string, CharacterInstance> = new Map()
  private templates: Map<string, CharacterTemplate> = new Map()

  static getInstance(): CharacterManager {
    if (!CharacterManager.instance) {
      CharacterManager.instance = new CharacterManager()
    }
    return CharacterManager.instance
  }

  constructor() {
    this.initializeTemplates()
  }

  // ===== 模板 =====
  initializeTemplates(): void {
    const templates: CharacterTemplate[] = [
      {
        id: 'scholar_001',
        name: "竹青",
        personality: '清冷禁欲',
        profession: '教令院学者',
        traits: ['吻技高超', '敏感体质', '体力充沛'],
        lustLevel: DEFAULT_LUST_LEVEL,
        lustLevelCap: DEFAULT_LUST_LEVEL_CAP,
        lustBaseValue: this.lustBaseForLevel(DEFAULT_LUST_LEVEL),
        baseVitals: this.createDefaultVitals(),
      },
      {
        id: 'secretary_001',
        name: "月影",
        personality: '清冷禁欲',
        profession: '月海亭秘书',
        traits: ['抚触精通', '被动达人', '体力充沛'],
        lustLevel: DEFAULT_LUST_LEVEL,
        lustLevelCap: DEFAULT_LUST_LEVEL_CAP,
        lustBaseValue: this.lustBaseForLevel(DEFAULT_LUST_LEVEL),
        baseVitals: this.createDefaultVitals(),
      }
    ]

    for (const template of templates) {
      this.templates.set(template.id, template as CharacterTemplate)
    }
  }

  // ===== 三状态条初始值 =====
  createDefaultVitals(custom?: Partial<VitalStats>): VitalStats {
    const base: VitalStats = {
      pleasureBar: 0,
      pleasureBarCap: DEFAULT_PLEASURE_BAR_CAP,
      energy: 0,
      energyCap: DEFAULT_ENERGY_CAP,
      stamina: DEFAULT_STAMINA_CAP, // 体力初始为满（= staminaCap）
      staminaCap: DEFAULT_STAMINA_CAP
    }
    if (custom) {
      if (custom.pleasureBar !== undefined) base.pleasureBar = custom.pleasureBar
      if (custom.pleasureBarCap !== undefined) base.pleasureBarCap = custom.pleasureBarCap
      if (custom.energy !== undefined) base.energy = custom.energy
      if (custom.energyCap !== undefined) base.energyCap = custom.energyCap
      if (custom.stamina !== undefined) base.stamina = custom.stamina
      if (custom.staminaCap !== undefined) base.staminaCap = custom.staminaCap
    }
    return base
  }

  // 情欲专精基础值按等级取值
  lustBaseForLevel(level: number): number {
    const v = LUST_BASE_BY_LEVEL[level]
    return v !== undefined ? v : (LUST_BASE_BY_LEVEL[DEFAULT_LUST_LEVEL] ?? DEFAULT_LUST_BASE_VALUE)
  }

  // 20 部位敏感度默认值（本轮固定占位；部位名取自 BODY_PART_NAMES 统一来源）
  createDefaultBodySensitivity(custom?: Record<string, BodySensitivity>): Record<string, BodySensitivity> {
    const bodySensitivity: Record<string, BodySensitivity> = {}
    for (const part of BODY_PART_NAMES) {
      if (custom && custom[part]) {
        bodySensitivity[part] = { base: custom[part].base, sync: custom[part].sync }
      } else {
        bodySensitivity[part] = { base: DEFAULT_BODY_SENSITIVITY, sync: DEFAULT_BODY_SENSITIVITY }
      }
    }
    return bodySensitivity
  }

  // 构造情欲上下文（词条增益由 sumTraits 聚合、欢愉条初始为 vitals 的值）
  private createLustProfile(template: CharacterTemplate, vitals: VitalStats): LustProfile {
    return {
      lustBaseValue: template.lustBaseValue,
      bodySensitivity: this.createDefaultBodySensitivity(),
      traitGains: sumTraits(template.traits),
      pleasureBar: vitals.pleasureBar,
      pleasureBarCap: vitals.pleasureBarCap,
      lustMultiplier: 0
    }
  }

  // 深拷贝词条聚合增益（含两个 Record 表）；旧存档缺失 traitGains 时退回空词条聚合
  private cloneTraitGains(gains: TraitGains): TraitGains {
    if (!gains) {
      return sumTraits([])
    }
    const postureBonuses: Record<string, number> = {}
    for (const k of Object.keys(gains.postureBonuses)) {
      postureBonuses[k] = gains.postureBonuses[k]
    }
    const bodyBonuses: Record<string, number> = {}
    for (const k of Object.keys(gains.bodyBonuses)) {
      bodyBonuses[k] = gains.bodyBonuses[k]
    }
    return {
      kissBonus: gains.kissBonus,
      strokeBonus: gains.strokeBonus,
      postureBonuses,
      bodyBonuses,
      energyBonus: gains.energyBonus,
      staminaBonus: gains.staminaBonus,
      sexBonus: gains.sexBonus
    }
  }

  // ===== 创建实例 =====
  createCharacter(templateId: string): CharacterInstance {
    const template = this.templates.get(templateId)
    if (!template) {
      throw new Error(`Template not found: ${templateId}`)
    }

    const vitals = this.cloneVitals(template.baseVitals)
    const lustProfile = this.createLustProfile(template, vitals)

    const instance: CharacterInstance = {
      id: template.id,
      name: template.name,
      personality: template.personality,
      profession: template.profession,
      traits: [...template.traits],
      lustLevel: template.lustLevel,
      lustLevelCap: template.lustLevelCap,
      lustBaseValue: template.lustBaseValue,
      baseVitals: this.cloneVitals(template.baseVitals),

      instanceId: this.generateInstanceId(),
      currentPhase: 0,
      lustProfile,
      vitals,
      ejacCools: 0
    }

    this.characters.set(instance.instanceId, instance)
    return instance
  }

  /**
   * 深拷贝现有角色为“局内工作副本”，不注册到 characters（一次性，局内使用）。
   * 用于封闭局内状态：局内结算写副本，离开即丢弃，不污染主角对象。
   */
  cloneCharacter(src: CharacterInstance): CharacterInstance {
    const clone: CharacterInstance = {
      id: src.id,
      name: src.name,
      personality: src.personality,
      profession: src.profession,
      traits: [...src.traits],
      lustLevel: src.lustLevel,
      lustLevelCap: src.lustLevelCap,
      lustBaseValue: src.lustBaseValue,
      baseVitals: this.cloneVitals(src.baseVitals),

      instanceId: src.instanceId + '_work',
      currentPhase: src.currentPhase,
      // 深拷贝 lustProfile（含 20 部位敏感度 + 词条聚合增益）
      lustProfile: {
        lustBaseValue: src.lustProfile.lustBaseValue,
        bodySensitivity: this.cloneSensitivity(src.lustProfile.bodySensitivity),
        traitGains: this.cloneTraitGains(src.lustProfile.traitGains),
        pleasureBar: src.lustProfile.pleasureBar,
        pleasureBarCap: src.lustProfile.pleasureBarCap,
        lustMultiplier: src.lustProfile.lustMultiplier
      },
      vitals: this.cloneVitals(src.vitals),
      ejacCools: src.ejacCools
    }
    return clone
  }

  private cloneSensitivity(src: Record<string, BodySensitivity>): Record<string, BodySensitivity> {
    const out: Record<string, BodySensitivity> = {}
    for (const k of Object.keys(src)) {
      out[k] = { base: src[k].base, sync: src[k].sync }
    }
    return out
  }

  // 自定义角色创建
  createCustomCharacter(
    name: string,
    personality: string,
    profession: string,
    traits: string[],
  ): CharacterInstance {
    const template: CharacterTemplate = {
      id: 'custom_' + Date.now(),
      name,
      personality,
      profession,
      traits,
      lustLevel: DEFAULT_LUST_LEVEL,
      lustLevelCap: DEFAULT_LUST_LEVEL_CAP,
      lustBaseValue: this.lustBaseForLevel(DEFAULT_LUST_LEVEL),
      baseVitals: this.createDefaultVitals(),
    }

    this.templates.set(template.id, template)
    return this.createCharacter(template.id)
  }

  // 情欲专精升级（一级一个档位，最高 lustLevelCap）
  upgradeLustLevel(instanceId: string): void {
    const character = this.characters.get(instanceId)
    if (!character) return
    if (character.lustLevel >= character.lustLevelCap) return

    character.lustLevel += 1
    const newBase = this.lustBaseForLevel(character.lustLevel)
    character.lustBaseValue = newBase
    character.lustProfile.lustBaseValue = newBase
    this.characters.set(instanceId, character)
  }

  // ===== 查询 / 更新 =====
  getCharacter(instanceId: string): CharacterInstance | undefined {
    return this.characters.get(instanceId)
  }

  // 更新三状态条（同步 vitals 与 lustProfile.pleasureBar）
  updateVitals(instanceId: string, vitals: Partial<VitalStats>): void {
    const character = this.characters.get(instanceId)
    if (!character) return

    if (vitals.pleasureBar !== undefined) {
      character.vitals.pleasureBar = vitals.pleasureBar
      character.lustProfile.pleasureBar = vitals.pleasureBar
    }
    if (vitals.pleasureBarCap !== undefined) {
      character.vitals.pleasureBarCap = vitals.pleasureBarCap
      character.lustProfile.pleasureBarCap = vitals.pleasureBarCap
    }
    if (vitals.energy !== undefined) character.vitals.energy = vitals.energy
    if (vitals.energyCap !== undefined) character.vitals.energyCap = vitals.energyCap
    if (vitals.stamina !== undefined) character.vitals.stamina = vitals.stamina
    if (vitals.staminaCap !== undefined) character.vitals.staminaCap = vitals.staminaCap

    this.characters.set(instanceId, character)
  }

  generateInstanceId(): string {
    return 'char_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9)
  }

  private cloneVitals(v: VitalStats): VitalStats {
    return {
      pleasureBar: v.pleasureBar,
      pleasureBarCap: v.pleasureBarCap,
      energy: v.energy,
      energyCap: v.energyCap,
      stamina: v.stamina,
      staminaCap: v.staminaCap
    }
  }
}
