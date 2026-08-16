@Component
export struct CurrentCommandArea {
  @Prop displayText: string;

  build() {
    Column() {
      Text(this.displayText)
        .fontSize(15)
        .fontColor($r('app.color.Card_text_color_main'))
        .padding(15)
        .textAlign(TextAlign.Center)
        .backgroundColor($r('app.color.Card_base_color'))
        .borderRadius(6)
    }
    .width('100%')
    .margin({ top: 10, left: 10, right: 10 })
  }
}