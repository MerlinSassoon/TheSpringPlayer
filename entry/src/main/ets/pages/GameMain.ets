// pages/GameMain.ets
// 约会主界面：专注「编排」——拿 session 快照 → 刷 @State → 展示 UI。
// 双主体结算 / 冷却 / 射精等业务逻辑已抽离到 managers/DateSessionManager.ets。
// CommandPanel 不再直接依赖 TameDataManager，所有数据经本页注入、操作经回调上抛。
import { StatusBar } from '../components/gameMainComponents/StatusBar'
import { ScenarioInteractionArea } from '../components/gameMainComponents/ScenarioInteractionArea'
import { CommandPanel } from '../components/gameMainComponents/CommandPanel'
import { DateSessionManager, DateSessionSnapshot } from '../managers/DateSessionManager'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'
import { NovelExporter } from '../utils/NovelExporter'

@Entry
@Component
struct GameMain {
  // ===== 会话管理层（方案A：业务编排收敛到 Manager） =====
  private session: DateSessionManager | null = null
  private characterManager: CharacterManager = CharacterManager.getInstance()
  private hostContext?: Context
  // 确认指令的处理器（由 CommandPanel 在 aboutToAppear 中登记，供确认按钮调用）
  private confirmCommand: () => void = () => {};

  @State textList: string[] = [];
  @State textParagraph: string = ''
  @State commandText: string = ''
  @State LoadedData: boolean = false;

  // ===== UI 状态（仅展示用途，由 session 快照刷新） =====
  // 约会对象
  @State character: CharacterInstance | undefined = undefined
  @State pleasureBar: number = 0
  @State pleasureBarCap: number = 100
  @State lustMultiplier: number = 0
  @State energy: number = 0
  @State energyCap: number = 10
  @State stamina: number = 100
  @State staminaCap: number = 100
  @State ejacCools: number = 0
  // 玩家
  @State playerRef: CharacterInstance | undefined = undefined
  @State playerPleasureBar: number = 0
  @State playerPleasureBarCap: number = 100
  @State playerLustMultiplier: number = 0
  @State playerEnergy: number = 0
  @State playerEnergyCap: number = 10
  @State playerStamina: number = 100
  @State playerStaminaCap: number = 100

  // ===== CommandPanel 数据注入（从 session/数据门面获取一次后注入组件） =====
  @State categoryList: string[] = []
  @State categoryParts: string[][] = []
  @State optionPartsData: Record<string, Record<string, string[]>[]> = {}

  async aboutToAppear() {
    this.hostContext = Runtime.contextOf(this.getUIContext())
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    console.log('[GameMain] 路由参数原始值:', JSON.stringify(params))

    if (this.hostContext) {
      const characterId = params && params['characterId'] ? params['characterId'] : ''
      // 方案A：由 DateSessionManager 统一完成初始化与双主体业务编排
      this.session = await DateSessionManager.create(
        this.hostContext as Context,
        characterId,
        (id: string) => this.characterManager.getCharacter(id)
      )

      // 从 session 取角色引用（用于 UI 展示）
      this.character = this.session.getPartner()
      this.playerRef = this.session.getPlayer()

      // 注入 CommandPanel 所需数据（方案C：数据由父级注入，组件不直接 getInstance）
      const tdm = this.session.getTameDataManager()
      this.categoryList = tdm.getCategoryList()
      this.categoryParts = tdm.getCategoryParts()
      this.optionPartsData = tdm.getOptionPartsData()

      // 用 session 快照刷新全部状态条
      this.applySnapshot(this.session.getSnapshot())
    }

    this.LoadedData = true;
  }

  // 拦截系统返回键：弹出退出确认框（返回 true 阻止 pop 页面栈）
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  // ===== 方案A：统一通过 DateSessionManager 执行指令与结算 =====

  /**
   * 面板确认指令后的统一入口：
   * 由 session.executeCommand 完成双主体结算，再用快照刷新 UI。
   */
  private handleCommandExecute(categoryIndex: number, categoryItem: string, optionParts: string): void {
    if (!this.session) {
      return
    }
    // 通过 TameDataManager/CommandSystem 生成指令（结构化当前状态）
    const tdm = this.session.getTameDataManager()
    // V2 情欲专精：以「指令发出者（玩家）」lustLevel 为降级档（默认 1 兜底）
    const level = this.playerLevel()
    tdm.getCurrentCommand(categoryIndex, categoryItem, optionParts, level)
    const state = tdm.currentCommand

    // 执行双主体结算（业务逻辑在 DateSessionManager 内）
    const snapshot = this.session.executeCommand(state)

    // 用快照刷新 UI
    this.applySnapshot(snapshot)

    // 体力耗尽检查（由页面做 UI 提示）
    if (snapshot.staminaExhausted) {
      this.checkStaminaExit()
    }
  }

  /**
   * 供 CommandPanel 查询某选项是否可派生（方案C：回调上抛，组件不直接依赖 Manager）
   * V2 语义：仅基础可达/合法才 false（置灰）；等级受限经降级派生仍返回 true。
   */
  private handleCanDerive(categoryIndex: number, categoryItem: string, optionParts: string): boolean {
    if (!this.session) {
      return true
    }
    return this.session.getTameDataManager().canDerive(categoryIndex, categoryItem, optionParts, this.playerLevel())
  }

  // V2 情欲专精：读取「指令发出者（玩家）」lustLevel 作为降级档；session/player 缺失时按 1（最低档）兜底。
  private playerLevel(): number {
    const player = this.session ? this.session.getPlayer() : undefined
    return (player && player.lustLevel) ? player.lustLevel : 1
  }

  /**
   * 供 CommandPanel 生成指令文本预览（方案C：回调上抛）
   */
  private handleOrganizeLanguage(categoryIndex: number, characterName: string): string {
    if (!this.session) {
      return ''
    }
    return this.session.getTameDataManager().organizeLanguage(categoryIndex, characterName)
  }

  /**
   * 应用 DateSessionManager 快照到 @State（UI 刷新单一入口）
   */
  private applySnapshot(s: DateSessionSnapshot): void {
    // 约会对象
    this.pleasureBar = s.partnerPleasureBar
    this.pleasureBarCap = s.partnerPleasureBarCap
    this.lustMultiplier = s.partnerLustMultiplier
    this.energy = s.partnerEnergy
    this.energyCap = s.partnerEnergyCap
    this.stamina = s.partnerStamina
    this.staminaCap = s.partnerStaminaCap
    this.ejacCools = s.partnerEjacCools
    // 玩家
    this.playerPleasureBar = s.playerPleasureBar
    this.playerPleasureBarCap = s.playerPleasureBarCap
    this.playerLustMultiplier = s.playerLustMultiplier
    this.playerEnergy = s.playerEnergy
    this.playerEnergyCap = s.playerEnergyCap
    this.playerStamina = s.playerStamina
    this.playerStaminaCap = s.playerStaminaCap
  }

  // 体力耗尽：提示并返回 Hub
  private checkStaminaExit(): void {
    // getUIContext().showAlertDialog 替代已废弃的 AlertDialog.show（API 18 起废弃）
    this.getUIContext().showAlertDialog({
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

  // 中断性交场景、返回 Hub 页面（由 ScenarioInteractionArea 的「离开」按钮触发）
  private returnToHub(): void {
    // 离开前二次确认，避免误触中断性交场景
    this.getUIContext().showAlertDialog({
      title: '离开',
      message: '是否离开本次场景并返回大厅？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确定离开',
        action: () => {
          this.getUIContext().getRouter().back()
        }
      }
    })
  }

  build() {
    Stack() {
      Column() {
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

        // 数据依赖区：仅在数据加载完成后再渲染，避免 CommandPanel 以空数据初始化
        // 导致默认选择失效、指令预览出现 undefined、对话区为空。
        if (this.LoadedData) {
          // 当前指令区域
          this.CurrentCommandArea()
          // 对话显示区域（含右上角确认 / 中止按钮）
          ScenarioInteractionArea({
            textParagraph: this.textParagraph,
            onConfirm: () => { this.confirmCommand() },
            onInterrupt: () => { this.returnToHub() }
          })

          // 玩家状态栏（玩家三状态条：独立于约会对象）
          StatusBar({
            character: this.playerRef,
            role: 'player',
            pleasureBar: this.playerPleasureBar,
            pleasureBarCap: this.playerPleasureBarCap,
            energy: this.playerEnergy,
            energyCap: this.playerEnergyCap,
            stamina: this.playerStamina,
            staminaCap: this.playerStaminaCap
          })

          // 指令面板
          CommandPanel({
            character: this.character,
            ejacCools: this.ejacCools,
              categoryList: this.categoryList,
              categoryParts: this.categoryParts,
              optionPartsData: this.optionPartsData,
            onRegisterConfirm: (handler) => {
              this.confirmCommand = handler
            },
            onConfirm: (textParagraph) => {
              this.textParagraph = textParagraph
              this.textList.push(textParagraph)
              if (textParagraph === '两人一起射精') {
                const ctx = this.hostContext
                if (ctx) {
                  (async () => {
                    await NovelExporter.writeTxt(ctx, ctx.filesDir + '/novel.txt', this.textList)
                  })();
                }
              }
            },
            onChange: (commandText) => { this.commandText = commandText },
            onExecuteCommand: (categoryIndex, categoryItem, optionParts) => {
                this.handleCommandExecute(categoryIndex, categoryItem, optionParts)
              },
              onCanDerive: (categoryIndex, categoryItem, optionParts) => {
                return this.handleCanDerive(categoryIndex, categoryItem, optionParts)
              },
              onOrganizeLanguage: (categoryIndex, characterName) => {
                return this.handleOrganizeLanguage(categoryIndex, characterName)
              }
          })
        }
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
  CurrentCommandArea(){
    Column() {
      Text(this.commandText)
        .fontSize(18)
        .fontColor($r('app.color.Card_text_color_orange'))
        .fontWeight('bold')
        .padding(5)
        .backgroundColor(Color.Transparent)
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
