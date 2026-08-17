import { CategoryWheel } from './CategoryWheel';
import { ConfirmButton } from './ConfirmButton';
import { TameDataManager } from '../../managers/TameDataManager';
import { CharacterInstance, LustProfile } from '../../models/Character';

@Component
export struct CommandPanel {
  @Prop character: CharacterInstance | undefined;
  // 欢愉倍率：由父组件(GameMain)以 @State 传入，随打满递增，确保精力/欢愉结算用最新值
  // （@Prop 对 character.lustProfile.lustMultiplier 的深层变更不同步，故单独传入基础值）
  @Prop lustMultiplier: number = 0;
  @Prop ejacCools: number = 0;
  // 玩家结算数据（由 GameMain 传快照，玩家 LustProfile + 玩家自身倍率）
  @Prop playerLustProfile: LustProfile | undefined = undefined;
  @Prop playerLustMultiplier: number = 0;
  onConfirm: (textParagraph: string) => void = () => {};
  onChange: (commandText: string) => void = () => {};
  onLustGain: (gain: number) => void = () => {};
  onEnergyGain: (gain: number) => void = () => {};
  onPlayerLustGain: (gain: number) => void = () => {};
  onPlayerEnergyGain: (gain: number) => void = () => {};
  onStatsSettle: (cmd: string) => void = () => {};

  @State currentCategoryIndex: number = 0;
  @State selectedCategoryItem: string = '面庞';
  @State selectedOptionParts: string = '';
  @State categoryList: string[] = [];
  @State categoryParts: string[][] = [];
  @State optionPartsData: Record<string, Record<string, string[]>[]> = {};
  @State enabledMap: Record<string, boolean> = {}; // 各选项当前是否可派生（用于置灰）
  private tameDataManager: TameDataManager | null = null

  onConfirmCommand(){
    this.tameDataManager?.getCurrentCommand(this.currentCategoryIndex, this.selectedCategoryItem, this.selectedOptionParts)
    // 先通知 GameMain 本次指令用于体力/射精/冷却结算
    if (this.tameDataManager) {
      this.onStatsSettle(this.tameDataManager.instantCommand)
    }
    // 计算并上报本次指令产生的欢愉值/精力值
    if (this.tameDataManager && this.character) {
      // 用最新的 lustMultiplier 覆盖结算用的 lustProfile（@Prop 深层不同步）
      const effProfile: LustProfile = {
        lustBaseValue: this.character.lustProfile.lustBaseValue,
        bodySensitivity: this.character.lustProfile.bodySensitivity,
        traitCommandBonus: this.character.lustProfile.traitCommandBonus,
        traitBodyBonus: this.character.lustProfile.traitBodyBonus,
        pleasureBar: this.character.lustProfile.pleasureBar,
        pleasureBarCap: this.character.lustProfile.pleasureBarCap,
        lustMultiplier: this.lustMultiplier
      }
      const lustGain: number = this.tameDataManager.calculateLustValueFor(
        'partner', this.tameDataManager.instantCommand, effProfile
      )
      this.onLustGain(lustGain)
      const energyGain: number = this.tameDataManager.calculateEnergyValueFor(
        'partner', this.tameDataManager.instantCommand, effProfile
      )
      this.onEnergyGain(energyGain)
    }
    // 玩家数值：用玩家 LustProfile 快照 + 玩家倍率，按玩家视角解析（如亲吻取嘴唇）
    if (this.tameDataManager && this.playerLustProfile) {
      const pEff: LustProfile = {
        lustBaseValue: this.playerLustProfile.lustBaseValue,
        bodySensitivity: this.playerLustProfile.bodySensitivity,
        traitCommandBonus: this.playerLustProfile.traitCommandBonus,
        traitBodyBonus: this.playerLustProfile.traitBodyBonus,
        pleasureBar: this.playerLustProfile.pleasureBar,
        pleasureBarCap: this.playerLustProfile.pleasureBarCap,
        lustMultiplier: this.playerLustMultiplier
      }
      const pLust = this.tameDataManager.calculateLustValueFor('player', this.tameDataManager.instantCommand, pEff)
      this.onPlayerLustGain(pLust)
      const pEnergy = this.tameDataManager.calculateEnergyValueFor('player', this.tameDataManager.instantCommand, pEff)
      this.onPlayerEnergyGain(pEnergy)
    }
    // 指令已变更，刷新可派生置灰状态
    this.refreshEnabled()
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