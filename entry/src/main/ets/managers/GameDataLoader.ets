// managers/GameDataLoader.ets
// 游戏数据加载器：从 rawfile 读取/解析 JSON，组装 CommandSystem 所需的上下文。
// 与 TameDataManager 分离：本模块只负责「加载原始数据 → CommandSystemContext」，
// TameDataManager 只负责「持有 CommandSystem 并提供上层门面 API」。
import util from '@ohos.util';
import resourceManager from '@ohos.resourceManager';
import { CommandSystemContext, ReachabilityTable, StringListDict, LustRates } from './CommandSystem'
import { TextSchema } from '../utils/TextLibrary'

// 加载后的数据载荷（显式声明，供对象字面量匹配）
export interface LoadedGameData {
  optionPartsData: Record<string, StringListDict[]>;
  categoryList: string[];
  categoryParts: string[][];
  scenarioInteraction: TextSchema;
  reachability: ReachabilityTable;
  lustRates: LustRates;
}

// 组装 CommandSystemContext（被 TameDataManager.getInstance 依赖）
export async function loadCommandSystemContext(context: Context): Promise<CommandSystemContext> {
  const data = await loadData(context)
  return {
    optionPartsData: data.optionPartsData,
    categoryList: data.categoryList,
    categoryParts: data.categoryParts,
    scenarioInteraction: data.scenarioInteraction,
    reachability: data.reachability,
    lustRates: data.lustRates
  }
}

// 读取并解析 rawfile JSON 为结构化载荷
async function loadData(context: Context): Promise<LoadedGameData> {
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
    const scenarioInteraction = JSON.parse(scenarioInteractionJson) as TextSchema;
    // 校验结构化 schema 2.0.0 三段式已就位（sustains / converts / action_texts）
    if (!(scenarioInteraction.sustains instanceof Object) || !Array.isArray(scenarioInteraction.converts) ||
        !Array.isArray(scenarioInteraction.action_texts)) {
      throw new Error('[GameDataLoader] scenarios_interaction.json 不是结构化 schema 2.0.0（缺 sustains/converts/action_texts 段）');
    }

    const reachabilityRaw: Uint8Array = await resMgr.getRawFileContent('reachability.json');
    const reachabilityJson: string = util.TextDecoder.create('utf-8').decodeToString(reachabilityRaw);
    const reachabilityDoc: Record<string, Object> = JSON.parse(reachabilityJson) as Record<string, Object>;
    const actions: Record<string, Object> = (reachabilityDoc['actions'] as Record<string, Object>) || {};
    const reachTable: ReachabilityTable = (actions['亲吻'] as ReachabilityTable) || {};

    const lustRatesRaw: Uint8Array = await resMgr.getRawFileContent('lust_stats.json');
    const lustRatesJson: string = util.TextDecoder.create('utf-8').decodeToString(lustRatesRaw);
    const lustRates = JSON.parse(lustRatesJson) as LustRates;

    console.info('[GameDataLoader] Data loaded successfully (structured schema 2.0.0)');
    return {
      optionPartsData, categoryList, categoryParts, scenarioInteraction,
      reachability: reachTable, lustRates
    };
  } catch (error) {
    console.error('[GameDataLoader] ========== 加载失败 ==========');
    if (error instanceof Error) {
      console.error(error.message);
      throw error;
    } else {
      throw new Error(String(error));
    }
  }
}
