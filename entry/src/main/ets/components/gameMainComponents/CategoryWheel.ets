@Component
export struct CategoryWheel {
  @Link currentCategoryIndex: number;
  @Prop categoryList: string[];

  @State private dragOffset: number = 0;
  @State private animOffset: number = 0;
  @State private isAnimating: boolean = false;
  private itemHeight: number = 28;
  private switchThreshold: number = 15;

  onChange: (newIndex: number, length: number) => void = () => {};

  private getDisplayOffset(): number {
    return this.dragOffset + this.animOffset - this.itemHeight;
  }

  private getTextAtOffset(relativeOffset: number): string {
    let rawIndex: number = this.currentCategoryIndex + relativeOffset;
    let length: number = this.categoryList.length;
    let wrappedIndex: number = ((rawIndex % length) + length) % length;
    return this.categoryList[wrappedIndex];
  }

  private getTextOpacity(relativePos: number): number {
    let totalOffset: number = this.getDisplayOffset() + this.itemHeight;
    let normalizedOffset: number = totalOffset / this.itemHeight;
    if (relativePos === 0) {
      return 1 - Math.abs(normalizedOffset) * 0.7;
    } else if (relativePos === -1 && normalizedOffset > 0) {
      return Math.min(Math.abs(normalizedOffset) * 0.7, 0.7);
    } else if (relativePos === 1 && normalizedOffset < 0) {
      return Math.min(Math.abs(normalizedOffset) * 0.7, 0.7);
    }
    return 0.3;
  }

  build() {
    Stack() {
      Circle()
        .width(60)
        .height(60)
        .fill($r('app.color.Card_base_color'))

      Circle()
        .width(55)
        .height(55)
        .fill(Color.Transparent)
        .stroke($r('app.color.Card_border_color'))
        .strokeWidth(2.5)

      Column() {
        Text(this.getTextAtOffset(-1))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_orange'))
          .height(this.itemHeight)
          .width('100%')
          .textAlign(TextAlign.Center)
          .translate({ y: this.getDisplayOffset() })
          .opacity(this.getTextOpacity(-1))

        Text(this.getTextAtOffset(0))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_orange'))
          .height(this.itemHeight)
          .width('100%')
          .textAlign(TextAlign.Center)
          .translate({ y: this.getDisplayOffset() })
          .opacity(this.getTextOpacity(0))

        Text(this.getTextAtOffset(1))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_orange'))
          .height(this.itemHeight)
          .width('100%')
          .textAlign(TextAlign.Center)
          .translate({ y: this.getDisplayOffset() })
          .opacity(this.getTextOpacity(1))
      }
      .width(60)
      .height(this.itemHeight)
      .clip(true)
    }
    .width(60)
    .height(60)
    .gesture(
      PanGesture({ direction: PanDirection.Vertical })
        .onActionUpdate((event: GestureEvent) => {
          if (!this.isAnimating) {
            this.dragOffset = event.offsetY;
          }
        })
        .onActionEnd((event: GestureEvent) => {
          if (this.isAnimating) {
            return;
          }
          let totalOffset: number = this.dragOffset;

          if (Math.abs(totalOffset) > this.switchThreshold) {
            this.isAnimating = true;
            let direction: number = totalOffset > 0 ? 1 : -1;
            this.animOffset = direction * this.itemHeight - totalOffset;

            this.getUIContext().animateTo({
              duration: 250,
              curve: Curve.FastOutSlowIn
            }, () => {});

            setTimeout(() => {
              let newIndex: number = this.currentCategoryIndex - direction;
              let length: number = this.categoryList.length;
              this.dragOffset = 0;
              this.animOffset = 0;
              this.isAnimating = false;

              this.onChange(newIndex, length); // 更新选项默认值
            }, 260);
          } else {
            this.getUIContext().animateTo({
              duration: 200,
              curve: Curve.EaseOut
            }, () => {
              this.dragOffset = 0;
            });
          }
        })
    )
    .position({ x: '100%', y: 0 })
    .translate({ x: '-100%', y: "-30%" })
  }
}