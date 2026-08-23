// pages/GameHub.ets
// 游戏大厅/Hub：角色（玩家）创建后进入的中枢页。
// 本页只有两块视图内容：
//   - 顶部一行两卡片：时间系统(Day1+时段) | Buff运势(占位)
//   - 中央立绘区：横向滑动对象列表（已创建对象），尾部固定灰色"创建"占位
// 底部为一行四等分导航按钮，点击跳转到各自独立页面：
//   约会 → GameMain | 战斗 → GameBattle | 休闲 → GameRelax | 玩家 → PlayerPanel
// 无子视图、无选中高亮态。
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterInstance } from '../models/Character'
import { PortraitCarousel, PortraitItem } from '../components/PortraitCarousel'
import { display } from '@kit.ArkUI'
import { AppExit } from '../utils/AppExit'

const TIMES = ['早', '中', '晚']

@Entry
@Component
struct GameHub {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  // 顶部时间系统占位
  @State day: number = 1
  @State timeIndex: number = 0
  // 中央对象列表（dateList + 尾部创建槽 = 轮转数组）
  @State dateList: CharacterInstance[] = []
  @State carouselIndex: number = 0
  // 图片宽 = 屏幕 60%（vp）
  @State portraitWidth: number = 200
  // 缓存的轮盘项（@State 使 @Prop items 能随重建同步更新；仅在 dateList 变化时重建）
  @State itemsCache: PortraitItem[] = []

  aboutToAppear(): void {
    // 图片宽 = 屏幕宽度的 75%（px→vp），含最小下限保护，避免换算异常导致宽度过小不可见
    try {
      const d = display.getDefaultDisplaySync()
      const w = this.getUIContext().px2vp(d.width * 0.75)
      this.portraitWidth = w > 120 ? w : 200
    } catch (e) {
      this.portraitWidth = 200
    }
    this.refreshDateList()
  }

  onPageShow(): void {
    // 从创建页/各玩法页返回时刷新列表，并定位到“当前选中对象”
    this.refreshDateList()
  }

  // 拦截系统返回键：弹出退出确认框（返回 true 阻止 pop 页面栈）
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  private refreshDateList(): void {
    this.dateList = this.gameStateManager.getDateList()
    this.rebuildItemsCache()
    // 记住上次选中：优先定位到 currentCharacter
    const cur = this.gameStateManager.getState().currentCharacter
    if (cur) {
      const idx = this.dateList.findIndex(c => c.instanceId === cur.instanceId)
      this.carouselIndex = idx >= 0 ? idx : 0
    } else {
      this.carouselIndex = 0
    }
  }

  // 重建轮盘项缓存（dateList 各对象 + 尾部创建槽）
  private rebuildItemsCache(): void {
    this.itemsCache = []
    for (const obj of this.dateList) {
      this.itemsCache.push({
        isCreateSlot: false,
        obj,
        portrait: $r('app.media.portrait_placeholder')
      })
    }
    // 尾部灰色创建槽（固定最后一位；作为有对象时下一循环回到第一个）
    this.itemsCache.push({
      isCreateSlot: true,
      obj: null,
      portrait: $r('app.media.portrait_create')
    })
  }

  private onCarouselIndexChange(index: number): void {
    const n = this.dateList.length
    // 若当前项不是创建槽，将其设为 currentCharacter（约会目标）
    if (index < n && this.dateList[index]) {
      this.gameStateManager.setCurrentCharacter(this.dateList[index])
    }
  }

  private onCreateTap(): void {
    this.createDateObject()
  }

  // 点击中央立绘（约会对象）→ 进入旅客面板
  private goTravelerPanel(index: number): void {
    if (index >= this.dateList.length) {
      return // 点中的是创建槽，不进入
    }
    const sel = this.dateList[index]
    if (!sel) {
      return
    }
    this.gameStateManager.setCurrentCharacter(sel)
    this.getUIContext().getRouter().pushUrl({ url: 'pages/PlayerPanel', params: { mode: 'traveler' } }).catch((err: Error) => {
      console.error('[GameHub] 跳转旅客面板失败:', err.message)
    })
  }

  // ===== 中央立绘区（横向轮盘） =====
  @Builder
  buildSpriteArea() {
    Column({ space: 8 }) {
      PortraitCarousel({
        items: this.itemsCache,
        itemWidth: this.portraitWidth,
        curIndex: $carouselIndex,
        onIndexChange: (index: number) => { this.onCarouselIndexChange(index) },
        onCreateTap: () => { this.onCreateTap() },
        onItemTap: (index: number) => { this.goTravelerPanel(index) }
      })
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
    .width('46%')
    .height(76)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(10)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .justifyContent(FlexAlign.Center)
    .shadow({
      radius: 25,
      color: $r('app.color.Component_Shadow'),
      offsetX: 0,
      offsetY: 8
    })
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
    .width('46%')
    .height(76)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(10)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .justifyContent(FlexAlign.Center)
    .shadow({
      radius: 25,
      color: $r('app.color.Component_Shadow'),
      offsetX: 0,
      offsetY: 8
    })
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
    this.getUIContext().getRouter().pushUrl({ url: 'pages/PlayerPanel', params: { mode: 'player' } }).catch((err: Error) => {
      console.error('[GameHub] 跳转玩家面板失败:', err.message)
    })
  }
  private goDate(): void {
    const sel = this.dateList[this.carouselIndex]
    if (!sel) return
    // 旅客自动化（TRAVELER_AUTOMATION_IMPL.md §D5）：约会入口统一改走场景（GameRelax），
    // 由场景内选旅客 → 预设动作 → 旅客配合后进 GameMain 回合。
    this.gameStateManager.setCurrentCharacter(sel)
    this.getUIContext().getRouter().pushUrl({
      url: 'pages/GameRelax',
      params: { fromHub: '1', characterId: sel.instanceId }
    }).catch((err: Error) => {
      console.error('[GameHub] 跳转场景失败:', err.message)
    })
  }

  @Builder
  buildNav() {
    Row() {
      // 约会：有对象才可点，否则禁灰
      Column() {
        Button('约会')
          .width('100%')
          .height(64)
          .fontSize(20)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .enabled(this.carouselIndex < this.dateList.length)
          .opacity(this.carouselIndex < this.dateList.length ? 1.0 : 0.4)
          .onClick(() => {
            this.goDate()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })

      Column() {
        Button('战斗')
          .width('100%')
          .height(64)
          .fontSize(20)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .onClick(() => {
            this.goBattle()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })

      Column() {
        Button('休闲')
          .width('100%')
          .height(64)
          .fontSize(20)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .onClick(() => {
            this.goRelax()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })

      Column() {
        Button('玩家')
          .width('100%')
          .height(64)
          .fontSize(20)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .onClick(() => {
            this.goPlayerPanel()
          })
      }
      .layoutWeight(1)
      .padding({ left: 3, right: 3 })
    }
    .width('100%')
    .backgroundColor(Color.White)
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth({ top: 1 })
  }

  build() {
    Column() {
      // 顶部一行两卡片
      Row() {
        this.buildTimeCard()
        this.buildBuffCard()
      }
      .width('100%')
      .padding(20)
      .justifyContent(FlexAlign.SpaceBetween)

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
