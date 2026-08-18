// components/gameMainComponents/PortraitCarousel.ets
// 横向立绘轮盘（自定义手势版）。
// 行为：
//   - 中央展示“当前项”一张 9:16 大立绘（宽度 = 容器宽，由父容器决定，如 60% 屏宽）。
//   - 预载“上一项/当前项/下一项”三张：滑动时相邻项从不可见(透明度0)淡入，离开中央后淡化消失；不叠加显式遮罩、不依赖裁剪制造“硬消失”。
//   - 相邻项缩小 + 轻微倾斜构建轮盘感。
//   - 项集为“轮转数组”：最后一项的下一个是第一项（无限循环）。
//   - 通过 onIndexChange 回调同步当前选中项。
import { CharacterInstance } from '../../models/Character'

// 轮盘项：约会对象或创建槽
export interface PortraitItem {
  isCreateSlot: boolean
  obj: CharacterInstance | null // 约会对象（创建槽为 null）
  portrait: Resource // 立绘图元（当前统一占位 PNG）
}

@Component
export struct PortraitCarousel {
  @Prop items: PortraitItem[]
  @Prop itemWidth: number = 200 // 图片宽（vp），高度按 9:16 计算
  @Link curIndex: number // 当前中央项的索引（轮转数组下标）
  onIndexChange: (index: number) => void = () => {}
  onCreateTap: () => void = () => {}
  onItemTap: (index: number) => void = () => {}

  private threshold: number = 60 // 切换阈值（px）
  private sideScale: number = 0.6 // 相邻项缩放（<1 缩小，可调）
  private sideTilt: number = 18 // 相邻项倾斜角（度，可调）
  @State private dragOffset: number = 0
  @State private isAnimating: boolean = false

  private total(): number {
    return this.items.length
  }

  private clampIndex(): number {
    const n = this.total()
    if (n === 0) return 0
    return ((this.curIndex % n) + n) % n
  }

  private at(rel: number): PortraitItem | null {
    const n = this.total()
    if (n === 0) return null
    const idx = ((this.clampIndex() + rel) % n + n) % n
    return this.items[idx]
  }

  private itemHeight(): number {
    const imgH = this.itemWidth * 16 / 9
    return imgH + 34
  }

  private imgHeight(): number {
    return this.itemWidth * 16 / 9
  }

  // 相邻项露头偏移量（相邻项中心距中央的跨度）：小于立绘半宽，使相邻立绘在屏内露出左右边缘预览
  private peek(): number {
    return this.itemWidth * 0.65
  }

  // 切换总位移（让相邻项中心从露头位置滑到中央的距离）
  private fullSpan(): number {
    return this.peek()
  }

  // 相邻项所在横向目标位移（上一项在左，下一项在右）
  private targetX(rel: number): number {
    return rel * this.peek()
  }

  // 整体滑动归一化位移（0 为静止；拖到满幅绝对值趋近 1）
  private shiftVal(): number {
    return this.dragOffset / this.fullSpan()
  }

  // 某 slot 当前距中央的连续距离 m（0=完全居中，1=完全到相邻位）。
  // 某项实际中心（归一化）= rel + shiftVal；距中央 0 的距离 = |rel + shiftVal|。
  private distM(rel: number): number {
    const m = Math.abs(rel + this.shiftVal())
    return m > 1 ? 1 : m
  }

  // 每帧不透明度（不区分中央/相邻，统一按距中央距离 m 计算）：
  //   m=0（该项滑到中央）→ 1；m=1（相邻露头位）→ 0.5（屏内预览）。
  //   这样任意一项滑入中央时淡入到 1，滑出到露头位时淡出到 0.5，形成交叉。
  private itemOpacity(rel: number): number {
    const m = this.distM(rel)
    const v = 1 - 1 * m
    if (v < 0) return 0
    if (v > 1) return 1
    return v
  }

  // 某 slot 的偏离方向（用于倾斜正负）：该项相对中央的位置符号
  private tiltSign(rel: number): number {
    const d = rel + this.shiftVal()
    return d >= 0 ? 1 : -1
  }

  // 每帧缩放：居中=1，完全偏出=sideScale，随距中央距离 m 平滑过渡
  private itemScale(rel: number): number {
    const m = this.distM(rel)
    return 1 - (1 - this.sideScale) * m
  }

  // 每帧倾斜角：居中=0，完全偏出=±sideTilt，随距中央距离 m 平滑过渡
  private itemTilt(rel: number): number {
    const m = this.distM(rel)
    return this.tiltSign(rel) * m * this.sideTilt
  }

  private isCreate(rel: number): boolean {
    const item = this.at(rel)
    return !!item && item.isCreateSlot
  }

  @Builder
  renderItem(rel: number) {
    if (this.isCreate(rel)) {
      Column({space: 10}) {
        Image($r('app.media.portrait_create'))
          .width('100%')
          .height(this.imgHeight())
          .borderRadius(10)
          .border({ width: 1, color: '#B0B0B0' })
          .objectFit(ImageFit.Cover)
          .onClick(() => {
            if (rel === 0) {
              this.onCreateTap()
            }
          })
        Text('创建对象')
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
          .margin({ top: 4 })
      }
      .width(this.itemWidth)
      .height(this.itemHeight())
      .scale({ x: this.itemScale(rel), y: this.itemScale(rel) })
      .rotate({ x: 0, y: 0, z: 1, angle: this.itemTilt(rel) })
      .translate({ x: this.targetX(rel) + this.dragOffset })
      .opacity(this.itemOpacity(rel))
    } else {
      Column({space: 10}) {
        Image(this.portraitOf(rel))
          .width('100%')
          .height(this.imgHeight())
          .borderRadius(10)
          .border({ width: 1, color: '#D9A98E' })
          .objectFit(ImageFit.Cover)
        // 旅客面板入口迁移到立绘下方的姓名文本上（点击立绘不再进入旅客面板）
        Text(this.nameOf(rel))
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
          .fontWeight(FontWeight.Bold)
          .margin({ top: 4 })
          .onClick(() => {
            if (rel === 0) {
              this.onItemTap(this.clampIndex())
            }
          })
      }
      .width(this.itemWidth)
      .height(this.itemHeight())
      .scale({ x: this.itemScale(rel), y: this.itemScale(rel) })
      .rotate({ x: 0, y: 0, z: 1, angle: this.itemTilt(rel) })
      .translate({ x: this.targetX(rel) + this.dragOffset })
      .opacity(this.itemOpacity(rel))
    }
  }

  private portraitOf(rel: number): Resource {
    const item = this.at(rel)
    return item ? item.portrait : $r('app.media.portrait_placeholder')
  }

  private nameOf(rel: number): string {
    const item = this.at(rel)
    return (item && item.obj) ? item.obj.name : ''
  }

  private handleDragEnd(): void {
    if (this.isAnimating) return
    const offset = this.dragOffset
    if (Math.abs(offset) > this.threshold) {
      this.isAnimating = true
      const dir: number = offset > 0 ? -1 : 1 // 向右拖→上一项；向左拖→下一项（用于 curIndex 切到上一/下一项）
      // 位移方向与索引方向相反：
      //   - 向左滑(offset<0, dir=+1)：内容应整体左移 fullSpan，把右侧下一项带入中央 → target=负
      //   - 向右滑(offset>0, dir=-1)：内容应整体右移 fullSpan，把左侧上一项带入中央 → target=正
      // 用二元减法 (0 - dir) 代替一元负号，规避 arkts-no-polymorphic-unops 检查
      const target: number = (0 - dir) * this.fullSpan()
      this.getUIContext().animateTo({
        duration: 250,
        curve: Curve.FastOutSlowIn
      }, () => {
        this.dragOffset = target
      })
      setTimeout(() => {
        const n = this.total()
        if (n > 0) {
          const next = (((this.clampIndex() + dir) % n) + n) % n
          this.curIndex = next
          this.onIndexChange(next)
        }
        this.dragOffset = 0
        this.isAnimating = false
      }, 260)
    } else {
      this.getUIContext().animateTo({
        duration: 200,
        curve: Curve.EaseOut
      }, () => {
        this.dragOffset = 0
      })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 上一项 / 当前项 / 下一项（层叠，中央在最上）
      this.renderItem(-1)
      this.renderItem(0)
      this.renderItem(1)
    }
    .width(this.itemWidth)
    .height(this.itemHeight())
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal })
        .onActionUpdate((event: GestureEvent) => {
          if (!this.isAnimating) {
            this.dragOffset = event.offsetX
          }
        })
        .onActionEnd((event: GestureEvent) => {
          this.handleDragEnd()
        })
    )
  }
}
