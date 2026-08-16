import util from '@ohos.util';
import resourceManager from '@ohos.resourceManager';

export type StringListDict = Record<string, string[]>;

export interface CommandParseResult {
  subjectMain_1?: string;
  subjectBracket_1?: string;
  subjectMain_2?: string;
  subjectBracket_2?: string;
  action?: string;
  targetA?: string;
  targetB?: string;
}
export interface CurrentCommandParse {
  categoryIndex: number,
  categoryItem: string,
  optionParts: string
}

export interface ScenarioSustain{
  type: 'sustain'  // 字面量类型标识
  start: ScenarioPart
  holding: ScenarioPart[]
  end: ScenarioPart
}
export interface ScenarioInstant{
  type: 'instant'  // 字面量类型标识
  start: ScenarioPart
}
export interface ScenarioPart{
  action: string
  body: string
  result: string
}
// 联合类型
export type ScenarioMap = ScenarioSustain | ScenarioInstant

interface LoadedData{
  optionPartsData: Record<string, StringListDict[]>,
  categoryList: string[],
  categoryParts: string[][],
  scenarioInteraction: Record<string, ScenarioMap>,
  categoryStats: Record<string, StringListDict>
}
let instance: TameDataManager | null = null;
let initPromise: Promise<TameDataManager> | null = null;

export class TameDataManager {
  readonly optionPartsData: Record<string, StringListDict[]> = {}
  readonly  categoryList: string[] = [];
  readonly categoryParts: string[][] = [];
  readonly scenarioInteraction: Record<string, ScenarioMap> = {}

  readonly categoryStats: Record<string, StringListDict> = {}

  instantCommand: string = ''
  sustainCommand: string = ''


  private constructor(data: LoadedData) {
    this.optionPartsData = data.optionPartsData;
    this.categoryList = data.categoryList;
    this.categoryParts = data.categoryParts;
    this.scenarioInteraction = data.scenarioInteraction;
    this.categoryStats = data.categoryStats;
  }

  static getInstance(context: Context): Promise<TameDataManager> {
    if (instance) return Promise.resolve(instance);
    if (initPromise) return initPromise;

    initPromise = (async () => {
      const data = await TameDataManager.loadData(context);
      instance = new TameDataManager(data);
      return instance;
    })();

    return initPromise;
  }

  private static async loadData(context: Context): Promise<LoadedData> {
    try {
      const resMgr: resourceManager.ResourceManager = context.resourceManager;

      // 加载选项数据
      const optionPartsRaw: Uint8Array = await resMgr.getRawFileContent('option_parts.json');
      const optionPartsJson: string = util.TextDecoder.create('utf-8').decodeToString(optionPartsRaw);
      const optionPartsData = JSON.parse(optionPartsJson) as Record<string, StringListDict[]>;

      // 加载类别配置
      const categoryConfigRaw: Uint8Array = await resMgr.getRawFileContent('category_config.json');
      const categoryConfigJson: string = util.TextDecoder.create('utf-8').decodeToString(categoryConfigRaw);
      const categoryConfig: Record<string, Object> = JSON.parse(categoryConfigJson) as Record<string, Object>;

      const categoryList = categoryConfig['categoryList'] as string[];
      const categoryParts = categoryConfig['categoryParts'] as string[][];
      console.log(`[TameDataManager 82]this.categoryList: ${categoryList}`)
      // 加载文本内容
      const scenarioInteractionRaw: Uint8Array = await resMgr.getRawFileContent('scenarios_interaction.json');
      const scenarioInteractionJson: string = util.TextDecoder.create('utf-8').decodeToString(scenarioInteractionRaw);
      const scenarioInteraction = JSON.parse(scenarioInteractionJson) as Record<string, ScenarioMap>;

      // 加载数据配置
      const categoryStatsRaw: Uint8Array = await resMgr.getRawFileContent('scenarios_interaction.json');
      const categoryStatsJson: string = util.TextDecoder.create('utf-8').decodeToString(categoryStatsRaw);
      const categoryStats = JSON.parse(categoryStatsJson) as Record<string, StringListDict>;

      console.info('[GameDataManager] Data loaded successfully');
      return {optionPartsData, categoryList, categoryParts, scenarioInteraction, categoryStats}
    } catch (error) {
      console.error('[GameDataManager] ========== 加载失败 ==========');
      console.error('[GameDataManager] 错误类型:', typeof error);
      console.error('[GameDataManager] 错误对象:', JSON.stringify(error));
      console.error('[GameDataManager] 错误字符串:', String(error));

      if (error instanceof Error) {
        console.error('[GameDataManager] Error.message:', error.message);
        console.error('[GameDataManager] Error.name:', error.name);
        console.error('[GameDataManager] Error.stack:', error.stack);
        throw error;
      } else {
        console.error('[GameDataManager] 非Error类型错误:', error);
        throw new Error(String(error));
      }
    }
  }

  getOptionPartsData(): Record<string, StringListDict[]> {
    return this.optionPartsData;
  }

  getCategoryList(): string[] {
    console.log(`[TameDataManager 113]this.categoryList: ${this.categoryList}`)
    return this.categoryList;
  }

  getCategoryParts(): string[][] {
    return this.categoryParts;
  }

  getScenarioInteraction(): Record<string, ScenarioMap> {
    return this.scenarioInteraction;
  }

  // 文本解析
  async getCurrentCommand(
    categoryIndex: number,
    categoryItem: string,
    optionParts: string,
  ): Promise<void> {
    const category = this.categoryList[categoryIndex]
    if (optionParts === '拔出'){ // 操干 停止 拔出
      this.instantCommand = '拔出';
      return;
    } else if (optionParts === '射精'){ // 操干 停止 射精
      this.instantCommand = '射精';
      return;
    }

    const regex = /^(?:(?<subjectMain_1>.+?)（(?<subjectBracket_1>.+?)）(?:到(?<subjectMain_2>.+?)（(?<subjectBracket_2>.+?)）)?)?(?:(?:(?:你))?(?<action>亲吻|爱抚)(?<targetA>.+?)(?:到(?<targetB>.+))?$)?/
    let result: RegExpExecArray | null = regex.exec(this.instantCommand)
    if (!result) {
      console.log('[TameDataManager 121 getCurrentCommand]解析失败')
      this.instantCommand = "";
      return;
    }
    let groups = result.groups
    /*console.log(`[RegExpExecArray 454]subjectMain_1:${groups?.subjectMain_1}\n subjectBracket_1: ${groups?.subjectBracket_1}\n
    subjectMain_2: ${groups?.subjectMain_2}\n subjectBracket_2: ${groups?.subjectBracket_2}\n
    action: ${groups?.action}\n targetA: ${groups?.targetA}\n targetB: ${groups?.targetB}`)

    console.log(`[RegExpExecArray 458]category: ${category}\ncategoryItem: ${categoryItem}\noptionParts:${optionParts}`)*/

    let newCommand = ''
    switch(category){
      case '操干':
        if (!groups?.subjectMain_1) { // 亲吻C | 亲吻C到D | 爱抚C | 爱抚C到D -> 体位
          if (!groups?.action){ // 空 -> 体位
            newCommand = `${optionParts}（${categoryItem}）`
          } else {
            newCommand = `${optionParts}（${categoryItem}）`
          }
        } else {  // 体位 | 体位你亲吻C | 体位你亲吻C到D | 体位你爱抚C | 体位你爱抚C到D | 体位A到体位B
          if (!groups?.subjectMain_2) { // 体位 | 体位你亲吻C | 体位你亲吻C到D | 体位你爱抚C | 体位你爱抚C到D -> 体位到optionParts
            newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）到${optionParts}（${categoryItem}）`
          } else {  // 体位A到体位B -> 体位B到optionParts
            newCommand = `${groups?.subjectMain_2}（${groups?.subjectBracket_2}）到${optionParts}（${categoryItem}）`
          }
          if (!this.scenarioInteraction[newCommand]){  // 库里有则用，无则体位optionParts
            newCommand = `${optionParts}（${categoryItem}）`
          }
        }
        break
      case '亲吻':
      case '爱抚':
        if (!groups?.action){  // 体位 | 体位A到体位B
          if (!groups?.subjectMain_2){  // 体位A -> 体位A你亲吻optionParts
            if (!groups?.subjectMain_1){  //
              newCommand = `${category}${optionParts}`
            } else {
              newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${optionParts}`
            }
          } else {  // 体位A到体位B -> 体位B你亲吻optionParts
            newCommand = `${groups?.subjectMain_2}（${groups?.subjectBracket_2}）你${category}${optionParts}`
          }
        } else { // 体位你亲吻C | 体位你亲吻C到D | 亲吻C | 亲吻C到D | 体位你爱抚C | 体位你爱抚C到D | 爱抚C | 爱抚C到D
          if (groups?.action === category){  // 体位你亲吻C | 体位你亲吻C到D | 亲吻C | 亲吻C到D
            if (!groups?.subjectMain_1){  // 亲吻C | 亲吻C到D
              if (!groups?.targetB){  // 亲吻C -> 亲吻C到optionParts
                newCommand = `${category}${groups?.targetA}到${optionParts}`
              } else {  // 亲吻C到D -> 亲吻D到optionParts
                newCommand = `${category}${groups?.targetB}到${optionParts}`
              }
              if (!this.scenarioInteraction[newCommand]){  // 库里有则用，无则亲吻optionParts
                newCommand = `${category}${optionParts}`
              }
            } else {  // 体位你亲吻C | 体位你亲吻C到D
              if (!groups?.targetB){  // 体位你亲吻C -> 亲吻C到optionParts
                newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${groups?.targetA}到${optionParts}`
              } else {  // 体位你亲吻C到D -> 亲吻D到optionParts
                newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${groups?.targetB}到${optionParts}`
              }
              if (!this.scenarioInteraction[newCommand]){  // 库里有则用，无则亲吻optionParts
                console.log(`[TameDataManager 225 指令错误]  newCommand: ${newCommand}`)
                newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${optionParts}`
              }
            }
          } else {  // 体位你爱抚C | 体位你爱抚C到D | 爱抚C | 爱抚C到D
            if (!groups?.subjectMain_1){  // 爱抚C | 爱抚C到D -> 亲吻optionParts
              newCommand = `${category}${optionParts}`
            } else {  // 体位你爱抚C | 体位你爱抚C到D -> 体位你亲吻optionParts
              newCommand = `${groups?.subjectMain_1}（${groups?.subjectBracket_1}）你${category}${optionParts}`
            }
          }
        }
        break
      default:
        newCommand = '非法指令'
    }

    if (!this.scenarioInteraction[newCommand]){
      console.log(`[TameDataManager 121 getCurrentCommand]非法指令 newCommand: ${newCommand}`)
    } else {
      this.instantCommand = newCommand
    }
  }

  // 组织语言
  organizeLanguage(currentCategoryIndex: number, replaceText: string): string {
    let paragraph = ''
    console.log(`[TameData] instantCommand == ${this.instantCommand}`)
    // 处理拔出命令
    if (this.instantCommand === '拔出') {
      const endParagraph: string = this.getEndParagraph(this.sustainCommand);
      this.resetCommands();
      paragraph = endParagraph;
    } else if ( this.instantCommand === '射精' ){
      this.resetCommands();
      paragraph = '两人一起射精';
    }
    else {
      // 处理默认情况
      console.log(`[TameDataManager 251]!this.instantCommand: ${!this.instantCommand} ${this.instantCommand}`);
      if (!this.instantCommand) {
        paragraph = `准备开始调教{target}...`;
      }
      else {
        // 解析即时命令
        const parseResult: CommandParseResult | null = this.parseInstantCommand(this.instantCommand);
        if (!parseResult) {
          console.log('[TameDataManager 260]解析失败');
        }
        else {
          // 更新持续命令
          this.updateSustainCommand(parseResult);

          // 生成段落文本
          const start: ScenarioPart | null = this.getStartParagraph(this.instantCommand) ?? null;
          const holding: ScenarioPart | null = this.getHoldingParagraph(this.sustainCommand) ?? null;

          if (start){
            if (!holding){
              paragraph = `${start.action}，${start.body}，${start.result}。\n`
            } else {
              console.log(`[TameDataManager 274] this.instantCommand: ${this.instantCommand} this.sustainCommand: ${this.sustainCommand}`)
              if (this.instantCommand === this.sustainCommand){
                paragraph = `${start.action}，${start.body}，${holding.action}，${holding.body}，${holding.result}。\n\n`
              } else {
                if (currentCategoryIndex !== 2){  // 如果指令不是操干，就持续操干加动作
                  paragraph = `${holding.action}，${start.action}，${start.body}，${start.result}。\n`
                } else {  // 否则新操干加持续动作
                  paragraph = `${start.action}，${start.body}，${holding.action}，${holding.body}，${holding.result}。\n\n`
                }
              }
            }
          }
        }
      }
    }
    console.log(`[TameData] paragraph == ${paragraph}`)
    return this.replaceTargetPlaceholder(paragraph, replaceText);
  }
  // 重置命令
  private resetCommands(): void {
    this.sustainCommand = '';
    this.instantCommand = '';
  }
  // 更新持续命令
  private updateSustainCommand(parseResult: CommandParseResult): void {
    if (!parseResult.subjectMain_2) {
      if (parseResult.subjectMain_1) {
        this.sustainCommand = `${parseResult.subjectMain_1}（${parseResult.subjectBracket_1}）`;
      }
    } else {
      this.sustainCommand = `${parseResult.subjectMain_2}（${parseResult.subjectBracket_2}）`;
    }
    console.log(`[TameDataManager 305]更新持续指令this.sustainCommand: ${this.sustainCommand}`)
  }


  // 获取结束段落
  getEndParagraph(sustainCommand: string): string {
    if (!sustainCommand) {
      return '';
    }

    const sustainScenarios: ScenarioMap | undefined = this.scenarioInteraction[sustainCommand];
    if (!sustainScenarios) {
      return '';
    }

    const end = (sustainScenarios as ScenarioSustain).end;
    return `${end.action}，${end.body}，${end.result}。\n`;
  }

  // 解析即时命令
  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    const regex: RegExp = /^(?:(?<subjectMain_1>.+?)（(?<subjectBracket_1>.+?)）(?:到(?<subjectMain_2>.+?)（(?<subjectBracket_2>.+?)）)?)?(?:(?:(?:你))?(?<action>亲吻|爱抚)(?<targetA>.+?)(?:到(?<targetB>.+))?$)?/;
    const result: RegExpExecArray | null = regex.exec(instantCommand);

    if (!result) {
      console.log('[GameMain 450]解析失败');
      return null;
    } else {
      console.log(`[GameMain 453 parseInstantCommand]解析成功${instantCommand}`);
    }

    const groups: CommandParseResult | undefined = result.groups as CommandParseResult;

    console.log(`[GameMain 456]subjectMain1:${groups?.subjectMain_1}\n subjectBracket1: ${groups?.subjectBracket_1}\n
    subjectMain2: ${groups?.subjectMain_2}\n subjectBracket2: ${groups?.subjectBracket_2}\n
    action: ${groups?.action}\n targetA: ${groups?.targetA}\n targetB: ${groups?.targetB}`);

    return groups;
  }

  // 获取开始段落
  getStartParagraph(instantCommand: string): ScenarioPart | null {
    if (!instantCommand) {
      return null;
    }

    const instantScenarios: ScenarioMap | undefined = this.scenarioInteraction[instantCommand];
    if (!instantScenarios) {
      return null;
    }

    return instantScenarios.start;//`${start.action}，${start.body}，${start.result}。\n`;
  }

  // 获取持续段落
  getHoldingParagraph(sustainCommand: string): ScenarioPart | null {
    if (!sustainCommand) {
      console.log(`[GameMain 491 非法指令] this.sustainCommand: ${sustainCommand}`);
      return null;
    }

    const sustainScenarios: ScenarioMap | undefined = this.scenarioInteraction[sustainCommand];
    if (!sustainScenarios) {
      return null;
    }

    const holding: ScenarioPart[] | undefined = (sustainScenarios as ScenarioSustain).holding;

    if (!holding || holding.length === 0) {
      return null;
    }

    const randomIndex: number = Math.floor(Math.random() * holding.length);
    return holding[randomIndex]; // `${randomHolding.action}，${randomHolding.body}，${randomHolding.result}。\n`;
  }

  // 替换目标占位符
  replaceTargetPlaceholder(text: string, replaceText: string): string {
    return text.replace(/{target}/g, replaceText);
  }


}