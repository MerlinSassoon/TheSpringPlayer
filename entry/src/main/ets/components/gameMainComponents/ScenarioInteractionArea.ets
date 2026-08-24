// 对话显示区域：顶部展示当前/历史正文，并在右侧悬浮
// 与 ConfirmButton 同风格的两枚圆形按钮：
//   - 「确定」：确认当前指令（由父级 GameMain 回调触发 CommandPanel 提交）——文案走 app.string.ScenarioArea_btn_confirm
//   - 「离开」：中断性交场景、返回 Hub 页面——文案走 app.string.ScenarioArea_btn_leave
// 拆并后的 ConfirmButton 已融入本组件，不再单独存在。

// 渲染层次约定：按钮组与「主 Stack（对话卡片）」为同级兄弟节点，
// 都挂在同一个外层 Stack 下。兄弟中后声明的绘制在上层，因此按钮覆盖在
// 卡片之上，避免此前「按钮嵌在卡片内部、层级反而低于主 Stack」的冲突。
@Component
export struct ScenarioInteractionArea {
  // [REVIEW A7] 展示串改为 @Prop（单向只读：父级 GameMain 传入，本组件只读展示，不反向写回）；
  //   原用 @Link 承载「只在父级更新的只读展示串」属过度双向绑定。纯 string 满足 @Prop 支持类型。
  @Prop textParagraph: string;
  // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span分槽] 前台展示拆成「玩家段 + 旅客段」两个 Span 并列，
  //   解决拍1 玩家输入新指令时上一条旅客段被覆盖的问题：两段各自更新、独立保留，仅展示层拆分；
  //   历史栈 textList 与小说导出仍由 textParagraph（merged 合成句）承载（§17.4 耦合确认）。
  @Prop travelerText: string;
  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 双 Span 衔接连接词（来自 AND_TRACK_TEMPLATES 随机连接符），
  //   替换先前硬编码的「且」，使分槽展示与合并句共用同一套连接模板。
  @Prop connector: string;
  private readonly fontSize: number = 16

  // 确认按钮点击（确认当前指令）
  onConfirm: () => void = () => {};
  // 离开按钮点击（中断性交场景、返回 Hub 页面）
  onInterrupt: () => void = () => {};

  @Builder
  circularButton(label: string | Resource, action: () => void) {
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
        // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span分槽]
        // 单 Text() 内嵌两个 Span：Span A = 玩家段（最新玩家动作，已去 result + 尾句号归一），
        //   Span B = 旅客段（最新已揭示旅客动作）；衔接用 AND_TRACK 随机连接词 connector（§19，非硬编码「且」）。
        //   两段各自更新、独立保留（旅客段在拍1 不随玩家段更新而丢失）。
        //   历史栈 textList/小说导出仍用 textParagraph（merged 句），本处仅前台展示层拆分。
        Text() {
          Span(this.textParagraph).fontSize(this.fontSize).fontColor($r('app.color.Card_text_color_main'))
          if (this.travelerText && this.travelerText.length > 0) {
            Span(this.connector).fontSize(this.fontSize).fontColor($r('app.color.Card_text_color_main'))
            Span(this.travelerText).fontSize(this.fontSize).fontColor($r('app.color.Card_text_color_main'))
          }
        }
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
      .border({ width: 1, color: $r('app.color.Card_embedded_border_color') })
      .borderRadius(6)

      // ===== 按钮组：与主 Stack 同级，声明在后绘制在上，覆盖在卡片之上 =====
      // [REVIEW A7] 按钮文案迁字符串资源（app.string.ScenarioArea_btn_leave/confirm）。
      Column({ space: 12 }) {
        this.circularButton($r('app.string.ScenarioArea_btn_leave'), () => { this.onInterrupt() })
        this.circularButton($r('app.string.ScenarioArea_btn_confirm'), () => { this.onConfirm() })
      }
      .position({ x: '100%', y: '100%' })
      .translate({ x: '-80%', y: '-80%' })
      .margin({ right: 10, bottom: 10 })
    }
    .layoutWeight(1)
    .margin({ top: 10, bottom: 10, left: 20, right: 20 })
  }
}
