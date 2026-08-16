@Component
export struct ConfirmButton {
  onConfirm: () => void = () => {};

  build() {
    Stack() {
      Circle()
        .width(75)
        .height(75)
        .fill($r('app.color.Card_base_color'))

      Circle()
        .width(70)
        .height(70)
        .fill(Color.Transparent)
        .stroke($r('app.color.Card_border_color'))
        .strokeWidth(3)

      Column() {
        Text('确定')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_orange'))
          .height(35)
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      .width(75)
      .height(35)
    }
    .width(75)
    .height(75)
    .position({ x: '100%', y: 0 })
    .translate({ x: '-100%', y: '-170%' })
    .onClick(() => {
      this.onConfirm();
    })
  }
}