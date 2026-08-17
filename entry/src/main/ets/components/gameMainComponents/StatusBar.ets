import { CharacterInstance } from '../../models/Character';
import { HpBars } from './HpBars'

@Component
export struct StatusBar {
  @Prop character: CharacterInstance | undefined;
  @Prop role: string = 'character' // 面板角色：'player'（玩家属性）| 'character'（当前人物属性）

  // 三条状态条实时值（由父组件以 @State 传入以实现箭头刷新；
  // 未传时回退到 character.vitals）
  @Prop pleasureBar: number = -1 // 欢愉值
  @Prop pleasureBarCap: number = -1
  @Prop energy: number = -1 // 精力值
  @Prop energyCap: number = -1
  @Prop stamina: number = -1 // 体力值
  @Prop staminaCap: number = -1

  // 玩家面板/人物面板统一按传入的 character 展示；character 为空时兜底占位
  private getDisplayName(): string {
    if (this.character) {
      return this.character.name
    }
    return this.role === 'player' ? '玩家' : '未知'
  }

  private getDisplaySub(): string {
    if (this.character) {
      return `${this.character.personality} | ${this.character.profession}`
    }
    return this.role === 'player' ? '玩家属性占位' : ''
  }

  private rv(v: number, fallback: number): number {
    return v >= 0 ? v : fallback
  }

  private pleasureValue(): number {
    const c = this.character
    const lp = c ? c.lustProfile : undefined
    return this.rv(this.pleasureBar, lp ? lp.pleasureBar : 0)
  }
  private pleasureTotal(): number {
    const c = this.character
    const lp = c ? c.lustProfile : undefined
    return this.rv(this.pleasureBarCap, lp ? lp.pleasureBarCap : 100)
  }
  private energyValue(): number {
    const c = this.character
    return this.rv(this.energy, c ? c.vitals.energy : 0)
  }
  private energyTotal(): number {
    const c = this.character
    return this.rv(this.energyCap, c ? c.vitals.energyCap : 100)
  }
  private staminaValue(): number {
    const c = this.character
    return this.rv(this.stamina, c ? c.vitals.stamina : 0)
  }
  private staminaTotal(): number {
    const c = this.character
    return this.rv(this.staminaCap, c ? c.vitals.staminaCap : 100)
  }

  build() {
    Column({ space: 0 }) {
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

        Row() {
          HpBars({
            pleasureValue: this.pleasureValue(),
            pleasureTotal: this.pleasureTotal(),
            energyValue: this.energyValue(),
            energyTotal: this.energyTotal(),
            staminaValue: this.staminaValue(),
            staminaTotal: this.staminaTotal()
          })
            .width('100%')
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 5 })
      }
    }
    .width('100%')
    .height('15%')
    .padding(10)
  }
}
