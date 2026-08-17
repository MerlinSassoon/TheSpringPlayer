// managers/CharacterManager.ets
import { CharacterInstance, CharacterTemplate, CharacterStats, ResistanceStats, LustProfile, BodySensitivity } from '../models/Character'

export class CharacterManager {
  private static instance: CharacterManager
  private characters: Map<string, CharacterInstance> = new Map()
  private templates: Map<string, CharacterTemplate> = new Map()

  static getInstance(): CharacterManager {
    if (!CharacterManager.instance) {       // 第一次调用：没有实例
      CharacterManager.instance = new CharacterManager()  // 创建一个，存到静态属性
    }
    return CharacterManager.instance        // 之后调用：直接返回已存在的那个
  }

  constructor() {
    this.initializeTemplates()
  }

  // 初始化角色模板
  initializeTemplates(): void {
    // 从JSON加载模板
    const templates: CharacterTemplate[] = [
      {
        id: 'scholar_001',
        name: "竹青",
        basePersonality: '清冷禁欲',
        selfTitle: '在下',
        speechPattern: '严谨学术',
        profession: '教令院学者',
        traits: ['知识渊博', '理性分析', '肌肉爱好者'],
        baseStats: this.createDefaultStats(),
        resistances: {
          physicalResistance: 0.3,
          mentalResistance: 0.8,
          emotionalResistance: 0.6,
          professionResistance: 0.9,
          traitResistance: 0.4
        }
      },
      {
        id: 'secretary_001',
        name: "月影",
        basePersonality: '清冷禁欲',
        selfTitle: '我',
        speechPattern: '简洁干练',
        profession: '月海亭秘书',
        traits: ['高效率', '完美主义', '擦枪走火'],
        baseStats: this.createDefaultStats(),
        resistances: {
          physicalResistance: 0.4,
          mentalResistance: 0.7,
          emotionalResistance: 0.5,
          professionResistance: 0.8,
          traitResistance: 0.5
        }
      }
    ]

    for (const template of templates) {
      this.templates.set(template.id, template as CharacterTemplate)
    }
  }

  createDefaultStats(customStats?: CharacterStats): CharacterStats {
    return customStats ? customStats : {
      energy: 0,
      obedience: 0,
      mentalState: 100,
      fatigue: 0,
      trust: 50,
      fear: 0
    }
  }

  // 默认人物数值系统（情欲专精/部位敏感度/词条增伤/欢愉条）。占位固定值，后续由人物/词条系统接管。
  createDefaultLustProfile(customSensitivity?: Record<string, BodySensitivity>): LustProfile {
    // 20 个目标部位（删除"发丝"后凑整）
    const parts: string[] = [
      '乳粒', '卵蛋', '后穴', '嘴唇', '小腿', '手指', '手臂', '耳廓',
      '背脊', '胸肌', '脖颈', '脚掌', '脚趾', '脚踝', '脸颊', '腹肌',
      '臀部', '额头', '鸡巴', '鼻梁'
    ]
    const bodySensitivity: Record<string, BodySensitivity> = {}
    // 满足"体力"20部位
    for (const part of parts) {
      if (customSensitivity && customSensitivity[part]) {
        bodySensitivity[part] = {
          base: customSensitivity[part].base,
          sync: customSensitivity[part].sync,
        };
      } else {
        bodySensitivity[part] = { base: 0.05, sync: 0.05 };
      }
    }

    return {
      lustBaseValue: 10,               // 情欲专精基础数值（占位）
      bodySensitivity: bodySensitivity,
      traitCommandBonus: 0.03,         // 指令类词条增伤（占位）
      traitBodyBonus: 0.03,            // 部位类词条增伤（占位）
      pleasureBar: 0,                  // 欢愉条当前值
      pleasureBarCap: 100,             // 欢愉条上限
      lustMultiplier: 0                // 当前欢愉倍率（初始0）
    }
  }


  // 创建角色实例
  createCharacter(
    templateId: string,
  ): CharacterInstance {
    const template = this.templates.get(templateId)
    if (!template) {
      throw new Error(`Template not found: ${templateId}`)
    }

    const instance: CharacterInstance = {
      id: template.id,
      name: template.name,
      basePersonality: template.basePersonality,
      selfTitle: template.selfTitle,
      speechPattern: template.speechPattern,
      profession: template.profession,
      traits: [...template.traits], // 数组展开是允许的，创建副本
      baseStats: {
        // 手动复制 stats 属性
        energy: template.baseStats.energy,
        obedience: template.baseStats.obedience,
        mentalState: template.baseStats.mentalState,
        fatigue: template.baseStats.fatigue,
        trust: template.baseStats.trust,
        fear: template.baseStats.fear,
      },
      resistances: {
        physicalResistance: template.resistances.physicalResistance,
        mentalResistance: template.resistances.mentalResistance,
        emotionalResistance: template.resistances.emotionalResistance,
        professionResistance: template.resistances.professionResistance,
        traitResistance: template.resistances.traitResistance,
      },

      instanceId: this.generateInstanceId(),
      currentStats: {
        // 手动复制 stats 属性
        energy: template.baseStats.energy,
        obedience: template.baseStats.obedience,
        mentalState: template.baseStats.mentalState,
        fatigue: template.baseStats.fatigue,
        trust: template.baseStats.trust,
        fear: template.baseStats.fear,
      },
      interrogationHistory: [],
      currentPhase: 0,
      dialogueState: {
        fearLevel: 0,
        cooperationLevel: 0,
        personalityShift: 0,
        currentEmotion: 'neutral'
      },
      activeCommands: [],
      lustProfile: this.createDefaultLustProfile(),
    }

    this.characters.set(instance.instanceId, instance)
    return instance
  }

  // 自定义角色创建
  createCustomCharacter(
    name: string,
    basePersonality: string,
    selfTitle: string,
    speechPattern: string,
    profession: string,
    traits: string[],
    customStats?: CharacterStats
  ): CharacterInstance {
    const template: CharacterTemplate = {
      id: 'custom_' + Date.now(),
      name,
      basePersonality,
      selfTitle,
      speechPattern,
      profession,
      traits,
      baseStats: this.createDefaultStats(customStats),
      resistances: this.calculateResistances(profession, traits)
    }

    this.templates.set(template.id, template)
    return this.createCharacter(template.id)
  }

  // 计算抗性
  calculateResistances(
    profession: string,
    traits: string[]
  ): ResistanceStats {
    const baseResistance: ResistanceStats = {
      physicalResistance: 0.3,
      mentalResistance: 0.5,
      emotionalResistance: 0.4,
      professionResistance: 0.6,
      traitResistance: 0.3
    }

    // 职业加成
    const professionBonuses: Record<string, Partial<ResistanceStats>> = {
      '骑士': { physicalResistance: 0.5 },
      '教令院学者': { mentalResistance: 0.3 },
      '月海亭秘书': { traitResistance: 0.2 },
      '艺术家': { emotionalResistance: 0.3 },
      '商人': { professionResistance: 0.2 },
      '医生': { mentalResistance: 0.2 }
    }

    const bonus = professionBonuses[profession]

    if (bonus !== undefined) {
      if (bonus.physicalResistance !== undefined) {
        baseResistance.physicalResistance += bonus.physicalResistance
      }
      if (bonus.mentalResistance !== undefined) {
        baseResistance.mentalResistance += bonus.mentalResistance
      }
      if (bonus.emotionalResistance !== undefined) {
        baseResistance.emotionalResistance += bonus.emotionalResistance
      }
      if (bonus.professionResistance !== undefined) {
        baseResistance.professionResistance += bonus.professionResistance
      }
    }

    // 词条加成
    for (const trait of traits) {
      if (trait.includes('坚韧')) {
        baseResistance.physicalResistance += 0.1
      }
      if (trait.includes('精神强韧')) {
        baseResistance.mentalResistance += 0.1
      }
      if (trait.includes('情感丰富')) {
        baseResistance.emotionalResistance += 0.1
      }
    }

    return baseResistance
  }

  // 获取角色
  getCharacter(instanceId: string): CharacterInstance | undefined {
    return this.characters.get(instanceId)
  }

  // 更新角色状态
  updateCharacterStats(
    instanceId: string,
    stats: Partial<CharacterStats>
  ): void {
    const character = this.characters.get(instanceId)
    if (character) {
      // 手动逐个更新属性
      if (stats.energy !== undefined) {
        character.currentStats.energy = stats.energy
      }
      if (stats.obedience !== undefined) {
        character.currentStats.obedience = stats.obedience
      }
      if (stats.mentalState !== undefined) {
        character.currentStats.mentalState = stats.mentalState
      }
      if (stats.fatigue !== undefined) {
        character.currentStats.fatigue = stats.fatigue
      }
      if (stats.trust !== undefined) {
        character.currentStats.trust = stats.trust
      }
      if (stats.fear !== undefined) {
        character.currentStats.fear = stats.fear
      }

      this.characters.set(instanceId, character)
    }
  }

  // 检查角色状态
  checkCharacterStatus(character: CharacterInstance): string {
    if (character.currentStats.mentalState <= 0) {
      return 'death'
    }
    if (character.currentStats.energy >= 100) {
      return 'complete_obedience'
    }
    if (character.currentStats.mentalState < 20) {
      return 'critical_mental'
    }
    return 'normal'
  }

  generateInstanceId(): string {
    return 'char_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9)
  }
}