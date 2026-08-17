// pages/PlayerPanel.ets
// 玩家面板占位页。
import router from '@ohos.router'

@Entry
@Component
struct PlayerPanel {
  build() {
    Column({ space: 20 }) {
      Text('玩家面板')

      Text('玩家面板（占位）')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_secondary'))

      Column() {
        Button('返回大厅')
          .width('60%')
          .height(44)
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor('#16213e')
          .onClick(() => {
            router.back()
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
