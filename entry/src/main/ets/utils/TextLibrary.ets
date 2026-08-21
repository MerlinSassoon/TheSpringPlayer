// utils/TextLibrary.ets
// 文本库适配层（方案一）：收敛「程序拼键」为唯一键规约 + 纯字符串键级查表。
// 目的：
//   - `scenarios_interaction.json`（scenarioInteraction）以中文字符串为键、被程序用硬编码分隔符拼接「猜键」，
//     键空间不封闭（9857 合法指令 / ~8% 命中 / 92% 缺口）。本适配层把「如何拼键 / 寻址文本库」集中为唯一入口，
//     消除散落在 CommandSystem 各处的裸 `scenarioInteraction[key]` 拼接。
//   - 为将来方案二（文本库改结构化寻址，杜绝猜键）预留唯一替换入口：届时只需改本文件内部「键规约 → 结构化寻址」，
//     调用方零改动。
//
// 设计边界：
//   - 纯适配、只读、无业务单例、不 import 任何 manager 单例/类型。
//   - 位于 utils 层，仅能做「字符串键 → ScenarioPart」级查表；不承载 CommandState 状态机。
//   - 段串构造（段→字符串）、体位键、整串键的「键规约」以常量与方法集中于此（见 §键规约）。
//   - 文本库数据经构造注入（由 CommandSystem 把 scenarioInteraction 传入），保持纯函数式、易测。
//
// 维护约定：
//   - 本文件是「文本库键规约」唯一权威；改动拼键方式只在此改。
//   - 新增查表语义方法（取体位句 / 取动作句 / 取精写）在此追加，勿在 CommandSystem 直接 `scenarioInteraction[key]`。

// ===== 最小结构类型（与 managers/CommandSystem 导出的 Scenario* 结构同构，避免反向依赖）=====
// 文本主语：action=玩家「你」、body=身体媒介（无主语）、result=对象「{target}」。
export interface ScenarioPart {
  action: string
  body: string
  result: string
}
export interface ScenarioSustain {
  type: 'sustain'
  start: ScenarioPart
  holding: ScenarioPart[]
  end: ScenarioPart
}
export interface ScenarioInstant {
  type: 'instant'
  start: ScenarioPart
}
export type ScenarioMap = ScenarioSustain | ScenarioInstant

// ===== 键规约（唯一权威；与 CommandSystem 旧字面拼接行为完全一致）=====
export const MARK = '并'          // 段连接
export const TO = '到'            // 延伸 X到Y
export const YOU = '你'           // 体位与动作段之间分隔（体位你亲吻X）
export const POSTURE_ACTIVE = '（主动）'
export const POSTURE_PASSIVE = '（被动）'

/**
 * 文本库适配层：持有 scenarioInteraction 数据 + 唯一键规约。
 */
export class TextLibrary {
  private readonly scenarioInteraction: Record<string, ScenarioMap>

  constructor(scenarioInteraction: Record<string, ScenarioMap>) {
    this.scenarioInteraction = scenarioInteraction;
  }

  // ===== 查询能力探测 =====
  has(key: string): boolean {
    return key !== '' && this.scenarioInteraction[key] !== undefined;
  }

  // ===== 键构造（段 / 体位 / 整串，唯一规约）=====
  // 段 → 字符串：亲吻X / 亲吻X到Y / 爱抚X / 爱抚X到Y
  segmentKey(action: string, start: string, end: string): string {
    return end !== '' ? `${action}${start}${TO}${end}` : `${action}${start}`;
  }

  // 多段 → 整段正文（以「并」连接，最多两段）
  combineSegments(segKeys: string[]): string {
    return segKeys.join(MARK);
  }

  // 体位 + 段正文 → 完整指令串（有段则「体位你段」，无段仅「体位」）
  combinePostureActions(posture: string, bodyKey: string): string {
    return bodyKey !== '' ? `${posture}${YOU}${bodyKey}` : posture;
  }

  // 单段动作键的「体位内 → 无体位」两级候选键：优先「体位你段」，否则裸段。
  actionCandidates(posture: string, segKey: string): string[] {
    const keys: string[] = []
    if (posture !== '' && posture.indexOf(TO) < 0) {
      keys.push(`${posture}${YOU}${segKey}`)
    }
    keys.push(segKey)
    return keys
  }

  // ===== 纯查表（返回 ScenarioPart | null，不空屏不抛错）=====
  // 整串/键的 start（精写优先入口；也承载单段动作句 / 纯体位/转换整串直取）
  getStart(key: string): ScenarioPart | null {
    if (!key) return null;
    const s = this.scenarioInteraction[key];
    if (!s) return null;
    return s.start;
  }

  // 键的 holding[] 随机一条（体位持续句取用）
  getHoldingRandom(key: string): ScenarioPart | null {
    if (!key) return null;
    const s = this.scenarioInteraction[key];
    if (!s) return null;
    const holding = (s as ScenarioSustain).holding;
    if (!holding || holding.length === 0) return null;
    const r = Math.floor(Math.random() * holding.length);
    return holding[r];
  }

  // 键的 end（withdraw 拔出 / 体位生命周期收束句）
  getEndRaw(key: string): ScenarioPart | null {
    if (!key) return null;
    const s = this.scenarioInteraction[key];
    if (!s) return null;
    return (s as ScenarioSustain).end;
  }

  // ===== 格式化辅助（拼接语义；与 CommandSystem 旧输出一致）=====
  // ScenarioPart → 一句「action，body，result。\n」
  partParagraph(sp: ScenarioPart | null): string {
    if (!sp) return '';
    return `${sp.action}，${sp.body}，${sp.result}。\n`;
  }

  // 体位 end 句（withdraw 时用；旧 getEndParagraph 行为）
  endParagraph(sustainPosture: string): string {
    return this.partParagraph(this.getEndRaw(sustainPosture));
  }
}
