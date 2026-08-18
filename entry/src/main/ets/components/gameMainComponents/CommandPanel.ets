import { CategoryWheel } from './CategoryWheel';
import { ConfirmButton } from './ConfirmButton';
import { TameDataManager } from '../../managers/TameDataManager';
import { CharacterInstance } from '../../models/Character';
import { Runtime } from '../../utils/Runtime';

// 纯 UI 指令输入组件：负责「拼单 + 派生校验 + 置灰 + 文本预览」。
// 不执行任何数值结算：确认后仅上报「已解析指令串」给父级(GameMain)，
// 由父级统一做体力/射精/冷却与双主体数值结算（恢复组件纯展示/输入边界）。
@Component
export struct CommandPanel {
  @Prop character: CharacterInstance | undefined;
  @Prop ejacCools: number = 0;
  onConfirm: (textParagraph: string) => void = () => {};
  onChange: (commandText: string) => void = () => {};
  // 确认时把「已解析指令串(instantCommand)」上报父级做结算
  onExecuteCommand: (cmd: string) => void = () => {};

  @State currentCategoryIndex: number = 0;
  @State selectedCategoryItem: string = '面庞';
  @State selectedOptionParts: string = '';
  @State categoryList: string[] = [];
  @State categoryParts: string[][] = [];
  @State optionPartsData: Record<string, Record<string, string[]>[]> = {};
  @State enabledMap: Record<string, boolean> = {}; // 各选项当前是否可派生（用于置灰）
  private tameDataManager: TameDataManager | null = null

  // 确认：构建指令 → 上报父级结算 → 刷新置灰 → 生成文本预览
  onConfirmCommand() {
    this.tameDataManager?.getCurrentCommand(this.currentCategoryIndex, this.selectedCategoryItem, this.selectedOptionParts)
    // 通知父级本次确认的指令（父级据此做体力/射精/冷却与双主体数值结算）
    if (this.tameDataManager) {
      this.onExecuteCommand(this.tameDataManager.instantCommand)
    }
    // 指令已变更，刷新可派生置灰状态
    this.refreshEnabled()
    // 生成文本预览并交由父级展示
    return this.tameDataManager?.organizeLanguage(this.currentCategoryIndex, this.character?.name ?? '未知')
  }

  onChangeCommand(){
    return `${this.categoryList[this.currentCategoryIndex]} ${['主动', '被动', '停止'].includes(this.selectedCategoryItem) ? this.selectedCategoryItem : ''} ${this.selectedOptionParts}`
  }

  async aboutToAppear(): Promise<void> {
    console.log(`[CommandPanel] 1. 进入 aboutToAppear，时间: ${Date.now()}`);

    const startTime = Date.now();
    this.tameDataManager = await TameDataManager.getInstance(
      Runtime.contextOf(this.getUIContext())
    );
    const endTime = Date.now();
    console.log(`[CommandPanel] 2. getInstance 返回，耗时: ${endTime - startTime}ms`);

    this.categoryParts = this.tameDataManager.getCategoryParts();
    this.optionPartsData = this.tameDataManager.getOptionPartsData();
    this.categoryList = this.tameDataManager.getCategoryList();

    // 初始化界面文本
    this.selectedOptionParts = this.getDefaultOptionPart();
    const textParagraph: string = this.tameDataManager?.organizeLanguage(this.currentCategoryIndex, this.character?.name ?? '未知')
    const commandText: string = `${this.categoryList[this.currentCategoryIndex]} ${['主动', '被动', '停止'].includes(this.selectedCategoryItem) ? this.selectedCategoryItem : ''} ${this.selectedOptionParts}`
    this.onConfirm(textParagraph)
    this.onChange(commandText)
    this.refreshEnabled()
    console.log(`[CommandPanel] 4. categoryList: ${this.categoryList}`);
  }

  build() {
    Stack() {
      Column({ space: 12 }) {
        // 类别选择
        Scroll() {
          Row() {
            ForEach(this.categoryParts[this.currentCategoryIndex], (item: string, _index: number) => {
              Button(item)
                .type(ButtonType.Normal)
                .width('32%')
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
        .width('75%')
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
      .shadow({
        radius: 25,
        color: $r('app.color.Component_Shadow'),
        offsetX: 0,
        offsetY: 8
      })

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

      ConfirmButton({ onConfirm: () => {  // 逻辑修正：什么叫onConfirm其实不是onConfirm?
        const textParagraph: string = this.onConfirmCommand() ?? ''
        this.onConfirm(textParagraph)
      } })
    }
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(6)
    .margin(10)
  }

  private getCurrentOptions(): string[] {
    // 亲吻/爱抚/操干类别均以 option_parts[''](全部位表/动作表) 作为候选来源，
    // 各部位在当前体位下是否可达(可派生)由 canDerive 置灰判断。
    // 若空键缺失则回退到当前体位键。
    const allTable = this.optionPartsData[''];
    const partsData = allTable ? allTable : this.optionPartsData[this.tameDataManager?.sustainCommand ?? ''];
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
    const partsData = allTable ? allTable : this.optionPartsData[this.tameDataManager?.sustainCommand ?? ''];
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
    return this.tameDataManager
      ? this.tameDataManager.canDerive(this.currentCategoryIndex, this.selectedCategoryItem, part)
      : true;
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
