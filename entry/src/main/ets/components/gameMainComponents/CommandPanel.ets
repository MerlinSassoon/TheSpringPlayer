import { CategoryWheel } from './CategoryWheel';
import { ConfirmButton } from './ConfirmButton';
import { TameDataManager } from '../../managers/TameDataManager';
import { CharacterInstance } from '../../models/Character';

@Component
export struct CommandPanel {
  @Prop character: CharacterInstance | undefined;
  onConfirm: (textParagraph: string) => void = () => {};
  onChange: (commandText: string) => void = () => {};
  onLustGain: (gain: number) => void = () => {};

  @State currentCategoryIndex: number = 0;
  @State selectedCategoryItem: string = '面庞';
  @State selectedOptionParts: string = '';
  @State categoryList: string[] = [];
  @State categoryParts: string[][] = [];
  @State optionPartsData: Record<string, Record<string, string[]>[]> = {};
  private tameDataManager: TameDataManager | null = null

  onConfirmCommand(){
    this.tameDataManager?.getCurrentCommand(this.currentCategoryIndex, this.selectedCategoryItem, this.selectedOptionParts)
    // 计算并上报本次指令产生的欢愉值
    if (this.tameDataManager && this.character) {
      const lustGain: number = this.tameDataManager.calculateLustValue(
        this.tameDataManager.instantCommand, this.character.lustProfile
      )
      this.onLustGain(lustGain)
    }
    return this.tameDataManager?.organizeLanguage(this.currentCategoryIndex, this.character?.name ?? '未知')
  }

  onChangeCommand(){
    return `${this.categoryList[this.currentCategoryIndex]} ${['主动', '被动', '停止'].includes(this.selectedCategoryItem) ? this.selectedCategoryItem : ''} ${this.selectedOptionParts}`
  }

  async aboutToAppear(): Promise<void> {
    console.log(`[CommandPanel] 1. 进入 aboutToAppear，时间: ${Date.now()}`);

    const startTime = Date.now();
    this.tameDataManager = await TameDataManager.getInstance(
      this.getUIContext().getHostContext() as Context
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
    const partsData = this.optionPartsData[this.tameDataManager?.sustainCommand ?? ''];//这种问题需要找解决方案
    if (!partsData) {
      return [];
    }
    const categoryData = partsData[this.currentCategoryIndex];
    if (!categoryData) {
      return [];
    }
    const options = categoryData[this.selectedCategoryItem];
    //console.log(`[CommandPanel getCurrentOptions 116] options: ${options}`)
    return options ?? ['你好'];
  }

  private getDefaultOptionPart(): string {
    const partsData = this.optionPartsData[this.tameDataManager?.sustainCommand ?? ''];
    if (partsData && partsData[this.currentCategoryIndex]) {
      const categoryData = partsData[this.currentCategoryIndex];
      const options = categoryData[this.selectedCategoryItem];
      if (options && options.length > 0) {
        return options[0];
      }
    }
    return '';
  }
}