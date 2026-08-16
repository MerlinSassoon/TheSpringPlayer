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

// 动作可达规则：键=起点目标词，值=允许延伸到的终点目标词数组
export type ReachabilityTable = Record<string, string[]>;

// 指令派生所需的三类合法词表
export interface CommandVocabulary {
  validPostures: string[];   // 合法体位，如 传教士位（主动）
  validTargets: string[];    // 合法动作目标词（亲吻/爱抚可到达的部位）
  reachability: ReachabilityTable; // 动作 X到Y 延伸可达性
}

interface LoadedData{
  optionPartsData: Record<string, StringListDict[]>,
  categoryList: string[],
  categoryParts: string[][],
  scenarioInteraction: Record<string, ScenarioMap>,
  categoryStats: Record<string, StringListDict>,
  vocabulary: CommandVocabulary
}
let instance: TameDataManager | null = null;
let initPromise: Promise<TameDataManager> | null = null;

export class TameDataManager {
  readonly optionPartsData: Record<string, StringListDict[]> = {}
  readonly  categoryList: string[] = [];
  readonly categoryParts: string[][] = [];
  readonly scenarioInteraction: Record<string, ScenarioMap> = {}

  readonly categoryStats: Record<string, StringListDict> = {}

  // 指令派生词表（数据驱动，从 option_parts / category_config / reachability 提取）
  private readonly validPostures: string[] = [];
  private readonly validTargets: string[] = [];
  private readonly reachability: ReachabilityTable = {};

  // 动作类别
  private static readonly ACTION_KISS: string = '亲吻';
  private static readonly ACTION_STROKE: string = '爱抚';
  // 非法派生标记（不会被写入 instantCommand 的占位，仅日志区分）
  private static readonly ILLEGAL_FLAG: string = '__非法指令__';

  instantCommand: string = ''
  sustainCommand: string = ''


  private constructor(data: LoadedData) {
    this.optionPartsData = data.optionPartsData;
    this.categoryList = data.categoryList;
    this.categoryParts = data.categoryParts;
    this.scenarioInteraction = data.scenarioInteraction;
    this.categoryStats = data.categoryStats;
    this.validPostures = data.vocabulary.validPostures;
    this.validTargets = data.vocabulary.validTargets;
    this.reachability = data.vocabulary.reachability;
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
      const categoryStatsRaw: Uint8Array = await resMgr.getRawFileContent('category_stats.json');
      const categoryStatsJson: string = util.TextDecoder.create('utf-8').decodeToString(categoryStatsRaw);
      const categoryStats = JSON.parse(categoryStatsJson) as Record<string, StringListDict>;

      // 加载动作可达性规则（亲吻/爱抚共用一张表）
      const reachabilityRaw: Uint8Array = await resMgr.getRawFileContent('reachability.json');
      const reachabilityJson: string = util.TextDecoder.create('utf-8').decodeToString(reachabilityRaw);
      const reachabilityDoc: Record<string, Object> = JSON.parse(reachabilityJson) as Record<string, Object>;
      const actions = (reachabilityDoc['actions'] as Record<string, Object>) || {};
      const reachTable = actions['亲吻'] as ReachabilityTable || {};

      // 从加载的数据构建指令派生词表
      const vocabulary: CommandVocabulary = TameDataManager.buildVocabulary(
        optionPartsData, categoryConfig, reachTable
      );

      console.info('[GameDataManager] Data loaded successfully');
      return {optionPartsData, categoryList, categoryParts, scenarioInteraction, categoryStats, vocabulary}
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

  // 从数据源构建指令派生词表（数据驱动，避免硬编码部位/体位）
  private static buildVocabulary(
    optionPartsData: Record<string, StringListDict[]>,
    categoryConfig: Record<string, Object>,
    reachTable: ReachabilityTable
  ): CommandVocabulary {
    // 1. 合法体位：取 option_parts 顶层键（如 传教士位（主动）），忽略空串键
    const postureSet: Set<string> = new Set();
    for (const key of Object.keys(optionPartsData)) {
      if (key.trim()) postureSet.add(key);
    }

    // 2. 合法目标词：遍历各体位各层的部位分类（面庞/身躯/手足/阳物/头部/躯干/四肢）
    const targetSet: Set<string> = new Set();
    const categoryKeys: string[] = ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢'];
    for (const key of Object.keys(optionPartsData)) {
      const layers: StringListDict[] = optionPartsData[key];
      if (!Array.isArray(layers)) continue;
      for (const layer of layers) {
        if (!layer || typeof layer !== 'object') continue;
        for (const catKey of categoryKeys) {
          const words: string[] = layer[catKey];
          if (Array.isArray(words)) {
            for (const w of words) targetSet.add(w);
          }
        }
      }
    }

    // 3. 可达表：亲吻/爱抚共用（直接使用传入表，只保留存在于合法目标的顶点）
    const filteredReach: ReachabilityTable = {};
    for (const from of Object.keys(reachTable)) {
      if (targetSet.has(from)) {
        filteredReach[from] = reachTable[from].filter(w => targetSet.has(w));
      }
    }

    return {
      validPostures: Array.from(postureSet),
      validTargets: Array.from(targetSet),
      reachability: filteredReach
    };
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

  // 指令派生：根据当前选择 + 上一条指令(instantCommand)，数据驱动地生成新指令
  getCurrentCommand(
    categoryIndex: number,
    categoryItem: string,
    optionParts: string,
  ): void {
    // 停止类的两个特判（保持原行为：短路交给 organizeLanguage 结束逻辑）
    if (optionParts === '拔出') {
      this.instantCommand = '拔出';
      this.afterCommit();
      return;
    }
    if (optionParts === '射精') {
      this.instantCommand = '射精';
      this.afterCommit();
      return;
    }

    const category = this.categoryList[categoryIndex];

    // 解析当前状态（上一条指令）
    // 无上一条指令视为空状态（无体位、无动作），默认直接派生亲吻X/爱抚X
    const state: CommandParseResult | null = this.instantCommand ? this.parseInstantCommand(this.instantCommand) : null;
    const base: CommandParseResult = state ?? {};

    // 按类别派发到单一规则函数（无 if/else 组合分支）
    let nextCommand: string;
    if (category === '操干') {
      nextCommand = this.derivePosture(base, optionParts, categoryItem);
    } else if (category === TameDataManager.ACTION_KISS || category === TameDataManager.ACTION_STROKE) {
      nextCommand = this.deriveAction(category, base, optionParts);
    } else {
      console.warn('[TameData] 未知指令类别:', category);
      return;
    }

    this.commitIfLegal(nextCommand);
  }

  /**
   * 操干：确立 / 切换体位（保留现状语义：重复同体位→保持；不同→ 体位A到体位B）
   */
  private derivePosture(state: CommandParseResult, optionParts: string, categoryItem: string): string {
    const newPosture: string = `${optionParts}（${categoryItem}）`;
    // 当前体位：优先取 体位A到体位B 中的 B，否则取当前体位
    const cur: string | null = this.currentPosture(state);
    if (!cur) {
      return newPosture;               // 无体位 → 确立
    }
    if (cur === newPosture) {
      return cur;                       // 重复同体位 → 保持
    }
    return `${cur}到${newPosture}`;     // 切换 → 体位A到体位B
  }

  /**
   * 亲吻/爱抚：在体位基础上派生动作目标。
   *   - 既有同动作且当前位置可达新目标 → 延伸为 '亲吻X到Y' / '爱抚X到Y'
   *     （当前位置取上一步的终点 targetB；若上步无"到B"则取起点 targetA）
   *   - 否则 → 新起点 '亲吻X' / '爱抚X'（换起点或换动作）
   * postureBase 负责带上前缀：体位A你 / 体位B你 / 空
   */
  private deriveAction(action: string, state: CommandParseResult, optionParts: string): string {
    const postureBase: string = this.actionPostureBase(state);
    // 当前位置：若上一步已是"X到Y"，动作停留在 Y(targetB)；否则停留在起点 X(targetA)
    const currentEnd: string | undefined = state.targetB ?? state.targetA;
    const sameAction: boolean = state.action === action;
    const hasStart: boolean = !!currentEnd && currentEnd !== optionParts;
    const reachable: boolean = this.canReach(currentEnd ?? '', optionParts);

    if (sameAction && hasStart && reachable) {
      return `${postureBase}${action}${currentEnd!}到${optionParts}`;
    }
    return `${postureBase}${action}${optionParts}`;
  }

  /** 动作前缀：体位A到体位B → 体位B你 ；体位 → 体位你 ；无体位 → '' */
  private actionPostureBase(state: CommandParseResult): string {
    if (state.subjectMain_2) {
      return `${state.subjectMain_2}（${state.subjectBracket_2}）你`;
    }
    if (state.subjectMain_1) {
      return `${state.subjectMain_1}（${state.subjectBracket_1}）你`;
    }
    return '';
  }

  /** 当前体位：优先 A到B 中的 B，否则 A */
  private currentPosture(state: CommandParseResult): string | null {
    if (state.subjectMain_2) {
      return `${state.subjectMain_2}（${state.subjectBracket_2}）`;
    }
    if (state.subjectMain_1) {
      return `${state.subjectMain_1}（${state.subjectBracket_1}）`;
    }
    return null;
  }

  /** 目标词 X 是否为合法单目标（在 option 词表内） */
  private isTargetLegal(target: string): boolean {
    return this.validTargets.indexOf(target) >= 0;
  }

  /** 动作是否可从 X 延伸到 Y（查可达表） */
  private canReach(from: string, to: string): boolean {
    const targets: string[] | undefined = this.reachability[from];
    return !!targets && targets.indexOf(to) >= 0;
  }

  /** 合法性校验 + 提交：合法则更新 instantCommand / sustainCommand */
  private commitIfLegal(candidate: string): void {
    // 解析候选，做三层合法域校验（体位 / 目标 / 可达）
    const parsed: CommandParseResult | null = this.parseInstantCommand(candidate);
    if (!parsed) {
      console.warn('[TameData] 指令派生失败:', candidate);
      return;
    }

    // 体位合法性（若含体位）
    const posture: string | null = this.currentPosture(parsed);
    if (posture && this.validPostures.indexOf(posture) < 0) {
      console.warn('[TameData] 非法体位，拒绝:', candidate);
      return;
    }

    // 目标合法性 + 可达性
    const targetA: string = parsed.targetA ?? '';
    const targetB: string = parsed.targetB ?? '';
    if (targetA && !this.isTargetLegal(targetA)) {
      console.warn('[TameData] 非法目标，拒绝:', candidate);
      return;
    }
    if (targetB) {
      if (!this.isTargetLegal(targetB) || !this.canReach(targetA, targetB)) {
        console.warn('[TameData] 非法延伸(不可达)，拒绝:', candidate);
        return;
      }
    }

    // 文本缺失：仅提示，不否决（指令本身合法）
    if (!this.scenarioInteraction[candidate]) {
      console.warn(`[TameData] 指令合法但文本库未覆盖，建议更新 scenarios_interaction.json: ${candidate}`);
    }

    this.instantCommand = candidate;
    this.afterCommit();
  }

  // 提交后同步 sustainCommand（当前持续体位，供 option_parts 查询 UI 选项）
  private syncSustainCommand(): void {
    const parsed: CommandParseResult | null =
      this.instantCommand && this.instantCommand !== '拔出' && this.instantCommand !== '射精'
        ? this.parseInstantCommand(this.instantCommand)
        : null;
    if (!parsed) return;

    if (parsed.subjectMain_2) {
      this.sustainCommand = `${parsed.subjectMain_2}（${parsed.subjectBracket_2}）`;
    } else if (parsed.subjectMain_1) {
      this.sustainCommand = `${parsed.subjectMain_1}（${parsed.subjectBracket_1}）`;
    }
  }

  // 提交后的共同处理：同步持续体位
  private afterCommit(): void {
    this.syncSustainCommand();
    console.log(`[TameData] 已更新指令 // instantCommand: ${this.instantCommand}  sustainCommand: ${this.sustainCommand}`);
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