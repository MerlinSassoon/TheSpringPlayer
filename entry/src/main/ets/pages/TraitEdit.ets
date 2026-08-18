// pages/TraitEdit.ets
// 词条编辑界面：编辑玩家当前的词条组合（上限 MAX_TRAIT_COUNT）。
// 数据流：
//   - 入口来自 PlayerPanel「编辑词条」（玩家模式）
//   - 读当前玩家(GameState.player)的 traits[] 作为初值
//   - 保存时：写回 player.traits 与 player.lustProfile.traitGains(=sumTraits)，
//     并同步到该玩家对应的进度存档（SaveManager），保证跨 reload 持久。
// 规则：
//   - 词条选项来源于 TraitConfig.getAllTraits()（勾选即参与数值）
//   - 支持自定义词条（仅作标签，不参与数值，同创建页语义）
//   - 数量上限 MAX_TRAIT_COUNT，超出弹提示拒绝
import { GameStateManager } from '../models/GameState'
import { CharacterInstance } from '../models/Character'
import { AppExit } from '../utils/AppExit'
import { MAX_TRAIT_COUNT } from '../configs/GameConfig'
import { getAllTraits, sumTraits } from '../configs/TraitConfig'
import { SaveManager } from '../managers/SaveManager'

@Entry
@Component
struct TraitEdit {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private saveManager: SaveManager | null = null
  @State character: CharacterInstance | null = null
  // 词条选项（全部已注册词条）
  @State traitOptions: string[] = []
  // 当前已选（编辑中）
  @State selectedTraits: string[] = []
  // 自定义词条输入
  @State customTraits: string = ''
  // 网格折叠态：默认两行，超两行才显示展开按钮
  @State traitExpanded: boolean = false
  private readonly gridCols: number = 3
  private readonly maxCollapsedRows: number = 2

  aboutToAppear(): void {
    this.traitOptions = getAllTraits().map(t => t.name)
    const player = this.gameStateManager.getPlayer()
    this.character = player
    if (player && player.traits) {
      this.selectedTraits = [...player.traits]
    }
  }

  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  private async initSave(): Promise<void> {
    if (!this.saveManager) {
      const ctx = this.getUIContext().getHostContext() as Context
      this.saveManager = await SaveManager.getInstance(ctx)
    }
  }

  // ===== 选择 =====
  private toggleTrait(trait: string): void {
    const player = this.gameStateManager.getPlayer()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: '未创建玩家，无法编辑词条', duration: 2000 })
      return
    }
    const index = this.selectedTraits.indexOf(trait)
    if (index > -1) {
      this.selectedTraits.splice(index, 1)
    } else {
      if (this.selectedTraits.length >= MAX_TRAIT_COUNT) {
        this.getUIContext().getPromptAction().showToast({ message: `词条已满（最多 ${MAX_TRAIT_COUNT} 个），请先取消一个再选`, duration: 2000 })
        return
      }
      this.selectedTraits.push(trait)
    }
  }

  private addCustomTrait(): void {
    const t = this.customTraits.trim()
    if (!t) {
      return
    }
    if (this.selectedTraits.length >= MAX_TRAIT_COUNT) {
      this.getUIContext().getPromptAction().showToast({ message: `词条已满（最多 ${MAX_TRAIT_COUNT} 个），请先移除再添加`, duration: 2000 })
      return
    }
    if (this.selectedTraits.indexOf(t) > -1) {
      this.getUIContext().getPromptAction().showToast({ message: '该词条已存在', duration: 1500 })
      return
    }
    this.selectedTraits.push(t)
    this.customTraits = ''
  }

  private removeCustomTrait(trait: string): void {
    const index = this.selectedTraits.indexOf(trait)
    if (index > -1) {
      this.selectedTraits.splice(index, 1)
    }
  }

  // ===== 保存 =====
  private async doSave(): Promise<void> {
    const player = this.gameStateManager.getPlayer()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: '未创建玩家，无法保存', duration: 2000 })
      return
    }
    // 写回 traits 与 lustProfile.traitGains
    player.traits = [...this.selectedTraits]
    player.lustProfile.traitGains = sumTraits(this.selectedTraits)
    // 同步到进度存档（防止 reload 后恢复）
    await this.persistToSave()
    this.getUIContext().getRouter().back()
  }

  // 找到该玩家对应的存档 slot，更新 player 快照并写回
  private async persistToSave(): Promise<void> {
    try {
      await this.initSave()
      const player = this.gameStateManager.getPlayer()
      if (!player || !this.saveManager) {
        return
      }
      const slots = await this.saveManager.getSlots()
      const idx = slots.findIndex(s => s.player.instanceId === player.instanceId)
      if (idx >= 0) {
        slots[idx].player = player
        await this.saveManager.saveSlot(slots[idx])
        console.log(`[TraitEdit] 已同步词条到存档 ${slots[idx].slotId}`)
      }
    } catch (e) {
      console.error('[TraitEdit] 同步存档失败:', e)
    }
  }

  // ===== UI 辅助 =====
  private collapsedCount(): number {
    return this.maxCollapsedRows * this.gridCols
  }
  private visibleOptions(): string[] {
    if (this.traitExpanded || this.traitOptions.length <= this.collapsedCount()) {
      return this.traitOptions
    }
    return this.traitOptions.slice(0, this.collapsedCount())
  }
  private needCollapse(): boolean {
    return this.traitOptions.length > this.collapsedCount()
  }

  build() {
    Column() {
      // 顶部标题
      Row() {
        Text('编辑词条')
          .fontSize(24)
          .fontColor($r('app.color.Card_text_color_main'))
          .fontWeight(FontWeight.Bold)
        Blank()
        Button('返回')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.getUIContext().getRouter().back()
          })
      }
      .width('100%')
      .padding({ left: 16, right: 8, top: 12, bottom: 6 })

      if (!this.character) {
        Column({ space: 8 }) {
          Text('未创建玩家')
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_secondary'))
          Text('请先在“开始游戏”中创建玩家')
            .fontSize(13)
            .fontColor($r('app.color.Card_text_color_secondary'))
          Button('开始游戏')
            .fontSize(14)
            .height(40)
            .fontColor(Color.White)
            .backgroundColor('#e94560')
            .borderRadius(20)
            .onClick(() => {
              this.getUIContext().getRouter().replaceUrl({ url: 'pages/CharacterCreate' })
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Column() {
          // 已选数量提示
          Row() {
            Text(`${this.selectedTraits.length} / ${MAX_TRAIT_COUNT}`)
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_orange'))
              .fontWeight(FontWeight.Bold)
            Blank()
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          Scroll() {
            Column({ space: 10 }) {
              // 词条网格（标签行右侧有展开按钮）
              Row() {
                Text('可选词条')
                  .fontSize(16)
                  .fontColor($r('app.color.Card_text_color_main'))
                Blank()
                if (this.needCollapse()) {
                  Button(this.traitExpanded ? '收起 ▲' : '展开 ▼')
                    .fontSize(12)
                    .fontColor($r('app.color.Card_text_color_secondary'))
                    .backgroundColor(Color.Transparent)
                    .stateEffect(false)
                    .onClick(() => {
                      this.traitExpanded = !this.traitExpanded
                    })
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16 })

              Grid() {
                ForEach(this.visibleOptions(), (trait: string) => {
                  GridItem() {
                    Button(trait)
                      .width('100%')
                      .height(40)
                      .fontSize(13)
                      .backgroundColor(this.selectedTraits.indexOf(trait) > -1 ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_base_color'))
                      .fontColor(this.selectedTraits.indexOf(trait) > -1 ? Color.White : $r('app.color.Card_text_color_main'))
                      .borderColor($r('app.color.Card_border_color'))
                      .borderWidth(this.selectedTraits.indexOf(trait) > -1 ? 2 : 0.8)
                      .borderRadius(8)
                      .onClick(() => {
                        this.toggleTrait(trait)
                      })
                  }
                })
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(6)
              .rowsGap(6)
              .width('100%')
              .padding({ left: 16, right: 16 })

              // 已选词条（自定义词条可移除）
              Text('已选词条')
                .fontSize(16)
                .fontColor($r('app.color.Card_text_color_main'))
                .padding({ left: 16, right: 16 })

              if (this.selectedTraits.length > 0) {
                ForEach(this.selectedTraits, (trait: string) => {
                  Row({ space: 8 }) {
                    Text(trait)
                      .fontSize(14)
                      .fontColor($r('app.color.Card_text_color_main'))
                      .layoutWeight(1)
                    // 仅自定义（未注册）词条显示移除按钮
                    if (this.traitOptions.indexOf(trait) < 0) {
                      Text('×')
                        .fontSize(16)
                        .fontColor($r('app.color.Card_text_color_secondary'))
                        .onClick(() => {
                          this.removeCustomTrait(trait)
                        })
                    }
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .backgroundColor($r('app.color.Card_base_color'))
                  .borderColor($r('app.color.Card_border_color'))
                  .borderWidth(1)
                  .borderRadius(8)
                }, (trait: string) => trait)
              } else {
                Row() {
                  Text('（未选择词条）')
                    .fontSize(14)
                    .fontColor($r('app.color.Card_text_color_secondary'))
                }
                .width('100%')
                .padding({ left: 16, right: 16 })
              }

              // 自定义词条输入
              Row({ space: 10 }) {
                TextInput({ placeholder: '添加自定义词条（仅标签）...', text: this.customTraits })
                  .layoutWeight(1)
                  .height(40)
                  .backgroundColor($r('app.color.Card_secondary_color'))
                  .fontColor($r('app.color.Card_text_color_main'))
                  .placeholderColor($r('app.color.Card_shadow_color'))
                  .borderColor($r('app.color.Card_border_color'))
                  .borderWidth(1)
                  .borderRadius(6)
                  .onChange((v: string) => {
                    this.customTraits = v
                  })
                Button('添加')
                  .width(70)
                  .height(40)
                  .fontSize(13)
                  .fontColor(Color.White)
                  .backgroundColor($r('app.color.Card_text_color_orange'))
                  .borderRadius(6)
                  .onClick(() => {
                    this.addCustomTrait()
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16 })

              Divider()
                .strokeWidth(1)
                .color($r('app.color.Card_border_color'))
                .width('90%')
            }
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.TopStart)
        }
        .width('100%')
        .layoutWeight(1)
      }

      // 保存按钮
      if (this.character) {
        Button('保存词条')
          .width('80%')
          .height(50)
          .fontSize(18)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.Card_text_color_orange'))
          .borderRadius(25)
          .margin({ bottom: 20 })
          .onClick(() => {
            this.doSave().then(() => {})
          })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }
}
