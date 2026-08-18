@Component
export struct ScenarioInteractionArea {
  @Link textParagraph: string;
  private readonly fontSize: number = 16

  build() {
    Column() {
      Text(this.textParagraph)
        .fontSize(this.fontSize)
        .fontColor($r('app.color.Card_text_color_main'))
        .textAlign(TextAlign.Start)
        // 首行缩进 2 字符（取两倍字号宽度）
        .textIndent(this.fontSize * 2)
        .padding(16)
        .width('100%')
    }
    .layoutWeight(1)
    .backgroundColor($r('app.color.Card_embedded_color'))
    .border({width: 1, color: '#EFCCC6'})
    .borderRadius(6)
    .margin({ top: 10, bottom: 10, left: 20, right: 20 })
  }
}