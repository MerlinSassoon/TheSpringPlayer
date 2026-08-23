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
//
// 布局（v2 重构）：
//   - 顶部「已挂载(N/MAX)」标签 + 「已加载词条」网格（当前角色已挂载词条）
//   - 分隔文本「词条列表」
//   - 全词条网格（所有可用词条）：单击 = 挂载/卸载；双击 = 进入该词条详情页 TraitViewPage
//   - 底部：「新建词条」+「保存挂载」
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterInstance } from '../models/Character'
import { AppExit } from '../utils/AppExit'
import { MAX_TRAIT_COUNT } from '../configs/GameConfig'
import { getAllTraits, getTraitByName } from '../configs/TraitConfig'
import { TraitDefinitionManager } from '../managers/TraitDefinitionManager'
import { Runtime } from '../utils/Runtime'
import {
  pageTitleModifier,
  returnButtonModifier,
  createButtonModifier,
  sectionLabelModifier,
  toggleButtonModifier,
  normalButtonModifier,
} from '../styles/CharacterCreateStyles'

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

  // ===== 挂载/卸载（单击）=====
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

  // ===== 双击：进入该词条详情页（只读预览）=====
  private openTraitView(trait: string): void {
    const def = getTraitByName(trait)
    const id = def ? def.id : trait
    this.getUIContext().getRouter().pushUrl({ url: 'pages/TraitViewPage', params: { id } })
      .catch((err: Error) => {
        console.error('[TraitMount] 跳转词条详情失败:', err.message)
      })
  }

  // 进入「新建词条」界面（编辑界面 create 模式）
  private goCreateTrait(new_mode: string): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/TraitEditor', params: { mode: new_mode } })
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

  // 已加载词条网格（当前角色已挂载词条；只读展示）。
  // Grid 作为 Column 子节点会默认「撑满剩余高度」，把下方组件顶出屏幕，
  // 因此按行数显式约束 Grid 高度（与按钮高度/行距对齐），避免自动撑开溢出。
  private mountedGridHeight(): number {
    const rows = Math.ceil(this.selectedTraits.length / this.gridCols)
    // 按钮高 30 + 行距 5
    return rows * 30 + (rows - 1) * 5
  }

  @Builder
  buildMountedGrid() {
    if (this.selectedTraits.length > 0) {
      Grid() {
        ForEach(this.selectedTraits, (trait: string) => {
          GridItem() {
            Button(trait)
              .attributeModifier(normalButtonModifier())
          }
        }, (trait: string) => trait)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')
      .height(this.mountedGridHeight())
    } else {
      Column() {
        Text('（未挂载词条）')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
    }
  }

  // 全词条网格（可挂载/卸载 + 双击看详情）
  @Builder
  buildTraitGrid() {
    Grid() {
      ForEach(this.visibleOptions(), (trait: string) => {
        GridItem() {
          Button(trait)
            .attributeModifier(normalButtonModifier())
            .backgroundColor(this.selectedTraits.indexOf(trait) > -1 ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_base_color'))
            .gesture(
              GestureGroup(GestureMode.Exclusive,
                TapGesture({ count: 2 })
                  .onAction(() => {
                    // 双击逻辑
                    this.openTraitView(trait)
                  }),
                TapGesture({ count: 1 })
                  .onAction(() => {
                    // 单击逻辑
                    this.toggleTrait(trait)
                  })
              )
            )
            /*.gesture(
              TapGesture({ count: 2 })
                .onAction(() => {
                  this.openTraitView(trait)
                })
            )
            .onClick(() => {
              this.toggleTrait(trait)
            })*/
        }
      }, (trait: string) => trait)
    }
    .columnsTemplate('1fr 1fr 1fr')
    .columnsGap(5)
    .rowsGap(5)
    .width('100%')
  }

  build() {
    Column() {
      // 顶部标题
      Text(this.target === 'traveler' ? '挂载词条 · 旅客' : '挂载词条')
        .attributeModifier(pageTitleModifier())
        .width('100%')
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth({ bottom: 2 })
        .padding({ left: 15, top: 20, bottom: 10 })
        .margin({ bottom: 15 })

      Button('返回')
        .attributeModifier(returnButtonModifier())
        .onClick(() => {
          this.getUIContext().getRouter().back()
        })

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
      } else {
        Column({ space: 12}){
          // 已加载词条（当前已挂载）
          Text(`已挂载(${this.selectedTraits.length} / ${MAX_TRAIT_COUNT})`)
            .attributeModifier(sectionLabelModifier())
            .fontColor($r('app.color.Card_text_color_main'))

          this.buildMountedGrid()

          Column({ space: 8 }){
            // 分隔文本
            Text('词条列表')
              .attributeModifier(sectionLabelModifier())
              .fontColor($r('app.color.Card_text_color_main'))

            // 全词条网格（可挂载/卸载，双击看详情）
            if (this.needCollapse()) {
              Button(this.traitExpanded ? '收起 ▲' : '展开 ▼')
                .attributeModifier(toggleButtonModifier())
                .position({ x: '100%', y: 0 })
                .translate({ x: '-100%', y: '-24%' })
                .onClick(() => {
                  this.traitExpanded = !this.traitExpanded
                })
            }

            Scroll() {
              this.buildTraitGrid()
            }
            .width('100%')
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          }
          .layoutWeight(1)
          .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 15, right: 15 })
        .margin({ bottom: 20 })
      }

      if (this.character) {
        Row({ space: 20 }) {
          Button('新建词条')
            .layoutWeight(1)
            .padding({ left: 30, right: 30 })
            .fontColor($r('app.color.Card_text_color_main'))
            .backgroundColor($r('app.color.Card_text_color_orange'))
            .onClick(() => {
              this.goCreateTrait('create')
            })

          Button('保存挂载')
            .layoutWeight(1)
            .padding({ left: 30, right: 30 })
            .fontColor($r('app.color.Card_text_color_main'))
            .backgroundColor($r('app.color.Card_text_color_orange'))
            .onClick(() => {
              this.doSave().then(() => {
              })
            })
        }
        .width('100%')
        .padding({ left: 15, right: 15 })
        .margin({ bottom: 20 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
    .alignItems(HorizontalAlign.Start)
  }
}
