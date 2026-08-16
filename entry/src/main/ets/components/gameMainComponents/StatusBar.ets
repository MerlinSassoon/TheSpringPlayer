import { CharacterInstance } from '../../models/Character';
import { HpBars, getHealthColor } from './HpBars'

const HpBarList = ["欢愉", "精力", "体力"]

@Component
export struct StatusBar {
  @Prop character: CharacterInstance | undefined;
  @State currentHpBarIndex: number = 0

  build() {
    Column({space: 0}) {
      if (this.character) {
        Column({ space: 2 }) {
          Text(`${this.character.name}`)
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_main'))
            .fontWeight(FontWeight.Bold)
          Text(`${this.character.basePersonality} | ${this.character.profession}`)
            .fontSize(14)
            .fontColor($r('app.color.Card_text_color_secondary'))
        }


        Row(){
          Stack(){
            Circle()
              .width(25)
              .height(25)
              .fill($r('app.color.Card_base_color'))

            Circle()
              .width(25)
              .height(25)
              .fill(Color.Transparent)
              .stroke(getHealthColor(HpBarList[this.currentHpBarIndex], false))
              .strokeWidth(1.5)

            Text(HpBarList[this.currentHpBarIndex])
              .fontSize(8)
              .fontWeight(FontWeight.Bold)
              .fontColor(getHealthColor(HpBarList[this.currentHpBarIndex], false))
          }
          .onClick(() => {
            this.currentHpBarIndex = (this.currentHpBarIndex + 1) % HpBarList.length
          })

          HpBars({currentHpBarIndex: this.currentHpBarIndex, value: 75, total: 100})
          .width('90%')
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 5})
        .justifyContent(FlexAlign.SpaceBetween)
      }
    }
    .width('100%')
    .height('15%')
    .padding(10)
  }


}