// pages/SaveSlotSelect.ets
// 存档管理页（读档 + 存档全面整合）。
// 通过底部「读档 / 存档」两按钮切换模式：
//   - 读档：每数据槽显示 非可点击备注文本框 + 「载入」+「删除」；点载入进大厅。
//   - 存档：每数据槽显示 可点击备注（就地展开输入框，默认取旧备注或占位）+「覆盖」+「删除」。
// 结构：固定 3 个角色槽(player_1/2/3) × 每槽固定 4 个存档格(cellIndex 0-3)。
//   格位绝对固定：创建时定死、覆盖沿用、删除留空洞、后续存进空格 —— 支持「12空4」「空空3空」等稀疏布局。
// 认领规则：空角色槽（整槽无存档）对任意角色开放，可认领；认领后整槽归该角色（含其空格，他人不可写）。
//   有主角色槽仅其归属角色可写；一角色可认领多个空角色槽（最多 3 个），跨玩家覆盖由 SaveManager 兜底。
// 容量：每个角色槽 ≤4 个存档格；全游戏不同角色总数 ≤3。
// 玩家身份一律以 player.instanceId 识别，不依赖姓名。
import { SaveManager, PLAYER_SLOT_KEYS, MAX_SLOTS_PER_PLAYER } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { GameStateManager } from '../managers/GameStateManager'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'

// 单个固定角色槽的展示视图（固定 4 个存档格，空位为 null；位置由 slotKey + cellIndex 固定）
interface PlayerSaveView {
  slotKey: string // 内置特殊标识：固定角色槽锚点（player_1/2/3），位置不随数据变动
  playerId: string // 该槽当前归属角色身份 id（空槽为空串）
  playerName: string
  isEmpty: boolean // 该角色槽当前无任何存档（空角色槽）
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
  // 重渲染令牌：每次数据 reload 后自增，并被 ForEach key 消费，
  // 强制删除/覆盖后整棵视图树无条件重建（规避 @State 嵌套对象不触发重绘的问题）。
  @State reloadTick: number = 0
  // 展开态（以 playerId 为键，@State 数组保证点击后可靠刷新）
  @State expandedIds: string[] = []
  // 备注编辑/待存态
  @State editingCellKey: string = '' // 正在展开输入框的格子身份
  @State noteDraft: string = '...' // 当前输入框草稿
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
    console.info(`[存档诊断][loadSlots] 读取到 slots 共 ${this.slots!.length} 条 (cellIndex=${this.slots!.map(s => s.cellIndex).join(',')})`)
    this.loaded = true
    this.refreshViews()
    this.reloadTick++ // 强制 UI 重建
  }

  // 按固定角色槽 + 固定数据格位构建视图（位置绝对固定：始终按 PLAYER_SLOT_KEYS 顺序渲染 3 个槽；
  // 每个存档按其 cellIndex 落位，删除留空洞，不等重排 → 支持「12空4」「空空3空」）
  private refreshViews(): void {
    // 兼容缺 playerSlot 的旧存档：按「同玩家既有锚点」或「首个空闲锚点」补全
    const pidAnchor: Record<string, string> = {}
    for (const s of this.slots) {
      if (s.playerSlot) {
        pidAnchor[this.playerIdOf(s)] = s.playerSlot
      }
    }
    const freeIter = PLAYER_SLOT_KEYS.slice()
    for (const s of this.slots) {
      if (!s.playerSlot) {
        let anchor = pidAnchor[this.playerIdOf(s)]
        if (!anchor) {
          anchor = freeIter.find(k => !this.anchorUsed(pidAnchor, k)) || ''
          if (anchor) {
            pidAnchor[this.playerIdOf(s)] = anchor
          }
        }
        s.playerSlot = anchor
      }
    }

    // 固定 3 个角色槽
    const views: PlayerSaveView[] = []
    for (let i = 0; i < PLAYER_SLOT_KEYS.length; i++) {
      const key = PLAYER_SLOT_KEYS[i]
      const zoneSlots = this.slots.filter(s => s.playerSlot === key)
      const cells: (SaveSlot | null)[] = new Array<SaveSlot | null>(MAX_SLOTS_PER_PLAYER).fill(null)
      // 先按已固化的 cellIndex 落位（覆盖后仍留在原格）
      for (const s of zoneSlots) {
        if (s.cellIndex !== undefined && s.cellIndex >= 0 && s.cellIndex < MAX_SLOTS_PER_PLAYER) {
          cells[s.cellIndex] = s
        }
      }
      // 兼容缺 cellIndex 的旧存档：顺序填入首个空格
      let free = 0
      for (const s of zoneSlots) {
        if (s.cellIndex === undefined) {
          while (free < MAX_SLOTS_PER_PLAYER && cells[free] !== null) {
            free++
          }
          if (free < MAX_SLOTS_PER_PLAYER) {
            cells[free] = s
            free++
          }
        }
      }
      const first = zoneSlots.length > 0 ? zoneSlots[0] : null
      const pid = first ? this.playerIdOf(first) : ''
      const name = first && first.player ? first.player.name : (first ? first.playerName : '空玩家位')
      views.push({
        slotKey: key,
        playerId: pid,
        playerName: name,
        isEmpty: zoneSlots.length === 0,
        cells
      })
    }

    this.playerViews = views
    console.info(`[存档诊断][refreshViews] playerViews=${views.length} 区 :: ` +
      views.map(v => `${v.slotKey}[isEmpty=${v.isEmpty}]:` +
        v.cells.map((c, i) => c ? `${i}@${c.slotId}/${c.playerName}` : `${i}空`).join(' ')).join(' || '))
  }

  // 判断某锚点是否已被某玩家占用
  private anchorUsed(pidAnchor: Record<string, string>, anchor: string): boolean {
    for (const k of Object.keys(pidAnchor)) {
      if (pidAnchor[k] === anchor) {
        return true
      }
    }
    return false
  }

  // 展开态判断：以固定玩家槽锚点 slotKey 为键（位置稳定）
  private isExpanded(view: PlayerSaveView): boolean {
    return this.expandedIds.indexOf(view.slotKey) >= 0
  }

  private toggleExpand(view: PlayerSaveView): void {
    const idx = this.expandedIds.indexOf(view.slotKey)
    const next: string[] = []
    for (const e of this.expandedIds) {
      next.push(e)
    }
    if (idx >= 0) {
      next.splice(idx, 1)
    } else {
      next.push(view.slotKey)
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

  // 该角色槽是否归当前角色所有：直接按槽的归属角色 ID(view.playerId) 判定，不遍历存档。
  // view.playerId 由 refreshViews 从该槽的归属角色派生，是本槽的"主人"身份。
  // 支持一个角色认领多个角色槽：只需比对当前角色 ID 与该槽归属即可。
  private isCurrentPlayerOwner(view: PlayerSaveView): boolean {
    const pid = this.currentPlayerId()
    return !!pid && !!view.playerId && view.playerId === pid
  }

  // 该角色槽是否可被当前角色写入：
  //   - 空角色槽（整槽下无任何存档）：对任意角色开放，可认领（无论当前角色是否已有专属槽）。
  //   - 有主的角色槽：仅其归属角色可写（含其空格）；其他角色不可写。
  //   跨角色覆盖由 SaveManager 兜底 + UI 置灰。
  private canSaveInto(view: PlayerSaveView): boolean {
    const pid = this.currentPlayerId()
    if (!pid) {
      return false
    }
    // 空角色槽：任意角色均可认领存档
    if (view.isEmpty) {
      return true
    }
    // 有主角色槽：仅归属角色可写（支持本人认领多个槽 → 全部可用）
    return this.isCurrentPlayerOwner(view)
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
    console.info(`[存档诊断] 点击删除 → deleteSlot(${slotId})`)
    await this.saveManager!.deleteSlot(slotId)
    await this.loadSlots()
    console.info(`[存档诊断] 删除完成，loadSlots 后 slots=${this.slots.length}`)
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

  // 空存档槽的展示文案：优先该空槽自身的「待呈现」备注，否则"备注：..."
  private emptyNoteText(emptyKey: string): string {
    const shown = this.pendingNotes[emptyKey]
    return shown ? `备注：${shown}` : '备注：...'
  }

  // 切换模式或保存后清空待存态
  private clearPending(): void {
    this.editingCellKey = ''
    this.noteDraft = ''
    this.pendingNotes = {}
  }

  // 存档/覆盖动作：target 为要写入的槽位（已有则覆盖；空则新建）。
  // cellIndex = 用户点击的格位序号(0-3)：新建时定死该格位 →「在格4存就固定在格4」，支持稀疏固定布局。
  private confirmStore(view: PlayerSaveView, cell: SaveSlot | null, cellIndex: number): void {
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
          this.doStore(view, cell, cellIndex).then(() => {})
        }
      }
    })
  }

  private async doStore(view: PlayerSaveView, cell: SaveSlot | null, cellIndex: number): Promise<void> {
    await this.init()
    const player = this.gameStateManager.getPlayer()
    if (!player) {
      this.getUIContext().getPromptAction().showToast({ message: '未加载玩家', duration: 2000 })
      return
    }
    // 备注取「待呈现」草稿或原备注：
    //   空槽用其稳定键 empty-<playerSlot>-<cellIndex> 取待呈现备注（与空槽备注编辑器同键），否则用全局 noteDraft。
    const cellKey = cell ? cell.slotId : this.cellKey(view, null, cellIndex)
    const note = this.effectiveNoteForKey(cell, cellKey)
    let ok: boolean = false

    if (cell) {
      // 覆盖已有槽（归属校验由 SaveManager 兜底；沿用原 playerSlot / cellIndex，位置固定不变）
      const update: SaveSlot = {
        slotId: cell.slotId,
        playerName: cell.playerName,
        playerSlot: cell.playerSlot ?? view.slotKey,
        cellIndex: cell.cellIndex ?? cellIndex,
        createdAt: cell.createdAt,
        updatedAt: Date.now(),
        note,
        player,
        dateList: this.gameStateManager.getDateList(),
        timeData: cell.timeData,
        buffData: cell.buffData
      }
      ok = await this.saveManager!.saveSlot(update)
    } else {
      // 新建空槽：固定到当前玩家区锚点 + 用户点击的格位 cellIndex（不移动到别处，位置固定）
      const name = player.name
      const slot: SaveSlot = {
        slotId: this.saveManager!.generateSlotId(),
        playerName: name,
        playerSlot: view.slotKey,
        cellIndex,
        createdAt: Date.now(),
        updatedAt: Date.now(),
        note,
        player,
        dateList: this.gameStateManager.getDateList()
      }
      ok = await this.saveManager!.saveSlot(slot)
    }
    this.clearPending()
    await this.loadSlots()
    console.info(`[存档诊断] 覆盖/新建完成 ok=${ok}，loadSlots 后 slots=${this.slots.length}`)
    if (!ok) {
      this.getUIContext().getPromptAction().showToast({ message: '保存失败：已达存档上限', duration: 2000 })
    }
  }

  // 保存时取值：有格取 effectiveNote；空槽优先取该空槽的「待呈现」备注，否则取全局 noteDraft
  private effectiveNoteForKey(cell: SaveSlot | null, cellKey: string): string {
    if (!cell) {
      if (this.pendingNotes[cellKey] !== undefined) {
        return this.pendingNotes[cellKey].trim()
      }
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
    return `empty-${view.slotKey}-${idx}`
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
      Row({ space: 15}) {
        Row() {
          if (this.mode === 'save' && this.editingCellKey === this.cellKey(view, null, idx)) {
            // 存档模式 + 正在编辑该空槽备注 → 就地输入框
            TextInput({ text: this.noteDraft })
              .width('100%')
              .height(28)
              .fontSize(13)
              .backgroundColor($r('app.color.Card_secondary_color'))
              .fontColor($r('app.color.Card_text_color_secondary'))
              .placeholderColor($r('app.color.Card_shadow_color'))
              .onChange((v: string) => {
                this.noteDraft = v
              })
              .onSubmit(() => {
                this.confirmNote(this.cellKey(view, null, idx))
              })
          } else {
            // 显示：仅呈现该空槽自身的「待呈现」备注，未设置则"备注：..."
            Text(this.emptyNoteText(this.cellKey(view, null, idx)))
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_secondary'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => {
                // 仅存档模式且该空槽可写时，可点击输入备注
                if (this.mode === 'save' && this.isWritable(view)) {
                  this.openEditor(this.cellKey(view, null, idx), '')
                }
              })
          }
        }
        .height(28)
        .layoutWeight(1)

        if (this.mode === 'save') {
          // 覆盖按钮：可写才可点；归属当前角色时用橙色强调
          Button('覆盖')
            .fontSize(12)
            .height(28)
            .fontColor(this.isWritable(view) ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
            .backgroundColor(this.isWritable(view) ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_embedded_color'))
            .enabled(this.isWritable(view))
            .opacity(this.isWritable(view) ? 1.0 : 0.4)
            .borderRadius(14)
            .onClick(() => {
              this.confirmStore(view, null, idx)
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
              Text(`备注：${this.effectiveNote(cell, this.cellKey(view, cell, idx))}...`)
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
                this.confirmStore(view, cell, idx)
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
  buildPlayerView(view: PlayerSaveView) {
    Column() {
      Row() {
        Text(this.headerOf(view))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.headerColor(view))
          .margin({ top: 8, bottom: 4, left: 5 })
          .layoutWeight(1)
        Button(this.isExpanded(view) ? '收起 ▲' : '展开 ▼')
          .fontSize(12)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .backgroundColor(Color.Transparent)
          .padding({ bottom: 0, right: 5 })
          .stateEffect(false)
          .onClick(() => {
            this.toggleExpand(view)
          })
      }
      .width('100%')

      if (this.isExpanded(view)) {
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

  // 玩家标题：固定槽位锚点 + 归属玩家（空槽标记为"空"，不显示次数）
  private headerOf(view: PlayerSaveView): string {
    if (view.isEmpty) {
      return '空槽'
    }
    return `${view.playerName}  #${this.shortId(view.playerId)}`
  }

  private shortId(id: string): string {
    if (!id) {
      return ''
    }
    return id.length > 8 ? id.substring(id.length - 8) : id
  }

  // 角色槽标题颜色：归属当前角色可存档可高亮 → main；否则 secondary
  private headerColor(view: PlayerSaveView): Resource {
    return this.viewHighlightable(view)
      ? $r('app.color.Card_text_color_main')
      : $r('app.color.Card_text_color_secondary')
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
            ForEach(this.playerViews, (v: PlayerSaveView) => {
              this.buildPlayerView(v)
            }, (v: PlayerSaveView) => `${v.slotKey}-${this.reloadTick}`)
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
