import { CategoryWheel } from './CategoryWheel';
import { CharacterInstance } from '../../models/Character';

// 纯 UI 指令输入组件：负责「拼单 + 派生校验 + 置灰 + 文本预览」。
// 不依赖任何 Manager/业务单例，所有数据经 props 注入、所有操作经回调上抛，
// 符合 ARCHITECTURE.md「组件不依赖 managers」分层铁律。
@Component
export struct CommandPanel {
  @Prop character: CharacterInstance | undefined;
  @Prop ejacCools: number = 0;

  // ===== 数据注入（由父级 GameMain 提供，组件不直接 getInstance） =====
  // 这些数据是父级 GameMain 在 async aboutToAppear 里加载后注入的，
  // 首次 build 时可能尚未就绪；用 @Watch 监听就绪后再初始化一次。
  @Prop @Watch('onDataReady') categoryList: string[] = [];
  @Prop @Watch('onDataReady') categoryParts: string[][] = [];
  @Prop optionPartsData: Record<string, Record<string, string[]>[]> = {};

  // ===== 回调上抛（由父级 GameMain 实现） =====
  onExecuteCommand: (categoryIndex: number, categoryItem: string, optionParts: string) => void = () => {};
  onCanDerive: (categoryIndex: number, categoryItem: string, optionParts: string) => boolean = () => true;
  onOrganizeLanguage: (categoryIndex: number, characterName: string) => string = () => '';
  onChange: (commandText: string) => void = () => {};
  onConfirm: (textParagraph: string) => void = () => {};
  // 注册「确认指令」处理器：确认按钮已拆并到 ScenarioInteractionArea，
  // 父级 GameMain 通过本回调把本组件的确认逻辑登记下来，供确认按钮调用。
  onRegisterConfirm: (handler: () => void) => void = () => {};

  @State currentCategoryIndex: number = 0;
  @State selectedCategoryItem: string = '面庞';
  @State selectedOptionParts: string = '额头';
  @State enabledMap: Record<string, boolean> = {}; // 各选项当前是否可派生（用于置灰）
  // 已完成初始化（数据就绪后仅初始化一次，避免 @Watch 对多个 prop 重复触发导致重复文本） 
  private initialized: boolean = false;

  // 确认按钮：只负责「触发执行」（问题① / DUAL_ACTOR_COMMAND §11.3，单一文本来源）。
  // 指令文本统一由会话层（applySnapshot 带 dualText/lastActionText）产出入对话流；
  // 不再并行 onOrganizeLanguage 返回整串精写并经 onConfirm 覆写——消除「一次确认双通道写文本」。
  onConfirmCommand(): void {
    // 通知父级执行指令（体力/射精/冷却与双主体数值结算由父级统一处理；合并句文本经快照入对话流）
    this.onExecuteCommand(this.currentCategoryIndex, this.selectedCategoryItem, this.selectedOptionParts)
    // 指令已变更，刷新可派生置灰状态
    this.refreshEnabled()
  }

  onChangeCommand(): string {
    return `${this.categoryList[this.currentCategoryIndex]} ${['主动', '被动', '停止'].includes(this.selectedCategoryItem) ? this.selectedCategoryItem : ''} ${this.selectedOptionParts}`
  }

  aboutToAppear(): void {
    console.log(`[CommandPanel] 1. 进入 aboutToAppear，时间: ${Date.now()}`);
    // 首次 build 时数据可能尚未注入（父级 async 加载中），initialize() 内部有数据就绪守卫。
    this.initialize();
    // 数据就绪后由 @Watch 再次触发 initialize() → 选中第一按钮 / 刷新文本 / 登记确认处理器。
  }

  // 数据注入变化（就绪）监听：父级加载完成写入 categoryList/categoryParts 后触发。
  private onDataReady(): void {
    this.initialize();
  }

  // 初始化：仅在数据就绪时执行一次，避免用空数据把默认选择刷掉。
  private initialize(): void {
    // 数据未就绪则延迟到 onDataReady 再初始化
    if (!this.categoryParts || this.categoryParts.length === 0) {
      return;
    }
    // 已初始化过则跳过（@Watch 可能对多个 prop 重复触发）
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    // 进入游戏默认选中当前类别的第一个按钮
    this.selectedCategoryItem = this.categoryParts[this.currentCategoryIndex]?.[0] ?? this.selectedCategoryItem
    // 初始化界面文本
    this.selectedOptionParts = this.getDefaultOptionPart();
    const textParagraph: string = this.onOrganizeLanguage(this.currentCategoryIndex, this.character?.name ?? '未知')
    const commandText: string = `${this.categoryList[this.currentCategoryIndex]} ${['主动', '被动', '停止'].includes(this.selectedCategoryItem) ? this.selectedCategoryItem : ''} ${this.selectedOptionParts}`
    this.onConfirm(textParagraph)
    this.onChange(commandText)
    this.refreshEnabled()
    // 登记确认处理器（确认按钮位于 ScenarioInteractionArea 右上角）
    // 问题①：仅触发执行（onExecuteCommand→会话层产合并句入对话流），不再 onConfirm 覆写文本。
    this.onRegisterConfirm(() => {
      this.onConfirmCommand()
    })
    console.log(`[CommandPanel] 4. categoryList: ${this.categoryList}`);
  }

  build() {
    // 外层 Stack：仅负责叠放，自身不裁剪，让 CategoryWheel 能悬浮到卡片外侧。
    Stack() {
      // 圆角卡片主体：自身裁剪到圆角形状，保证 Card_base_color 上的 border-radius 生效，
      // 不受 CategoryWheel 上溢遮挡（避免圆角「失效」）。
      Column({ space: 12 }) {
        // 类别选择
        Scroll() {
          Row() {
            ForEach(this.categoryParts[this.currentCategoryIndex], (item: string, _index: number) => {
              Button(item)
                .type(ButtonType.Normal)
                .width('25%')
                .height(32)
                .backgroundColor(this.selectedCategoryItem === item ? $r('app.color.Card_base_color') : 'transparent')
                .fontColor(this.selectedCategoryItem === item ? $r('app.color.Card_text_color_main') : $r('app.color.Card_text_color_secondary'))
                .borderRadius({ topLeft: 6, topRight: 6, bottomLeft: 0, bottomRight: 0 })
                .onClick(() => {
                  this.selectedCategoryItem = item;
                  this.selectedOptionParts = this.getDefaultOptionPart();
                  this.onChange(this.onChangeCommand())
                  this.refreshEnabled()
                })
            })
          }
          .alignItems(VerticalAlign.Top)
          .width('auto')
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('80%')
        .align(Alignment.Start)
        .backgroundColor($r('app.color.Card_shadow_color'))
        .borderRadius({ topLeft: 6, topRight: 6, bottomLeft: 0, bottomRight: 0 })

        // 选项网格
        Grid() {
          ForEach(
            this.getCurrentOptions(),
            (part: string, _index: number) => {
              GridItem() {
                Button(part)
                  .type(ButtonType.Normal)
                  .width('85%')
                  .height(36)
                  .backgroundColor('#FED7B0')
                  .fontColor(Color.Black)
                  .fontSize(14)
                  .border({
                    width: 1,
                    color: this.selectedOptionParts === part ? '#f85149' : '#FFCBA4'
                  })
                  .borderRadius(6)
                  .enabled(this.enabledMap[part] ?? true)
                  .opacity((this.enabledMap[part] ?? true) ? 1.0 : 0.35)
                  .onClick(() => {
                    this.selectedOptionParts = part;
                    this.onChange(this.onChangeCommand())
                  })
              }
              .margin({ top: 5, bottom: 5 })
            }
          )
        }
        .columnsTemplate('1fr 1fr 1fr')
        .rowsGap(5)
        .columnsGap(5)
        .height(110)
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      // 圆角卡片：设置 borderRadius 后必须搭配 clip(true)，否则（如文档所述）
      // 子组件/背景超出卡片自身的区域不会被裁剪，圆角边缘会被内部溢出破坏而失效。
      .backgroundColor($r('app.color.Card_base_color'))
      .borderRadius(6)

      // 悬浮类别指针：作为与卡片同级的兄弟叠放，不被卡片裁剪，覆盖在右上角
      CategoryWheel({
        currentCategoryIndex: $currentCategoryIndex,
        categoryList: this.categoryList,
        onChange: (newIndex, length) => { // 逻辑修正：什么叫onChange其实不是onChange?
          this.currentCategoryIndex = ((newIndex % length) + length) % length;
          this.selectedCategoryItem = this.categoryParts[this.currentCategoryIndex][0];
          this.selectedOptionParts = this.getDefaultOptionPart();
          this.onChange(this.onChangeCommand())
          this.refreshEnabled()
        },
      })
    }
    .shadow({
      radius: 25,
      color: $r('app.color.Component_Shadow'),
      offsetX: 0,
      offsetY: 8
    })
    .borderRadius(6)
    .margin(10)
  }

  private getCurrentOptions(): string[] {
    // 亲吻/爱抚/操干类别均以 option_parts[''](全部位表/动作表) 作为候选来源，
    // 各部位在当前体位下是否可达(可派生)由回调 onCanDerive 置灰判断。
    const allTable = this.optionPartsData[''];
    const partsData = allTable ? allTable : this.optionPartsData[''];
    if (!partsData) {
      return [];
    }
    const categoryData = partsData[this.currentCategoryIndex];
    if (!categoryData) {
      return [];
    }
    const options = categoryData[this.selectedCategoryItem];
    return options ?? ['你好'];
  }

  private getDefaultOptionPart(): string {
    const allTable = this.optionPartsData[''];
    const partsData = allTable ? allTable : this.optionPartsData[''];
    if (partsData && partsData[this.currentCategoryIndex]) {
      const categoryData = partsData[this.currentCategoryIndex];
      const options = categoryData[this.selectedCategoryItem];
      if (options && options.length > 0) {
        // 选第一个可派生的选项，避免默认值本身非法
        for (const opt of options) {
          if (this.isOptionDerivable(opt)) {
            return opt;
          }
        }
      }
    }
    return '';
  }

  // 该部位在当前状态下可否派生出合法指令（不可派生则按钮置灰）
  private isOptionDerivable(part: string): boolean {
    // 射精冷却期内禁止一切体位（操干）指令
    if (this.ejacCools > 0 && this.categoryList[this.currentCategoryIndex] === '操干') {
      return false;
    }
    return this.onCanDerive(this.currentCategoryIndex, this.selectedCategoryItem, part);
  }

  // 重新计算当前选项集的可派生性并写入 @State enabledMap（驱动按钮置灰即时刷新）
  private refreshEnabled(): void {
    const opts = this.getCurrentOptions();
    const map: Record<string, boolean> = {};
    for (const opt of opts) {
      map[opt] = this.isOptionDerivable(opt);
    }
    this.enabledMap = map;

    // 若当前默认选中项已被置灰(不可派生)，自动切到第一个可派生项，避免点确认报非法
    if (!(map[this.selectedOptionParts] ?? false)) {
      const fallback = opts.find(o => map[o]);
      if (fallback && fallback !== this.selectedOptionParts) {
        this.selectedOptionParts = fallback;
        this.onChange(this.onChangeCommand());
      }
    }
  }
}
