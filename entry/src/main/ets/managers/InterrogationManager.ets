// managers/InterrogationManager.ets
import { CharacterInstance, ActiveCommand } from '../models/Character'
import { CommandTemplate, CommandResult, CommandCategory, ModifierType } from '../models/Command'
import { ValueCalculator } from './ValueCalculator'
import { TextManager } from './TextManager'
import common from '@ohos.app.ability.common'

export class InterrogationManager {
  private character: CharacterInstance
  private activeCommands: ActiveCommand[] = []
  textManager: TextManager
  private commandTemplates: Map<string, CommandTemplate> = new Map<string, CommandTemplate>()

  constructor(character: CharacterInstance, context: common.UIAbilityContext) {
    this.character = character
    this.textManager = new TextManager(context)
    this.commandTemplates = new Map<string, CommandTemplate>()
    this.initializeCommands()
  }

  private initializeCommands(): void {
    const commands: CommandTemplate[] = [
      {
        id: 'fatigue_interrogation',
        name: '疲劳审讯',
        category: CommandCategory.PHYSICAL,
        baseEnergyIncrease: 15,
        baseMentalDamage: 5,
        durationRounds: 3,
        requiredStats: {
          minEnergy: 0,
          maxFatigue: 80
        },
        modifiers: [
          {
            type: ModifierType.EXPERIENCE,
            value: 0.1,
            condition: 'default'
          }
        ],
        parentCommand: undefined,
        childCommands: []
      },
      {
        id: 'sleep_deprivation',
        name: '剥夺睡眠',
        category: CommandCategory.PHYSICAL,
        baseEnergyIncrease: 20,
        baseMentalDamage: 8,
        durationRounds: 5,
        requiredStats: {
          minEnergy: 10,
          maxFatigue: 70
        },
        modifiers: [
          {
            type: ModifierType.EXPERIENCE,
            value: 0.15,
            condition: 'default'
          }
        ],
        parentCommand: 'fatigue_interrogation',
        childCommands: []
      },
      {
        id: 'psychological_pressure',
        name: '心理施压',
        category: CommandCategory.PSYCHOLOGICAL,
        baseEnergyIncrease: 12,
        baseMentalDamage: 10,
        durationRounds: 2,
        requiredStats: {
          minMentalState: 30
        },
        modifiers: [
          {
            type: ModifierType.TECHNIQUE,
            value: 0.2,
            condition: 'skilled'
          },
          {
            type: ModifierType.INERTIA,
            value: 0.1,
            condition: 'resistant'
          }
        ],
        parentCommand: undefined,
        childCommands: ['emotional_manipulation']
      },
      {
        id: 'emotional_manipulation',
        name: '情感操控',
        category: CommandCategory.PSYCHOLOGICAL,
        baseEnergyIncrease: 18,
        baseMentalDamage: 15,
        durationRounds: 3,
        requiredStats: {
          minMentalState: 20,
          minEnergy: 20
        },
        modifiers: [
          {
            type: ModifierType.TECHNIQUE,
            value: 0.25,
            condition: 'master'
          }
        ],
        parentCommand: 'psychological_pressure',
        childCommands: []
      },
      {
        id: 'environment_control',
        name: '环境控制',
        category: CommandCategory.ENVIRONMENTAL,
        baseEnergyIncrease: 10,
        baseMentalDamage: 3,
        durationRounds: 4,
        requiredStats: {},
        modifiers: [
          {
            type: ModifierType.EXPERIENCE,
            value: 0.08,
            condition: 'default'
          }
        ],
        parentCommand: undefined,
        childCommands: ['temperature_control', 'lighting_control']
      },
      {
        id: 'temperature_control',
        name: '温度控制',
        category: CommandCategory.ENVIRONMENTAL,
        baseEnergyIncrease: 12,
        baseMentalDamage: 4,
        durationRounds: 3,
        requiredStats: {
          minEnergy: 15
        },
        modifiers: [
          {
            type: ModifierType.EXPERIENCE,
            value: 0.1,
            condition: 'default'
          }
        ],
        parentCommand: 'environment_control',
        childCommands: []
      },
      {
        id: 'lighting_control',
        name: '光照控制',
        category: CommandCategory.ENVIRONMENTAL,
        baseEnergyIncrease: 11,
        baseMentalDamage: 3,
        durationRounds: 3,
        requiredStats: {
          minEnergy: 10
        },
        modifiers: [
          {
            type: ModifierType.EXPERIENCE,
            value: 0.09,
            condition: 'default'
          }
        ],
        parentCommand: 'environment_control',
        childCommands: []
      },
      {
        id: 'gentle_conversation',
        name: '温和对话',
        category: CommandCategory.SOCIAL,
        baseEnergyIncrease: 8,
        baseMentalDamage: 1,
        durationRounds: 1,
        requiredStats: {
          maxFatigue: 80
        },
        modifiers: [
          {
            type: ModifierType.TECHNIQUE,
            value: 0.15,
            condition: 'charismatic'
          }
        ],
        parentCommand: undefined,
        childCommands: ['friendly_approach']
      },
      {
        id: 'friendly_approach',
        name: '友善接触',
        category: CommandCategory.SOCIAL,
        baseEnergyIncrease: 6,
        baseMentalDamage: 0,
        durationRounds: 2,
        requiredStats: {
          minEnergy: 30
        },
        modifiers: [
          {
            type: ModifierType.TECHNIQUE,
            value: 0.2,
            condition: 'empathetic'
          }
        ],
        parentCommand: 'gentle_conversation',
        childCommands: []
      },
      {
        id: 'direct_confrontation',
        name: '直接质问',
        category: CommandCategory.SPECIAL,
        baseEnergyIncrease: 25,
        baseMentalDamage: 20,
        durationRounds: 1,
        requiredStats: {
          minMentalState: 50
        },
        modifiers: [
          {
            type: ModifierType.TECHNIQUE,
            value: 0.3,
            condition: 'decisive'
          }
        ],
        parentCommand: undefined,
        childCommands: []
      }
    ]

    for (const command of commands) {
      this.commandTemplates.set(command.id, command)
    }
  }


  // 执行拷问指令
  async executeCommand(
    commandTemplate: CommandTemplate,
    implementer: string // 实施主体
  ): Promise<CommandResult> {
    // 检查指令是否可用
    if (!this.canExecuteCommand(commandTemplate)) {
      return {
        success: false,
        energyChange: 0,
        mentalDamage: 0,
        obedienceChange: 0,
        dialogue: 'error_command_unavailable',
        scenarioId: 'error_scenario',
        sideEffects: ['指令不可用']
      }
    }

    // 计算数值变化
    const energyIncrease = ValueCalculator.calculateEnergyIncrease(
      commandTemplate,
      this.character
    )
    const safetyThreshold = ValueCalculator.calculateSafetyThreshold(
      commandTemplate,
      this.character
    )
    const isSafe = ValueCalculator.checkSafety(
      energyIncrease,
      safetyThreshold,
      this.character
    )

    // 应用指令效果
    const newCommand: ActiveCommand = {
      commandId: commandTemplate.id,
      remainingRounds: commandTemplate.durationRounds,
      startTime: Date.now(),
      multiplier: 1.0
    }

    this.activeCommands.push(newCommand)

    // 更新角色状态
    this.character.currentStats.energy += energyIncrease
    if (!isSafe) {
      const mentalDamage = commandTemplate.baseMentalDamage *
        (1 + Math.random() * 0.5)
      this.character.currentStats.mentalState -= mentalDamage
    }

    // 获取对话和场景
    const dialogue = await this.textManager.getDialogue(
      this.character,
      commandTemplate,
      isSafe
    )

    const scenario = await this.textManager.getScenario(
      implementer,
      implementer,
      implementer,
      implementer
    )

    const result: CommandResult = {
      success: true,
      energyChange: energyIncrease,
      mentalDamage: isSafe ? 0 : commandTemplate.baseMentalDamage,
      obedienceChange: this.calculateObedienceChange(energyIncrease),
      dialogue: dialogue,
      scenarioId: scenario,
      sideEffects: this.calculateSideEffects(commandTemplate, isSafe)
    }

    // 记录拷问历史
    this.character.interrogationHistory.push({
      commandId: commandTemplate.id,
      timestamp: Date.now(),
      result: result,
      dialogue: dialogue
    })

    // 检查阶段变化
    this.checkPhaseTransition()

    return result
  }

  // 检查指令是否可执行
  canExecuteCommand(command: CommandTemplate): boolean {
    // 检查精力值要求
    if (command.requiredStats.minEnergy &&
      this.character.currentStats.energy < command.requiredStats.minEnergy) {
      return false
    }

    // 检查心智状态
    if (command.requiredStats.minMentalState &&
      this.character.currentStats.mentalState < command.requiredStats.minMentalState) {
      return false
    }

    // 检查疲劳度
    if (command.requiredStats.maxFatigue &&
      this.character.currentStats.fatigue > command.requiredStats.maxFatigue) {
      return false
    }

    return true
  }

  // 更新活跃指令
  updateActiveCommands(): void {
    this.activeCommands = this.activeCommands.filter(cmd => {
      cmd.remainingRounds--
      return cmd.remainingRounds > 0
    })
  }

  // 计算服从度变化
  calculateObedienceChange(energyIncrease: number): number {
    const mentalState = this.character.currentStats.mentalState
    const baseChange = energyIncrease * 0.1

    // 心智状态影响
    if (mentalState < 30) {
      return baseChange * 2 // 心智脆弱时服从度提升更快
    }

    return baseChange
  }

  // 计算副作用
  calculateSideEffects(
    command: CommandTemplate,
    isSafe: boolean
  ): string[] {
    const effects: string[] = []

    if (!isSafe) {
      effects.push('心智体受损')
      if (this.character.currentStats.mentalState < 20) {
        effects.push('濒临崩溃')
      }
    }

    // 检查特殊效果
    if (command.category === 'psychological' && Math.random() > 0.7) {
      effects.push('心理创伤')
    }

    return effects
  }

  // 检查阶段转换
  checkPhaseTransition(): void {
    const energy = this.character.currentStats.energy
    const oldPhase = this.character.currentPhase

    if (energy > 80) {
      this.character.currentPhase = 3
    } else if (energy > 50) {
      this.character.currentPhase = 2
    } else if (energy > 20) {
      this.character.currentPhase = 1
    } else {
      this.character.currentPhase = 0
    }

    if (oldPhase !== this.character.currentPhase) {
      this.onPhaseChange(oldPhase, this.character.currentPhase)
    }
  }

  // 阶段变化处理
  onPhaseChange(oldPhase: number, newPhase: number): void {
    if (newPhase > oldPhase) {
      // 角色更加服从
      this.character.dialogueState.cooperationLevel += 0.2
      this.character.dialogueState.fearLevel += 0.1
    }
  }

  // 组合指令效果
  getCombinedEffects(): Map<string, number> {
    const effects = new Map<string, number>()

    for (const cmd of this.activeCommands) {
      const template = this.getCommandTemplate(cmd.commandId)
      if (template) {
        for (const modifier of template.modifiers) {
          const current = effects.get(modifier.type) || 0
          effects.set(modifier.type, current + modifier.value)
        }
      }
    }

    return effects
  }

  // 获取指令模板
  getCommandTemplate(commandId: string): CommandTemplate | undefined {
    return this.commandTemplates.get(commandId)
  }

  // 获取活跃指令
  getActiveCommands(): ActiveCommand[] {
    return this.activeCommands
  }

  // 获取场景文本
  getScenarioText(scenarioId: string): string {
    // 从TextManager获取场景文本
    return `场景描述: ${scenarioId}`
  }

  getCharacter(): CharacterInstance {
    return this.character
  }
}