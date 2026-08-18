// pages/SaveSlotSelect.ets
// 存档选择界面：进入"继续游戏"后展示所有进度存档。
// 组织：按玩家分组；组标题 = 玩家名；下方为进度列表。
//   - 每组默认显示 2 行，超出显示"展开/折叠"按钮。
//   - 点击某进度 → 加载(设 GameState 的 player+dateList) → 进入大厅 GameHub。
//   - 支持删除进度存档。
import { SaveManager } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { GameStateManager } from '../managers/GameStateManager'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'

// 按玩家分组的临时结构
interface PlayerGroup {
  playerName: string
  slots: SaveSlot[]
}

@Entry
@Component
struct SaveSlotSelect {
  private saveManager: SaveManager | null = null
  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  // 拦截系统返回键：弹出退出确认框
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  @State slots: SaveSlot[] = []
  @State loaded: boolean = false
  // 组展开态（key = playerName）
  @State expandedGroups: Record<string, boolean> = {}
  private readonly maxCollapsedRows = 2

  aboutToAppear(): void {
    this.loadSlots()
  }

  private async init(): Promise<void> {
    if (!this.saveManager) {
      const ctx = Runtime.contextOf(this.getUIContext())
      this.saveManager = await SaveManager.getInstance(ctx)
    }
  }

  private async loadSlots(): Promise<void> {
    await this.init()
    this.slots = await this.saveManager!.getSlots()
    this.loaded = true
  }

  private grouped(): PlayerGroup[] {
    const map = new Map<string, SaveSlot[]>()
    for (const s of this.slots) {
      const list = map.get(s.playerName)
      if (list) {
        list.push(s)
      } else {
        map.set(s.playerName, [s])
      }
    }
    const out: PlayerGroup[] = []
    map.forEach((slots, name) => {
      // 按更新时间倒序
      slots.sort((a, b) => b.updatedAt - a.updatedAt)
      out.push({ playerName: name, slots })
    })
    return out
  }

  private visibleSlots(group: PlayerGroup): SaveSlot[] {
    if (this.expandedGroups[group.playerName] || group.slots.length <= this.maxCollapsedRows) {
      return group.slots
    }
    return group.slots.slice(0, this.maxCollapsedRows)
  }

  private needCollapse(group: PlayerGroup): boolean {
    return group.slots.length > this.maxCollapsedRows
  }

  // ArkTS 不允许对象展开(spread)；用显式复制构建新 Record，触发 @State 整体重赋值刷新
  private withGroupExpanded(name: string, val: boolean): Record<string, boolean> {
    const out: Record<string, boolean> = {}
    const keys = Object.keys(this.expandedGroups)
    for (const k of keys) {
      out[k] = this.expandedGroups[k]
    }
    out[name] = val
    return out
  }

  private fmtTime(ts: number): string {
    const d = new Date(ts)
    const pad = (n: number) => n < 10 ? '0' + n : '' + n
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
  }

  private loadSlot(slot: SaveSlot): void {
    // 加载玩家 + 约会对象列表到全局状态
    this.gameStateManager.setPlayer(slot.player)
    this.gameStateManager.setDateList(slot.dateList)
    // 预留：时间系统 / 运势接口（slot.timeData / slot.buffData 暂不启用）
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/GameHub' })
      .catch((err: Error) => {
        console.error('[SaveSlotSelect] 进入大厅失败:', err.message)
      })
  }

  private confirmDelete(slot: SaveSlot): void {
    this.getUIContext().showAlertDialog({
      title: '删除存档',
      message: `确定删除「${slot.playerName}」的这条进度吗？`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '删除',
        action: () => {
          this.doDelete(slot.slotId).then(() => {})
        }
      }
    })
  }

  private async doDelete(slotId: string): Promise<void> {
    await this.init()
    await this.saveManager!.deleteSlot(slotId)
    await this.loadSlots()
  }

  @Builder
  buildSlotRow(item: SaveSlot) {
    Column() {
      // 第一行：玩家名 + 时间戳；右侧显示"旅客{N}位"（含前两位旅客名））
      Row({ space: 10 }) {
        Text(item.playerName)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_orange'))
        Text(this.fmtTime(item.updatedAt))
          .fontSize(12)
          .fontColor($r('app.color.Card_text_color_secondary'))
        Blank()
        if (item.dateList.length > 0) {
          Text(this.travelerSummary(item))
            .fontSize(12)
            .fontColor($r('app.color.Card_text_color_secondary'))
        }
      }
      .width('100%')

      // 第二行：备注（若存在）+ 右侧 载入/删除
      Row({ space: 10 }) {
        Text(`备注：${this.noteText(item)}...`)
          .fontSize(13)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('载入')
          .fontSize(12)
          .height(28)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor($r('app.color.Card_text_color_orange'))
          .borderRadius(14)
          .onClick(() => {
            this.loadSlot(item)
          })
        Button('删除')
          .fontSize(12)
          .height(28)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .backgroundColor(Color.Transparent)
          .border({ width: 1, color: $r('app.color.Card_border_color') })
          .borderRadius(14)
          .onClick(() => {
            this.confirmDelete(item)
          })
      }
      .width('100%')
      .margin({ top: 6 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(12)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth(1)
    .borderRadius(8)
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 8 })
  }

  // "旅客{N}位：甲、乙、..."，最多前两位名字，超出用 ...
  private travelerSummary(item: SaveSlot): string {
    const n = item.dateList.length
    const names = item.dateList.map(t => t.name)
    let ns = names[0] || ''
    if (names.length >= 2) {
      ns += '、' + names[1]
    }
    if (names.length > 2) {
      ns += '...'
    }
    return `旅客${n}位：${ns}`
  }

  // "备注：{前5字}..."；无备注时返回空串
  private noteText(item: SaveSlot): string {
    const raw = item.note ? item.note.trim() : ''
    if (!raw) {
      return ''
    }
    const clipped = raw.length > 15 ? raw.substring(0, 15) : raw
    return `${clipped}`
  }

  @Builder
  buildGroup(group: PlayerGroup) {
    Column({ space: 6 }) {
      // 组标题
      Row(){
        Text(`${group.playerName}（${group.slots.length}）`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_main'))
          .margin({ top: 8, bottom: 4, left: 5})

        Blank()

        // 展开/折叠按钮
        if (this.needCollapse(group)) {
          Button(this.expandedGroups[group.playerName] ? '收起 ▲' : '展开 ▼')
            .fontSize(12)
            .fontColor($r('app.color.Card_text_color_secondary'))
            .backgroundColor(Color.Transparent)
            .padding({ bottom:0, right: 5})
            .stateEffect(false)
            .onClick(() => {
              this.expandedGroups = this.withGroupExpanded(group.playerName, !this.expandedGroups[group.playerName])
            })
        }
      }
      .width('100%')

      // 进度行
      ForEach(this.visibleSlots(group), (s: SaveSlot) => {
        this.buildSlotRow(s)
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        Text('选择存档')
          .fontSize(24)
          .fontColor($r('app.color.Card_text_color_main'))
          .fontWeight(FontWeight.Bold)
        Blank()
        Button('返回')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.getUIContext().getRouter().back()
          })
      }
      .width('100%')
      .padding({ left: 16, right: 8, top: 12, bottom: 6 })

      if (this.loaded) {
        if (this.slots.length === 0) {
          Column({ space: 8 }) {
            Text('暂无存档')
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_secondary'))
            Text('请先在“开始游戏”中创建玩家')
              .fontSize(13)
              .fontColor($r('app.color.Card_text_color_secondary'))
            Button('开始游戏')
              .fontSize(14)
              .height(40)
              .fontColor(Color.White)
              .backgroundColor('#e94560')
              .borderRadius(20)
              .onClick(() => {
                this.getUIContext().getRouter().replaceUrl({ url: 'pages/CharacterCreate' })
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column({ space: 0 }) {
              ForEach(this.grouped(), (g: PlayerGroup) => {
                this.buildGroup(g)
              })
            }
            .width('100%')
            .padding({ left: 12, right: 12, bottom: 16 })
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.TopStart)
        }
      } else {
        Column() {
          Text('加载中...')
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }
}
