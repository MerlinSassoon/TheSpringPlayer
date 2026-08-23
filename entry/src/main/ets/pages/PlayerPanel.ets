// pages/PlayerPanel.ets
// 个人页面（仿微信个人页风格）。
// 复用为：玩家面板 / 旅客面板，通过路由参数 mode 区分。
//   player   —— 展示玩家(GameState.player)，含“设置”按钮
//   traveler —— 展示当前约会对象(GameState.currentCharacter)，无设置按钮
// 展示信息：姓名、三状态条(欢愉/精力/体力)、性格、职业、词条。
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterInstance } from '../models/Character'
import { AppExit } from '../utils/AppExit'
import { EditModeManager } from '../managers/EditModeManager'
import { SaveManager } from '../managers/SaveManager'
import { Runtime } from '../utils/Runtime'
import { Toast } from '../utils/Toast'
import { cleanCharacterTraits } from '../managers/TraitResolver'
import { getTraitByName } from '../configs/TraitConfig'
import {
  pageTitleModifier,
  returnButtonModifier,
  createButtonModifier,
  sectionLabelModifier,
  toggleButtonModifier,
  normalButtonModifier,
  littleButtonModifier,
} from '../styles/CharacterCreateStyles'

@Entry
@Component
struct PlayerPanel {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private editModeManager: EditModeManager = EditModeManager.getInstance()
  private saveManager: SaveManager | null = null

  // 模式：玩家面板 or 旅客面板
  @State mode: string = 'player'
  @State character: CharacterInstance | null = null

  // 三状态条（从 character 读取；由 @State character 驱动刷新）
  // 设置展开栏位
  @State settingsOpen: boolean = false
  @State editMode: boolean = false
  @State musicOn: boolean = true
  @State sfxOn: boolean = true
  // 词条网格折叠态：默认两行，超两行才显示展开按钮
  @State traitsExpanded: boolean = false
  private readonly gridCols: number = 3
  private readonly maxCollapsedRows: number = 2

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['mode']) {
      this.mode = params['mode']
    }
    // 编辑态从共享单例读取：玩家页开启后，旅客页约见时读到同一状态
    this.editMode = this.editModeManager.isEnabled()
    this.loadCharacter()
  }

  // 从词条编辑等页返回时强制刷新（先置空再填充，触发 @State 重渲染）
  onPageShow(): void {
    this.character = null
    this.editMode = this.editModeManager.isEnabled()
    this.loadCharacter()
  }

  // 拦截系统返回键：弹出退出确认框（返回 true 阻止 pop 页面栈）
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  private loadCharacter(): void {
    if (this.mode === 'traveler') {
      // 旅客面板：展示当前选中的约会对象
      const cur = this.gameStateManager.getState().currentCharacter
      // 用正式对象展示（只读）
      this.character = cur
    } else {
      // 玩家面板：展示玩家；无则提示需先创建
      const player = this.gameStateManager.getPlayer()
      this.character = player
    }
  }

  private getDisplayName(): string {
    if (this.character) {
      return this.character.name
    }
    return this.mode === 'traveler' ? '未选择旅客' : '未创建玩家'
  }

  private getLustLevelText(): string {
    return this.character ? `情欲专精 LV${this.character.lustLevel}` : ''
  }

  private async initSave(): Promise<void> {
    if (!this.saveManager) {
      const ctx = Runtime.contextOf(this.getUIContext())
      this.saveManager = await SaveManager.getInstance(ctx)
    }
  }

  // ===== 清理非法词条（全局）=====
  // 扫描内存 GameState(player + 约会对象列表) 与所有持久化存档，移除不在当前词条
  // 注册表中的非法词条名（旧词条更新后被抛弃 -> 清理掉），并保持 lustProfile.traits 同步。
  private async cleanInvalidTraits(): Promise<void> {
    let total = 0
    const seen = new Set<string>()

    // 清理内存 GameState
    const player = this.gameStateManager.getPlayer()
    if (player && !seen.has(player.instanceId)) {
      seen.add(player.instanceId)
      total += cleanCharacterTraits(player)
    }
    const dateList = this.gameStateManager.getDateList()
    for (const c of dateList) {
      if (!seen.has(c.instanceId)) {
        seen.add(c.instanceId)
        total += cleanCharacterTraits(c)
      }
    }

    // 清理持久化存档
    let slotsCleaned = 0
    try {
      await this.initSave()
      if (this.saveManager) {
        const slots = await this.saveManager.getSlots()
        for (const s of slots) {
          let dirty = false
          if (s.player) {
            const before = cleanCharacterTraits(s.player)
            if (before > 0) {
              dirty = true
              total += before
            }
          }
          for (const c of s.dateList) {
            const before = cleanCharacterTraits(c)
            if (before > 0) {
              dirty = true
              total += before
            }
          }
          if (dirty) {
            await this.saveManager.saveSlot(s)
            slotsCleaned++
          }
        }
      }
    } catch (e) {
      console.error('[PlayerPanel] 清理存档词条失败:', e)
    }

    const msg = total > 0
      ? `已清理 ${total} 个非法词条（内存+${slotsCleaned} 个存档）`
      : '未发现非法词条'
    Toast.show(this.getUIContext(), { message: msg, duration: 2500 })
    console.log(`[PlayerPanel] 清理完成: ${msg}`)
  }

  // ===== 双击词条卡片：进入词条详情页（只读预览）=====
  private openTraitView(trait: string): void {
    const def = getTraitByName(trait)
    const id = def ? def.id : trait
    this.getUIContext().getRouter().pushUrl({ url: 'pages/TraitViewPage', params: { id } })
      .catch((err: Error) => {
        console.error('[PlayerPanel] 跳转词条详情失败:', err.message)
      })
  }

  build() {
    Column() {
      // 顶部标题栏
      Text(this.mode === 'player' ? '个人资料' : '旅客资料')
        .attributeModifier(pageTitleModifier())
        .width('100%')
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth({ bottom: 2 })
        .padding({ left: 15, top: 20, bottom: 10 })

      Button('返回')
        .attributeModifier(returnButtonModifier())
        .onClick(() => {
          this.getUIContext().getRouter().back()
        })

      // 主体内容区（可滚动；占满可用高度，设置/底部贴底）
      Scroll() {
        if (this.character) {
          Column() {
            this.buildCharacterInfo()
            // 属性：性格/职业/词条
            this.buildAttributes()

            Column(){
              // 敏感度展示（常态展示，玩家/旅客均显示）：只读查看当前角色部位敏感度有效值
              Row() {
                Text('敏感度展示')
                  .fontSize(16)
                  .fontColor($r('app.color.Card_text_color_main'))
                Blank()
                Text('›')
                  .fontSize(14)
                  .fontColor($r('app.color.Card_text_color_secondary'))
              }
              .width('100%')
              .height(44)
              .padding({ left: 16, right: 16 })
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth({ top: 1 })
              .onClick(() => {
                const mode = this.mode === 'traveler' ? 'traveler' : 'player'
                this.getUIContext().getRouter().pushUrl({ url: 'pages/BodySensitivityDisplay', params: { mode } })
                  .catch((err: Error) => {
                    console.error('[PlayerPanel] 跳转部位敏感度展示失败:', err.message)
                  })
              })

              // 编辑模式下的编辑操作区（仅编辑状态展示）：
              // 敏感度编辑（玩家/旅客均显示）+ 挂载词条（玩家/旅客均显示）+ 编辑词条（仅玩家显示）
              if (this.editMode) {
                // 挂载词条 → 挂载已定义词条到当前角色（玩家/旅客）
                Row() {
                  Text('词条挂载')
                    .fontSize(16)
                    .fontColor($r('app.color.Card_text_color_main'))
                  Blank()
                  Text('›')
                    .fontSize(14)
                    .fontColor($r('app.color.Card_text_color_secondary'))
                }
                .width('100%')
                .height(44)
                .padding({ left: 16, right: 16 })
                .backgroundColor($r('app.color.Card_base_color'))
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth({ top: 1 })
                .onClick(() => {
                  const mode = this.mode === 'traveler' ? 'traveler' : 'player'
                  this.getUIContext().getRouter().pushUrl({ url: 'pages/TraitMount', params: { mode } })
                    .catch((err: Error) => {
                      console.error('[PlayerPanel] 跳转挂载词条失败:', err.message)
                    })
                })
              }

            }
            .width('100%')
          }
          .width('100%')
        } else {
          // 空态
          Column({ space: 8 }) {
            Text('暂无数据')
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_secondary'))
            Text('请先在“开始游戏”中创建玩家')
              .fontSize(13)
              .fontColor($r('app.color.Card_text_color_secondary'))
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      // 设置（仅玩家面板显示；置于底部）
      if (this.mode === 'player') {
        if (this.editMode) {
          // 清理非法词条 → 扫描内存与存档，移除不在当前词条注册表中的非法词条
          // （原「词条编辑」入口经重构迁移至此，编辑/新建词条改走词条详情页 TraitViewPage / TraitMount）
          Row() {
            Text('清理非法词条')
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_main'))
            Blank()
            Text('›')
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_secondary'))
          }
          .width('100%')
          .height(44)
          .padding({ left: 16, right: 16 })
          .backgroundColor($r('app.color.Card_base_color'))
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth({ top: 1 })
          .onClick(() => {
            this.cleanInvalidTraits().then(() => {
            })
          })
        }
        this.buildSaveEntrance()
        this.buildSettingsArea()
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.Background_color'))
  }

  // 顶部个人卡片：姓名 / 头像占位
  @Builder
  buildCharacterInfo() {
    Row({ space: 18 }) {
      // 头像占位
      Column()
        .width(56)
        .height(56)
        .borderRadius(28)
        .backgroundColor($r('app.color.Card_border_color'))
      Column({ space: 4 }) {
        Text(this.getDisplayName())
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_main'))
        Text(this.getLustLevelText())
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth({ bottom: 2 })
    .margin({ bottom: 15 })
  }

  // 属性块：性格 / 职业 / 词条
  @Builder
  buildAttributes() {
    Column({ space: 12 }) {
      Row() {
        Text('性格')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
        Blank()
        Text(this.character ? this.character.personality : '-')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      Row() {
        Text('职业')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
        Blank()
        Text(this.character ? this.character.profession : '-')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 词条另起一行：标签行（右侧透明展开按钮）+ 可折叠网格
      Column({ space: 8 }) {
        Text('词条')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))

        // 折叠/展开下拉按钮（内容超两行才显示）
        if (this.needTraitsCollapse()) {
          Button(this.traitsExpanded ? '收起 ▲' : '展开 ▼')
            .attributeModifier(toggleButtonModifier())
            .onClick(() => {
              this.traitsExpanded = !this.traitsExpanded
            })
        }

        if (this.character && this.character.traits.length > 0) {
          this.buildTraitsGrid()
        } else {
          Row() {
            Text('-')
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_secondary'))
          }
          .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, bottom: 12 })
    }
    .width('100%')
  }

  // 词条网格：圆角矩形包裹，默认两行，超两行显示展开按钮。
  // 每个词条卡片仅响应「双击」→ 进入该词条详情页（只读预览），单击不触发任何操作。
  @Builder
  buildTraitsGrid() {
    Column() {
      Grid() {
        ForEach(this.visibleTraits(), (trait: string) => {
          GridItem() {
            Button(trait)
              .attributeModifier(normalButtonModifier())
              .gesture(
                TapGesture({ count: 2 })
                  .onAction(() => {
                    this.openTraitView(trait)
                  })
              )
          }
        }, (trait: string) => trait)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')
    }
    .width('100%')
  }

  private needTraitsCollapse(): boolean {
    return this.character ? this.character.traits.length > this.collapsedTraitCount() : false
  }

  private collapsedTraitCount(): number {
    return this.maxCollapsedRows * this.gridCols
  }

  private visibleTraits(): string[] {
    if (!this.character) {
      return []
    }
    const ts = this.character.traits
    if (this.traitsExpanded || ts.length <= this.collapsedTraitCount()) {
      return ts
    }
    return ts.slice(0, this.collapsedTraitCount())
  }

  // 存档区块（仅玩家面板）：加载存档 + 新建进度
  @Builder
  buildSaveEntrance() {
    Column() {
      // 加载存档 → 存档选择界面
      Row() {
        Text('存档管理')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
        Blank()
        Text('›')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .height(44)
      .backgroundColor($r('app.color.Card_base_color'))
      .borderColor($r('app.color.Card_border_color'))
      .borderWidth({ top: 1 })
      .onClick(() => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/SaveSlotSelect' })
          .catch((err: Error) => {
            console.error('[PlayerPanel] 跳转存档选择失败:', err.message)
          })
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.Card_base_color'))
  }

  // 设置区：点击展开/收拢设置栏位（仅玩家面板）
  @Builder
  buildSettingsArea() {
    Column() {
      // 设置入口按钮
      Row() {
        Text('设置')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
        Blank()
        Text(this.settingsOpen ? '收起' : '展开')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .height(44)
      .onClick(() => {
        this.settingsOpen = !this.settingsOpen
      })

      // 展开的栏位
      if (this.settingsOpen) {
        Column({ space: 8 }) {
          // 编辑状态
          Row() {
            Text('编辑状态')
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.editMode })
              .onChange((v: boolean) => {
                this.editMode = v
                this.editModeManager.setEnabled(v)
              })
          }
          .width('100%')

          // 音乐
          Row() {
            Text('音乐')
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.musicOn })
              .onChange((v: boolean) => {
                this.musicOn = v
              })
          }
          .width('100%')

          // 音效
          Row() {
            Text('音效')
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.sfxOn })
              .onChange((v: boolean) => {
                this.sfxOn = v
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 10 })
      }
    }
    .width('100%')
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth({ top: 1 })
  }
}
