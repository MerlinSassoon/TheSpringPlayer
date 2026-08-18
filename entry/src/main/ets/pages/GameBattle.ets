// pages/GameBattle.ets
// 战斗系统占位页。
import { AppExit } from '../utils/AppExit'

@Entry
@Component
struct GameBattle {
  // 拦截系统返回键：弹出退出确认框
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  build() {
    Column({ space: 20 }) {
      Text('战斗')

      Text('战斗系统（开发中）')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_secondary'))

      Column() {
        Button('返回大厅')
          .width('60%')
          .height(44)
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor('#e94560')
          .onClick(() => {
            this.getUIContext().getRouter().back()
          })
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.End)
      .padding({ bottom: 30 })
    }
    .width('100%')
    .height('100%')
    .padding({ top: 40 })
    .backgroundColor($r('app.color.Background_color'))
  }
}
