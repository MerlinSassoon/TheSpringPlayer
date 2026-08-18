// components/SavePlayerZone.ets
// 存档「玩家分区」纯展示组件（存档选择页的单个固定角色槽）。
// 职责：按传入的 PlayerSaveView 领域视图渲染「标题 + 展开/收起 + 4 个数据格卡片」。
// 设计遵循 ARCHITECTURE.md 铁律：
//   - 纯展示/纯交互，不 import 任何 manager/单例；数据类型(PlayerSaveView/SaveSlot)仅作只读类型引用。
//   - 所有状态由父级通过 @Prop 注入，所有动作经回调(onToggleExpand/onLoadCell/...) 上抛。
// 页面持有：mode / expandedIds / editingCellKey / noteDraft / pendingNotes 与全部业务动作。

import { PlayerSaveView } from '../managers/SaveManager'
import { SaveSlot } from '../models/SaveSlot'
import { SaveNote } from './SaveNote'

// @Prop 引用型默认值（父级绑定前使用；绑定后以父级传入的深拷贝为准）
const DEFAULT_VIEW: PlayerSaveView = {
  slotKey: '',
  playerId: '',
  playerName: '',
  isEmpty: false,
  cells: []
}

@Component
export struct SavePlayerZone {
  // ===== Props：页面持有的只读状态（本组件不修改，仅展示） =====
  @Prop mode: 'load' | 'save' = 'load'
  @Prop view: PlayerSaveView = DEFAULT_VIEW
  @Prop isExpanded: boolean = false
  // 该槽是否可写（= 页面 isWritable(view)：存档模式 且 当前玩家可写入）
  @Prop writable: boolean = false
  // 正在展开输入框的格子身份
  @Prop editingCellKey: string = ''
  // 输入框草稿
  @Prop noteDraft: string = ''
  // 已回车确认但尚未覆盖的各格「待呈现」备注（key=格子键）
  @Prop pendingNotes: Record<string, string> = {}

  // ===== 事件：一律上抛给页面处理（页面持有状态与动作） =====
  onToggleExpand: () => void = () => {}
  onLoadCell: (cell: SaveSlot) => void = () => {}
  onDeleteCell: (cell: SaveSlot) => void = () => {}
  onStoreCell: (cell: SaveSlot | null, idx: number) => void = () => {}
  onNoteEdit: (key: string, currentNote: string) => void = () => {}
  onNoteSubmit: (key: string) => void = () => {}
  onDraftChange: (value: string) => void = () => {}

  // ===== 展示推导（纯函数，无状态） =====

  // 格子稳定键：有数据用 slotId；空槽用 empty-<slotKey>-<idx>
  private cellKey(cell: SaveSlot | null, idx: number): string {
    if (cell) {
      return cell.slotId
    }
    return `empty-${this.view.slotKey}-${idx}`
  }

  // 有数据格子最终展示/保存的备注：优先待呈现草稿，否则取存档原备注
  private effectiveNote(cell: SaveSlot, idx: number): string {
    const key = this.cellKey(cell, idx)
    if (this.pendingNotes[key] !== undefined) {
      return this.pendingNotes[key].trim()
    }
    return (cell.note ?? '').trim()
  }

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

  private shortId(id: string): string {
    if (!id) {
      return ''
    }
    return id.length > 8 ? id.substring(id.length - 8) : id
  }

  // 玩家标题：固定槽位锚点 + 归属玩家（空槽标记为"空"）
  private headerOf(): string {
    if (this.view.isEmpty) {
      return '空槽'
    }
    return `${this.view.playerName}  #${this.shortId(this.view.playerId)}`
  }

  // 标题是否高亮：读档模式恒高亮；存档模式仅当前玩家可写（= writable）时可高亮
  private viewHighlightable(): boolean {
    return this.mode === 'load' ? true : this.writable
  }

  private headerColor(): Resource {
    return this.viewHighlightable()
      ? $r('app.color.Card_text_color_main')
      : $r('app.color.Card_text_color_secondary')
  }

  // ===== 单个数据格（读档 / 存档模式共用外壳，按钮按模式区分） =====
  @Builder
  buildCell(cell: SaveSlot | null, idx: number) {
    if (!cell) {
      // ===== 空档占位 =====
      Row({ space: 15 }) {
        SaveNote({
          content: this.pendingNotes[this.cellKey(null, idx)] ?? '',
          editable: this.mode === 'save' && this.editingCellKey === this.cellKey(null, idx),
          writable: this.writable,
          draft: this.noteDraft,
          noteKey: this.cellKey(null, idx),
          onEdit: (key: string) => {
            this.onNoteEdit(key, '')
          },
          onSubmit: (key: string) => {
            this.onNoteSubmit(key)
          },
          onDraftChange: (v: string) => {
            this.onDraftChange(v)
          }
        })
        .layoutWeight(1)

        if (this.mode === 'save') {
          // 覆盖按钮：可写才可点；归属当前角色时用橙色强调
          Button('覆盖')
            .fontSize(12)
            .height(28)
            .fontColor(this.writable ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
            .backgroundColor(this.writable ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_embedded_color'))
            .enabled(this.writable)
            .opacity(this.writable ? 1.0 : 0.4)
            .borderRadius(14)
            .onClick(() => {
              this.onStoreCell(null, idx)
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

        // 第二行：备注（统一格式）+ 操作按钮
        Row({ space: 10 }) {
          SaveNote({
            content: this.effectiveNote(cell, idx),
            editable: this.mode === 'save' && this.editingCellKey === this.cellKey(cell, idx),
            writable: this.writable,
            draft: this.noteDraft,
            noteKey: this.cellKey(cell, idx),
            onEdit: (key: string) => {
              this.onNoteEdit(key, cell.note ?? '')
            },
            onSubmit: (key: string) => {
              this.onNoteSubmit(key)
            },
            onDraftChange: (v: string) => {
              this.onDraftChange(v)
            }
          })
          .layoutWeight(1)

          if (this.mode === 'save') {
            // 覆盖按钮始终显示；非本人 ID 或无身份时置灰（不消失）
            Button('覆盖')
              .fontSize(12)
              .height(28)
              .fontColor(this.writable ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
              .backgroundColor(this.writable ? $r('app.color.Card_text_color_orange') : $r('app.color.Card_embedded_color'))
              .enabled(this.writable)
              .opacity(this.writable ? 1.0 : 0.4)
              .borderRadius(14)
              .onClick(() => {
                this.onStoreCell(cell, idx)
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
                this.onLoadCell(cell)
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
              this.onDeleteCell(cell)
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

  // ===== 玩家槽：标题 + 展开/收起 + 数据格 =====
  build() {
    Column() {
      Row() {
        Text(this.headerOf())
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.headerColor())
          .margin({ top: 8, bottom: 4, left: 5 })
          .layoutWeight(1)
        Button(this.isExpanded ? '收起 ▲' : '展开 ▼')
          .fontSize(12)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .backgroundColor(Color.Transparent)
          .padding({ bottom: 0, right: 5 })
          .stateEffect(false)
          .onClick(() => {
            this.onToggleExpand()
          })
      }
      .width('100%')

      if (this.isExpanded) {
        ForEach([0, 1, 2, 3], (i: number) => {
          this.buildCell(this.view.cells[i], i)
        })
      } else {
        // 收起默认展示前两项
        this.buildCell(this.view.cells[0], 0)
        this.buildCell(this.view.cells[1], 1)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
