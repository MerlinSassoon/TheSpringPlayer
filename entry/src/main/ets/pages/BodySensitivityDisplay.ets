// pages/BodySensitivityDisplay.ets
// 部位敏感度展示界面（「敏感度展示」只读页）。
// 目标角色由路由参数 mode 决定：
//   - mode=player    ：展示玩家(GameState.player)
//   - mode=traveler  ：展示当前约会对象(GameState.currentCharacter)
// 卡片复刻 BodySensitivityEditor（20 部位按面庞/身躯/手足/阳物四类分组，每组可展开/收起），
// 每部位展示两列倍率：
//   - 基础倍率 = baseSens × (1 + bodyBonus)
//       base      = 目标角色 lustProfile.bodySensitivity[part].base
//       bodyBonus = 目标角色词条聚合增益 sumTraits(...).bodyBonuses[part]（缺省 0，见 TraitResolver）
//   - 同调倍率 = syncSens
//       sync      = 目标角色 lustProfile.bodySensitivity[part].sync
// 只读展示，无滑条、数值无边框（纯文本不套框）。
//
// 说明：未落存、可即时反映词条挂载/编辑后聚合增益的变化（每次展开展读实时聚合）。
import { AppExit } from '../utils/AppExit'
import { BODY_PART_CATEGORIES, BodyPartCategory } from '../configs/TraitConfig'
import { CharacterInstance, BodySensitivity } from '../models/Character'
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterManager } from '../managers/CharacterManager'
import { EditModeManager } from '../managers/EditModeManager'
import { sumTraits } from '../managers/TraitResolver'
import {
  pageTitleModifier,
  returnButtonModifier,
  sectionLabelModifier,
  toggleButtonModifier,
  createButtonModifier,
} from '../styles/CharacterCreateStyles'

// 每个分类折叠时默认展示的部位行数
const COLLAPSED_ROWS = 2

@Entry
@Component
struct BodySensitivityDisplay {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private editModeManager: EditModeManager = EditModeManager.getInstance()
  // 展示目标模式：player | traveler
  private target: string = 'player'
  // 目标角色（只读）
  private character: CharacterInstance | null = null
  // 编辑态（决定底部「修改敏感度」按钮是否可用；置灰启用时仅可打开编辑页）
  @State editMode: boolean = false
  // 四类分组（面庞/身躯/手足/阳物）
  private categories: BodyPartCategory[] = BODY_PART_CATEGORIES.slice()
  // 全部 20 部位（按分类顺序展平，作为倍率索引基准）
  private partNames: string[] = []
  // 每部位基础倍率 = base × (1 + bodyBonus) / 同调倍率 syncSens（只读展示，无滑条）
  @State partBaseValue: number[] = []
  @State partSyncValue: number[] = []
  // 各分类展开态（默认收起）
  @State expandedCategories: boolean[] = []

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['mode']) {
      this.target = params['mode']
    }
    // 编辑态从共享单例读取
    this.editMode = this.editModeManager.isEnabled()
    // 展平分类顺序得到全部部位名（分类展示索引基准）
    for (const cat of this.categories) {
      for (const p of cat.parts) {
        this.partNames.push(p)
      }
    }
    this.partBaseValue = this.partNames.map(() => 0)
    this.partSyncValue = this.partNames.map(() => 0)
    this.expandedCategories = this.categories.map(() => false)
    this.loadTarget()
  }

  // 从敏感度编辑页返回时强制刷新：重新读取角色敏感度/词条聚合增益，
  // 并同步共享编辑态，使最新修改立即反映到展示数据与按钮可用态。
  onPageShow(): void {
    this.loadTarget()
    this.editMode = this.editModeManager.isEnabled()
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

  // 载入目标角色敏感度与词条聚合增益，计算每部位基础/同调倍率
  private loadTarget(): void {
    const c = this.resolveTarget()
    this.character = c
    const defaultSens = CharacterManager.getInstance().createDefaultBodySensitivity()
    const sens = (c && c.lustProfile && c.lustProfile.bodySensitivity)
      ? c.lustProfile.bodySensitivity
      : defaultSens
    // 词条聚合增益（实时，反映当前挂载/编辑后的词条）
    const gains = sumTraits(c && c.lustProfile ? c.lustProfile.traits : [])
    for (let i = 0; i < this.partNames.length; i++) {
      const name = this.partNames[i]
      const s: BodySensitivity | undefined = sens ? sens[name] : undefined
      // 同调倍率 = syncSens
      this.partSyncValue[i] = s
        ? (isNaN(s.sync) ? 0 : s.sync)
        : (isNaN(defaultSens[name].sync) ? 0 : defaultSens[name].sync)
      // 基础倍率 = baseSens × (1 + bodyBonus)
      const base = s
        ? (isNaN(s.base) ? 0 : s.base)
        : (isNaN(defaultSens[name].base) ? 0 : defaultSens[name].base)
      const bodyBonus = (gains && gains.bodyBonuses[name]) ? gains.bodyBonuses[name] : 0
      this.partBaseValue[i] = base * (1 + bodyBonus)
    }
  }

  // 某部位名在展平 partNames 中的索引（每个部位只出现一次）
  private indexOfPart(part: string): number {
    return this.partNames.indexOf(part)
  }

  // 当前分类折叠态应展示的部位（展开时全量，折叠时前 COLLAPSED_ROWS 行）
  private visibleCategoryParts(catParts: string[], expanded: boolean): string[] {
    if (expanded || catParts.length <= COLLAPSED_ROWS) {
      return catParts
    }
    return catParts.slice(0, COLLAPSED_ROWS)
  }

  // ===== 构建 =====
  // 单条敏感度行（复刻 BodySensitivityEditor 布局）：部位名 + 基础倍率列 + 同调倍率列
  // 只读：无滑条、数值为纯文本无边框。
  @Builder
  buildSensitivityRow(part: string, idx: number) {
    Column({ space: 8 }) {
      Row() {
        Text(part)
          .attributeModifier(sectionLabelModifier())
          .fontSize(16)
          .fontColor($r('app.color.Card_text_color_main'))
        Blank()
      }
      .width('100%')

      // 基础倍率行：baseSens × (1 + bodyBonus)
      Row({ space: 8 }) {
        Text('基础倍率')
          .fontSize(16)
          .width(70)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .maxLines(1)
        Blank()
        Text(this.partBaseValue[idx].toFixed(2))
          .fontSize(16)
          .textAlign(TextAlign.Center)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 同调倍率行：syncSens
      Row({ space: 8 }) {
        Text('同调倍率')
          .fontSize(16)
          .width(70)
          .fontColor($r('app.color.Card_text_color_secondary'))
          .maxLines(1)
        Blank()
        Text(this.partSyncValue[idx].toFixed(2))
          .fontSize(16)
          .textAlign(TextAlign.Center)
          .fontColor($r('app.color.Card_text_color_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 12, bottom: 8 })
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth(1)
    .borderRadius(8)
  }

  // 分类标题行：分类名 + 部位数 + 右侧「展开 ▼ / 收起 ▲」
  @Builder
  buildCategoryHeader(name: string, count: number, catIdx: number) {
    Text(name)
      .attributeModifier(sectionLabelModifier())
      .padding({ left: 4 })

    if (count > COLLAPSED_ROWS) {
      Button(this.expandedCategories[catIdx] ? '收起 ▲' : '展开 ▼')
        .attributeModifier(toggleButtonModifier())
        .position({ x: '100%', y: 0 })
        .translate({ x: '-100%', y: '-24%' })
        .onClick(() => {
          const next = this.expandedCategories.map(() => false)
          next[catIdx] = !this.expandedCategories[catIdx]
          this.expandedCategories = next
        })
    }
  }

  // 单个分类：标题 + 部位行列表（折叠时默认只展示前 COLLAPSED_ROWS 行）
  @Builder
  buildCategory(cat: BodyPartCategory, catIdx: number) {
    Column({ space: 8 }) {
      this.buildCategoryHeader(cat.name, cat.parts.length, catIdx)
      ForEach(this.visibleCategoryParts(cat.parts, this.expandedCategories[catIdx]), (part: string) => {
        this.buildSensitivityRow(part, this.indexOfPart(part))
      }, (part: string) => part)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      // 标题栏
      Text('敏感度展示')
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

      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.categories, (cat: BodyPartCategory, catIdx: number) => {
            this.buildCategory(cat, catIdx)
          }, (cat: BodyPartCategory) => cat.name)
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 15, right: 15 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .margin({ bottom: 20 })

      Column(){
        Button('修改敏感度')
          .attributeModifier(createButtonModifier())
          // 仅编辑态可用：非编辑态置灰并禁用点击
          .enabled(this.editMode)
          .fontColor(this.editMode
            ? $r('app.color.Card_text_color_main')
            : Color.White)
          .backgroundColor(this.editMode
            ? $r('app.color.Card_text_color_orange')
            : $r('app.color.Card_text_color_secondary'))
          .onClick(() => {
            if (!this.editMode) {
              return
            }
            const mode = this.target === 'traveler' ? 'traveler' : 'player'
            this.getUIContext().getRouter().pushUrl({ url: 'pages/BodySensitivityEditor', params: { mode } })
              .catch((err: Error) => {
                console.error('[BodySensitivityDisplay] 跳转部位敏感度编辑失败:', err.message)
              })
          })
      }
      .width('100%')
      .margin({ bottom: 20 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
    .alignItems(HorizontalAlign.Start)
  }
}
