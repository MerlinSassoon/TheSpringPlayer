// pages/TraitViewPage.ets
// 词条静态展示页面（「详情 / 只读预览」页）。
// 完全复刻 TraitEditor 的编辑区 UI，但改为纯展示模式，不可编辑：
//   - 词条名称：去掉输入框，改为居中静态文本显示词条名
//   - 数值显示：去掉滑动条（Slider），仅保留数值文本，且数值不套边框
//   - 底部按钮：仅保留「编辑词条」（→ TraitEditor?mode=edit&id=... 进入编辑模式）
// 入口：路由参数 id（由 TraitMount / PlayerPanel 双击词条卡片进入）。
import { AppExit } from '../utils/AppExit'
import { Toast } from '../utils/Toast'
import { TraitDef, POSTURE_NAMES, BODY_PART_NAMES, getTraitById,
  BODY_PART_CATEGORIES, POSTURE_CATEGORIES } from '../configs/TraitConfig'
import {
  pageTitleModifier,
  returnButtonModifier,
  sectionLabelModifier,
  toggleButtonModifier,
  createButtonModifier,
} from '../styles/CharacterCreateStyles'

@Entry
@Component
struct TraitViewPage {
  // 目标词条 id（路由参数）
  @State traitId: string = ''
  // 展示数据（从词条定义读取后同步为 @State，驱动展示刷新）
  @State name: string = ''
  @State hasData: boolean = false
  @State kissBonus: string = '0'
  @State strokeBonus: string = '0'
  @State energyBonus: string = '0'
  @State staminaBonus: string = '0'
  @State sexBonus: string = '0'
  // 按体位 / 按部位（与 POSTURE_NAMES / BODY_PART_NAMES 对齐，0 表示未声明）
  @State postureValues: string[] = []
  @State bodyValues: string[] = []
  // 折叠态（与 TraitEditor 一致的默认收拢）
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

  async aboutToAppear(): Promise<void> {
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['id']) {
      this.traitId = params['id']
    }
    this.postureValues = POSTURE_NAMES.map(() => '0')
    this.bodyValues = BODY_PART_NAMES.map(() => '0')
    const def = this.traitId ? getTraitById(this.traitId) : undefined
    if (def) {
      this.loadFromDef(def)
      this.hasData = true
    } else {
      // 找不到词条（可能已被删除）：提示后返回
      Toast.show(this.getUIContext(), { message: '未找到该词条', duration: 2000 })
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
    for (let i = 0; i < POSTURE_NAMES.length; i++) {
      const v = def.postureBonuses ? def.postureBonuses[POSTURE_NAMES[i]] : undefined
      this.postureValues[i] = this.fmt(v)
    }
    for (let i = 0; i < BODY_PART_NAMES.length; i++) {
      const v = def.bodyBonuses ? def.bodyBonuses[BODY_PART_NAMES[i]] : undefined
      this.bodyValues[i] = this.fmt(v)
    }
  }

  // 数字格式化：undefined → '0'
  private fmt(v: number | undefined): string {
    if (v === undefined) {
      return '0'
    }
    return String(v)
  }

  // 剥离体位名的「（主动）/（被动）」后缀，仅供 UI 显示（定位仍用完整名）
  private stripPostureSuffix(full: string): string {
    const idx = full.indexOf('（')
    return idx > 0 ? full.substring(0, idx) : full
  }

  // 体位网格可见项：展开显示全部分类；折叠仅显示首项（与 TraitEditor 一致）
  private postureVisibleItems(categoryName: string): string[] {
    if (this.postureExpanded[categoryName]) {
      return POSTURE_CATEGORIES[categoryName]
    }
    return POSTURE_CATEGORIES[categoryName]?.slice(0, 1) || []
  }

  // 部位网格可见项：展开显示全部分类；折叠有意不显示（与 TraitEditor 一致）
  private bodyVisibleItems(categoryName: string): string[] {
    if (this.bodyExpanded[categoryName]) {
      return BODY_PART_CATEGORIES.find(category => category.name === categoryName)?.parts || []
    }
    return []
  }

  // 进入编辑模式：跳转 TraitEditor 并携带当前词条 id
  private goEdit(): void {
    this.getUIContext().getRouter().pushUrl({
      url: 'pages/TraitEditor',
      params: { mode: 'edit', id: this.traitId }
    }).catch((err: Error) => {
      console.error('[TraitViewPage] 跳转编辑词条失败:', err.message)
    })
  }

  // ===== 只读行构建 =====
  // 单值维度（kiss/stroke/energy/stamina/sex）：标签 + 数值文本（无滑条、无边框）
  @Builder
  buildScalarRow(label: string, value: string) {
    Row({ space: 10 }) {
      Text(label)
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_main'))
        .width(70)
        .textAlign(TextAlign.Center)
      Blank()
      Row() {
        Text(`${value}`)
          .fontSize(16)
          .height(36)
          .padding({ left: 8, right: 8 })
          .textAlign(TextAlign.LEFT)
          .fontColor($r('app.color.Card_text_color_main'))
      }
      .height(36)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  // 单行体位：体位名 + 数值（无滑条、无边框）
  @Builder
  buildPostureRow(posture: string, gi: number) {
    Row({ space: 8 }) {
      Text(this.stripPostureSuffix(posture))
        .fontSize(14)
        .fontColor($r('app.color.Card_text_color_main'))
        .width(70)
        .textAlign(TextAlign.Center)
        .maxLines(1)
      Blank()
      Row() {
        Text(`${this.postureValues[gi]}`)
          .fontSize(14)
          .height(30)
          .padding({ left: 8, right: 8 })
          .textAlign(TextAlign.LEFT)
          .fontColor($r('app.color.Card_text_color_main'))
      }
      .height(30)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  buildPostureGrid(category_name: string) {
    Column() {
      ForEach(this.postureVisibleItems(category_name), (posture: string) => {
        this.buildPostureRow(posture, POSTURE_NAMES.indexOf(posture))
      })
    }
    .width('100%')
  }

  // 单行部位：部位名 + 数值（无滑条、无边框）
  @Builder
  buildBodyRow(part: string, gi: number) {
    Row({ space: 8 }) {
      Text(part)
        .fontSize(14)
        .fontColor($r('app.color.Card_text_color_main'))
        .width(70)
        .textAlign(TextAlign.Center)
      Blank()
      Row() {
        Text(`${this.bodyValues[gi]}`)
          .fontSize(14)
          .height(30)
          .padding({ left: 8, right: 8 })
          .textAlign(TextAlign.LEFT)
          .fontColor($r('app.color.Card_text_color_main'))
      }
      .height(30)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  buildBodyGrid(category_name: string) {
    Column() {
      ForEach(this.bodyVisibleItems(category_name), (part: string) => {
        this.buildBodyRow(part, BODY_PART_NAMES.indexOf(part))
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      // 标题栏
      Text('词条详情')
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

      if (this.hasData) {
        Scroll() {
          Column({ space: 12 }) {
            // 词条名称（居中静态文本）
            Text(this.name)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.Card_text_color_main'))
              .textAlign(TextAlign.Center)
              .width('100%')

            Text('动作增伤')
              .attributeModifier(sectionLabelModifier())

            Column() {
              this.buildScalarRow('亲吻增伤', this.kissBonus)
              this.buildScalarRow('爱抚增伤', this.strokeBonus)

              Text('体位增伤')
                .fontSize(16)
                .fontColor($r('app.color.Card_text_color_main'))
                .width(70)
                .height(36)
                .textAlign(TextAlign.Center)

              ForEach(['主动', '被动'], (category_name: string, _: number) => {
                Column() {
                  Text(category_name)
                    .fontSize(14)
                    .fontColor($r('app.color.Card_text_color_main'))

                  Button(this.postureExpanded[category_name] ? '收起 ▲' : '展开 ▼')
                    .attributeModifier(toggleButtonModifier())
                    .position({ x: '100%', y: 0 })
                    .translate({ x: '-100%', y: '-32%' })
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
              .margin({ top: 12 })

            ForEach(BODY_PART_CATEGORIES.map(category => category.name),
              (category_name: string, _: number) => {
                Column() {
                  Text(category_name)
                    .fontSize(16)
                    .fontColor($r('app.color.Card_text_color_main'))
                    .width(70)
                    .height(36)
                    .textAlign(TextAlign.Center)

                  Button(this.bodyExpanded[category_name] ? '收起 ▲' : '展开 ▼')
                    .attributeModifier(toggleButtonModifier())
                    .position({ x: '100%', y: 0 })
                    .translate({ x: '-100%', y: '-24%' })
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
              .margin({ top: 12 })

            this.buildScalarRow('射精增益', this.energyBonus)
            this.buildScalarRow('体力增益', this.staminaBonus)
            this.buildScalarRow('精力增益', this.sexBonus)
          }
          .padding({ left: 15, right: 15 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .margin({ bottom: 20 })

        // 底部：编辑词条（进入编辑模式）
        Row() {
          Button('编辑词条')
            .attributeModifier(createButtonModifier())
            .onClick(() => {
              this.goEdit()
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ bottom: 20 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.Background_color'))
    .alignItems(HorizontalAlign.Start)
  }
}
