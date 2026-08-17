// pages/GameMain.ets
import { StatusBar } from '../components/gameMainComponents/StatusBar'
import { CurrentCommandArea } from '../components/gameMainComponents/CurrentCommandArea'
import { ScenarioInteractionArea } from '../components/gameMainComponents/ScenarioInteractionArea'
import { CommandPanel } from '../components/gameMainComponents/CommandPanel'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'

import fs from '@ohos.file.fs';

@Entry
@Component
struct GameMain {
  @State character: CharacterInstance | undefined = undefined
  private characterManager: CharacterManager = CharacterManager.getInstance()
  private hostContext?: Context

  @State textList: string[] = [];
  @State textParagraph: string = ''
  @State commandText: string = ''
  @State LoadedData: boolean = false;

  // 人物三状态条（@State 驱动 StatusBar 实时刷新）
  @State pleasureBar: number = 0
  @State pleasureBarCap: number = 100
  @State lustMultiplier: number = 0
  // 精力 / 体力（本轮仅展示，暂无增减逻辑）
  @State energy: number = 0
  @State energyCap: number = 100
  @State stamina: number = 0
  @State staminaCap: number = 100
  // 玩家三状态条（玩家系统未实现，占位0）
  @State playerPleasureBar: number = 0
  @State playerPleasureBarCap: number = 100
  @State playerEnergy: number = 0
  @State playerEnergyCap: number = 100
  @State playerStamina: number = 0
  @State playerStaminaCap: number = 100

  async aboutToAppear() {
    this.hostContext = this.getUIContext().getHostContext()
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    console.log('[GameMain] 路由参数原始值:', JSON.stringify(params))
    if (params && params['characterId']) {
      const characterId = params['characterId']
      this.character = this.characterManager.getCharacter(characterId)
      console.log('[GameMain] 角色实例获取结果:', this.character ? `成功，角色名: ${this.character.name}` : '失败，未找到角色')
    } else {
      console.warn('[GameMain] 未获取到有效的characterId参数')
    }

    if (!this.character) {
      // 创建默认角色
      this.character = this.characterManager.createCharacter('scholar_001')
    }

    // 初始化三状态条
    if (this.character) {
      const lp = this.character.lustProfile
      this.pleasureBar = lp.pleasureBar
      this.pleasureBarCap = lp.pleasureBarCap
      this.lustMultiplier = lp.lustMultiplier
      this.energy = this.character.vitals.energy
      this.energyCap = this.character.vitals.energyCap
      this.stamina = this.character.vitals.stamina
      this.staminaCap = this.character.vitals.staminaCap
    }

    this.LoadedData = true;
  }

  // 性交内循环：指令产生欢愉值 → 累加欢愉条 → 打满则 lustMultiplier+0.1 并归零。
  // 仅触碰 pleasureBar / lustMultiplier；情欲专精(lustLevel)为全局属性，不受此循环影响。
  handleLustGain(gain: number): void {
    if (!this.character || gain <= 0) {
      return
    }
    const lp = this.character.lustProfile
    const cap = lp.pleasureBarCap
    this.pleasureBar += gain
    if (cap > 0) {
      while (this.pleasureBar >= cap) {
        this.pleasureBar -= cap
        this.lustMultiplier += 0.1
        console.log(`[欢愉] 欢愉条打满！欢愉倍率提升到: ${this.lustMultiplier}`)
      }
    }
    // 同步回角色（lustProfile 与 vitals 保持一致）
    lp.pleasureBar = this.pleasureBar
    lp.pleasureBarCap = this.pleasureBarCap
    lp.lustMultiplier = this.lustMultiplier
    this.character.vitals.pleasureBar = this.pleasureBar
    this.character.vitals.pleasureBarCap = this.pleasureBarCap
  }

  build() {
    Stack() {
      Column() {
        // 玩家状态栏（占位三状态条）
        StatusBar({
          character: this.character,
          role: 'player',
          pleasureBar: this.playerPleasureBar,
          pleasureBarCap: this.playerPleasureBarCap,
          energy: this.playerEnergy,
          energyCap: this.playerEnergyCap,
          stamina: this.playerStamina,
          staminaCap: this.playerStaminaCap
        })

        // 当前指令区域
        CurrentCommandArea({ displayText: this.commandText })
        // 对话显示区域
        ScenarioInteractionArea({ textParagraph: this.textParagraph })

        // 当前人物状态栏（三状态条）
        StatusBar({
          character: this.character,
          role: 'character',
          pleasureBar: this.pleasureBar,
          pleasureBarCap: this.pleasureBarCap,
          energy: this.energy,
          energyCap: this.energyCap,
          stamina: this.stamina,
          staminaCap: this.staminaCap
        })

        // 指令面板
        CommandPanel({
          character: this.character,
          onConfirm: (textParagraph) => {
            this.textParagraph = textParagraph
            this.textList.push(textParagraph)
            if (textParagraph === '两人一起射精') {
              const ctx = this.hostContext
              if (ctx) {
                (async () => {
                  await writeToTxt(ctx, ctx.filesDir + '/novel.txt', this.textList)
                })();
              }
            }
          },
          onChange: (commandText) => { this.commandText = commandText },
          onLustGain: (gain: number) => { this.handleLustGain(gain) }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.Background_color'))

      if (!this.LoadedData) {
        this.LoadingData()
      }
    }
  }

  @Builder
  LoadingData() {
    Column() {
      Text('加载中...') {}
      .fontSize(48)
      .fontColor($r('app.color.Card_text_color_main'))
      .backgroundColor($r('app.color.Background_color'))
    }
  }
}

async function writeToTxt(context: Context, filePath: string, stringList: string[]): Promise<void> {
  try {
    if (!fs.accessSync(context.filesDir)) {
      fs.mkdirSync(context.filesDir, true)
      console.info('创建目录:', context.filesDir)
    }

    const content = stringList.join('\n') + '\n';
    const file = fs.openSync(filePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      const written = fs.writeSync(file.fd, content);
      console.info('写入成功');
      console.info('路径:', filePath);
      console.info('写入字节数:', written);
    } finally {
      fs.closeSync(file);
    }
  } catch (error) {
    console.error('写入失败:', JSON.stringify(error));
  }
}
