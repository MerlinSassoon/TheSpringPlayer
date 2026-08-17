// pages/GameMain.ets
import { StatusBar } from '../components/gameMainComponents/StatusBar'
import { CurrentCommandArea } from '../components/gameMainComponents/CurrentCommandArea'
import { ScenarioInteractionArea } from '../components/gameMainComponents/ScenarioInteractionArea'
import { CommandPanel } from '../components/gameMainComponents/CommandPanel'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance, LustProfile } from '../models/Character'
import { TameDataManager } from '../managers/TameDataManager'
import { EJAC_COOL_DURATION } from '../managers/CommandSystem'

import fs from '@ohos.file.fs';

@Entry
@Component
struct GameMain {
  @State character: CharacterInstance | undefined = undefined
  private characterManager: CharacterManager = CharacterManager.getInstance()
  private tameDataManager: TameDataManager | null = null
  private hostContext?: Context
  private lastCommand: string = ''

  @State textList: string[] = [];
  @State textParagraph: string = ''
  @State commandText: string = ''
  @State LoadedData: boolean = false;

  // 人物三状态条（@State 驱动 StatusBar 实时刷新）
  @State pleasureBar: number = 0
  @State pleasureBarCap: number = 100
  @State lustMultiplier: number = 0
  // 精力 / 体力（体力随体位指令/射精扣除）
  @State energy: number = 0
  @State energyCap: number = 10
  @State stamina: number = 100
  @State staminaCap: number = 100
  @State ejacCools: number = 0
  // 玩家三状态条（玩家系统未实现，占位0）
  @State playerPleasureBar: number = 0
  @State playerPleasureBarCap: number = 100
  @State playerEnergy: number = 0
  @State playerEnergyCap: number = 100
  @State playerStamina: number = 0
  @State playerStaminaCap: number = 100

  async aboutToAppear() {
    this.hostContext = this.getUIContext().getHostContext()
    if (this.hostContext) {
      this.tameDataManager = await TameDataManager.getInstance(this.hostContext as Context)
      // 每局开始重置指令状态，避免跨页面残留
      this.tameDataManager.resetCommandState()
    }
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    console.log('[GameMain] 路由参数原始值:', JSON.stringify(params))
    let src: CharacterInstance | undefined = undefined
    if (params && params['characterId']) {
      const characterId = params['characterId']
      src = this.characterManager.getCharacter(characterId)
      console.log('[GameMain] 角色实例获取结果:', src ? `成功，角色名: ${src.name}` : '失败，未找到角色')
    } else {
      console.warn('[GameMain] 未获取到有效的characterId参数')
    }

    if (!src) {
      // 创建默认角色
      src = this.characterManager.createCharacter('scholar_001')
    }

    // 封闭局内状态：复制一份“局内工作副本”，局内结算写副本，离开即丢弃，不影响主角对象
    this.character = this.characterManager.cloneCharacter(src)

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
      this.ejacCools = this.character.ejacCools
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

  // 精力值结算：每次指令累加精力值（上限 energyCap）。打满→射精：额外扣体力、精力归零、进入体位冷却
  handleEnergyGain(gain: number): void {
    if (!this.character || gain <= 0) {
      return
    }
    this.energy += gain
    if (this.energy >= this.energyCap) {
      this.energy = 0
      this.character.vitals.energy = 0
      this.handleEjac()
    } else {
      this.character.vitals.energy = this.energy
    }
    console.log(`[精力] 精力值 +${gain} → ${this.energy}/${this.energyCap}`)
  }

  // 构造当前结算用的 LustProfile 快照（以 GameMain 的最新 lustMultiplier 为准）
  private effProfile(): LustProfile {
    const lp = this.character ? this.character.lustProfile : undefined
    return {
      lustBaseValue: lp ? lp.lustBaseValue : 10,
      bodySensitivity: lp ? lp.bodySensitivity : {},
      traitCommandBonus: lp ? lp.traitCommandBonus : 0,
      traitBodyBonus: lp ? lp.traitBodyBonus : 0,
      pleasureBar: lp ? lp.pleasureBar : 0,
      pleasureBarCap: lp ? lp.pleasureBarCap : 100,
      lustMultiplier: this.lustMultiplier
    }
  }

  // 每次指令统一结算：体位扣体力、冷却递减、体力耗尽退出
  private handleStatsSettle(cmd: string): void {
    if (!this.character || !this.tameDataManager) {
      return
    }
    this.lastCommand = cmd
    const isPosture = this.tameDataManager.isPostureCommand(cmd)
    // 记录指令开始时的冷却（决定本次体位是否被允许）
    const wasPostureAllowed = this.character.ejacCools <= 0
    // 冷却递减（每确认一条指令减 1）
    if (this.character.ejacCools > 0) {
      this.character.ejacCools -= 1
      if (this.character.ejacCools < 0) {
        this.character.ejacCools = 0
      }
    }
    this.ejacCools = this.character.ejacCools
    // 体位指令扣体力（非冷却期才扣除；冷却期体位已被 UI 置灰，这里是防御）
    if (isPosture && wasPostureAllowed) {
      const cost = this.tameDataManager.calculateStaminaCostByPosture(cmd, this.effProfile())
      this.handleStaminaDeduct(cost, '体位')
    }
    this.checkStaminaExit()
  }

  // 射精：额外扣体力 + 进入 5 条体位冷却
  private handleEjac(): void {
    if (!this.character || !this.tameDataManager) {
      return
    }
    const cost = this.tameDataManager.calculateEjacStaminaCost(this.lastCommand || '', this.effProfile())
    this.handleStaminaDeduct(cost, '射精')
    this.character.ejacCools = EJAC_COOL_DURATION
    this.ejacCools = EJAC_COOL_DURATION
    console.log(`[射精] 触发！额外扣除体力 → 进入 ${EJAC_COOL_DURATION} 条体位冷却`)
    this.checkStaminaExit()
  }

  // 扣除体力（封底到 0）
  private handleStaminaDeduct(cost: number, label: string): void {
    if (!this.character) {
      return
    }
    this.stamina -= cost
    if (this.stamina < 0) {
      this.stamina = 0
    }
    this.character.vitals.stamina = this.stamina
    console.log(`[体力] ${label} -${cost.toFixed(2)} → ${this.stamina.toFixed(2)}/${this.staminaCap}`)
  }

  // 体力耗尽：提示并返回 Hub
  private checkStaminaExit(): void {
    if (this.character && this.stamina <= 0) {
      AlertDialog.show({
        title: '体力耗尽',
        message: '约会对象的体力已耗尽，本次性交结束。',
        autoCancel: false,
        alignment: DialogAlignment.Center,
        confirm: {
          value: '返回大厅',
          action: () => {
            this.getUIContext().getRouter().back()
          }
        }
      })
    }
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
          lustMultiplier: this.lustMultiplier,
          ejacCools: this.ejacCools,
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
          onLustGain: (gain: number) => { this.handleLustGain(gain) },
          onEnergyGain: (gain: number) => { this.handleEnergyGain(gain) },
          onStatsSettle: (cmd: string) => { this.handleStatsSettle(cmd) }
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
