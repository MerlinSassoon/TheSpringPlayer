// utils/TextLibrary.ets
// 文本库适配层（方案二）：结构化 schema 2.0.0 + 三段维度索引寻址，杜绝「猜键」。
//
// 目的：
//   - `scenarios_interaction.json` 已由「字符串键 Record<string, ScenarioMap>」迁移为
//     结构化三段式（sustains[10 体位持续] · converts[90 体位转换] · action_texts[674 动作]），
//     见 docs/REFACTOR_TEXT_SCHEMA.md（方案二唯一理解源）。
//   - 本适配层过去（方案一）用「中文字符串键」直接 `scenarioInteraction[key]` 猜键；
//     现在改为：构造时对结构化 schema 建立**维度索引**，运行时把「唯一键规约」解析回维度，
//     再按维度精确取数（index(posture, action, from, to) + sustains/converts）。
//   - **调用方 CommandSystem 零改动**：公开方法签名（string-key 入参 + ScenarioPart 返回）与方案一完全一致，
//     仅内部寻址方式从「records[key]」改为「维度索引」，因此文本生成逻辑无需任何调整。
//
// 设计边界：
//   - 纯适配、只读、无业务单例、不 import 任何 manager 单例/类型。
//   - 位于 utils 层，仅做「字符串键 → ScenarioPart」级解析/查表；不承载 CommandState 状态机。
//   - 段串构造（段→字符串）、体位键、整串键的「键规约」以常量与方法集中于此（见 §键规约）。
//   - 文本库数据（结构化 schema）经构造注入（由 GameDataLoader → CommandSystemContext → 本类），保持纯函数式、易测。
//
// 维护约定：
//   - 本文件是「文本库键规约 + 维度寻址」唯一权威；改动解析/寻址方式只在此改。
//   - 公开 string-key API（getStart / getHoldingRandom / getEndRaw / actionCandidates / segmentKey / …）为方案一兼容留痕，
//     使 CommandSystem 的文本定位/组合逻辑稳定不变；若将来彻底告别字符串键，再统一替换调用方。
//   - 键解析（parseKeyToDim）与迁移脚本 tools/migrate_text_scenario.py、覆盖率工具
//     tools/analyze_text_coverage.py 的解析规则必须保持一致。

// ===== 结构化 schema 2.0.0 类型（与 scenarios_interaction.json 同构）=====
// 文本主语：action=玩家「你」、body=身体媒介（无主语）、result=对象「{target}」。
export interface ScenarioPart {
  action: string
  body: string
  result: string
}
// 体位持续（sustains 段：posture → 生命周期文本）
export interface ScenarioSustain {
  start: ScenarioPart
  holding: ScenarioPart[]
  end: ScenarioPart
}
// 体位转换（converts 段：from→to 单向）
export interface ScenarioConvert {
  from: string
  to: string
  start: ScenarioPart
}
// 动作文本（action_texts 段：维度寻址 (posture, action, from, to)）
export interface ScenarioAction {
  posture: string
  action: string
  from: string
  to: string
  start: ScenarioPart
}
// 结构化文本库（schema 2.0.0，774 载荷 = 10 sustains + 90 converts + 674 action_texts）
export interface TextSchema {
  meta?: Record<string, Object>;
  body_parts: string[];
  postures: string[];
  sustains: Record<string, ScenarioSustain>;
  converts: ScenarioConvert[];
  action_texts: ScenarioAction[];
}

// 动作键解析结果：从「唯一键规约」字符串解析出的动作维度
export interface ScenarioDims {
  posture: string
  action: string
  from: string
  to: string
}

// ===== 键规约（唯一权威；与 CommandSystem 旧字面拼接行为完全一致，不得改动）=====
export const MARK = '并'          // 段连接
export const TO = '到'            // 延伸 X到Y / 体位转换 A到B
export const YOU = '你'           // 体位与动作段之间分隔（体位你亲吻X）
export const POSTURE_ACTIVE = '（主动）'
export const POSTURE_PASSIVE = '（被动）'

// 动作段维度内部组合分隔（独立于文本语料的低概率分隔，杜绝与中文字符串键冲突）
const DIM_SEP = '\u0001'

// 体位前缀匹配（与迁移/覆盖率工具一致）：形如「传教士位（主动）」。注意全角括号。
const POSTURE_RE = /^(.+?（(?:主动|被动)）)(.*)$/
// 动作段解析：亲吻X / 亲吻X到Y / 爱抚X / 爱抚X到Y
const SEG_RE = /^(亲吻|爱抚)(.+?)(?:到(.+))?$/

/**
 * 文本库适配层：持有结构化 schema + 维度索引 + 唯一键规约。
 * 方案二：内部寻址由「字符串键 Record」改为「sustains/converts/action_texts 维度索引」；
 * 公开方法仍接收字符串键，内部解析回维度后（或直接取 sustain/convert 键）精确寻址。
 */
export class TextLibrary {
  // ---- 三段维度索引 ----
  // sustains：posture → 对应语素
  private readonly sustainStart: Record<string, ScenarioPart> = {}
  private readonly sustainHolding: Record<string, ScenarioPart[]> = {}
  private readonly sustainEnd: Record<string, ScenarioPart> = {}
  // converts：[from+TO+to] → start
  private readonly convertStart: Record<string, ScenarioPart> = {}
  // action_texts：(posture, action, from, to) → start
  private readonly actionStart: Record<string, ScenarioPart> = {}

  constructor(schema: TextSchema) {
    // ---- sustains（10 体位持续）----
    const sustains = schema.sustains ?? {};
    for (const post of Object.keys(sustains)) {
      const s = sustains[post];
      if (!s) continue;
      if (s.start) this.sustainStart[post] = s.start;
      if (Array.isArray(s.holding) && s.holding.length > 0) this.sustainHolding[post] = s.holding;
      if (s.end) this.sustainEnd[post] = s.end;
    }
    // ---- converts（90 体位转换 from→to）----
    for (const c of schema.converts ?? []) {
      if (c && c.from && c.to && c.start) {
        this.convertStart[`${c.from}${TO}${c.to}`] = c.start;
      }
    }
    // ---- action_texts（674 存活动作，维度寻址）----
    for (const e of schema.action_texts ?? []) {
      if (!e || !e.action || !e.from || !e.start) continue;
      const to: string = e.to ?? '';
      this.actionStart[this.composeDim(e.posture ?? '', e.action, e.from, to)] = e.start;
    }
  }

  // ===== 维度索引 =====
  private composeDim(posture: string, action: string, from: string, to: string): string {
    return `${posture}${DIM_SEP}${action}${DIM_SEP}${from}${DIM_SEP}${to}`;
  }

  /**
   * 把「唯一键规约」字符串解析为动作维度 (posture, action, from, to)。
   * 覆盖形态：
   *   - 动作键：体位你亲吻X[到Y] / 亲吻X[到Y] → posture + action + from + (to)
   * 纯体位（sustain）与体位转换 A到B 无动作段，由调用方（getStart/has）先在 sustains/converts 处理，
   * 不在本解析覆盖。
   * 解析失败返回 null。
   */
  private parseKeyToDim(key: string): ScenarioDims | null {
    if (!key) return null;
    const pm = POSTURE_RE.exec(key);
    let posture = '';
    let rest = key;
    if (pm) {
      posture = pm[1];
      rest = pm[2] ?? '';
      if (rest.indexOf(YOU) === 0) rest = rest.substring(1);
    }
    const sm = SEG_RE.exec(rest);
    if (!sm) return null;
    return { posture: posture, action: sm[1], from: sm[2], to: sm[3] ?? '' };
  }

  // ===== 查询能力探测 =====
  has(key: string): boolean {
    if (!key) return false;
    // 纯体位持续 / 体位转换 A到B
    if (this.sustainStart[key] !== undefined) return true;
    if (this.convertStart[key] !== undefined) return true;
    // 动作键（维度寻址）
    const dim = this.parseKeyToDim(key);
    if (!dim) return false;
    return this.actionStart[this.composeDim(dim.posture, dim.action, dim.from, dim.to)] !== undefined;
  }

  // ===== 键构造 / 规约（与方案一一致，CommandSystem 依赖）=====
  // 段 → 字符串：亲吻X / 亲吻X到Y / 爱抚X / 爱抚X到Y
  segmentKey(action: string, start: string, end: string): string {
    return end !== '' ? `${action}${start}${TO}${end}` : `${action}${start}`;
  }

  // 多段 → 整段正文（以「并」连接，最多两段）。注意：双段串不作为维度键参与动作寻址，
  // 运行时由 CommandSystem 组合器覆盖（库里无双段精确键）。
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
  // 整串/键的 start（精写优先入口；也承载单段动作句 / 纯体位/转换整串直取）。
  // 寻址顺序：纯体位(sustains) → 体位转换(converts) → 动作段(action_texts 维度)。
  getStart(key: string): ScenarioPart | null {
    if (!key) return null;
    // 1) 纯体位持续 start
    const sustain = this.sustainStart[key];
    if (sustain !== undefined) return sustain;
    // 2) 体位转换 A到B
    const conv = this.convertStart[key];
    if (conv !== undefined) return conv;
    // 3) 动作段维度寻址
    const dim = this.parseKeyToDim(key);
    if (!dim) return null;
    return this.actionStart[this.composeDim(dim.posture, dim.action, dim.from, dim.to)] ?? null;
  }

  // 键的 holding[] 随机一条（体位持续句取用）
  getHoldingRandom(key: string): ScenarioPart | null {
    if (!key) return null;
    const holding = this.sustainHolding[key];
    if (!holding || holding.length === 0) return null;
    const r = Math.floor(Math.random() * holding.length);
    return holding[r];
  }

  // 键的 end（withdraw 拔出 / 体位生命周期收束句）
  getEndRaw(key: string): ScenarioPart | null {
    if (!key) return null;
    return this.sustainEnd[key] ?? null;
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
