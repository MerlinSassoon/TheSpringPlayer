// pages/SaveSlotSelect.ets
// 存档管理页（读档 + 存档全面整合）。
// 通过底部「读档 / 存档」两按钮切换模式：
//   - 读档：每数据槽显示 非可点击备注文本框 + 「载入」+「删除」；点载入进大厅。
//   - 存档：每数据槽显示 可点击备注（就地展开输入框，默认取旧备注或占位）+「覆盖」+「删除」。
// 结构：固定 3 个玩家槽 × 每槽固定 4 个数据槽（空位显示为占位），经「展开 / 收起」折叠。
// 容量约束：每位玩家 ≤ 4 档；全玩家总数 ≤ 3（由 SaveManager 统一校验）。
// 玩家身份一律以 player.instanceId 识别，不依赖姓名。
import { SaveManager } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { GameStateManager } from '../managers/GameStateManager'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'

const MAX_SLOTS_PER_PLAYER = 4
const MAX_PLAYERS = 3

// 单个玩家槽的展示视图（固定 4 个数据格，空位为 null）
interface PlayerSaveView {
  playerId: string
  playerName: string
  isNewPlayer: boolean // 该玩家位当前无存档（空玩家位）
  cells: (SaveSlot | null)[] // 长度固定 4
}

@Entry
@Component
struct SaveSlotSelect {
  private saveManager: SaveManager | null = null
  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  // 拦截系统返回键
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  @State mode: 'load' | 'save' = 'load'
  @State slots: SaveSlot[] = []
  @State loaded: boolean = false
  @State playerViews: PlayerSaveView[] = []
  // 展开态（以 playerId 为键，@State 数组保证点击后可靠刷新）
  @State expandedIds: string[] = []
  // 备注编辑/待存态
  @State editingCellKey: string = '' // 正在展开输入框的格子身份
  @State noteDraft: string = '' // 当前输入框草稿
  @State pendingNotes: Record<string, string> = {} // 已回车确认但尚未覆盖的各格「待呈现」备注（key=格子键）

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    this.mode = (params && params['mode'] === 'save') ? 'save' : 'load'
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
    this.refreshViews()
  }

  private refreshViews(): void {
    const map = new Map<string, SaveSlot[]>()
    for (const s of this.slots) {
      const pid = this.playerIdOf(s)
      const list = map.get(pid)
      if (list) {
        list.push(s)
      } else {
        map.set(pid, [s])
      }
    }

    const tmp: PlayerSaveView[] = []
    map.forEach((list, pid) => {
      list.sort((a, b) => b.updatedAt - a.updatedAt)
      const cells: (SaveSlot | null)[] = []
      for (const s of list) {
        cells.push(s)
      }
      while (cells.length < MAX_SLOTS_PER_PLAYER) {
        cells.push(null)
      }
      const name = list[0] && list[0].player ? list[0].player.name : (list[0] ? list[0].playerName : '')
      tmp.push({ playerId: pid, playerName: name, isNewPlayer: false, cells })
    })

    // 固定 3 个玩家槽（不足用空玩家位补齐）
    while (tmp.length < MAX_PLAYERS) {
      const empty: (SaveSlot | null)[] = []
      for (let i = 0; i < MAX_SLOTS_PER_PLAYER; i++) {
        empty.push(null)
      }
      tmp.push({ playerId: '', playerName: '空玩家位', isNewPlayer: true, cells: empty })
    }

    this.playerViews = tmp
  }

  // 展开态判断：以 playerId 为键（空玩家位用位置号区分）
  private isExpanded(view: PlayerSaveView, index: number): boolean {
    const id = view.isNewPlayer ? `empty-${index}` : view.playerId
    return this.expandedIds.indexOf(id) >= 0
  }

  private toggleExpand(view: PlayerSaveView, index: number): void {
    const id = view.isNewPlayer ? `empty-${index}` : view.playerId
    const idx = this.expandedIds.indexOf(id)
    const next: string[] = []
    for (const e of this.expandedIds) {
      next.push(e)
    }
    if (idx >= 0) {
      next.splice(idx, 1)
    } else {
      next.push(id)
    }
    // 重新赋数组触发 @State 刷新
    this.expandedIds = next
  }

  private playerIdOf(s: SaveSlot): string {
    return s.player && s.player.instanceId ? s.player.instanceId : s.slotId
  }

  private currentPlayerId(): string {
    const p = this.gameStateManager.getPlayer()
    return p ? p.instanceId : ''
  }

  // 该槽位是否可以被当前玩家写入（存档模式下）
  private canSaveInto(view: PlayerSaveView): boolean {
    const pid = this.currentPlayerId()
    if (!pid) {
      return false
    }
    if (view.isNewPlayer) {
      return true // 空玩家位，当前玩家可占用
    }
    return view.playerId === pid
  }

  // 存档模式下该槽是否可写（= 存档模式 且 当前玩家可写入）
  private isWritable(view: PlayerSaveView): boolean {
    return this.mode === 'save' && this.canSaveInto(view)
  }

  // ===== 读档操作 =====
  private loadSlot(slot: SaveSlot): void {
    // 载入玩家 + 约会对象列表到全局状态
    this.gameStateManager.setPlayer(slot.player)
    this.gameStateManager.setDateList(slot.dateList)
    // 预留：时间系统 / 运势接口（slot.timeData / slot.buffData 暂不启用）
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/GameHub' })
      .catch((err: Error) => {
        console.error('[SaveSlotSelect] 进入大厅失败:', err.message)
      })
  }

  // ===== 存档操作 =====
  private confirmDelete(slot: SaveSlot): void {
    this.getUIContext().showAlertDialog({
      title: '删除存档',
      message: `确定删除「${slot.playerName}」的这一条进度吗？`,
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

  // 点击备注：就地展开输入框（仅存档模式）
  private openEditor(key: string, currentNote: string): void {
    this.editingCellKey = key
    // 若该格已有「待呈现」备注则以其为草稿，否则取已有备注
    this.noteDraft = (this.pendingNotes[key] !== undefined) ? this.pendingNotes[key] : currentNote
  }

  // 回车确认：收起输入框，并把草稿写入该格的「待呈现」备注
  private confirmNote(cellKey: string): void {
    const next: Record<string, string> = {}
    for (const k of Object.keys(this.pendingNotes)) {
      next[k] = this.pendingNotes[k]
    }
    next[cellKey] = this.noteDraft
    this.pendingNotes = next
    this.editingCellKey = ''
  }

  // 格子最终展示/保存的备注内容：优先待呈现草稿，否则取存档原备注
  private effectiveNote(cell: SaveSlot, cellKey: string): string {
    if (this.pendingNotes[cellKey] !== undefined) {
      return this.pendingNotes[cellKey].trim()
    }
    return (cell.note ?? '').trim()
  }

  // 切换模式或保存后清空待存态
  private clearPending(): void {
    this.editingCellKey = ''
    this.noteDraft = ''
    this.pendingNotes = {}
  }

  // 存档/覆盖动作：target 为要写入的槽位（已有则覆盖；空则新建）
  private confirmStore(view: PlayerSaveView, cell: SaveSlot | null): void {
    if (!this.canSaveInto(view)) {
      this.getUIContext().getPromptAction().showToast({ message: '只能保存到自己的存档位', duration: 2000 })
      return
    }
    this.getUIContext().showAlertDialog({
      title: cell ? '覆盖存档' : '新建存档',
      message: (cell ? '用当前玩家数据覆盖这一条进度吗？' : '把当前玩家进度保存到该空档吗？'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确定',
        action: () => {
          this.doStore(view, cell).then(() => {})
        }
      }
    })
  }

  private async doStore(view: PlayerSaveView, cell: SaveSlot | null): Promise<void> {
    await this.init()
    const player = this.gameStateManager.getPlayer()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: '未加载玩家', duration: 2000 })
      return
    }
    // 备注取「待呈现」草稿或原备注
    const cellKey = cell ? cell.slotId : ''
    const note = this.effectiveNoteForKey(cell, cellKey)

    if (cell) {
      // 覆盖已有槽（归属校验由 SaveManager 兜底）
      const update: SaveSlot = {
        slotId: cell.slotId,
        playerName: cell.playerName,
        createdAt: cell.createdAt,
        updatedAt: Date.now(),
        note,
        player,
        dateList: this.gameStateManager.getDateList(),
        timeData: cell.timeData,
        buffData: cell.buffData
      }
      await this.saveManager!.saveSlot(update)
    } else {
      // 新建空槽（保存当前玩家进度）
      const name = player.name
      const slot: SaveSlot = {
        slotId: this.saveManager!.generateSlotId(),
        playerName: name,
        createdAt: Date.now(),
        updatedAt: Date.now(),
        note,
        player,
        dateList: this.gameStateManager.getDateList()
      }
      await this.saveManager!.saveSlot(slot)
    }
    this.clearPending()
    await this.loadSlots()
  }

  // 保存时取值：有格取 effectiveNote，空档直接取草稿
  private effectiveNoteForKey(cell: SaveSlot | null, cellKey: string): string {
    if (!cell) {
      return this.noteDraft.trim()
    }
    return this.effectiveNote(cell, cellKey)
  }

  // ===== 展示辅助 =====
  private fmtTime(ts: number): string {
    const d = new Date(ts)
    const pad = (n: number) => n < 10 ? '0' + n : '' + n
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
  }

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

  private noteDisplay(cell: SaveSlot | null): string {
    if (!cell) {
      return '...' // 空档备注占位
    }
    const raw = cell.note ? cell.note.trim() : ''
    if (!raw) {
      return '...'
    }
    return raw
  }

  private cellKey(view: PlayerSaveView, cell: SaveSlot | null, idx: number): string {
    if (cell) {
      return cell.slotId
    }
    return `empty-${view.playerId}-${idx}`
  }

  private switchMode(m: 'load' | 'save'): void {
    // 切换模式丢弃未保存的备注编辑/待存态；展开态保留
    this.clearPending()
    this.mode = m
    this.refreshViews()
  }

  // ===== 单个数据槽（读档 / 存档模式共用外壳，内部按钮按模式区分） =====
  @Builder
  buildCell(view: PlayerSaveView, cell: SaveSlot | null, idx: number) {
    if (!cell) {
      // ===== 空档占位 =====
      Row() {
        Row(){
          Text('备注：...')
            .fontSize(14)
            .fontColor($r('app.color.Card_text_color_secondary'))
        }
        .height(28)

        Blank()
        if (this.mode === 'save') {
          // 覆盖按钮始终显示；非本人 ID 或无身份时置灰
          Button('覆盖')
            .fontSize(12)
            .height(28)
            .fontColor(this.isWritable(view) ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
            .backgroundColor(this.isWritable(view) ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_embedded_color'))
            .enabled(this.isWritable(view))
            .opacity(this.isWritable(view) ? 1.0 : 0.4)
            .borderRadius(14)
            .onClick(() => {
              this.confirmStore(view, null)
            })
        }
      }
      .width('100%')
      .padding(12)
      .backgroundColor($r('app.color.Card_embedded_color'))
      .borderColor($r('app.color.Card_border_color'))
      .borderWidth(1)
      .borderStyle(BorderStyle.Dashed)
      .borderRadius(8)
      .margin({ bottom: 8 })
    } else {
      // ===== 有数据的槽 =====
      Column() {
        // 第一行：玩家名 + 时间 + 旅客概况
        Row({ space: 10 }) {
          Text(cell.playerName)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.Card_text_color_orange'))
          Text(this.fmtTime(cell.updatedAt))
            .fontSize(12)
            .fontColor($r('app.color.Card_text_color_secondary'))
          Blank()
          if (cell.dateList.length > 0) {
            Text(this.travelerSummary(cell))
              .fontSize(12)
              .fontColor($r('app.color.Card_text_color_secondary'))
          }
        }
        .width('100%')

        // 第二行：备注（统一带「备注：」前缀）+ 操作按钮
        Row({ space: 10 }) {
          if (this.mode === 'load') {
            // 读档模式：备注不可点击
            Text(`备注：${this.noteDisplay(cell)}`)
              .fontSize(13)
              .fontColor($r('app.color.Card_text_color_secondary'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          } else {
            // 存档模式：本人槽位备注可点击就地编辑，非本人只读
            if (this.editingCellKey === this.cellKey(view, cell, idx)) {
              TextInput({ text: this.noteDraft })
                .width('100%')
                .height(32)
                .layoutWeight(1)
                .fontSize(13)
                .backgroundColor($r('app.color.Card_secondary_color'))
                // 输入框内旧内容用 secondary 色
                .fontColor($r('app.color.Card_text_color_secondary'))
                .placeholderColor($r('app.color.Card_shadow_color'))
                .onChange((v: string) => {
                  this.noteDraft = v
                })
                // 回车确认并收起输入框（保留为待呈现备注）
                .onSubmit(() => {
                  this.confirmNote(this.cellKey(view, cell, idx))
                })
            } else {
              // 优先呈现「回车确认后的待存备注」，否则显示存档原备注
              Text(`备注：${this.effectiveNote(cell, this.cellKey(view, cell, idx))}`)
                .fontSize(13)
                .fontColor(this.isWritable(view) ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .onClick(() => {
                  if (this.isWritable(view)) {
                    this.openEditor(this.cellKey(view, cell, idx), cell.note ?? '')
                  }
                })
            }
          }

          if (this.mode === 'save') {
            // 覆盖按钮始终显示；非本人 ID 或无身份时置灰（不消失）
            Button('覆盖')
              .fontSize(12)
              .height(28)
              .fontColor(this.isWritable(view) ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
              .backgroundColor(this.isWritable(view) ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_embedded_color'))
              .enabled(this.isWritable(view))
              .opacity(this.isWritable(view) ? 1.0 : 0.4)
              .borderRadius(14)
              .onClick(() => {
                this.confirmStore(view, cell)
              })
          }
          if (this.mode === 'load') {
            Button('载入')
              .fontSize(12)
              .height(28)
              .fontColor($r('app.color.Card_text_color_main'))
              .backgroundColor($r('app.color.Card_text_color_orange'))
              .borderRadius(14)
              .onClick(() => {
                this.loadSlot(cell)
              })
          }
          Button('删除')
            .fontSize(12)
            .height(28)
            .fontColor($r('app.color.Card_text_color_secondary'))
            .backgroundColor(Color.Transparent)
            .border({ width: 1, color: $r('app.color.Card_border_color') })
            .borderRadius(14)
            .onClick(() => {
              this.confirmDelete(cell)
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
  }

  // 玩家槽：标题 + 展开/收起 + 数据格
  @Builder
  buildPlayerView(view: PlayerSaveView, index: number) {
    Column() {
      Row() {
        Text(this.headerOf(view))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.viewHighlightable(view) ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
          .margin({ top: 8, bottom: 4, left: 5 })
          .layoutWeight(1)
        Button(this.isExpanded(view, index) ? '收起 ▲' : '展开 ▼')
          .fontSize(12)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .backgroundColor(Color.Transparent)
          .padding({ bottom: 0, right: 5 })
          .stateEffect(false)
          .onClick(() => {
            this.toggleExpand(view, index)
          })
      }
      .width('100%')

      if (this.isExpanded(view, index)) {
        ForEach([0, 1, 2, 3], (i: number) => {
          this.buildCell(view, view.cells[i], i)
        })
      } else {
        // 收起默认展示前两项
        this.buildCell(view, view.cells[0], 0)
        this.buildCell(view, view.cells[1], 1)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // 玩家标题：改为显示当前玩家身份短 ID（去掉「次数/最高次数」）
  private headerOf(view: PlayerSaveView): string {
    if (view.isNewPlayer) {
      return '空玩家位'
    }
    return `${view.playerName}  #${this.shortId(view.playerId)}`
  }

  private shortId(id: string): string {
    if (!id) {
      return ''
    }
    return id.length > 8 ? id.substring(id.length - 8) : id
  }

  private viewHighlightable(view: PlayerSaveView): boolean {
    if (this.mode === 'load') {
      return true
    }
    return this.canSaveInto(view)
  }

  // ===== 底部模式切换 =====
  @Builder
  buildModeBar() {
    Row({ space: 20 }) {
      Button('载入存档')
        .layoutWeight(1)
        .padding({ left: 30, right: 30})
        .fontColor(this.mode === 'load' ? $r('app.color.Card_text_color_main'): Color.White)
        .backgroundColor(this.mode === 'load' ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_shadow_color'))
        .onClick(() => {
          this.switchMode('load')
        })
      Button('覆盖存档')
        .layoutWeight(1)
        .padding({ left: 30, right: 30})
        .fontColor(this.mode === 'save' ? $r('app.color.Card_text_color_main'): Color.White)
        .backgroundColor(this.mode === 'save' ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_shadow_color'))
        .onClick(() => {
          this.switchMode('save')
        })
    }
    .width('80%')
    .borderColor($r('app.color.Card_border_color'))
    .margin({ top: 20, bottom: 20 })
  }

  build() {
    Column() {
      Row() {
        Text(this.mode === 'load' ? '载入存档' : '覆盖存档')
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

      if (!this.loaded) {
        Column() {
          Text('加载中...')
            .fontSize(16)
            .fontColor($r('app.color.Card_text_color_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 0 }) {
            ForEach(this.playerViews, (v: PlayerSaveView, index: number) => {
              this.buildPlayerView(v, index)
            })
            if (this.mode === 'load' && this.slots.length === 0) {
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
              .margin({ top: 24 })
            }
          }
          .width('100%')
          .padding({ left: 12, right: 12, bottom: 16 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }

      // 底部模式切换
      this.buildModeBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }
}
