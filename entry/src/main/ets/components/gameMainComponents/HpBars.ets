const HpBarList = ["欢愉", "精力", "体力"]

@Component
export struct HpBars {
  @Prop currentHpBarIndex: number
  @Prop value: number
  @Prop total: number

  build(){
    Column({space: 2}){
      Progress({
        value: this.value,
        total: this.total,
        type: ProgressType.Capsule
      })
        .width('100%')
        .height(8)
        .color(getHealthColor(HpBarList[this.currentHpBarIndex], false))
        .backgroundColor(getHealthColor(HpBarList[this.currentHpBarIndex], true))
      //.border({width: 0.5, color: Color.Black})
      //.borderRadius(5)

      Progress({
        value: this.value,
        total: this.total,
        type: ProgressType.Capsule
      })
        .width('100%')
        .height(4)
        .color(getHealthColor(HpBarList[(this.currentHpBarIndex + 1) % HpBarList.length], false))
        .backgroundColor(getHealthColor(HpBarList[(this.currentHpBarIndex + 1) % HpBarList.length], true))

      Progress({
        value: this.value,
        total: this.total,
        type: ProgressType.Capsule
      })
        .width('100%')
        .height(4)
        .color(getHealthColor(HpBarList[(this.currentHpBarIndex + 2) % HpBarList.length], false))
        .backgroundColor(getHealthColor(HpBarList[(this.currentHpBarIndex + 2) % HpBarList.length], true))

    }

  }
}

export function getHealthColor(name: string, isSub: boolean): string | Color {
  let barColor: string | Color = ''
  switch(name){
    case '欢愉':
      if(!isSub){
        barColor = '#FF2E4C'
      }else{
        barColor = '#FFD6DE'
      }
      break;
    case '精力':
      if(!isSub){
        barColor = '#FFB347'
      }else{
        barColor = '#FCE8CB'
      }
      break;
    case '体力':
      if(!isSub){
        barColor = '#00D2FF'
      }else{
        barColor = '#B3F0FF'
      }
      break;
    default:
      if(!isSub){
        barColor = Color.Green
      }else{
        barColor = Color.White
      }
      break;
  }
  return barColor;
}

