// pages/TraitEditor.ets
// 编辑词条界面：编辑「已有的一个词条」的全部数值与维度，或新建一个词条。
// 数据流：
//   - mode = edit   ：进入时读对应词条(TraitDef)填充表单，保存后写覆盖层
//   - mode = create ：空表单，保存后作为新词条写入（成为可挂载项）
//   - 持久化：经 TraitDefinitionManager.saveTrait() 写入 Preferences 覆盖层，
//     覆盖「默认静态定义」，全部查询/聚合即时生效。
// 维度：kissBonus/strokeBonus/energyBonus/staminaBonus/sexBonus（单值）
//       postureBonuses（按 10 体位）、bodyBonuses（按 20 部位）
// 数值编辑用原生 Slider（圆形滑块）+ 旁侧可点击数值（点击唤出修改框、回车确定、越界取最值）：
//   单值维度 -0.5 ~ 0.5；体位/部位增伤 0 ~ 0.5；步长 0.01。
import { AppExit } from '../utils/AppExit'
import { TraitDef, POSTURE_NAMES, BODY_PART_NAMES, getTraitById, getTraitByName, getAllTraits,
  BODY_PART_CATEGORIES,
  POSTURE_CATEGORIES} from '../configs/TraitConfig'
import { cleanCharacterTraits } from '../managers/TraitResolver'
import { TraitDefinitionManager } from '../managers/TraitDefinitionManager'
import { GameStateManager } from '../managers/GameStateManager'
import { SaveManager } from '../managers/SaveManager'
import { Runtime } from '../utils/Runtime'
import {
  pageTitleModifier,
  returnButtonModifier,
  createButtonModifier,
  sectionLabelModifier,
  toggleButtonModifier,
  normalButtonModifier,
  littleButtonModifier,
} from '../styles/CharacterCreateStyles'

// 滑块范围（词条维度取值区间）
// 单值维度（kiss/stroke/energy/stamina/sex）可取负（如 staminaBonus=-0.06）
const SCALAR_MIN = -0.5
const SCALAR_MAX = 0.5
// 体位/部位增伤仅非负
const GRID_MIN = 0
const GRID_MAX = 0.5
const STEP = 0.01

@Entry
@Component
struct TraitEditor {
  private traitDefManager: TraitDefinitionManager | null = null
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private saveManager: SaveManager | null = null
  @State mode: string = 'edit'
  @State traitId: string = ''
  @State name: string = ''
  // 单值维度（字符串承载数值；Slider 与点击编辑均读写这些字段）
  @State kissBonus: string = '0'
  @State strokeBonus: string = '0'
  @State energyBonus: string = '0'
  @State staminaBonus: string = '0'
  @State sexBonus: string = '0'
  // 按体位 / 按部位（与 POSTURE_NAMES / BODY_PART_NAMES 对齐）
  @State postureValues: string[] = []
  @State bodyValues: string[] = []
  // 折叠态
  @State postureExpanded: Record<string, boolean> = {
    '主动': false,
    '被动': false
  }
  @State bodyExpanded: Record<string, boolean> = {
    '面庞': false,
    '身躯': false,
    '手足': false,
    '阳物': false
  }
  // 编辑模式下：未指定 id 时先展示词条列表供选择
  @State showForm: boolean = false
  @State traitList: string[] = []
  @State pickerTitle: string = '选择要编辑的词条'
  // 数值「点击编辑」状态：单值 5 个 + 体位 + 部位各一组合
  @State scalarEditing: boolean[] = [false, false, false, false, false]
  @State postureEditing: boolean[] = []
  @State bodyEditing: boolean[] = []
  // 当前打开的数值输入框草稿（一次只编辑一个）
  @State draft: string = '0'

  async aboutToAppear(): Promise<void> {
    const ctx = Runtime.contextOf(this.getUIContext())
    this.traitDefManager = await TraitDefinitionManager.getInstance(ctx)
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['mode']) {
      this.mode = params['mode']
    }
    // 体位/部位数值表用 0 填充
    this.postureValues = POSTURE_NAMES.map(() => '0')
    this.bodyValues = BODY_PART_NAMES.map(() => '0')
    this.postureEditing = POSTURE_NAMES.map(() => false)
    this.bodyEditing = BODY_PART_NAMES.map(() => false)
    if (this.mode === 'create') {
      // 直接进入空表单
      this.traitId = 'custom_' + Date.now()
      this.showForm = true
      this.traitList = getAllTraits().map(t => t.name)
    } else {
      // edit：若有 id 直接加载，否则先显示词条列表供选择
      const id = params && params['id'] ? params['id'] : ''
      this.traitId = id
      if (id) {
        const def = getTraitById(id)
        if (def) {
          this.loadFromDef(def)
          this.showForm = true
          this.pickerTitle = def.name
        }
      }
      this.traitList = getAllTraits().map(t => t.name)
    }
  }

  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  private loadFromDef(def: TraitDef): void {
    this.name = def.name
    this.kissBonus = this.fmt(def.kissBonus)
    this.strokeBonus = this.fmt(def.strokeBonus)
    this.energyBonus = this.fmt(def.energyBonus)
    this.staminaBonus = this.fmt(def.staminaBonus)
    this.sexBonus = this.fmt(def.sexBonus)
    // 体位
    for (let i = 0; i < POSTURE_NAMES.length; i++) {
      const v = def.postureBonuses ? def.postureBonuses[POSTURE_NAMES[i]] : undefined
      this.postureValues[i] = this.fmt(v)
    }
    // 部位
    for (let i = 0; i < BODY_PART_NAMES.length; i++) {
      const v = def.bodyBonuses ? def.bodyBonuses[BODY_PART_NAMES[i]] : undefined
      this.bodyValues[i] = this.fmt(v)
    }
  }

  // 从列表选择要编辑的词条
  private selectTraitToEdit(name: string): void {
    const def = getTraitByName(name)
    if (!def) {
      return
    }
    this.traitId = def.id
    this.loadFromDef(def)
    this.pickerTitle = def.name
    this.showForm = true
  }

  // 数字格式化：undefined → '0'
  private fmt(v: number | undefined): string {
    if (v === undefined) {
      return '0'
    }
    return String(v)
  }

  private parseNum(s: string): number {
    const n = parseFloat(s)
    return isNaN(n) ? 0 : n
  }

  // 数值规整：四舍五入到 0.01，并夹在 [min, max]
  private clampNum(v: number, min: number, max: number): number {
    if (isNaN(v)) {
      return min
    }
    let n = Math.round(v * 100) / 100
    if (n < min) {
      n = min
    }
    if (n > max) {
      n = max
    }
    return n
  }

  // ===== 清理非法词条（全局）=====
  // 扫描内存 GameState(player + 约会对象列表) 与所有持久化存档，移除不在当前词条
  // 注册表中的非法词条名（旧词条更新后被抛弃 -> 清理掉），并保持 lustProfile.traits 同步。
  private async cleanInvalidTraits(): Promise<void> {
    let total = 0
    const seen = new Set<string>()

    // 清理内存 GameState
    const player = this.gameStateManager.getPlayer()
    if (player && !seen.has(player.instanceId)) {
      seen.add(player.instanceId)
      total += cleanCharacterTraits(player)
    }
    const dateList = this.gameStateManager.getDateList()
    for (const c of dateList) {
      if (!seen.has(c.instanceId)) {
        seen.add(c.instanceId)
        total += cleanCharacterTraits(c)
      }
    }

    // 清理持久化存档
    let slotsCleaned = 0
    try {
      await this.initSave()
      if (this.saveManager) {
        const slots = await this.saveManager.getSlots()
        for (const s of slots) {
          let dirty = false
          if (s.player) {
            const before = cleanCharacterTraits(s.player)
            if (before > 0) {
              dirty = true
              total += before
            }
          }
          for (const c of s.dateList) {
            const before = cleanCharacterTraits(c)
            if (before > 0) {
              dirty = true
              total += before
            }
          }
          if (dirty) {
            await this.saveManager.saveSlot(s)
            slotsCleaned++
          }
        }
      }
    } catch (e) {
      console.error('[TraitEditor] 清理存档词条失败:', e)
    }

    const msg = total > 0
      ? `已清理 ${total} 个非法词条（内存+${slotsCleaned} 个存档）`
      : '未发现非法词条'
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2500 })
    console.log(`[TraitEditor] 清理完成: ${msg}`)
  }

  private async initSave(): Promise<void> {
    if (!this.saveManager) {
      const ctx = Runtime.contextOf(this.getUIContext())
      this.saveManager = await SaveManager.getInstance(ctx)
    }
  }

  // ===== 保存 =====
  private async doSave(): Promise<void> {
    if (!this.traitDefManager) {
      await this.initManager()
    }
    if (!this.traitDefManager) {
      this.getUIContext().getPromptAction().showToast({ message: '词条服务未初始化', duration: 2000 })
      return
    }
    const tname = this.name.trim()
    if (!tname) {
      this.getUIContext().getPromptAction().showToast({ message: '请填写词条名称', duration: 2000 })
      return
    }
    // 组装 postureBonuses / bodyBonuses（只保留非 0 项）
    const postureBonuses: Record<string, number> = {}
    for (let i = 0; i < POSTURE_NAMES.length; i++) {
      const v = this.parseNum(this.postureValues[i])
      if (v !== 0) {
        postureBonuses[POSTURE_NAMES[i]] = v
      }
    }
    const bodyBonuses: Record<string, number> = {}
    for (let i = 0; i < BODY_PART_NAMES.length; i++) {
      const v = this.parseNum(this.bodyValues[i])
      if (v !== 0) {
        bodyBonuses[BODY_PART_NAMES[i]] = v
      }
    }
    const def: TraitDef = {
      id: this.traitId || 'custom_' + Date.now(),
      name: tname,
      kissBonus: this.parseNum(this.kissBonus) !== 0 ? this.parseNum(this.kissBonus) : undefined,
      strokeBonus: this.parseNum(this.strokeBonus) !== 0 ? this.parseNum(this.strokeBonus) : undefined,
      energyBonus: this.parseNum(this.energyBonus) !== 0 ? this.parseNum(this.energyBonus) : undefined,
      staminaBonus: this.parseNum(this.staminaBonus) !== 0 ? this.parseNum(this.staminaBonus) : undefined,
      sexBonus: this.parseNum(this.sexBonus) !== 0 ? this.parseNum(this.sexBonus) : undefined,
      postureBonuses: Object.keys(postureBonuses).length > 0 ? postureBonuses : undefined,
      bodyBonuses: Object.keys(bodyBonuses).length > 0 ? bodyBonuses : undefined
    }
    await this.traitDefManager.saveTrait(def)
    this.getUIContext().getPromptAction().showToast({ message: `词条「${tname}」已保存`, duration: 1500 })
    this.getUIContext().getRouter().back()
  }

  private async initManager(): Promise<void> {
    const ctx = Runtime.contextOf(this.getUIContext())
    this.traitDefManager = await TraitDefinitionManager.getInstance(ctx)
  }

  // ===== 构建 =====
  // 写回某个 @State 字符串字段的通用处理（Slider onChange 把 number 转字符串）
  private writeScalarField(target: string, v: string): void {
    if (target === 'kiss') {
      this.kissBonus = v
    } else if (target === 'stroke') {
      this.strokeBonus = v
    } else if (target === 'energy') {
      this.energyBonus = v
    } else if (target === 'stamina') {
      this.staminaBonus = v
    } else if (target === 'sex') {
      this.sexBonus = v
    }
  }

  // scalar target → index（0:kiss 1:stroke 2:energy 3:stamina 4:sex）
  private scalarIndex(target: string): number {
    if (target === 'kiss') return 0
    if (target === 'stroke') return 1
    if (target === 'energy') return 2
    if (target === 'stamina') return 3
    return 4
  }

  // 读取指定单值维度的 @State 当前值（供数值文本响应式刷新）
  private getScalarValue(target: string): string {
    if (target === 'kiss') return this.kissBonus
    if (target === 'stroke') return this.strokeBonus
    if (target === 'energy') return this.energyBonus
    if (target === 'stamina') return this.staminaBonus
    return this.sexBonus
  }

  // —— 单值维度 点击编辑 ——
  private startScalarEdit(target: string): void {
    this.draft = this.getScalarValue(target)
    const arr = this.scalarEditing.slice()
    for (let i = 0; i < arr.length; i++) {
      arr[i] = false
    }
    arr[this.scalarIndex(target)] = true
    this.scalarEditing = arr
  }

  private commitScalarEdit(target: string): void {
    const clamped = this.clampNum(this.parseNum(this.draft), SCALAR_MIN, SCALAR_MAX)
    this.writeScalarField(target, clamped.toFixed(2))
    const arr = this.scalarEditing.slice()
    arr[this.scalarIndex(target)] = false
    this.scalarEditing = arr
  }

  // —— 体位/部位 点击编辑 ——
  private startPostureEdit(i: number): void {
    this.draft = this.postureValues[i]
    const arr = this.postureEditing.map(() => false)
    arr[i] = true
    this.postureEditing = arr
  }

  private commitPostureEdit(i: number): void {
    this.postureValues[i] = this.clampNum(this.parseNum(this.draft), GRID_MIN, GRID_MAX).toFixed(2)
    this.postureEditing = this.postureEditing.map(() => false)
  }

  private startBodyEdit(i: number): void {
    this.draft = this.bodyValues[i]
    const arr = this.bodyEditing.map(() => false)
    arr[i] = true
    this.bodyEditing = arr
  }

  private commitBodyEdit(i: number): void {
    this.bodyValues[i] = this.clampNum(this.parseNum(this.draft), GRID_MIN, GRID_MAX).toFixed(2)
    this.bodyEditing = this.bodyEditing.map(() => false)
  }

  // 单值维度：Lable + 圆形滑条（-0.5~0.5）+ 数值
  @Builder
  buildScalarInput(label: string, value: string, target: string) {
    Row({ space: 10 }) {
      Text(label)
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_main'))
        .width(70)
        .textAlign(TextAlign.Center)
      Slider({
        value: this.clampNum(this.parseNum(value), SCALAR_MIN, SCALAR_MAX),
        min: SCALAR_MIN,
        max: SCALAR_MAX,
        step: STEP,
        style: SliderStyle.OutSet
      })
        .layoutWeight(1)
        .showSteps(false)
        .trackColor($r('app.color.Card_border_color'))
        .selectedColor($r('app.color.Card_text_color_orange'))
        .onChange((v: number) => {
          this.writeScalarField(target, this.clampNum(v, SCALAR_MIN, SCALAR_MAX).toFixed(2))
        })

      if (this.scalarEditing[this.scalarIndex(target)]) {
        TextInput({ text: this.draft })
          .width(70)
          .height(32)
          .fontSize(16)
          .backgroundColor($r('app.color.Card_secondary_color'))
          .fontColor($r('app.color.Card_text_color_main'))
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth(1)
          .borderRadius(6)
          .onChange((v: string) => {
            this.draft = v
          })
          .onSubmit(() => {
            this.commitScalarEdit(target)
          })
      } else {
        // 数值文本直读 @State（响应拖动实时刷新），点击唤出修改框
        Text(this.parseNum(this.getScalarValue(target)).toFixed(2))
          .fontSize(16)
          .width(70)
          .textAlign(TextAlign.Center)
          .fontColor($r('app.color.Card_text_color_orange'))
          .padding(4)
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth(1)
          .borderRadius(6)
          .onClick(() => {
            this.startScalarEdit(target)
          })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  buildPostureGrid(category_name: string) {
    if (this.postureExpanded[category_name]) {
      Column() {
        ForEach(POSTURE_CATEGORIES[category_name], (posture: string, i: number) => {
          Row({ space: 8 }) {
            Text(posture)
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
              .width(70)
              .textAlign(TextAlign.Center)
              .maxLines(1)
            Slider({
              value: this.clampNum(this.parseNum(this.postureValues[i]), GRID_MIN, GRID_MAX),
              min: GRID_MIN,
              max: GRID_MAX,
              step: STEP,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .showSteps(false)
              .trackColor($r('app.color.Card_border_color'))
              .selectedColor($r('app.color.Card_text_color_orange'))
              .onChange((v: number) => {
                this.postureValues[i] = this.clampNum(v, GRID_MIN, GRID_MAX).toFixed(2)
              })
            if (this.postureEditing[i]) {
              TextInput({ text: this.draft })
                .width(70)
                .height(32)
                .fontSize(16)
                .backgroundColor($r('app.color.Card_secondary_color'))
                .fontColor($r('app.color.Card_text_color_main'))
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onChange((v: string) => {
                  this.draft = v
                })
                .onSubmit(() => {
                  this.commitPostureEdit(i)
                })
            } else {
              Text(this.parseNum(this.postureValues[i]).toFixed(2))
                .fontSize(16)
                .width(70)
                .textAlign(TextAlign.Center)
                .fontColor($r('app.color.Card_text_color_orange'))
                .padding(3)
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onClick(() => {
                  this.startPostureEdit(i)
                })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        })
      }
      .width('100%')
    }else {
      Column() {
        ForEach(POSTURE_CATEGORIES[category_name]?.filter((_, index) => index < 1) || [], (posture: string, i: number) => {
          Row({ space: 8 }) {
            Text(posture)
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
              .width(70)
              .textAlign(TextAlign.Center)
              .maxLines(1)
            Slider({
              value: this.clampNum(this.parseNum(this.postureValues[i]), GRID_MIN, GRID_MAX),
              min: GRID_MIN,
              max: GRID_MAX,
              step: STEP,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .showSteps(false)
              .trackColor($r('app.color.Card_border_color'))
              .selectedColor($r('app.color.Card_text_color_orange'))
              .onChange((v: number) => {
                this.postureValues[i] = this.clampNum(v, GRID_MIN, GRID_MAX).toFixed(2)
              })
            if (this.postureEditing[i]) {
              TextInput({ text: this.draft })
                .width(70)
                .height(32)
                .fontSize(16)
                .backgroundColor($r('app.color.Card_secondary_color'))
                .fontColor($r('app.color.Card_text_color_main'))
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onChange((v: string) => {
                  this.draft = v
                })
                .onSubmit(() => {
                  this.commitPostureEdit(i)
                })
            } else {
              Text(this.parseNum(this.postureValues[i]).toFixed(2))
                .fontSize(16)
                .width(70)
                .textAlign(TextAlign.Center)
                .fontColor($r('app.color.Card_text_color_orange'))
                .padding(3)
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onClick(() => {
                  this.startPostureEdit(i)
                })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        })
      }
      .width('100%')
    }
  }

  @Builder
  buildBodyGrid(category_name: string) {
    if (this.bodyExpanded[category_name]) {
      Column() {
        ForEach(BODY_PART_CATEGORIES.find(category => category.name === category_name)?.parts || [],
          (part: string, i: number) => {
          Row({ space: 8 }) {
            Text(part)
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
              .width(70)
              .textAlign(TextAlign.Center)
            Slider({
              value: this.clampNum(this.parseNum(this.bodyValues[i]), GRID_MIN, GRID_MAX),
              min: GRID_MIN,
              max: GRID_MAX,
              step: STEP,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .showSteps(false)
              .trackColor($r('app.color.Card_border_color'))
              .selectedColor($r('app.color.Card_text_color_orange'))
              .onChange((v: number) => {
                this.bodyValues[i] = this.clampNum(v, GRID_MIN, GRID_MAX).toFixed(2)
              })
            if (this.bodyEditing[i]) {
              TextInput({ text: this.draft })
                .width(70)
                .height(32)
                .fontSize(16)
                .backgroundColor($r('app.color.Card_secondary_color'))
                .fontColor($r('app.color.Card_text_color_main'))
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onChange((v: string) => {
                  this.draft = v
                })
                .onSubmit(() => {
                  this.commitBodyEdit(i)
                })
            } else {
              Text(this.parseNum(this.bodyValues[i]).toFixed(2))
                .fontSize(16)
                .width(70)
                .textAlign(TextAlign.Center)
                .fontColor($r('app.color.Card_text_color_orange'))
                .padding(3)
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onClick(() => {
                  this.startBodyEdit(i)
                })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        })
      }
      .width('100%')
    }else {
      Column() {
        ForEach(BODY_PART_CATEGORIES.find(category => category.name === category_name)?.parts?.filter((_, index) => index < 0) || [],
          (part: string, i: number) => {
          Row({ space: 8 }) {
            Text(part)
              .fontSize(14)
              .fontColor($r('app.color.Card_text_color_main'))
              .width(70)
              .textAlign(TextAlign.Center)
            Slider({
              value: this.clampNum(this.parseNum(this.bodyValues[i]), GRID_MIN, GRID_MAX),
              min: GRID_MIN,
              max: GRID_MAX,
              step: STEP,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .showSteps(false)
              .trackColor($r('app.color.Card_border_color'))
              .selectedColor($r('app.color.Card_text_color_orange'))
              .onChange((v: number) => {
                this.bodyValues[i] = this.clampNum(v, GRID_MIN, GRID_MAX).toFixed(2)
              })
            if (this.bodyEditing[i]) {
              TextInput({ text: this.draft })
                .width(70)
                .height(32)
                .fontSize(16)
                .backgroundColor($r('app.color.Card_secondary_color'))
                .fontColor($r('app.color.Card_text_color_main'))
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onChange((v: string) => {
                  this.draft = v
                })
                .onSubmit(() => {
                  this.commitBodyEdit(i)
                })
            } else {
              Text(this.parseNum(this.bodyValues[i]).toFixed(2))
                .fontSize(16)
                .width(70)
                .textAlign(TextAlign.Center)
                .fontColor($r('app.color.Card_text_color_orange'))
                .padding(3)
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .borderRadius(6)
                .onClick(() => {
                  this.startBodyEdit(i)
                })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        })
      }
      .width('100%')
    }
  }

  // 编辑模式下的词条选择列表
  @Builder
  buildPicker() {
    Scroll() {
      Column({ space: 8 }) {
        ForEach(this.traitList, (trait: string) => {
          Row() {
            Text(trait)
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_main'))
            Blank()
            Text('›')
              .fontSize(16)
              .fontColor($r('app.color.Card_text_color_secondary'))
          }
          .width('100%')
          .height(36)
          .padding({ left: 16, right: 16 })
          .backgroundColor($r('app.color.Card_base_color'))
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth(1)
          .borderRadius(8)
          .onClick(() => {
            this.selectTraitToEdit(trait)
          })
        })
      }
      .width('100%')
      .padding({ left: 15, right: 15 })
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)
    .margin({ bottom: 20})
  }

  build() {
    Column() {
      // 标题栏
      Text(this.mode === 'create' ? '新建词条' : '编辑词条')
        .attributeModifier(pageTitleModifier())
        .width('100%')
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth({ bottom: 2 })
        .padding({ left: 15, top: 20, bottom: 10 })
        .margin({ bottom: 15 })

      Button('返回')
        .attributeModifier(returnButtonModifier())
        .onClick(() => {
          this.getUIContext().getRouter().back()
        })

      if (this.showForm) {
        Scroll() {
          Column() {
            // 名称
            Column({ space: 6 }) {
              Text('词条名称')
                .attributeModifier(sectionLabelModifier())
              TextInput({ placeholder: '如：吻技高超', text: this.name })
                .width('100%')
                .height(40)
                .backgroundColor($r('app.color.Card_secondary_color'))
                .fontColor($r('app.color.Card_text_color_main'))
                .placeholderColor($r('app.color.Card_shadow_color'))
                .borderColor($r('app.color.Card_border_color'))
                .borderWidth(1)
                .onChange((v: string) => {
                  this.name = v
                })
            }
            .width('100%')

            Text('动作增伤')
              .attributeModifier(sectionLabelModifier())
              .margin({ top: 12})

            Column(){
              this.buildScalarInput('亲吻增伤', this.kissBonus, 'kiss')
              this.buildScalarInput('爱抚增伤', this.strokeBonus, 'stroke')

              Text('体位增伤')
                .fontSize(16)
                .fontColor($r('app.color.Card_text_color_main'))
                .width(70)
                .height(36)
                .textAlign(TextAlign.Center)

              ForEach(['主动', '被动'], (category_name: string, _: number) => {
                Column(){
                  Text(category_name)
                    .fontSize(14)
                    .fontColor($r('app.color.Card_text_color_main'))

                  Button(this.postureExpanded[category_name] ? '收起 ▲' : '展开 ▼')
                    .attributeModifier(toggleButtonModifier())
                    .position({x: '100%', y: 0 })
                    .translate({x: '-100%', y: '-32%'})
                    .onClick(() => {
                      this.postureExpanded[category_name] = !this.postureExpanded[category_name]
                    })

                  this.buildPostureGrid(category_name)
                }
                .width('100%')
              })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Text('部位增伤')
              .attributeModifier(sectionLabelModifier())
              .margin({ top: 12})

            ForEach(BODY_PART_CATEGORIES.map(category => category.name),
              (category_name: string, _: number) =>{
                Column(){
                  Text(category_name)
                    .fontSize(16)
                    .fontColor($r('app.color.Card_text_color_main'))
                    .width(70)
                    .height(36)
                    .textAlign(TextAlign.Center)

                  Button(this.bodyExpanded[category_name] ? '收起 ▲' : '展开 ▼')
                    .attributeModifier(toggleButtonModifier())
                    .position({x: '100%', y: 0 })
                    .translate({x: '-100%', y: "-24%"})
                    .onClick(() => {
                      this.bodyExpanded[category_name] = !this.bodyExpanded[category_name]
                    })

                  this.buildBodyGrid(category_name)
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }
            )

            Text('其他增伤')
              .attributeModifier(sectionLabelModifier())
              .margin({ top: 12})

            this.buildScalarInput('射精增益', this.energyBonus, 'energy')
            this.buildScalarInput('体力增益', this.staminaBonus, 'stamina')
            this.buildScalarInput('精力增益', this.sexBonus, 'sex')

          }
          .padding({ left: 15, right: 15 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .margin({ bottom: 20})

        Row({ space: 20 }) {
          Button(this.mode === 'create' ? '创建词条' : '保存修改')
            .layoutWeight(1)
            .padding({ left: 30, right: 30 })
            .fontColor($r('app.color.Card_text_color_main'))
            .backgroundColor($r('app.color.Card_text_color_orange'))
            .onClick(() => {
              this.doSave().then(() => {
              })
            })
          Button('清理非法词条')
            .layoutWeight(1)
            .padding({ left: 30, right: 30 })
            .fontColor($r('app.color.Card_text_color_main'))
            .backgroundColor($r('app.color.Card_text_color_orange'))
            .onClick(() => {
              this.cleanInvalidTraits().then(() => {
              })
            })
        }
        .width('100%')
        .margin({ bottom: 20 })
        .padding({ left: 15, right: 15 })
      } else {
        this.buildPicker()

        Row() {
          Button('清理非法词条')
            .attributeModifier(createButtonModifier())
            .margin({ bottom: 20 })
            .onClick(() => {
              this.cleanInvalidTraits().then(() => {
              })
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
    .alignItems(HorizontalAlign.Start)
  }
}
