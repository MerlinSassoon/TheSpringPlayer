// pages/SaveCreate.ets
// 新建进度存档表单（从玩家面板"新建进度"进入）。
// 作用：把当前玩家(GameState.player)与其约会对象列表快照，保存为一条新的进度存档。
// 表单：玩家名（只读展示）+ 可选备注 +“创建进度”提交。
import { SaveManager } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { GameStateManager } from '../managers/GameStateManager'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'

@Entry
@Component
struct SaveCreate {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private saveManager: SaveManager | null = null

  // 拦截系统返回键：弹出退出确认框
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  @State playerName: string = ''
  @State note: string = ''
  @State hasPlayer: boolean = false

  aboutToAppear(): void {
    const player = this.gameStateManager.getPlayer()
    if (player) {
      this.playerName = player.name
      this.hasPlayer = true
    } else {
      this.hasPlayer = false
    }
  }

  private async init(): Promise<void> {
    if (!this.saveManager) {
      const ctx = Runtime.contextOf(this.getUIContext())
      this.saveManager = await SaveManager.getInstance(ctx)
    }
  }

  private async doCreate(): Promise<void> {
    // 先确保 SaveManager 已初始化（aboutToAppear 未提前 init，须在此懒加载）
    await this.init()
    const player = this.gameStateManager.getPlayer()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: '未创建玩家，无法新建进度', duration: 2000 })
      return
    }
    if (!this.saveManager) {
      this.getUIContext().getPromptAction().showToast({ message: '存档服务初始化失败', duration: 2000 })
      return
    }
    const slot: SaveSlot = {
      slotId: this.saveManager.generateSlotId(),
      playerName: player.name,
      createdAt: Date.now(),
      updatedAt: Date.now(),
      note: this.note.trim(),
      player,
      dateList: this.gameStateManager.getDateList()
      // 预留：timeData / buffData 在此接口后续填充
    }
    await this.saveManager.saveSlot(slot)
    // 返回存档选择界面
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/SaveSlotSelect' })
      .catch((err: Error) => {
        console.error('[SaveCreate] 返回存档选择失败:', err.message)
      })
  }

  build() {
    Column() {
      Row() {
        Text('新建进度')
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

      if (!this.hasPlayer) {
        Column() {
          Text('未创建玩家，无法新建进度')
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_secondary'))
          Button('去创建')
            .fontSize(14)
            .height(40)
            .fontColor(Color.White)
            .backgroundColor('#e94560')
            .borderRadius(20)
            .margin({ top: 12 })
            .onClick(() => {
              this.getUIContext().getRouter().replaceUrl({ url: 'pages/CharacterCreate' })
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Column() {
          // 玩家信息
          Row() {
            Text('玩家')
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_main'))
            Blank()
            Text(this.playerName)
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_secondary'))
          }
          .width('100%')
          .padding(16)
          .backgroundColor($r('app.color.Card_base_color'))
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth(1)
          .borderRadius(8)

          // 备注输入
          Column({ space: 6 }) {
            Text('备注（可选）')
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
            TextInput({ placeholder: '如：第 1 天 / 主线推进前', text: this.note })
              .width('100%')
              .height(40)
              .backgroundColor($r('app.color.Card_secondary_color'))
              .fontColor($r('app.color.Card_text_color_main'))
              .placeholderColor($r('app.color.Card_shadow_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(1)
              .onChange((v: string) => {
                this.note = v
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 16 })
        }
        .width('100%')
        .padding(16)
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }

      if (this.hasPlayer) {
        Button('创建进度')
          .width('80%')
          .height(50)
          .fontSize(18)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor($r('app.color.Card_text_color_orange'))
          .borderRadius(25)
          .margin({ bottom: 20 })
          .onClick(() => {
            this.doCreate().then(() => {})
          })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }
}
