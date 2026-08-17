// 三条独立状态条：欢愉值 / 精力值 / 体力值（各含独立 value / total）
export const HpBarList = ["欢愉", "精力", "体力"]

@Component
export struct HpBars {
  // 欢愉值
  @Prop pleasureValue: number
  @Prop pleasureTotal: number
  // 精力值
  @Prop energyValue: number
  @Prop energyTotal: number
  // 体力值
  @Prop staminaValue: number
  @Prop staminaTotal: number

  build() {
    Column({ space: 2 }) {
      // 欢愉值条
      Progress({
        value: this.pleasureValue,
        total: this.pleasureTotal > 0 ? this.pleasureTotal : 1,
        type: ProgressType.Capsule
      })
        .width('100%')
        .height(8)
        .color(getHealthColor(HpBarList[0], false))
        .backgroundColor(getHealthColor(HpBarList[0], true))

      // 精力值条
      Progress({
        value: this.energyValue,
        total: this.energyTotal > 0 ? this.energyTotal : 1,
        type: ProgressType.Capsule
      })
        .width('100%')
        .height(8)
        .color(getHealthColor(HpBarList[1], false))
        .backgroundColor(getHealthColor(HpBarList[1], true))

      // 体力值条
      Progress({
        value: this.staminaValue,
        total: this.staminaTotal > 0 ? this.staminaTotal : 1,
        type: ProgressType.Capsule
      })
        .width('100%')
        .height(8)
        .color(getHealthColor(HpBarList[2], false))
        .backgroundColor(getHealthColor(HpBarList[2], true))
    }
  }
}

export function getHealthColor(name: string, isSub: boolean): string | Color {
  let barColor: string | Color = ''
  switch (name) {
    case '欢愉':
      if (!isSub) {
        barColor = '#FF2E4C'
      } else {
        barColor = '#FFD6DE'
      }
      break
    case '精力':
      if (!isSub) {
        barColor = '#FFB347'
      } else {
        barColor = '#FCE8CB'
      }
      break
    case '体力':
      if (!isSub) {
        barColor = '#00D2FF'
      } else {
        barColor = '#B3F0FF'
      }
      break
    default:
      if (!isSub) {
        barColor = Color.Green
      } else {
        barColor = Color.White
      }
      break
  }
  return barColor
}
