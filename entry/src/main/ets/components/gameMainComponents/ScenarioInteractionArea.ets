@Component
export struct ScenarioInteractionArea {
  @Link textParagraph: string;

  build() {
    Column() {
      Text(this.textParagraph)
        .fontSize(16)
        .padding(16)
        .fontColor($r('app.color.Card_text_color_main'))
        .width('100%')
    }
    .layoutWeight(1)
    .backgroundColor($r('app.color.Card_embedded_color'))
    .border({width: 1, color: '#EFCCC6'})
    .borderRadius(6)
    .margin({ top: 10, bottom: 10, left: 20, right: 20 })
  }
}