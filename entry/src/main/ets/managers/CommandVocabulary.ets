// managers/CommandVocabulary.ets
// [REVIEW S1] 从 CommandSystem 拆出「词集/词表构建」层（第二聚簇）：
//   纯数据/纯函数，构建合法体位、合法目标词、动作延伸可达表。
// 依赖方向：零业务 import（仅自身类型），供 CommandSystem 构造期使用 + 重导出保持既有消费方不变。

// 字符串键值数组（== optionPartsData 内层：类别 → 该层可选词集）
export type StringListDict = Record<string, string[]>;

// 动作可达规则：键=起点目标词，值=允许延伸到的终点目标词数组
export type ReachabilityTable = Record<string, string[]>;

// 指令派生所需的三类合法词表
export interface CommandVocabulary {
  validPostures: string[];   // 合法体位，如 传教士位（主动）
  validTargets: string[];    // 合法动作目标词（亲吻/爱抚可到达的部位）
  reachability: ReachabilityTable; // 动作 X到Y 延伸可达性
}

// 层内类别键（来自 optionPartsData 的类别分组，用于收集全部目标词）
const CATEGORY_KEYS: string[] = ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢'];

// [REVIEW S1] 构建合法词表：体位集（optionPartsData 顶层非空键）+ 目标词集（各层类别词）+ 可达表过滤
export function buildVocabulary(
  optionPartsData: Record<string, StringListDict[]>,
  reachTable: ReachabilityTable
): CommandVocabulary {
  const postureSet: Set<string> = new Set();
  for (const key of Object.keys(optionPartsData)) {
    if (key.trim()) postureSet.add(key);
  }
  const targetSet: Set<string> = new Set();
  for (const key of Object.keys(optionPartsData)) {
    const layers = optionPartsData[key];
    if (!Array.isArray(layers)) continue;
    for (const layer of layers) {
      if (!layer || typeof layer !== 'object') continue;
      for (const catKey of CATEGORY_KEYS) {
        const words = layer[catKey];
        if (Array.isArray(words)) {
          for (const w of words) targetSet.add(w);
        }
      }
    }
  }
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
