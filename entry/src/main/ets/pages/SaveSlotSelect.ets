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
import { SaveManager, PlayerSaveView } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { SavePlayerZone } from '../components/SavePlayerZone'
import { GameStateManager } from '../managers/GameStateManager'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'
import {
  pageTitleModifier,
  returnButtonModifier,
  createButtonModifier,
  sectionLabelModifier,
  toggleButtonModifier,
  normalButtonModifier,
} from '../styles/CharacterCreateStyles'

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
    this.loaded = true
    this.refreshViews()
    this.reloadTick++ // 强制 UI 重建
  }

  // 按固定角色槽 + 固定数据格位构建视图（领域推导已收敛到 SaveManager.buildPlayerViews，
  // 页面只负责调用并刷 @State；含旧档兼容补全/锚点分配/格位落位等纯领域逻辑）
  private refreshViews(): void {
    const views = this.saveManager!.buildPlayerViews(this.slots)
    this.playerViews = views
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

  private currentPlayerId(): string {
    const p = this.gameStateManager.getPlayer()
    return p ? p.instanceId : ''
  }

  // 该角色槽是否归当前角色所有（规则已收敛到 SaveManager.isCurrentPlayerOwner，
  // 此处仅取当前玩家身份传入，避免页内重复实现）
  private isCurrentPlayerOwner(view: PlayerSaveView): boolean {
    return this.saveManager!.isCurrentPlayerOwner(view, this.currentPlayerId())
  }

  // 该角色槽是否可被当前角色写入（规则已收敛到 SaveManager.canSaveInto：
  // 空角色槽对任意角色开放可认领；有主槽仅归属角色可写；跨角色覆盖由 SaveManager 兜底 + UI 置灰）
  private canSaveInto(view: PlayerSaveView): boolean {
    return this.saveManager!.canSaveInto(view, this.currentPlayerId())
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
    .width('100%')
    .margin({ bottom: 20 })
    .padding({ left: 15, right: 15})
  }

  build() {
    Column() {
      Text(this.mode === 'load' ? '载入存档' : '覆盖存档')
        .attributeModifier(pageTitleModifier())
        .width('100%')
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth({ bottom: 2 })
        .padding({ left: 15, top: 20, bottom: 10 })
        .margin({ bottom: 15})

      Button('返回')
        .attributeModifier(returnButtonModifier())
        .onClick(() => {
          this.getUIContext().getRouter().back()
        })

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
          Column({ space: 12 }) {
            ForEach(this.playerViews, (v: PlayerSaveView) => {
              SavePlayerZone({
                mode: this.mode,
                view: v,
                isExpanded: this.isExpanded(v),
                writable: this.isWritable(v),
                editingCellKey: this.editingCellKey,
                noteDraft: this.noteDraft,
                pendingNotes: this.pendingNotes,
                onToggleExpand: () => {
                  this.toggleExpand(v)
                },
                onLoadCell: (cell: SaveSlot) => {
                  this.loadSlot(cell)
                },
                onDeleteCell: (cell: SaveSlot) => {
                  this.confirmDelete(cell)
                },
                onStoreCell: (cell: SaveSlot | null, idx: number) => {
                  this.confirmStore(v, cell, idx)
                },
                onNoteEdit: (key: string, currentNote: string) => {
                  this.openEditor(key, currentNote)
                },
                onNoteSubmit: (key: string) => {
                  this.confirmNote(key)
                },
                onDraftChange: (value: string) => {
                  this.noteDraft = value
                }
              })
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
          .padding({ left: 15, right: 15 })
        }
        .layoutWeight(1)
        .margin({ bottom: 20})
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }

      // 底部模式切换
      this.buildModeBar()
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.Background_color'))
  }
}
