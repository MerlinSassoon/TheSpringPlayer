// styles/CharacterCreateStyles.ets
//
// characterCreate.ets 页面的 UI 样式，按官方推荐方式抽到 AttributeModifier 中，便于跨页面复用。
// 使用 @kit.ArkUI 中暴露的组件专属 Modifier 类（CommonModifier / ColumnModifier / RowModifier /
// GridModifier / ScrollModifier / TextModifier / TextInputModifier / ButtonModifier）链式配置属性。
// 说明：AttributeModifier 封装的"静态"复用样式集中在此处；依赖 @State 选中态的动态单一属性
// （如选项按钮的边框宽 borderWidth 高亮）通过"每次 build 时按当前选中态构造新修饰器"的方式处理，
// 这符合官方"条件单一属性可用三目/按态构造"的推荐做法。
import { CommonModifier, ColumnModifier, RowModifier, GridModifier, ScrollModifier, TextModifier, TextInputModifier, ButtonModifier } from '@kit.ArkUI'

// ---------------------------------------------------------------------------
// 页面裁体
// ---------------------------------------------------------------------------

// 页面标题 Text：主色加粗大标题
export function pageTitleModifier(): TextModifier {
  return new TextModifier()
    .fontSize($r('app.float.page_heading_one_size'))
    .fontColor($r('app.color.Card_text_color_main'))
    .fontWeight(FontWeight.Bold)
}

// 页面顶部返回 按键
export function returnButtonModifier(): ButtonModifier {
  return new ButtonModifier()
    .fontSize($r('app.float.page_heading_five_size'))
    .fontColor($r('app.color.Card_text_color_main'))
    .stateEffect(false)
    .backgroundColor(Color.Transparent)
    .padding(0)
    .position({ x: '100%', y: 0 })
    .translate({ x: '-160%', y: '40%' })
}

// 底部创建按钮（主操作）：80% 宽 + 橙色强调
export function createButtonModifier(): ButtonModifier {
  return new ButtonModifier()
    .width('80%')
    .height(50)
    .fontSize($r('app.float.page_heading_two_size'))
    .fontColor($r('app.color.Card_text_color_main'))
    .backgroundColor($r('app.color.Card_text_color_orange'))
    .borderRadius(24)
}

// 小按钮：橙色强调
export function littleButtonModifier(): ButtonModifier {
  return new ButtonModifier()
    .fontSize($r('app.float.page_heading_six_size'))
    .height(28)
    .fontColor($r('app.color.Card_text_color_main'))
    .backgroundColor($r('app.color.Card_text_color_orange'))
    .borderRadius(14)
}

// 分区标题 Text：橙色加粗
export function sectionLabelModifier(): TextModifier {
  return new TextModifier()
    .fontSize($r('app.float.page_heading_three_size'))
    .fontColor($r('app.color.Card_text_color_orange'))
    .fontWeight(FontWeight.Bold)
}

// 折叠/展开按钮：透明无涟漪的次要文字按钮
export function toggleButtonModifier(): ButtonModifier {
  return new ButtonModifier()
    .fontSize($r('app.float.page_heading_six_size'))
    .fontColor($r('app.color.Card_text_color_secondary'))
    .stateEffect(false)
    .backgroundColor(Color.Transparent)
    .padding(0)
}

// 圆角矩形方框样式
export function normalButtonModifier(): ButtonModifier {
  return new ButtonModifier()
    .width('100%')
    .height(30)
    .fontSize($r('app.float.page_heading_five_size'))
    .fontColor($r('app.color.Card_text_color_main'))
    .borderRadius(6)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth(1)
    .stateEffect(false)
}