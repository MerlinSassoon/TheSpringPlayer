# 文本库适配层（方案一）：收敛「程序拼键」为单一规约（REFACTOR_TEXT_ADAPTER）

> ⚠️ **历史归档文档**：本文记录方案一「字符串键适配层」的设计与实施，**已实现并验证成功（`20260821.1.033`）**。
> **当前已被方案二取代**（`20260821.1.034` 数据层 + `20260821.1.036` 调用方替换）：`utils/TextLibrary.ets` 已由「字符串键查表」升级为「结构化 `TextSchema` + 三维索引寻址」，代码不再走方案一的字符串键规约。方案一作为**历史理解与方案二演进依据**保留，**不再作为当前实现参考**。
> **当前文本库实现**见 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) §4（结构化 schema 当前结论）；方案二原始稿见同目录 [`REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)。

> 状态：✅ 历史（方案一已实现并验证成功，后被方案二取代）
> 原始状态记录：`utils/TextLibrary.ets` 已实现；`CommandSystem` 文本查表全部改走适配层，行为零变化；版本 `20260821.1.033`。
> 它不重写文本库 JSON，不改变精写文本，只把「程序如何解析 / 寻址文本库」这件事规范化。
> 相关：层级③ 组合器（已完成，见 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) §B）；层级②/①（暂缓）。

---

## 1. 问题：文本库被程序化解析，其硬编码键值是否适应？

### 1.1 核心质疑（用户提出的架构级判断）

**现状**：`scenarios_interaction.json` 是 `Record<string, ScenarioMap>` —— 键 = **中文字符串**（指令串 / 体位串），
值 = `ScenarioMap { start, holding[], end }`。程序用 `scenarioInteraction[key]` 做**字面量精确查表**。

**质疑**：经过 B 阶段（结构化定位器 + 级联组合）之后，文本系统在逻辑上已经**不再（也不应该）是
「一条指令键 → 一条文本值」的字典**，而是「结构化 `CommandState` → 组合器 → 文本」。那么这套**以字符串为键、
被程序用硬编码分隔符拼接出来**的旧字典，在逻辑上是否还适应新组合模型？

**结论（基于代码取证）**：无论层，这套键是被「程序硬编码拼接规则」消费的，且**键空间不封闭**——程序能拼出形态，
但键不保证在库里。这既是 `9857 合法指令 / 774 命中 / 92% 缺口` 的根源，也意味着「程序拼键」本质上是在**猜键**。

---

## 2. 现状取证（裸查表调用点与键形态）

### 2.1 文本库键被谁消费（`.031` 状态）

| 消费点 | 位置 | 拼键方式 |
|---|---|---|
| 精写命中 · 整串查键 | `lookupScenario` → `getStartParagraph(full)` | `renderState(state)` 生成完整串再查 |
| 体位持续句 | `posturePartOf` / `getHoldingParagraph(posture)` | `scenarioInteraction[posture]`（体位名，非转换态串） |
| 体位 `end` | `getEndParagraph(sustainPosture)` | `scenarioInteraction[sustainPosture]` |
| 单段动作语素定位 | `lookupSegment` → `getStartParagraph(k)` | 拼 `${posture}你${segStr}`（体位内）+ `segStr`（无体位） |
| 纯体位/转换整串直取 | `organizeLanguage`（`segments.length===0` 档） | `getStartParagraph(renderState(state))` |

> 拼键核心分隔符由代码硬编码：`你`（体位与动作段之间）、`并`（段连接）、`到`（延伸）、`（主动）/（被动）`（体位标记）。

### 2.2 键形态与覆盖（关键事实，不必重算）

- 合法指令空间 **9857** 条（提交快照）；早期基线 9867 系旧生成器多计 10 条非法同位转换，`.035` 已归正，与快照一致。
- 文本库 **~1005 键**，9857 中直接命中 **774（~8%）**，缺口 **9083（~92%）**，集中在**复合段 ~7750 条**。
- **库里没有 `亲吻X并爱抚Y` 形式的双段键**（grep `并` 0 命中）→ 双段必须走组合器，字典层结构上空。
- 单段键（`亲吻X` / `亲吻X到Y` / `体位你亲吻X` / `体位你亲吻X到Y`）为**子集裁剪**，程序能拼但库里非全量。

### 2.3 双重「脱节」——本问题的本质

- **层面 A（键空间不封闭）**：程序可拼出各种键形态，但库不保证有对应键 → 纯「拼键→查表」必然大面积 miss。
- **层面 B（值语义错位）**：`ScenarioMap { start, holding[], end }` 先验上是给「体位持续」语义建模的，
  程序却拿同一套结构承载「瞬时动作 `亲吻X`」（只用 `start`），甚至让 `holding[]/end` 承载单段动作 → 结构语义与实际用途错位。

> 一句话：这套库既是「指令串→文本」字典、又是「体位→生命周期文本」小表、又是「瞬时动作→一句话」碎片池，
> 三种语义混在一张以字符串为键的 map 里，还要求程序用硬编码拼接规则去「猜」键。这正是「不适应组合逻辑」之处。

---

## 3. 方案分档（迁移强度递增）与决策

| 方案 | 强度 | 内容 | 决策 |
|---|---|---|---|
| **方案 0** | 低 | 维持现状（字典为主、组合器兜底） | ❌ 不采纳：魔法拼接仍在、语义混乱未收 |
| **方案 1** | 中 | **收敛键构造为单一适配层 `TextLibrary`**；库不改、精写优先；代码不再散落拼键 | ✅ **采用（本次确认）** |
| **方案 2** | 高 | 库改结构化寻址（按 `{体位,动作,起点,终点,段型}` 维度组织），杜绝猜键 → 需重写 JSON + 迁移 1005 键 | ✅ **已采纳并完成**（`20260821.1.034/036`，当前结论见 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) §4，原始稿见 [`REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)）|
| **方案 3** | 极高 | 语素原子化（动作方式×部位×反应），与约束同构（文档层级①） | ⏸ 成本极高，暂缓 |

> **历史记录（方案 1 时点）聚焦方案 1**：因为 B 阶段已用「结构化定位 + 级联组合」把文本生成主力从「查表」转为「组合」，
> 剩余裸查表调用点是**少而明确**的 `scenarioInteraction[...]`。当时收拢为一个 `TextLibrary` 适配层
> 既直接回应「程序化解析硬编码键是否适应」的质疑，又不破坏既有精写文本；并为方案 2 的结构化迁移留出唯一的替换入口（该入口在 `.036` 已按预期用于方案 2 调用方替换，调用方零改动）。

---

## 4. 方案 1 设计

### 4.1 目标：单一「键构造规约」+ 语义化查表适配层

把散落在 `CommandSystem` 各处的拼键 / 查表收成**唯一入口**：

```
CommandSystem（文本定位/组合）──▶ TextLibrary（managers 或 utils，唯一查表适配层）
                                      ├─ getPoseWord(posture)          // 体位持续句（holding随机/start）
                                      ├─ getPoseEnd(posture)           // 体位 .end（withdraw）
                                      ├─ getActionSentence(seg, posture?) // 单段动作句（体位内→无体位降级）
                                      ├─ getExact(state)               // 整串精写（renderState 键）
                                      └─ has(key)                      // 键是否存在（供 hasAnyLocatedText）
```

### 4.2 设计要点

1. **唯一键规约**：`TextLibrary` 内部持有唯一的「键形态」定义（`你` / `并` / `到` / 体位标记 拼接），
   `CommandSystem` 不再用 `${posture}你${segStr}` 这类字面拼接。
2. **语义方法封装**：调用方用「取体位句 / 取动作句 / 取精写」的语义意图，而非裸 `scenarioInteraction[key]`。
3. **精写优先不变**：`getExact` 仍是文学优先的第一档；组合器仍走现状。
4. **零行为变化**：封装只改「寻址方式」，不改「键内容」与「返回语义」，行为零变化、可逐点替换。
5. **只读**：不 import manager 单例；`TextLibrary` 可作为纯数据适配层（组合 `CommandSystem.scenarioInteraction` 或注入）。

### 4.3 建议改动文件

- **新增**：`utils/TextLibrary.ets`（纯适配、只读、无业务单例、不 import 任何 manager；纯字符串键级查表）。
- **改**：`managers/CommandSystem.ets` —— `renderState` / `lookupScenario` / `posturePartOf` / `lookupSegment` /
  `getStartParagraph` / `getHoldingParagraph` / `getEndParagraph` / `hasAnyLocatedText` 内部改走 `TextLibrary` 语义方法；
  `organizeLanguage` 组合逻辑本身**不改**。
- ✅ **方案 2 调用方替换已在此入口完成**（`20260821.1.036`）：在方案一预留的唯一替换入口内，把 `TextLibrary` 内部「键规约 → 结构化寻址」替换为三维索引，调用方（`CommandSystem`）零改动，正印证本节「留唯一入口的价值」。

---

## 5. 验收标准

1. ✅ `CommandSystem` 不再直接 `scenarioInteraction[key]` 裸拼接查表（全部经 `TextLibrary`）。（方案一阶段保留的 `getScenarioInteraction()` 取值接口已在方案二清理 `.037` 中移除——该接口在调用方替换后已无消费点。）
2. ✅ 每次改动小步、可构建、行为零变化（`git diff` 仅 TextLibrary.ets 新增 + CommandSystem.ets 目标改造）。
3. ✅ 精写文本（整串）仍优先于组合文本；未被覆盖时行为不变。
4. ✅ `TextLibrary` 不 import 任何 manager 单例/类型，只做只读查表/规约（位于 utils，符合 managers→utils 单向依赖）。
5. ✅ 文档同步：方案一阶段已完成；现在 [`../README.md`](../README.md)（方案二当前结论见 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) §4）、[`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) 均已更新到方案二状态，本文档归档为历史。

---

## 6. 后续（不在方案 1 内；其中已完成项已落到方案二）

- ✅ **重跑 `gen_legal_commands.py` 同步漂移** —— 已由 `.035` 完成：生成器新增 `Vocabulary.posture_transitions()`（含同位去重）归正，合法指令回到 **9857**（与提交快照一致）。
- ✅ **方案 2（结构化寻址）** —— 已由 `.034`（数据层）+ `.036`（调用方替换）+ `.037`（清理）完成，当前结论见 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) §4，原始稿见 [`REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)。`TextLibrary` 由字符串键查表改为 `TextSchema` 三维索引，公开 string-key API 保持兼容（方案一的调用方零改动目标达成）。
- （后续）数值联动反应句（按欢愉/精力选句 + 先押后写）。

---

## 7. 维护约定

- 本文档是**方案一（历史）唯一理解源**，**不再更新**；当前文本库实现见 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) §4（结构化 schema 当前结论，原始稿见 [`REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)）；[`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md) 是**文本系统唯一理解源**。
- 保留价值：记录「程序化解析硬编码键」这一架构级问题的确认、方案分档与演进依据。
