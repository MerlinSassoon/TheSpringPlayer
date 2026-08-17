import { CharacterInstance } from '../../models/Character';
import { HpBars, getHealthColor } from './HpBars'

const HpBarList = ["欢愉", "精力", "体力"]

@Component
export struct StatusBar {
  @Prop character: CharacterInstance | undefined;
  @Prop role: string = 'character' // 面板角色：'player'（玩家属性）| 'character'（当前人物属性）
  @Prop pleasureBar: number = 0 // 欢愉条当前值
  @Prop pleasureBarCap: number = 100 // 欢愉条上限
  @State currentHpBarIndex: number = 0

  // 玩家系统未实现，玩家面板暂用占位标题；人物面板显示角色名
  private getDisplayName(): string {
    if (this.role === 'player') {
      return '玩家'
    }
    return this.character ? this.character.name : '未知'
  }

  private getDisplaySub(): string {
    if (this.role === 'player') {
      return '玩家属性占位'
    }
    return this.character
      ? `${this.character.basePersonality} | ${this.character.profession}`
      : ''
  }

  build() {
    Column({space: 0}) {
      if (this.character || this.role === 'player') {
        Column({ space: 2 }) {
          Text(this.getDisplayName())
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_main'))
            .fontWeight(FontWeight.Bold)
          Text(this.getDisplaySub())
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

          HpBars({currentHpBarIndex: this.currentHpBarIndex, value: this.pleasureBar, total: this.pleasureBarCap})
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