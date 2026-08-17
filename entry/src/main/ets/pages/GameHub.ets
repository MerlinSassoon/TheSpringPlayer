// pages/GameHub.ets
// 游戏大厅/Hub：角色（玩家）创建后进入的中枢页。
// 本页只有两块视图内容：
//   - 顶部一行两卡片：时间系统(Day1+时段) | Buff运势(占位)
//   - 中央立绘区（占主视区域；预留横向滑动对象列表接口，本轮单占位）
// 底部为一行四等分导航按钮，点击跳转到各自独立页面：
//   约会 → GameMain | 战斗 → GameBattle | 休闲 → GameRelax | 玩家 → PlayerPanel
// 无子视图、无选中高亮态。
import { GameStateManager } from '../models/GameState'

const TIMES = ['早', '中', '晚']

@Entry
@Component
struct GameHub {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  // 顶部时间系统占位
  @State day: number = 1
  @State timeIndex: number = 0
  // 中央约会对象立绘
  @State hasDateObject: boolean = false
  @State dateName: string = ''
  @State datePersonality: string = ''
  @State dateProfession: string = ''

  aboutToAppear(): void {
    this.refreshDateObject()
  }

  onPageShow(): void {
    // 从创建页/各玩法页返回时刷新立绘
    this.refreshDateObject()
  }

  private refreshDateObject(): void {
    const cur = this.gameStateManager.getState().currentCharacter
    if (cur) {
      this.hasDateObject = true
      this.dateName = cur.name
      this.datePersonality = cur.personality
      this.dateProfession = cur.profession
    } else {
      this.hasDateObject = false
      this.dateName = ''
      this.datePersonality = ''
      this.dateProfession = ''
    }
  }

  // ===== 中央立绘区 =====
  // 预留：未来做成横向滑动对象列表，当前对象即约会对象；本轮单占位。
  @Builder
  buildSpriteArea() {
    Column({ space: 8 }) {
      if (this.hasDateObject) {
        Column({ space: 6 }) {
          // 占位立绘块
          Column()
            .width(140)
            .height(200)
            .backgroundColor('#EBCDB8')
            .borderRadius(8)
            .border({ width: 1, color: '#D9A98E' })
          Text(this.dateName)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.Card_text_color_main'))
          Text(`${this.datePersonality} | ${this.dateProfession}`)
            .fontSize(14)
            .fontColor($r('app.color.Card_text_color_secondary'))
        }
        .justifyContent(FlexAlign.Center)
      } else {
        Column({ space: 8 }) {
          Column()
            .width(140)
            .height(200)
            .backgroundColor('#D8D8D8')
            .borderRadius(8)
            .border({ width: 1, color: '#B0B0B0' })
          Text('无约会对象')
            .fontSize(16)
            .fontColor('#999999')
          Button('创建约会对象')
            .fontSize(14)
            .backgroundColor('#e94560')
            .onClick(() => {
              this.createDateObject()
            })
        }
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  private createDateObject(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/CharacterCreate', params: { mode: 'date' } }).catch((err: Error) => {
      console.error('跳转创建约会对象失败:', err.message)
    })
  }

  // ===== 顶部两卡片 =====
  @Builder
  buildTimeCard() {
    Column({ space: 4 }) {
      Text(`Day ${this.day}`)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.Card_text_color_main'))
      Row() {
        ForEach(TIMES, (t: string, i: number) => {
          Text(t)
            .fontSize(15)
            .fontColor(this.timeIndex === i ? '#e94560' : '#999999')
            .fontWeight(this.timeIndex === i ? FontWeight.Bold : FontWeight.Normal)
            .padding({ left: 6, right: 6 })
            .onClick(() => {
              this.timeIndex = i
            })
        })
      }
    }
    .width('48%')
    .height(76)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(10)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  buildBuffCard() {
    Column({ space: 4 }) {
      Text('运势')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.Card_text_color_main'))
      Text('运势影响数值（占位）')
        .fontSize(12)
        .fontColor($r('app.color.Card_text_color_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('48%')
    .height(76)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(10)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .justifyContent(FlexAlign.Center)
  }

  // ===== 底部导航 =====
  private goBattle(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/GameBattle' }).catch((err: Error) => {
      console.error('[GameHub] 跳转战斗失败:', err.message)
    })
  }
  private goRelax(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/GameRelax' }).catch((err: Error) => {
      console.error('[GameHub] 跳转休闲失败:', err.message)
    })
  }
  private goPlayerPanel(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/PlayerPanel' }).catch((err: Error) => {
      console.error('[GameHub] 跳转玩家面板失败:', err.message)
    })
  }
  private goDate(): void {
    const cur = this.gameStateManager.getState().currentCharacter
    if (!cur) return
    this.getUIContext().getRouter().pushUrl({
      url: 'pages/GameMain',
      params: { characterId: cur.instanceId }
    }).catch((err: Error) => {
      console.error('[GameHub] 跳转约会失败:', err.message)
    })
  }

  @Builder
  buildNav() {
    Row() {
      // 约会：有对象才可点，否则禁灰
      Column() {
        Button('约会')
          .width('100%')
          .height(44)
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor('#e94560')
          .enabled(this.hasDateObject)
          .opacity(this.hasDateObject ? 1.0 : 0.4)
          .onClick(() => {
            this.goDate()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })

      Column() {
        Button('战斗')
          .width('100%')
          .height(44)
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor('#0f3460')
          .onClick(() => {
            this.goBattle()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })

      Column() {
        Button('休闲')
          .width('100%')
          .height(44)
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor('#533483')
          .onClick(() => {
            this.goRelax()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })

      Column() {
        Button('玩家')
          .width('100%')
          .height(44)
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor('#16213e')
          .onClick(() => {
            this.goPlayerPanel()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })
    }
    .width('100%')
    .padding({ left: 6, right: 6, top: 6, bottom: 16 })
  }

  build() {
    Column() {
      // 顶部一行两卡片
      Row({ space: 8 }) {
        this.buildTimeCard()
        this.buildBuffCard()
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 8 })

      // 中央立绘区（公共主体，占主视区域）
      this.buildSpriteArea()

      // 底部导航
      this.buildNav()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }
}
