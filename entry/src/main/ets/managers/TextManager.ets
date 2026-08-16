// managers/TextManager.ets
import { CharacterInstance } from '../models/Character'
import { CommandTemplate } from '../models/Command'
import common from '@ohos.app.ability.common'
import util from '@ohos.util'

export interface DialogueData {
  id: string
  text: string
  variations: DialogueVariation[]
  conditions: DialogueCondition[]
}

export interface DialogueVariation {
  personalityType: string
  profession: string
  text: string
  traits: string[]
}

export interface DialogueCondition {
  field: string
  operator: string
  value: string
}

export interface ScenarioData {
  id: string
  name: string
  description: string
  effects: ScenarioEffect[]
  variations: ScenarioVariation[]
}

export interface ScenarioEffect {
  type: string
  value: number
  duration: number
}

export interface ScenarioVariation {
  condition: string
  description: string
}

export interface ScenarioSustain{
  type: 'sustain'  // 字面量类型标识
  start: ScenarioPart
  holding: ScenarioPart[]
  end: ScenarioPart
}

export interface ScenarioInstant{
  type: 'instant'  // 字面量类型标识
  start: ScenarioPart
}

export interface ScenarioPart{
  action: string
  body: string
  result: string
}

// 联合类型
export type ScenarioMap = ScenarioSustain | ScenarioInstant



export class TextManager {
  dialogues: Map<string, DialogueData> = new Map()
  scenarios: Map<string, ScenarioData> = new Map()
  scenarios_2: Record<string, ScenarioMap> = {}
  private dialogueCache: Map<string, string> = new Map()
  private context: common.UIAbilityContext | null = null

  constructor(context: common.UIAbilityContext) {
    this.context = context
    this.loadTextData()
  }

  // 加载JSON数据
  async loadTextData(): Promise<void> {
    if (!this.context) {
      console.error('Context not available')
      return
    }
    console.log('context:', this.context)  // 看是不是 undefined
    console.log('resourceManager:', this.context.resourceManager)
    try {
      // 通过 Context 获取资源管理器
      const resMgr = this.context.resourceManager

      // 读取文件
      const scenariosBuffer: Uint8Array = await resMgr.getRawFileContent('scenarios.json')
      // 转换为字符串
      const scenariosJson = this.arrayBufferToString(scenariosBuffer)

      // 解析JSON数据（可选，如果不需要commandsJson可以注释掉）
      // this.parseCommands(JSON.parse(commandsJson))
      console.log('dialoguesJson 前100字符:', scenariosJson.substring(0, 100))
      console.log('dialogues数据类型:', Array.isArray(JSON.parse(scenariosJson)), typeof JSON.parse(scenariosJson))
      console.log('dialogues数据:', JSON.stringify(JSON.parse(scenariosJson)).substring(0, 200))

      this.scenarios_2 = JSON.parse(scenariosJson)
      console.log(typeof this.scenarios_2)
      let tests: ScenarioSustain | ScenarioInstant | undefined = this.scenarios_2["火车便当（主动）你亲吻鼻子到耳廓"]
      console.log(typeof tests)
      console.log(tests?.start?.action)
      console.info('Text data loaded successfully')
    } catch (err) {
      // 详细错误日志
      console.error('========== 内容导入失败 ==========');
      console.error('错误信息:', err.message);
      console.error('错误名称:', err.name);
      console.error('错误堆栈:', err.stack);
    }
  }

  // 辅助方法：将 ArrayBuffer 转换为字符串
  private arrayBufferToString(buffer: Uint8Array): string {
    try {
      const textDecoder = new util.TextDecoder()
      const uint8Array = new Uint8Array(buffer)
      // 使用 decodeToString 方法
      return textDecoder.decodeToString(uint8Array)
    } catch (error) {
      console.error('Failed to convert ArrayBuffer to string:', error)
      return ''
    }
  }

  parseDialogues(data: DialogueData[]): void {
    for (const item of data) {
      this.dialogues.set(item.id, item)
    }
  }

  parseScenarios(data: ScenarioData[]): void {
    for (const item of data) {
      this.scenarios.set(item.id, item)
    }
  }

  // 获取对话文本
  async getDialogue(
    character: CharacterInstance,
    command: CommandTemplate,
    isSafe: boolean
  ): Promise<string> {
    const cacheKey = `${character.instanceId}_${command.id}_${isSafe}`

    // 检查缓存
    if (this.dialogueCache.has(cacheKey)) {
      const cachedDialogue = this.dialogueCache.get(cacheKey)!
      if (cachedDialogue) {
        return cachedDialogue
      }
    }

    // 寻找匹配的对话
    const suitableDialogues = this.findSuitableDialogues(character, command)
    if (suitableDialogues.length === 0) {
      console.log(`[TextManager: 141] dialogue == ${suitableDialogues.length}`)
      return this.getDefaultDialogue()
    }

    // 选择最合适的对话
    const selected = this.selectBestDialogue(
      suitableDialogues,
      character,
      command,
      isSafe
    )
    console.log(`[TextManager: 151] dialogue == ${selected}`)
    // 缓存选择结果
    this.dialogueCache.set(cacheKey, selected)
    return selected
  }

  findSuitableDialogues(
    character: CharacterInstance,
    command: CommandTemplate
  ): DialogueData[] {
    const suitable: DialogueData[] = []

    let count = 0
    for (const dialogue of this.dialogues.values()) {
      console.log(`[TextManager: 165] 对话库内部循环次数：${count++}`)
      if (this.checkDialogueConditions(dialogue, character, command)) {
        suitable.push(dialogue)
        console.log(`[TextManager: 167] suitable.length == ${suitable.length}`)
      }
    }

    return suitable
  }

  checkDialogueConditions(
    dialogue: DialogueData,
    character: CharacterInstance,
    command: CommandTemplate
  ): boolean {
    // 第一步：检查对话的conditions条件
    // 没有条件 = 通过
    if (!dialogue.conditions || dialogue.conditions.length === 0) {
      return true
    }

    let count = 0
    // 所有条件都满足才通过（AND关系）
    for (const condition of dialogue.conditions) {
      console.log(`[TextManager: 189] 对话内conditions循环次数：${count++}`)
      if (!this.evaluateCondition(condition, character, command)) {
        console.log(`[TextManager: 191] condition.field == ${condition.field}`)
        return false
      }
    }
    return true
  }

  // 评估单个条件
  evaluateCondition(
    condition: DialogueCondition,
    character: CharacterInstance,
    command: CommandTemplate,
  ): boolean {
    const fieldValue = this.getFieldValue(condition.field, character, command)
    console.log(`[TextManager: 201] condition.field == ${condition.field}`)
    console.log(`[TextManager: 202] fieldValue == ${fieldValue}`)
    if (fieldValue === undefined || fieldValue === null) {
      return false
    }

    switch (condition.operator) {
      case 'eq':  // 等于
        return fieldValue === condition.value

      case 'neq':  // 不等于
        return fieldValue !== condition.value

      case 'gt':  // 大于
        return Number(fieldValue) > Number(condition.value)

      case 'gte':  // 大于等于
        return Number(fieldValue) >= Number(condition.value)

      case 'lt':  // 小于
        return Number(fieldValue) < Number(condition.value)

      case 'lte':  // 小于等于
        return Number(fieldValue) <= Number(condition.value)

      case 'in':  // 包含（用于数组匹配）
        if (Array.isArray(fieldValue)) {
          const values = condition.value.split(',').map(v => v.trim())
          return values.some(v => fieldValue.includes(v))
        }
        return condition.value.split(',').map(v => v.trim()).includes(String(fieldValue))

      case 'nin':  // 不包含
        if (Array.isArray(fieldValue)) {
          const values = condition.value.split(',').map(v => v.trim())
          return !values.some(v => fieldValue.includes(v))
        }
        return !condition.value.split(',').map(v => v.trim()).includes(String(fieldValue))

      case 'contains':  // 字符串包含
        return String(fieldValue).includes(condition.value)

      case 'startswith':  // 以...开头
        return String(fieldValue).startsWith(condition.value)

      case 'endswith':  // 以...结尾
        return String(fieldValue).endsWith(condition.value)

      default:
        console.warn(`Unknown operator: ${condition.operator}`)
        return true
    }
  }

  // 获取字段值
  private getFieldValue(
    field: string,
    character: CharacterInstance,
    command: CommandTemplate,
  ): string | number | boolean | string[] | undefined {
    switch (field) {
      // 角色相关字段
      case 'personality':
        return character.basePersonality

      case 'profession':
        return character.profession

      case 'traits':
        return character.traits

      case 'selfTitle':
        return character.selfTitle

      case 'speechPattern':
        return character.speechPattern

      // 指令种类
      case 'command_id':
        return command.id

      // 角色数值字段
      case 'energy':
        return character.currentStats.energy

      case 'mentalState':
        return character.currentStats.mentalState

      case 'obedience':
        return character.currentStats.obedience

      case 'fatigue':
        return character.currentStats.fatigue

      case 'trust':
        return character.currentStats.trust

      case 'fear':
        return character.currentStats.fear

      // 角色阶段
      case 'phase':
        return character.currentPhase

      // 对话状态
      case 'cooperationLevel':
        return character.dialogueState.cooperationLevel

      case 'fearLevel':
        return character.dialogueState.fearLevel

      case 'personalityShift':
        return character.dialogueState.personalityShift

      case 'currentEmotion':
        return character.dialogueState.currentEmotion

      // 抗性字段
      case 'physicalResistance':
        return character.resistances.physicalResistance

      case 'mentalResistance':
        return character.resistances.mentalResistance

      case 'emotionalResistance':
        return character.resistances.emotionalResistance

      case 'professionResistance':
        return character.resistances.professionResistance

      default:
        console.warn(`Unknown field: ${field}`)
        return undefined
    }
  }

  // 选择最佳对话文本
  selectBestDialogue(
    dialogues: DialogueData[],
    character: CharacterInstance,
    command: CommandTemplate,
    isSafe: boolean
  ): string {
    let bestText: string = dialogues[0].text
    let bestScore: number = -1
    console.log(`[TextManager: 343] dialogue == ${bestText}`)
    // 获取角色属性
    const characterProfession: string = this.getFieldValue('profession', character, command) as string
    const characterPersonality: string = this.getFieldValue('personality', character, command) as string
    const characterTraits: string[] = (this.getFieldValue('traits', character, command) as string[]) || []

    for (const dialogue of dialogues) {
      // 没有变体，只用默认text评分
      if (!dialogue.variations || dialogue.variations.length === 0) {
        const defaultScore = isSafe ? 1.5 : 1
        if (defaultScore > bestScore) {
          bestScore = defaultScore
          bestText = dialogue.text
        }
        continue
      }

      // 遍历变体找最佳匹配
      for (const variation of dialogue.variations) {
        let score: number = 0

        // 职业匹配
        if (variation.profession === characterProfession) {
          score += 3
        } else {
          score += 1
        }

        // 性格匹配
        if (variation.personalityType === characterPersonality) {
          score += 2
        } else {
          score += 0.5
        }

        // 词条匹配
        if (variation.traits && variation.traits.length > 0) {
          for (const trait of variation.traits) {
            if (characterTraits.includes(trait)) {
              score += 1
            }
          }
        }

        // 安全状态加分
        if (isSafe) {
          score += 0.5
        }

        // 更新最佳
        if (score > bestScore) {
          bestScore = score
          bestText = variation.text
        }
      }

      // 检查默认text是否更好
      const defaultScore = isSafe ? 1.5 : 1
      if (defaultScore > bestScore) {
        bestScore = defaultScore
        bestText = dialogue.text
      }
    }
    console.log(`[TextManager: 406] dialogue == ${bestText}`)
    return bestText
  }

  // 获取场景描述
  async getScenario(
    category: string,
    categoryItem: string,
    optionParts: string,
    lastCommand: string
  ): Promise<string> {
    if (optionParts === '拔出'){ // 操干 停止 拔出
      return '拔出'
    } else if (optionParts === '射精'){ // 操干 停止 射精
      return '射精'
    }

    const regex = /^(?:(?<subjectMain_1>.+?)（(?<subjectBracket_1>.+?)）(?:到(?<subjectMain_2>.+?)（(?<subjectBracket_2>.+?)）)?)?(?:(?:(?:你))?(?<action>亲吻|爱抚)(?<targetA>.+?)(?:到(?<targetB>.+))?$)?/
    let result: RegExpExecArray | null = regex.exec(lastCommand)
    if (!result) {
      console.log('[RegExpExecArray 448]解析失败')
      return "[RegExpExecArray]解析失败"
    }
    let groups = result.groups
    /*console.log(`[RegExpExecArray 454]subjectMain_1:${groups?.subjectMain_1}\n subjectBracket_1: ${groups?.subjectBracket_1}\n
    subjectMain_2: ${groups?.subjectMain_2}\n subjectBracket_2: ${groups?.subjectBracket_2}\n
    action: ${groups?.action}\n targetA: ${groups?.targetA}\n targetB: ${groups?.targetB}`)

    console.log(`[RegExpExecArray 458]category: ${category}\ncategoryItem: ${categoryItem}\noptionParts:${optionParts}`)*/

    let newCommand = ''
    switch(category){
      case '操干':
        if (!groups?.subjectMain_1) { // 亲吻C | 亲吻C到D | 爱抚C | 爱抚C到D -> 体位
          if (!groups?.action){ // 空 -> 体位
            newCommand = `${optionParts}（${categoryItem}）`
          } else {
            newCommand = `${optionParts}（${categoryItem}）`
          }
        } else {  // 体位 | 体位你亲吻C | 体位你亲吻C到D | 体位你爱抚C | 体位你爱抚C到D | 体位A到体位B
          if (!groups?.subjectMain_2) { // 体位 | 体位你亲吻C | 体位你亲吻C到D | 体位你爱抚C | 体位你爱抚C到D -> 体位到optionParts
            newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）到${optionParts}（${categoryItem}）`
          } else {  // 体位A到体位B -> 体位B到optionParts
            newCommand = `${groups?.subjectMain_2}（${groups?.subjectBracket_2}）到${optionParts}（${categoryItem}）`
          }
          if (!this.scenarios_2[newCommand]){  // 库里有则用，无则体位optionParts
            newCommand = `${optionParts}（${categoryItem}）`
          }
        }
        break
      case '亲吻':
      case '爱抚':
        if (!groups?.action){  // 体位 | 体位A到体位B
          if (!groups?.subjectMain_2){  // 体位A -> 体位A你亲吻optionParts
            if (!groups?.subjectMain_1){  //
              newCommand = `${category}${optionParts}`
            } else {
              newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${optionParts}`
            }
          } else {  // 体位A到体位B -> 体位B你亲吻optionParts
            newCommand = `${groups?.subjectMain_2}（${groups?.subjectBracket_2}）你${category}${optionParts}`
          }
        } else { // 体位你亲吻C | 体位你亲吻C到D | 亲吻C | 亲吻C到D | 体位你爱抚C | 体位你爱抚C到D | 爱抚C | 爱抚C到D
          if (groups?.action === category){  // 体位你亲吻C | 体位你亲吻C到D | 亲吻C | 亲吻C到D
            if (!groups?.subjectMain_1){  // 亲吻C | 亲吻C到D
              if (!groups?.targetB){  // 亲吻C -> 亲吻C到optionParts
                newCommand = `${category}${groups?.targetA}到${optionParts}`
              } else {  // 亲吻C到D -> 亲吻D到optionParts
                newCommand = `${category}${groups?.targetB}到${optionParts}`
              }
              if (!this.scenarios_2[newCommand]){  // 库里有则用，无则亲吻optionParts
                newCommand = `${category}${optionParts}`
              }
            } else {  // 体位你亲吻C | 体位你亲吻C到D
              if (!groups?.targetB){  // 体位你亲吻C -> 亲吻C到optionParts
                newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${groups?.targetA}到${optionParts}`
              } else {  // 体位你亲吻C到D -> 亲吻D到optionParts
                newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${groups?.targetB}到${optionParts}`
              }
              if (!this.scenarios_2[newCommand]){  // 库里有则用，无则亲吻optionParts
                console.log(`[RegExpExecArray 512 指令错误]  newCommand: ${newCommand}`)
                newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${optionParts}`
              }
            }
          } else {  // 体位你爱抚C | 体位你爱抚C到D | 爱抚C | 爱抚C到D
            if (!groups?.subjectMain_1){  // 爱抚C | 爱抚C到D -> 亲吻optionParts
              newCommand = `${category}${optionParts}`
            } else {  // 体位你爱抚C | 体位你爱抚C到D -> 体位你亲吻optionParts
              newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${optionParts}`
            }
          }
        }
        break
      default:
        newCommand = '非法指令'
    }

    if (!this.scenarios_2[newCommand]){
      console.log(`[RegExpExecArray 531 非法指令] newCommand: ${newCommand}`)
    }
    return newCommand
  }

  checkScenarioMatch(
    scenario: ScenarioData,
    command: CommandTemplate,
    implementer: string
  ): boolean {
    // 检查场景匹配度
    return scenario.id.includes(command.category)
  }

  getScenarioVariation(
    scenario: ScenarioData,
    character: CharacterInstance
  ): ScenarioData {
    // 寻找最佳场景变体
    for (const variation of scenario.variations) {
      if (this.evaluateVariationCondition(variation.condition, character)) {
        return {
          id: scenario.id,
          name: scenario.name,
          description: variation.description,
          effects: scenario.effects, // 如果不需要修改，直接引用
          variations: scenario.variations // 如果不需要修改，直接引用
        }
      }
    }
    return scenario
  }

  evaluateVariationCondition(
    condition: string,
    character: CharacterInstance
  ): boolean {
    // 评估变体条件
    return true // 简化处理
  }

  getDefaultDialogue(): string {
    return "..."
  }

  getDefaultScenario(): ScenarioData {
    return {
      id: 'default',
      name: "默认场景",
      description: '标准的拷问场景',
      effects: [],
      variations: []
    }
  }
}