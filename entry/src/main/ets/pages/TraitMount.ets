// pages/TraitMount.ets
// 挂载词条界面：把「已定义词条」挂载/卸载到目标角色（玩家或旅客，上限 MAX_TRAIT_COUNT）。
// 区分：这里是「使用已经定义的词条」，词条本身的数值/维度由「编辑词条」(TraitEditor) 维护。
// 数据流：
//   - 入口来自 PlayerPanel「挂载词条」，路由参数 mode 决定目标：
//       mode=player     → 玩家(GameState.player)
//       mode=traveler   → 当前约会对象(GameState.currentCharacter)
//   - 读目标角色的 traits[] 作为初值
//   - 词条选项 = 工作注册表（默认 + 用户新增/编辑的覆盖，见 TraitDefinitionManager）
//   - 保存时写回目标角色 traits 与 lustProfile.traits（词条名称）；
//     仅写内存，跨局保留由「手动到存档界面覆盖/新建」经 deepCopyCharacter 快照承载（不即时落档）；
//     数值由结算时向词条系统即时解析（不固化）。
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterInstance } from '../models/Character'
import { AppExit } from '../utils/AppExit'
import { MAX_TRAIT_COUNT } from '../configs/GameConfig'
import { getAllTraits } from '../configs/TraitConfig'
import { TraitDefinitionManager } from '../managers/TraitDefinitionManager'
import { Runtime } from '../utils/Runtime'

@Entry
@Component
struct TraitMount {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private traitDefManager: TraitDefinitionManager | null = null
  // 挂载目标模式：player | traveler
  private target: string = 'player'
  @State character: CharacterInstance | null = null
  // 词条选项（工作注册表全部词条名）
  @State traitOptions: string[] = []
  // 当前已挂载
  @State selectedTraits: string[] = []
  // 网格折叠态
  @State traitExpanded: boolean = false
  private readonly gridCols: number = 3
  private readonly maxCollapsedRows: number = 2

  async aboutToAppear(): Promise<void> {
    // 先加载词条定义（含用户覆盖），保证挂载选项即时正确
    const ctx = Runtime.contextOf(this.getUIContext())
    this.traitDefManager = await TraitDefinitionManager.getInstance(ctx)
    this.traitOptions = getAllTraits().map(t => t.name)
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['mode']) {
      this.target = params['mode']
    }
    const c = this.resolveTarget()
    this.character = c
    if (c && c.traits) {
      this.selectedTraits = [...c.traits]
    }
  }

  // 按目标模式取角色实例
  private resolveTarget(): CharacterInstance | null {
    if (this.target === 'traveler') {
      return this.gameStateManager.getState().currentCharacter ?? null
    }
    return this.gameStateManager.getPlayer()
  }

  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  // ===== 挂载/卸载 =====
  private toggleTrait(trait: string): void {
    const player = this.resolveTarget()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: this.target === 'traveler' ? '未选择旅客，无法挂载词条' : '未创建玩家，无法挂载词条', duration: 2000 })
      return
    }
    const index = this.selectedTraits.indexOf(trait)
    if (index > -1) {
      this.selectedTraits.splice(index, 1)
    } else {
      if (this.selectedTraits.length >= MAX_TRAIT_COUNT) {
        this.getUIContext().getPromptAction().showToast({ message: `词条已满（最多 ${MAX_TRAIT_COUNT} 个），请先取消一个再挂载`, duration: 2000 })
        return
      }
      this.selectedTraits.push(trait)
    }
  }

  // 进入「新建词条」界面（编辑界面 create 模式）
  private goCreateTrait(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/TraitEditor', params: { mode: 'create' } })
      .catch((err: Error) => {
        console.error('[TraitMount] 跳转新建词条失败:', err.message)
      })
  }

  // ===== 保存 =====
  // 仅写内存目标对象（玩家/旅客），不直接落存档；
  // 跨局保留由「手动到存档界面覆盖/新建」经 deepCopyCharacter 快照承载。
  private async doSave(): Promise<void> {
    const player = this.resolveTarget()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: this.target === 'traveler' ? '未选择旅客，无法保存' : '未创建玩家，无法保存', duration: 2000 })
      return
    }
    player.traits = [...this.selectedTraits]
    // lustProfile 持词条名称，数值由结算时向词条系统即时解析（不固化）
    player.lustProfile.traits = [...this.selectedTraits]
    this.getUIContext().getPromptAction().showToast({ message: '挂载已更新（可在存档界面覆盖保留）', duration: 2000 })
    this.getUIContext().getRouter().back()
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

  @Builder
  buildTraitGrid() {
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
  }

  @Builder
  buildSelectedList() {
    if (this.selectedTraits.length > 0) {
      ForEach(this.selectedTraits, (trait: string) => {
        Row({ space: 8 }) {
          Text(trait)
            .fontSize(14)
            .fontColor($r('app.color.Card_text_color_main'))
          Blank()
          Text('›')
            .fontSize(14)
            .fontColor($r('app.color.Card_text_color_secondary'))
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
        Text('（未挂载词条）')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
  }

  build() {
    Column() {
      // 顶部标题
      Row() {
        Text(this.target === 'traveler' ? '挂载词条 · 旅客' : '挂载词条')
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
          Text(this.target === 'traveler' ? '未选择旅客' : '未创建玩家')
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_secondary'))
          Text(this.target === 'traveler' ? '请先在约会中选择一名旅客' : '请先在“开始游戏”中创建玩家')
            .fontSize(13)
            .fontColor($r('app.color.Card_text_color_secondary'))
          if (this.target !== 'traveler') {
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
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Column() {
          // 已挂载数量
          Row() {
            Text(`${this.selectedTraits.length} / ${MAX_TRAIT_COUNT}`)
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_orange'))
              .fontWeight(FontWeight.Bold)
            Blank()
            Button('添加新词条')
              .fontSize(13)
              .height(32)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.Card_text_color_orange'))
              .borderRadius(16)
              .onClick(() => {
                this.goCreateTrait()
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          Scroll() {
            Column({ space: 10 }) {
              // 可选词条（工作注册表）
              Row() {
                Text('可挂载词条')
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

              this.buildTraitGrid()

              Text('已挂载词条')
                .fontSize(16)
                .fontColor($r('app.color.Card_text_color_main'))
                .padding({ left: 16, right: 16 })

              this.buildSelectedList()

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

      if (this.character) {
        Button('保存挂载')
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
