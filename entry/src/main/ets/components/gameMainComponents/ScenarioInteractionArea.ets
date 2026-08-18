// 对话显示区域：顶部展示当前/历史正文，并在右侧悬浮
// 与 ConfirmButton 同风格的两枚圆形按钮：
//   - 「确定」：确认当前指令（由父级 GameMain 回调触发 CommandPanel 提交）
//   - 「离开」：中断性交场景、返回 Hub 页面
// 拆并后的 ConfirmButton 已融入本组件，不再单独存在。

// 渲染层次约定：按钮组与「主 Stack（对话卡片）」为同级兄弟节点，
// 都挂在同一个外层 Stack 下。兄弟中后声明的绘制在上层，因此按钮覆盖在
// 卡片之上，避免此前「按钮嵌在卡片内部、层级反而低于主 Stack」的冲突。
@Component
export struct ScenarioInteractionArea {
  @Link textParagraph: string;
  private readonly fontSize: number = 16

  // 确认按钮点击（确认当前指令）
  onConfirm: () => void = () => {};
  // 离开按钮点击（中断性交场景、返回 Hub 页面）
  onInterrupt: () => void = () => {};

  @Builder
  circularButton(label: string, action: () => void) {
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

      Text(label)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.Card_text_color_orange'))
        .height(28)
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .width(60)
    .height(60)
    .onClick(() => {
      action()
    })
  }

  build() {
    // 外层 Stack：仅负责把「主 Stack（卡片）」与「按钮组」作为同级兄弟叠放。
    Stack() {
      // ===== 主 Stack：对话卡片（正文容器） =====
      Stack() {
        Text(this.textParagraph)
          .fontSize(this.fontSize)
          .fontColor($r('app.color.Card_text_color_main'))
          .textAlign(TextAlign.Start)
          // 首行缩进 2 字符（取两倍字号宽度）
          .textIndent(this.fontSize * 2)
          .padding(16)
          .width('100%')
      }
      .height('100%')
      .width('100%')
      .align(Alignment.Top)
      .backgroundColor($r('app.color.Card_embedded_color'))
      .border({ width: 1, color: '#EFCCC6' })
      .borderRadius(6)

      // ===== 按钮组：与主 Stack 同级，声明在后绘制在上，覆盖在卡片之上 =====
      Column({ space: 12 }) {
        this.circularButton('离开', () => { this.onInterrupt() })
        this.circularButton('确定', () => { this.onConfirm() })
      }
      .position({ x: '100%', y: '100%' })
      .translate({ x: '-80%', y: '-80%' })
      .margin({ right: 10, bottom: 10 })
    }
    .layoutWeight(1)
    .margin({ top: 10, bottom: 10, left: 20, right: 20 })
  }
}
