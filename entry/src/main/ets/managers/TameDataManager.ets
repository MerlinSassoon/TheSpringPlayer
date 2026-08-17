// managers/TameDataManager.ets
// 总门面：负责数据加载、创建并组合 CommandSystem(指令+数值一体)。
// 对上层(CommandPanel/GameMain)保持既有接口不变。

import util from '@ohos.util';
import resourceManager from '@ohos.resourceManager';
import {
  CommandSystem, CommandSystemContext, CommandParseResult,
  ScenarioMap, ReachabilityTable, StringListDict, LustRates, PersonaProvider, LustProfileProvider
} from './CommandSystem';
import { LustProfile } from '../models/Character'

let instance: TameDataManager | null = null;
let initPromise: Promise<TameDataManager> | null = null;

// 加载后的数据载荷（显式声明，供对象字面量匹配）
interface LoadedData {
  optionPartsData: Record<string, StringListDict[]>;
  categoryList: string[];
  categoryParts: string[][];
  scenarioInteraction: Record<string, ScenarioMap>;
  reachability: ReachabilityTable;
  lustRates: LustRates;
}

export class TameDataManager {
  private readonly optionPartsData: Record<string, StringListDict[]> = {}
  private readonly categoryList: string[] = [];
  private readonly categoryParts: string[][] = [];
  private readonly scenarioInteraction: Record<string, ScenarioMap> = {}

  // 合并的指令+数值系统
  private cs: CommandSystem

  private constructor(data: LoadedData, cs: CommandSystem) {
    this.optionPartsData = data.optionPartsData;
    this.categoryList = data.categoryList;
    this.categoryParts = data.categoryParts;
    this.scenarioInteraction = data.scenarioInteraction;
    this.cs = cs;
  }

  static getInstance(context: Context): Promise<TameDataManager> {
    if (instance) return Promise.resolve(instance);
    if (initPromise) return initPromise;

    initPromise = (async () => {
      const data = await TameDataManager.loadData(context);
      const ctx: CommandSystemContext = {
        optionPartsData: data.optionPartsData,
        categoryList: data.categoryList,
        categoryParts: data.categoryParts,
        scenarioInteraction: data.scenarioInteraction,
        reachability: data.reachability,
        lustRates: data.lustRates
      };
      const cs = new CommandSystem(ctx);
      instance = new TameDataManager(data, cs);
      return instance;
    })();

    return initPromise;
  }

  private static async loadData(context: Context): Promise<LoadedData> {
    try {
      const resMgr: resourceManager.ResourceManager = context.resourceManager;

      const optionPartsRaw: Uint8Array = await resMgr.getRawFileContent('option_parts.json');
      const optionPartsJson: string = util.TextDecoder.create('utf-8').decodeToString(optionPartsRaw);
      const optionPartsData = JSON.parse(optionPartsJson) as Record<string, StringListDict[]>;

      const categoryConfigRaw: Uint8Array = await resMgr.getRawFileContent('category_config.json');
      const categoryConfigJson: string = util.TextDecoder.create('utf-8').decodeToString(categoryConfigRaw);
      const categoryConfig: Record<string, Object> = JSON.parse(categoryConfigJson) as Record<string, Object>;
      const categoryList = categoryConfig['categoryList'] as string[];
      const categoryParts = categoryConfig['categoryParts'] as string[][];

      const scenarioInteractionRaw: Uint8Array = await resMgr.getRawFileContent('scenarios_interaction.json');
      const scenarioInteractionJson: string = util.TextDecoder.create('utf-8').decodeToString(scenarioInteractionRaw);
      const scenarioInteraction = JSON.parse(scenarioInteractionJson) as Record<string, ScenarioMap>;

      const reachabilityRaw: Uint8Array = await resMgr.getRawFileContent('reachability.json');
      const reachabilityJson: string = util.TextDecoder.create('utf-8').decodeToString(reachabilityRaw);
      const reachabilityDoc: Record<string, Object> = JSON.parse(reachabilityJson) as Record<string, Object>;
      const actions = (reachabilityDoc['actions'] as Record<string, Object>) || {};
      const reachTable = actions['亲吻'] as ReachabilityTable || {};

      const lustRatesRaw: Uint8Array = await resMgr.getRawFileContent('lust_stats.json');
      const lustRatesJson: string = util.TextDecoder.create('utf-8').decodeToString(lustRatesRaw);
      const lustRates = JSON.parse(lustRatesJson) as LustRates;

      console.info('[TameDataManager] Data loaded successfully');
      return {
        optionPartsData, categoryList, categoryParts, scenarioInteraction,
        reachability: reachTable, lustRates
      };
    } catch (error) {
      console.error('[TameDataManager] ========== 加载失败 ==========');
      if (error instanceof Error) {
        console.error(error.message);
        throw error;
      } else {
        throw new Error(String(error));
      }
    }
  }

  // ===== 人物/词条接入点 =====
  setPersona(persona: PersonaProvider): void {
    this.cs.setPersona(persona);
  }

  // ===== 指令状态 =====
  get instantCommand(): string {
    return this.cs.instantCommand;
  }
  get sustainCommand(): string {
    return this.cs.sustainCommand;
  }

  // ===== UI 数据 =====
  getCategoryList(): string[] {
    return this.cs.getCategoryList();
  }
  getCategoryParts(): string[][] {
    return this.cs.getCategoryParts();
  }
  getOptionPartsData(): Record<string, StringListDict[]> {
    return this.cs.getOptionPartsData();
  }
  getScenarioInteraction(): Record<string, ScenarioMap> {
    return this.cs.getScenarioInteraction();
  }

  // ===== 指令系统 =====
  getCurrentCommand(categoryIndex: number, categoryItem: string, optionParts: string): void {
    this.cs.getCurrentCommand(categoryIndex, categoryItem, optionParts);
  }
  // 供 UI 预判当前部位按键可否派生出合法指令
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string): boolean {
    return this.cs.canDerive(categoryIndex, categoryItem, optionParts);
  }
  organizeLanguage(currentCategoryIndex: number, replaceText: string): string {
    return this.cs.organizeLanguage(currentCategoryIndex, replaceText);
  }
  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    return this.cs.parseInstantCommand(instantCommand);
  }
  // 重置指令状态（每局开始调用，避免跨页面残留）
  resetCommandState(): void {
    this.cs.resetCommandState();
  }

  // ===== 数值系统（兼容旧调用 calculateLustValue(cmd, lustProfile?)） =====
  calculateLustValue(cmd: string, lustProfile?: LustProfile): number {
    if (lustProfile) {
      const provider = new LustProfileProvider(lustProfile);
      return this.cs.calculateLustValueByProvider(cmd, provider);
    }
    return this.cs.calculateLustValue(cmd);
  }

  // ===== 精力值计算 =====
  calculateEnergyValue(cmd: string, lustProfile: LustProfile): number {
    const provider = new LustProfileProvider(lustProfile);
    return this.cs.calculateEnergyValue(cmd, provider);
  }

  // ===== 体力/射精 =====
  isPostureCommand(cmd: string): boolean {
    return this.cs.isPostureCommand(cmd);
  }
  intakePostureRate(cmd: string): number {
    return this.cs.postureRateOf(cmd);
  }
  calculateStaminaCostByPosture(cmd: string, lustProfile: LustProfile): number {
    const provider = new LustProfileProvider(lustProfile);
    return this.cs.staminaCostByPosture(cmd, provider);
  }
  calculateEjacStaminaCost(cmd: string, lustProfile: LustProfile): number {
    const provider = new LustProfileProvider(lustProfile);
    return this.cs.ejacStaminaCost(cmd, provider);
  }
}
