// components/SaveNote.ets
// 槽位「备注」统一展示/编辑组件（空数据槽与有数据槽共用）：
//   - 文本统一 13 号；可点(=可写)时 main 色，不可点时 secondary 色。
//   - 展示格式固定：「备注：」前缀 + 内容；内容无→「...」；>15 字符→取前 15 字符 +「...」。
//   - 点击（可写时）→ 就地展开输入框；回车确认回收。
// 组件只负责「一个备注的展示形态」，取数/键/落库均由父组件负责（避免状态下沉、保持可复用）。

const NOTE_PREFIX: string = '备注：'
const NOTE_EMPTY: string = '...'
const NOTE_MAX_LEN: number = 15

// 备注展示文案：前缀固定不计入截断；内容为空→「...」；超长→前 15 字符 +「...」
export function formatNote(content: string): string {
  const c = (content ?? '').trim()
  if (!c) {
    return NOTE_PREFIX + NOTE_EMPTY
  }
  const shown = c.length > NOTE_MAX_LEN ? c.substring(0, NOTE_MAX_LEN) + '...' : c
  return NOTE_PREFIX + shown
}

@Component
export struct SaveNote {
  // 原始备注内容（不含前缀，父组件已取好「待呈现/已保存」的值）
  @Prop content: string = ''
  // 是否编辑态（= 该格正展开输入框）
  @Prop editable: boolean = false
  // 是否可写（可写 → 可点、main 色；否则 secondary、不可点）
  @Prop writable: boolean = false
  // 输入框草稿（受控：父组件 @State 持有，onChange 回传）
  @Prop draft: string = ''
  // 本格稳定键（空槽用 empty-<slotKey>-<idx>，有数据槽用 slotId）；非展示 @Prop，仅用于回调上抛
  noteKey: string = ''

  // 事件回调（父组件持有状态与动作，子组件只上抛）
  onEdit: (key: string) => void = (key: string) => {}
  onSubmit: (key: string) => void = (key: string) => {}
  onDraftChange: (value: string) => void = (value: string) => {}

  build() {
    if (this.editable) {
      TextInput({ text: this.draft })
        .width('100%')
        .height(28)
        .fontSize(13)
        .backgroundColor($r('app.color.Card_secondary_color'))
        .fontColor($r('app.color.Card_text_color_secondary'))
        .placeholderColor($r('app.color.Card_shadow_color'))
        .onChange((v: string) => {
          this.onDraftChange(v)
        })
        .onSubmit(() => {
          this.onSubmit(this.noteKey)
        })
    } else {
      Text(formatNote(this.content))
        .height(28)
        .lineHeight(28)
        .fontSize(13)
        .fontColor(this.writable ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
        .layoutWeight(1)
        .maxLines(1)
        .onClick(() => {
          if (this.writable) {
            this.onEdit(this.noteKey)
          }
        })
    }
  }
}
