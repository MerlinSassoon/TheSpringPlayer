// pages/BodySensitivityEditor.ets
// 部位敏感度定制界面（「私密属性」编辑页）。
// 目标角色由路由参数 mode 决定：
//   - mode=player    ：编辑玩家(GameState.player)
//   - mode=traveler  ：编辑当前约会对象(GameState.currentCharacter)
// 数据落点：目标角色实例的 lustProfile.bodySensitivity（20 部位 × base/sync）。
//   —— 仅写内存角色对象（玩家/旅客/当前对象），不直接落存档；
//      跨局保留由「手动到存档界面覆盖/新建」经 deepCopyCharacter 快照承载。
// 数值编辑用原生 Slider（圆形滑块）+ 旁侧可点击数值（点击唤出修改框、回车确定、越界取最值）。
// 范围 0.00 ~ 1.00，步长 0.01。
import { AppExit } from '../utils/AppExit'
import { BODY_PART_NAMES } from '../configs/TraitConfig'
import { CharacterInstance, BodySensitivity } from '../models/Character'
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterManager } from '../managers/CharacterManager'

// 敏感度滑条范围
const SENS_MIN = 0
const SENS_MAX = 1
const SENS_STEP = 0.01

@Entry
@Component
struct BodySensitivityEditor {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  // 编辑目标模式：player | traveler
  private target: string = 'player'
  // 目标角色（只在约见时确定，保存时写回）
  private character: CharacterInstance | null = null
  // 20 部位名称（顺序固定，与 BODY_PART_NAMES 一致）
  private partNames: string[] = []
  // 每部位 base / sync（数值承载，Slider 直接读写；显示时 toFixed(2)）
  @State partBase: number[] = []
  @State partSync: number[] = []
  // 数值「点击编辑」状态（base/sync 各一组）+ 当前打开输入框草稿
  @State baseEditing: boolean[] = []
  @State syncEditing: boolean[] = []
  @State draft: string = '0'

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['mode']) {
      this.target = params['mode']
    }
    this.partNames = BODY_PART_NAMES.slice()
    this.partBase = this.partNames.map(() => 0)
    this.partSync = this.partNames.map(() => 0)
    this.baseEditing = this.partNames.map(() => false)
    this.syncEditing = this.partNames.map(() => false)
    this.loadTarget()
  }

  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  // 按目标模式取角色实例
  private resolveTarget(): CharacterInstance | null {
    if (this.target === 'traveler') {
      return this.gameStateManager.getState().currentCharacter ?? null
    }
    return this.gameStateManager.getPlayer()
  }

  // 载入目标角色现有敏感度（缺失部位回退到默认占位 0.05）
  private loadTarget(): void {
    const c = this.resolveTarget()
    this.character = c
    const defaultSens = CharacterManager.getInstance().createDefaultBodySensitivity()
    const sens = (c && c.lustProfile && c.lustProfile.bodySensitivity)
      ? c.lustProfile.bodySensitivity
      : defaultSens
    for (let i = 0; i < this.partNames.length; i++) {
      const name = this.partNames[i]
      const s: BodySensitivity | undefined = sens ? sens[name] : undefined
      this.partBase[i] = this.clamp(s ? s.base : 0.05)
      this.partSync[i] = this.clamp(s ? s.sync : 0.05)
    }
  }

  private clamp(v: number): number {
    if (isNaN(v)) {
      return 0
    }
    let n = Math.round(v * 100) / 100
    if (n < SENS_MIN) {
      n = SENS_MIN
    }
    if (n > SENS_MAX) {
      n = SENS_MAX
    }
    return n
  }

  // ===== 保存：写回目标角色 lustProfile.bodySensitivity =====
  private doSave(): void {
    if (!this.character || !this.character.lustProfile) {
      this.getUIContext().getPromptAction().showToast({ message: '未找到目标角色，无法保存', duration: 2000 })
      return
    }
    const sens: Record<string, BodySensitivity> = {}
    for (let i = 0; i < this.partNames.length; i++) {
      sens[this.partNames[i]] = {
        base: this.partBase[i],
        sync: this.partSync[i]
      }
    }
    this.character.lustProfile.bodySensitivity = sens
    this.getUIContext().getPromptAction().showToast({ message: '部位敏感度已更新（可在存档界面覆盖保留）', duration: 2000 })
    this.getUIContext().getRouter().back()
  }

  // —— 数值点击编辑：base ——
  private startBaseEdit(i: number): void {
    this.draft = this.partBase[i].toFixed(2)
    const arr = this.baseEditing.map(() => false)
    arr[i] = true
    this.baseEditing = arr
  }

  private commitBaseEdit(i: number): void {
    this.partBase[i] = this.clamp(this.parseNum(this.draft))
    this.baseEditing = this.baseEditing.map(() => false)
  }

  private parseNum(s: string): number {
    const n = parseFloat(s)
    return isNaN(n) ? 0 : n
  }

  // —— 数值点击编辑：sync ——
  private startSyncEdit(i: number): void {
    this.draft = this.partSync[i].toFixed(2)
    const arr = this.syncEditing.map(() => false)
    arr[i] = true
    this.syncEditing = arr
  }

  private commitSyncEdit(i: number): void {
    this.partSync[i] = this.clamp(this.parseNum(this.draft))
    this.syncEditing = this.syncEditing.map(() => false)
  }

  // ===== 构建 =====
  // 单条敏感度行：部位名 + 两列(base/sync)，每列 = 圆形滑条 + 可点击数值（点击唤出修改框，回车确定）
  @Builder
  buildSensitivityRow(part: string, baseIdx: number, syncIdx: number) {
    Column({ space: 6 }) {
      Row() {
        Text(part)
          .fontSize(15)
          .fontColor($r('app.color.Card_text_color_main'))
          .fontWeight(FontWeight.Medium)
        Blank()
      }
      .width('100%')

      // base 行
      Row({ space: 8 }) {
        Text('base')
          .fontSize(12)
          .width(36)
          .fontColor($r('app.color.Card_text_color_secondary'))
        Slider({
          value: this.partBase[baseIdx],
          min: SENS_MIN,
          max: SENS_MAX,
          step: SENS_STEP,
          style: SliderStyle.OutSet
        })
          .layoutWeight(1)
          .showSteps(false)
          .trackColor($r('app.color.Card_border_color'))
          .selectedColor($r('app.color.Card_text_color_orange'))
          .onChange((v: number) => {
            this.partBase[baseIdx] = this.clamp(v)
          })
        if (this.baseEditing[baseIdx]) {
          TextInput({ text: this.draft })
            .width(64)
            .height(30)
            .fontSize(12)
            .backgroundColor($r('app.color.Card_secondary_color'))
            .fontColor($r('app.color.Card_text_color_main'))
            .borderColor($r('app.color.Card_border_color'))
            .borderWidth(1)
            .borderRadius(6)
            .onChange((v: string) => {
              this.draft = v
            })
            .onSubmit(() => {
              this.commitBaseEdit(baseIdx)
            })
        } else {
          // 数值直读 @State（响应拖动），点击唤出修改框
          Text(this.partBase[baseIdx].toFixed(2))
            .fontSize(13)
            .width(64)
            .textAlign(TextAlign.RIGHT)
            .fontColor($r('app.color.Card_text_color_orange'))
            .padding(3)
            .borderColor($r('app.color.Card_border_color'))
            .borderWidth(1)
            .borderRadius(6)
            .onClick(() => {
              this.startBaseEdit(baseIdx)
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // sync 行
      Row({ space: 8 }) {
        Text('sync')
          .fontSize(12)
          .width(36)
          .fontColor($r('app.color.Card_text_color_secondary'))
        Slider({
          value: this.partSync[syncIdx],
          min: SENS_MIN,
          max: SENS_MAX,
          step: SENS_STEP,
          style: SliderStyle.OutSet
        })
          .layoutWeight(1)
          .showSteps(false)
          .trackColor($r('app.color.Card_border_color'))
          .selectedColor($r('app.color.Card_text_color_orange'))
          .onChange((v: number) => {
            this.partSync[syncIdx] = this.clamp(v)
          })
        if (this.syncEditing[syncIdx]) {
          TextInput({ text: this.draft })
            .width(64)
            .height(30)
            .fontSize(12)
            .backgroundColor($r('app.color.Card_secondary_color'))
            .fontColor($r('app.color.Card_text_color_main'))
            .borderColor($r('app.color.Card_border_color'))
            .borderWidth(1)
            .borderRadius(6)
            .onChange((v: string) => {
              this.draft = v
            })
            .onSubmit(() => {
              this.commitSyncEdit(syncIdx)
            })
        } else {
          Text(this.partSync[syncIdx].toFixed(2))
            .fontSize(13)
            .width(64)
            .textAlign(TextAlign.RIGHT)
            .fontColor($r('app.color.Card_text_color_orange'))
            .padding(3)
            .borderColor($r('app.color.Card_border_color'))
            .borderWidth(1)
            .borderRadius(6)
            .onClick(() => {
              this.startSyncEdit(syncIdx)
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth(1)
    .borderRadius(8)
  }

  @Builder
  buildSensitivityList() {
    Column({ space: 8 }) {
      ForEach(this.partNames, (part: string, i: number) => {
        this.buildSensitivityRow(part, i, i)
      }, (part: string) => part)
    }
    .width('100%')
    .padding({ left: 12, right: 12 })
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text('部位敏感度 · 私密属性')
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

      Text('身体部位敏感度：base=基础，sync=同调（范围 0.00 ~ 1.00）')
        .fontSize(13)
        .fontColor($r('app.color.Card_text_color_secondary'))
        .padding({ left: 16, right: 16, bottom: 8 })

      Scroll() {
        Column({ space: 12 }) {
          this.buildSensitivityList()
          Divider().strokeWidth(1).color($r('app.color.Card_border_color')).width('92%')
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)

      Button('保存修改')
        .width('80%')
        .height(50)
        .fontSize(18)
        .fontColor(Color.White)
        .backgroundColor($r('app.color.Card_text_color_orange'))
        .borderRadius(25)
        .margin({ bottom: 20 })
        .onClick(() => {
          this.doSave()
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
  }
}
