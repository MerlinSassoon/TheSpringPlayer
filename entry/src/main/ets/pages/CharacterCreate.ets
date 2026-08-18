// pages/CharacterCreate.ets
import { CharacterManager } from '../managers/CharacterManager'
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterInstance } from '../models/Character'
import { SaveManager } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'
import { MAX_TRAIT_COUNT } from '../configs/GameConfig'
import { getAllTraits } from '../configs/TraitConfig'
import { TraitDefinitionManager } from '../managers/TraitDefinitionManager'

@Entry
@Component
struct CharacterCreate {
  @State personName: string = ''
  @State selectedPersonality: string = ''
  @State selectedProfession: string = ''
  @State selectedTraits: string[] = []
  @State customTraits: string = ''
  @State characterPreview: string = ''
  // 三网格折叠态：默认显示两行，超两行才显示下拉展开按钮
  @State personalityExpanded: boolean = false
  @State professionExpanded: boolean = false
  @State traitExpanded: boolean = false
  // 创建模式：'player'（创建玩家）| 'date'（创建约会对象）
  private createMode: string = 'player'
  // 网格默认折叠行数
  private readonly maxCollapsedRows: number = 2
  private readonly gridCols: number = 3

  private characterManager: CharacterManager = CharacterManager.getInstance()
  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  async aboutToAppear(): Promise<void> {
    const router = this.getUIContext().getRouter()
    const params = router.getParams() as Record<string, string>
    if (params && params['mode']) {
      this.createMode = params['mode']
    }
    // 载入词条定义（含用户覆盖），刷新可选词条
    try {
      const ctx = Runtime.contextOf(this.getUIContext())
      const mgr = await TraitDefinitionManager.getInstance(ctx)
      this.traitOptions = getAllTraits().map(t => t.name)
    } catch (e) {
      console.error('[CharacterCreate] 载入词条定义失败:', e)
      this.traitOptions = getAllTraits().map(t => t.name)
    }
    // 模式标题提示
    console.log(`[CharacterCreate] 创建模式: ${this.createMode}`)
  }

  // 从新建词条等页返回时刷新可选词条
  onPageShow(): void {
    this.traitOptions = getAllTraits().map(t => t.name)
  }

  // 拦截系统返回键：弹出退出确认框（返回 true 阻止 pop 页面栈）
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  // 性格大类选项
  private personalityOptions: string[] = [
    '清冷禁欲',
    '热情开朗',
    '懦弱胆小',
    '坚韧不屈',
    '狡猾多变',
    '理性冷静',
    '感性冲动',
    '傲慢自负'
  ]

  // 职业选项
  private professionOptions: string[] = [
    '教令院学者',
    '月海亭秘书',
    '骑士',
    '商人',
    '艺术家',
    '医生',
    '军人',
    '教师'
  ]

  // 词条选项（工作注册表：默认 + 用户新增/编辑的词条名；@State 使返回时随 onPageShow 刷新）
  @State traitOptions: string[] = []

  build() {
    Column() {
      // 标题
      Text(this.createMode == 'player' ? '捏塑你的形象' : '捕获异度旅客')
        .fontSize(24)
        .fontColor($r('app.color.Card_text_color_main'))
        .fontWeight(FontWeight.Bold)
        .padding({ top: 20, bottom: 10 })

      // 角色预览
      this.buildCharacterPreview()

      Scroll() {
        Column() {
          // 姓名
          this.buildPersonNameInput()

          // 性格选择
          this.buildPersonalitySelector()

          // 职业选择
          this.buildProfessionSelector()

          // 词条选择
          this.buildTraitSelector()
        }
        .width('100%')
        .padding(15)
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)

      // 创建按钮
      Button(this.createMode === 'player' ? "捏塑完成" : "确认捕获")
        .width('80%')
        .height(50)
        .fontSize(18)
        .fontColor($r('app.color.Card_text_color_main'))
        .backgroundColor($r('app.color.Card_text_color_orange'))
        .margin({ bottom: 20 })
        .onClick(() => {
          this.createCharacter()
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }

  @Builder
  buildCharacterPreview() {
    Column() {
      Text(this.personName ? this.personName : '竹青')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_main'))
      Text(this.getCharacterPreview())
        .fontSize(14)
        .fontColor($r('app.color.Card_text_color_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth({ bottom: 2 })
    .padding(10)
    .margin({ bottom: 5 })
  }

  @Builder
  buildPersonNameInput() {
    Column() {
      Text('姓名')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_orange'))
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 10 })

      TextInput({ placeholder: '例如：竹青，月影...', text: this.personName })
        .width('100%')
        .height(40)
        .backgroundColor($r('app.color.Card_secondary_color'))
        .fontColor($r('app.color.Card_text_color_main'))
        .placeholderColor($r('app.color.Card_shadow_color'))
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth(1)
        .onChange((value: string) => {
          this.personName = value
          this.updatePreview()
        })
    }
    .width('100%')
    .margin({ bottom: 15 })
  }

  @Builder
  buildPersonalitySelector() {
    Column() {
      Row(){
        Text('性格')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_orange'))
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 10 })

        Row(){
          // 折叠/展开下拉按钮（仅内容超两行时显示）
          if (this.needCollapse(this.personalityOptions)) {
            Button(this.personalityExpanded ? '收起 ▲' : '展开 ▼')
              .fontSize(12)
              .fontColor($r('app.color.Card_text_color_secondary'))
              .stateEffect(false)
              .backgroundColor(Color.Transparent)
              .padding({ bottom: 15, right: 15 })
              .onClick(() => {
                this.personalityExpanded = !this.personalityExpanded
              })
          }
        }
        .position({x: '100%', y: 0 })
        .translate({x: '-100%', y: 0})
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      Grid() {
        ForEach(this.visibleOptions(this.personalityOptions, this.personalityExpanded), (personality: string) => {
          GridItem() {
            Button(personality)
              .width('100%')
              .height(30)
              .fontSize(13)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(this.selectedPersonality === personality ? 2 : 0.8)
              .fontColor($r('app.color.Card_text_color_main'))
              .borderRadius(6)
              .onClick(() => {
                this.selectedPersonality = personality
                this.updatePreview()
              })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')
      .margin({ bottom: 15 })
    }
  }

  @Builder
  buildProfessionSelector() {
    Column() {
      Row(){
        Text('职业')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_orange'))
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 10 })

        Row(){
          // 折叠/展开下拉按钮（仅内容超两行时显示）
          if (this.needCollapse(this.professionOptions)) {
            Button(this.professionExpanded ? '收起 ▲' : '展开 ▼')
              .fontSize(12)
              .fontColor($r('app.color.Card_text_color_secondary'))
              .stateEffect(false)
              .backgroundColor(Color.Transparent)
              .padding({ bottom: 15, right: 15 })
              .onClick(() => {
                this.professionExpanded = !this.professionExpanded
              })
          }
        }
        .position({x: '100%', y: 0 })
        .translate({x: '-100%', y: 0})
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      Grid() {
        ForEach(this.visibleOptions(this.professionOptions, this.professionExpanded), (profession: string) => {
          GridItem() {
            Button(profession)
              .width('100%')
              .height(30)
              .fontSize(13)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(this.selectedProfession === profession ? 2 : 0.8)
              .fontColor($r('app.color.Card_text_color_main'))
              .borderRadius(6)
              .onClick(() => {
                this.selectedProfession = profession
                this.updatePreview()
              })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')
      .margin({ bottom: 15 })
    }
  }

  @Builder
  buildTraitSelector() {
    Column() {
      Row(){
        Text('词条')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_orange'))
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 10 })

        Row(){
          // 词条折叠/展开下拉按钮（词条超过两行时显示）
          if (this.needCollapse(this.traitOptions)) {
            Button(this.traitExpanded ? '收起 ▲' : '展开 ▼')
              .fontSize(12)
              .fontColor($r('app.color.Card_text_color_secondary'))
              .stateEffect(false)
              .backgroundColor(Color.Transparent)
              .padding({ bottom: 15, right: 15})
              .onClick(() => {
                this.traitExpanded = !this.traitExpanded
              })
          }
        }
        .position({ x: '100%', y: 0 })
        .translate({ x: '-100%', y: 0 })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      Grid() {
        ForEach(this.visibleOptions(this.traitOptions, this.traitExpanded), (trait: string) => {
          GridItem() {
            Button(trait)
              .width('100%')
              .height(35)
              .fontSize(13)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(this.selectedTraits.includes(trait) ? 2 : 0.8)
              .fontColor($r('app.color.Card_text_color_main'))
              .borderRadius(6)
              .onClick(() => {
                this.toggleTrait(trait)
                this.updatePreview()
              })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')

      // 自定义词条输入
      Row({ space : 15}) {
        TextInput({ placeholder: '添加自定义词条...' })
          .layoutWeight(1)
          .height(35)
          .backgroundColor($r('app.color.Card_secondary_color'))
          .fontColor($r('app.color.Card_text_color_main'))
          .placeholderColor($r('app.color.Card_shadow_color'))
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth(1)
          .onChange((value: string) => {
            this.customTraits = value
          })

        Button('添加')
          .width(60)
          .height(35)
          .fontSize(12)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor($r('app.color.Card_text_color_orange'))
          .onClick(() => {
            if (this.customTraits && this.customTraits.trim()) {
              this.tryAddCustomTrait(this.customTraits.trim())
            }
          })
      }
      .width('100%')
      .margin({ top: 10, bottom: 15 })

      // 新建词条（定义数值与维度）→ 编辑词条界面 create 模式
      Button('添加新词条（定义数值与维度）')
        .width('100%')
        .height(38)
        .fontSize(13)
        .fontColor($r('app.color.Card_text_color_main'))
        .backgroundColor($r('app.color.Card_base_color'))
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth(1)
        .borderRadius(8)
        .onClick(() => {
          this.getUIContext().getRouter().pushUrl({ url: 'pages/TraitEditor', params: { mode: 'create' } })
            .catch((err: Error) => {
              console.error('[CharacterCreate] 跳转新建词条失败:', err.message)
            })
        })
    }
  }

  // 添加自定义词条：达上限时提示并拒绝
  private tryAddCustomTrait(trait: string): void {
    if (this.selectedTraits.length >= MAX_TRAIT_COUNT) {
      this.getUIContext().getPromptAction().showToast({ message: `词条已满（最多 ${MAX_TRAIT_COUNT} 个），请先移除再添加`, duration: 2000 })
      return
    }
    if (this.selectedTraits.indexOf(trait) > -1) {
      this.getUIContext().getPromptAction().showToast({ message: '该词条已存在', duration: 1500 })
      return
    }
    this.selectedTraits.push(trait)
    this.customTraits = ''
    this.updatePreview()
  }

  toggleTrait(trait: string): void {
    const index = this.selectedTraits.indexOf(trait)
    if (index > -1) {
      // 已选中 → 移除
      this.selectedTraits.splice(index, 1)
    } else {
      // 未选中 → 达上限时拒绝
      if (this.selectedTraits.length >= MAX_TRAIT_COUNT) {
        this.getUIContext().getPromptAction().showToast({ message: `词条已满（最多 ${MAX_TRAIT_COUNT} 个），请先取消一个再选`, duration: 2000 })
        return
      }
      this.selectedTraits.push(trait)
    }
  }

  // 折叠显示时的最大项数（行数 × 列数）
  private collapsedCount(): number {
    return this.maxCollapsedRows * this.gridCols
  }

  // 根据折叠态返回可见选项：内容超过两行时默认只显示前 collapsedCount 项
  private visibleOptions(options: string[], expanded: boolean): string[] {
    if (expanded || options.length <= this.collapsedCount()) {
      return options
    }
    return options.slice(0, this.collapsedCount())
  }

  // 是否需要显示下拉展开按钮（内容超过两行才需要）
  private needCollapse(options: string[]): boolean {
    return options.length > this.collapsedCount()
  }

  getCharacterPreview(): string {
    const personality = this.selectedPersonality || '性格'
    const profession = this.selectedProfession || '职业'
    return `${personality} | ${profession}`
  }

  updatePreview(): void {
    this.characterPreview = this.getCharacterPreview()
  }

  createCharacter(): void {
    if (!this.selectedPersonality || !this.selectedProfession) {
      this.getUIContext().showAlertDialog({
        title: '提示',
        message: '请至少选择性格和职业',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        confirm: {
          value: '确定',
          action: () => {}
        }
      })
      return
    }

    try {
      const character = this.characterManager.createCustomCharacter(
        this.personName || "竹青",
        this.selectedPersonality,
        this.selectedProfession,
        this.selectedTraits
      )

      if (this.createMode === 'date') {
        // 创建约会对象：存为当前约会对象，返回大厅（立绘点亮）
        this.gameStateManager.setCurrentCharacter(character)
        this.getUIContext().getRouter().back()
      } else {
        // 创建玩家：存为玩家，自动建立初始进度存档，进入大厅/Hub
        this.gameStateManager.setPlayer(character)
        // 玩家总数上限拦截：最多 3 名玩家，超限则不建立新档也不进入大厅
        this.createInitialSave(character).then((ok: boolean) => {
          if (ok) {
            this.getUIContext().getRouter().pushUrl({ url: 'pages/GameHub' })
          } else {
            this.getUIContext().showAlertDialog({
              title: '无法创建',
              message: '最多只能创建 3 名玩家，已达到上限。',
              autoCancel: true,
              alignment: DialogAlignment.Center,
              confirm: {
                value: '确定',
                action: () => {}
              }
            })
          }
        })
      }
    } catch (error) {
      console.error('Character creation failed:', error)
      this.getUIContext().showAlertDialog({
        title: '错误',
        message: '角色创建失败，请重试',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        confirm: {
          value: '确定',
          action: () => {}
        }
      })
    }
  }

  // 创建玩家后自动建立初始进度存档（dateList 初始为空，后续在游戏中逐步追加旅客）
  // @returns true=建档成功；false=被上限拦截（如已达 3 名玩家上限）
  private async createInitialSave(player: CharacterInstance): Promise<boolean> {
    try {
      const ctx = Runtime.contextOf(this.getUIContext())
      const sm = await SaveManager.getInstance(ctx)
      const slot: SaveSlot = {
        slotId: sm.generateSlotId(),
        playerName: player.name,
        createdAt: Date.now(),
        updatedAt: Date.now(),
        player,
        dateList: []
      }
      const ok = await sm.saveSlot(slot)
      console.log(`[存档] 为玩家 ${player.name} 建立初始进度存档: ${ok}`)
      return ok
    } catch (e) {
      console.error('[存档] 创建初始进度失败:', e)
      return false
    }
  }
}