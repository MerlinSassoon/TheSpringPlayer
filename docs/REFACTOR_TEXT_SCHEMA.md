# 文本库结构化 Schema（方案二）：从「字符串键拼表」到「维度寻址」（REFACTOR_TEXT_SCHEMA）

> 状态：✅ 已落地（Schema 设计 + 迁移脚本写盘 774 载荷 + **调用方替换 `TextLibrary` 维度索引寻址**均完成；引用核验 `tools/verify_text_library.py` PASS）
> 本文档是**方案二（文本库改结构化寻址，杜绝猜键）唯一理解源**。
> 前置：方案一已收敛「程序拼键」为单一适配层 `utils/TextLibrary.ets`（见 `REFACTOR_TEXT_ADAPTER.md`），其公开 string-key API 成为方案二调用方替换的稳定入口。
> 关联：指令空间硬约束 / 文本组合规划见 `TEXT_SYSTEM.md`；数值系统见 `NUMERIC_SYSTEM.md`。

---

## 0. 一句话概括

把 `scenarios_interaction.json` 从「以中文字符串为键的 `Record<string, ScenarioMap>`」重排为
**按 `(posture, action, from, to)` 维度寻址的结构化表**（`sustains` / `converts` 独立成段），
使 `TextLibrary` 只需**按枚举维度取数**，程序不再用 `你 / 并 / 到 /（主动）` 猜键。

---

## 1. 迁移决策（用户已确认）

### D1 ✅ 部位词表以 `option_parts.json` 为准，废弃部位彻底删除

经取证，文本库 key 里的旧部位 `发丝` / `大腿根` 是项目推进过程中**被抛弃的字段**：

| 部位 | `option_parts`(约束层) | 旧文本库(待删) |
|---|---|---|
| `后穴` | ✓ | ✗ |
| `臀部` | ✓ | ✗ |
| `发丝` | ✗ | ✓（废弃） |
| `大腿根` | ✗ | ✓（废弃） |

- **以 option_parts 的 20 部位为准**：`额头、鼻梁、脸颊、嘴唇、耳廓、脖颈、胸肌、乳粒、腹肌、背脊、手臂、手指、小腿、脚掌、脚趾、脚踝、鸡巴、卵蛋、臀部、后穴`。
- 引用 `发丝` / `大腿根` 的 **110 条瞬时动作键彻底删除**（全部为 action 键，无转换/sustain 键），迁移基准 1005 → **895 键**。
- 删除的文本由 `CommandSystem` 组合器 / 降级句兜底（`organizeLanguage` 级联五档，永不空屏），不丢显示、只丢精写优先命中 → 降为组合句。

### D2 ✅ 体位转换键（90 条）一并结构化迁移

90 条转换键经核实为 **45 条"主动→X" + 45 条"被动→X"**，与 `option_parts` 第 2 层 `主动/被动` 双向转换枚举完全吻合。
结构化后在 schema 单列 `converts[]`，用 `{ from, to, start }` 承载，**不塞进** `(posture, action, from, to)` 动作维度（转换键没有 action/from/to）。

### D3 ✅ 死键剔除：以 option_parts/reachability 约束为准，剔除运行时不可触发键

迁移脚本复刻 `CommandSystem` 运行时派生/校验规则（`deriveActionState`/`candidateLegal`），
对每条动作文本判定「引擎能否生成」，不能生成的**彻底剔除**（不是留档）：
- **触发充要条件**：`from ∈ 体位动作层词集`（`option_parts`）**且**（若延伸）`to ∈ 词集` **且** `(from,to) ∈ reachability`。
- **reachability 为引擎单表**：`CommandSystem.reachability = reachability.json.actions['亲吻']`（亲/爱抚共用），
  以 `GameDataLoader.ets` 第 51-55 行为准（不要按 action 分表，否则把爱抚延伸键误判为死键）。
- 结果：动作文本 **895 → 674 存活**，剔除 **121 死键**（56 不可达 + 49 from 不在词集 + 16 to 不在词集）。
- 意义：键空间从「存在但不可达」的反向不封闭收拢为**仅存运行时可达的精写**。

---

## 2. 迁移前后快照（取证数据基线）

### 2.1 源：旧 `scenarios_interaction.json`（1005 键）

| 类别 | 键数 | 形态 | 旧值结构 |
|---|---|---|---|
| 纯体位 sustain | 10 | `体位（主动/被动）` | `{ start, holding[3], end }` |
| 体位转换 | 90 | `体位A到体位B` | `{ start }` |
| 体位·动作 | 665 | `体位（主动/被动）你亲吻/爱抚X[到Y]` | `{ start }` |
| 无体位·动作 | 240 | `亲吻/爱抚X[到Y]` | `{ start }` |
| **合计** | **1005** | — | — |

其中 `发丝 / 大腿根` 相关 **110 键**（全为动作类）在 D1 中删除 → **895 键进入新 schema**（D1 后迁移基准）。

### 2.2 目标：新建 `scenarios_interaction.json`（结构化，774 项载荷）

```
迁移基准 895 = 10 sustains + 90 converts + 795 action_texts      （D1 后）
最终 774   = 10 sustains + 90 converts + 674 action_texts_live    （D3 剔除 121 死键后）
```

---

## 3. Schema 最终形态（ArkTS / JSON 同构）

### 3.1 JSON 结构（数据文件）

```jsonc
{
  // ---- 元信息 ----
  "meta": {
    "schemaVersion": "2.0.0",
    "sourceKeyCount": 1005,
    "migratedKeyCount": 895,
    "liveActionCount": 674,
    "deadActionRemoved": 121,
    "obsoletePartsRemoved": ["发丝", "大腿根"],
    "runtimeRule": "option_parts wordset + reachability(replicate CommandSystem)",
    "bodyPartVocab": "option_parts"        // 部位词表真源
  },

  // ---- 部位词表（真源 option_parts）----
  "body_parts": [
    "额头","鼻梁","脸颊","嘴唇","耳廓","脖颈","胸肌","乳粒","腹肌","背脊",
    "手臂","手指","小腿","脚掌","脚趾","脚踝","鸡巴","卵蛋","臀部","后穴"
  ],

  // ---- 体位维度（10 个，真源 option_parts）----
  "postures": [
    "传教士位（主动）","传教士位（被动）","侧躺插入（主动）","侧躺插入（被动）",
    "背后抱操（主动）","背后抱操（被动）","骑乘位（主动）","骑乘位（被动）",
    "火车便当（主动）","火车便当（被动）"
  ],

  // ---- 纯体位持续（旧 10 键 sustain）----
  "sustains": {
    "传教士位（主动）": { "start": {...}, "holding": [{...},{...},{...}], "end": {...} },
    // ... 共 10 个
  },

  // ---- 体位转换（旧 90 键 convert，from→to 单向）----
  "converts": [
    { "from": "传教士位（主动）", "to": "传教士位（被动）", "start": {...} },
    // ... 共 90 条
  ],

  // ---- 动作文本（存活动作键 674：结构化维度寻址，均已通过运行时可达校验）----
  "action_texts": [
    { "posture": "",             "action": "亲吻", "from": "额头", "to": "",       "start": {...} },
    { "posture": "传教士位（主动）", "action": "爱抚", "from": "乳粒", "to": "鸡巴",  "start": {...} },
    // ... 共 674 条
  ]
}
```

### 3.2 维度寻址语义

`action_texts[]` 中每条 = 一个**合法维度组合** `(posture, action, from, to)`，语义：

| 维度 | 取值 | 说明 |
|---|---|---|
| `posture` | `''`（无体位）或 `postures[]` 中 10 个之一 | 空串 = 无体位动作 |
| `action` | `'亲吻'` 或 `'爱抚'` | 动作类型 |
| `from` | `body_parts[]` 中一个 | 动作起点部位 |
| `to` | `''`（无延伸）或 `body_parts[]` 中一个 | 形如 `亲吻X到Y` 的延伸终点；`''` = 单目标 |

**寻址规则**：`TextLibrary` 改 `index(action_texts, posture, action, from, to)` 精确取数。
程序只需**枚举合法维度组合**（承自 `option_parts` 词集 + `reachability` 可达表）即可得到全部存在的文本，
不再用分隔符拼字符串 "猜键" → **键空间封闭**。

### 3.3 为什么 sustain / convert 独立成段

- `sustains`（10）与 `converts`（90）**没有** `action / from / to` 维度：纯体位键只有 `posture` 维度；转换键只有 `from→to`（体位级）维度。若强行塞进 `action_texts[]` 会造出大量 `action='' from='' to=''` 的空洞条目。
- 故三分段：`sustains`（posture 键）· `converts`（from→to 体位键）· `action_texts`（posture+action+from+to 动作键）。三段覆盖最终 774 载荷（10+90+674），无重叠、无遗漏。

---

## 4. 迁移校验要求（脚本核心断言）

迁移脚本 `tools/migrate_text_scenario.py` 必须满足（**可复现、失败即报**）：

1. **键不丢**：旧 1005 键中，「非废弃部位」键逐一映射；废弃 110 键显式跳过；映射基准 `sustains + converts + action_texts` = **895**（D1 后）。
2. **文案不变**：每个迁移键的 `start.action / body / result` 与旧键**逐字段相等**（sustain 另校验 `holding[3]` 与 `end`）。
3. **维度合法**：
   - `posture` ∈ `{''} ∪ postures[]`；
   - `action` ∈ `{亲吻, 爱抚}`；
   - `from` / `to` ∈ `body_parts[]`；
   - `converts[i].from / to` ∈ `postures[]`。
4. **死键剔除（决策 B）**：对每条动作文本复刻运行时规则判定，不可触发（`from`/`to` 不在词集 或 不可达）则剔除；断言存活 **674**、剔除 **121**。
5. **双向可逆**：脚本打印 `895 = 10 + 90 + 795` 与最终 `774 = 10 + 90 + 674` 自检，并输出 `tools/migrate_text_report.json`。

---

## 5. TextLibrary 适配层迁移（方案一 → 方案二）

| 旧（方案一，字符串键） | 新（方案二，维度寻址） |
|---|---|
| `segmentKey(action,start,end)` | `index(posture='', action, from, to)` |
| `combinePostureActions(posture, bodyKey)` | 直接传 `posture` 维度 |
| `getHoldingRandom(posture)` → 查 `scenarioInteraction[posture]` | 查 `sustains[posture].holding` |
| `getEndRaw(posture)` | 查 `sustains[posture].end` |
| `getStart(key)` → 查任意串键 | 按维度精确索引 three 段 |
| `has(key)` | 三段联合存在性检测 |

> ✅ **调用方替换已落地（本次）**：`TextLibrary` 内部已把「字符串键规约」替换为「三段维度索引」——
> 构造时读 `TextSchema` 建立 `sustainStart/Holding/End`（sustains）、`convertStart`（converts）、`actionStart`（action_texts 维度 `(posture,action,from,to)`）；
> 公开 string-key API（`getStart`/`getHoldingRandom`/`getEndRaw`/`actionCandidates`/`segmentKey`/`has`/…）与方案一完全一致，内部把字符串键解析回维度后精确寻址。
> **调用方（`CommandSystem`）逻辑零改动**——这正是方案一留唯一替换入口的价值（见 `REFACTOR_TEXT_ADAPTER.md` §4.3）；
> 仅数据接线类型由 `Record<string, ScenarioMap>` 更新为 `TextSchema`（`CommandSystemContext`/`GameDataLoader`）；`CommandSystem.scenarioInteraction` 旧字段、`TameDataManager.getScenarioInteraction()` 门面等方案二后失效代码已清理（`20260821.1.037`）。
> 引用核验 `tools/verify_text_library.py` **PASS**（10+90+674 全部精确命中、文案一致，双段并串/噪声键正确返回 null）。

---

## 6. 已知数据事实与待办

- ✅ **旧库延伸键超出 reachability 已被 D3 消除**：原编译期 warning（~百余键不可达）在 B 决策下随死键一并剔除，`--write` 后 **0 warning**，存活的延伸键均在可达表内。
- **覆盖率基线（当前适配规则，`tools/analyze_text_coverage.py`）**：合法指令 **9857**（生成器修正后归正；早期基线 9867 系旧生成器多计 10 条非法同位转换）→ 库覆盖（非通用降级句）**8256（83.7%）**，未覆盖 1611（单段 71 · 双段 1528 · 体位转换 10）。报告见 `tools/text_coverage_report.json`。双段组合器是覆盖率主力（83.7% 中 7300 来自双段组合）。
- **体位转换计数（纠偏 + 已修正生成器，`2026-08` 会话）**：`操干-体位转换` 的真实合法数量 = **90**（跨体位，option_parts 第 2 层授权子集；库 `converts`=90、同位 `from==to` 为 0，正确）。旧生成器枚举 100（L126 按全集 `A到B` 10×10）属枚举缺陷——含 **10 条非法同位自我转换**（如`传教士位（主动）到传教士位（主动）`），引擎 `derivePostureState`（`CommandSystem.ets` L470-482）在 `from===newPosture` 时直接返单体位、从不产生 `A到A`。**已修正**：新增 `Vocabulary.posture_transitions()`（第 2 层授权 ∪主动/被动 + 标记 + 同位去重），生成 90 与库零差异。**不是约束漂移**；早期文档把 100 vs 90 记为「指令空间与第 2 层约束漂移」是误记，现纠正。
- **`option_parts` 有 `后穴 / 臀部`，旧文本库无对应键**：不作为诊断问题，新 schema 以 option_parts 为真源，部位维度已含；后续补文本可选。
- ✅ **调用方替换已完成（本次）**：`utils/TextLibrary.ets` 已改「三段维度索引寻址」（`index(action_texts, posture, action, from, to)` + sustains/converts），`CommandSystem` 文本逻辑零改动。覆盖率基线在本方案下仍为 **8256/9857（83.7%）**（`tools/analyze_text_coverage.py`，与适配规则一致）；新增 `tools/verify_text_library.py` 可复现引用核验（PASS）。**待办**：DevEco/hvigor 编译验证 + 运行期抽查（本环境无 hvigor 构建）。

---

## 7. 维护约定

- 本文档是**方案二（结构化文本库）唯一理解源**；`TEXT_SYSTEM.md` 仍是**文本系统整体唯一理解源**。
- 结构化**不重写文本文案**：`action/body/result` 内容从旧库逐条搬迁，仅重排存储与寻址方式。
- 废弃部位删除为一次性迁移动作；`meta.obsoletePartsRemoved` 留档，供审计。
- 状态标记随实现推进勾除。
