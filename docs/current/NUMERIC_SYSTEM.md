# 指令与数值系统：指令派生规则、乘区公式、双主体结算、词条注入（理解与汇总）

> 本文档固化对「指令 + 数值」系统的完整理解，供后续调参与扩展时直接引用，避免重复拆解。
> 内容覆盖：**指令派生规则（状态机型）**、基础数据源、五条核心公式、双主体解析、词条注入、业务编排、占位辨析。
> 状态标记：`☐ 待做` · `◐ 进行中` · `✅ 已完成` · `⸙ 已理解/待采纳`

> **与文本系统的分工**：指令**派生状态机**（动态如何从当前指令长出下一指令）以本文档为准；
> 文本系统文档 [`TEXT_SYSTEM.md`](TEXT_SYSTEM.md) §2 聚焦的是**指令空间硬约束**（词集/可达/段数上限等静态合法性）。
> 两者互补：静态硬规则决定「哪些指令合法」，派生状态机决定「在已押单基础上点按钮会长出哪条合法指令」。

---

## 1. 一句话概括

**指令串即数值真源**：一条指令串解析出「基础动作/体位、同调动作、部位」，经
`lustBaseValue × cmdTerm × bodyTerm × multiTerm` 等乘区公式，为**双主体（约会对象/玩家）**各自结算出欢愉/精力/体力三条独立数值链路。

指令由**派生状态机**（`deriveActionState`）在合法指令空间内持续生长（§2），确定后的指令串才进入数值解析（§5）与结算。

---

## 2. 指令派生规则（状态机型，`CommandSystem.deriveActionState`）

指令在**合法指令空间内**持续生长。核心状态结构 `CommandState { kind, posture, segments[] }`，
单个动作段 `LustSegment { action: 亲吻|爱抚, start, end }`（`end=''` 表示单目标无延伸）。
前一个押单作为「当前状态」，点新零部件长出新指令。

> ✅ **A 阶段：结构化真源（已落地）**
> `CommandState` 加判别字段 `kind: 'none' | 'normal' | 'withdraw' | 'ejaculate'`，
> 真源由结构化字段承载，替代原字符串 `instantCommand`。派生/校验/数值直接消费 `currentState`
> （`CommandSystem.currentState` / `sustainPosture`），不再有「序列化↔反序列化」往返；
> 字符串仅在需要文本查键/日志时才经 `renderState(state)` 瞬时生成。
> 接口签名一步到位改为 `CommandState`：`executeCommand(state)`、`calculateLustValueFor(target,state,profile)` 等。
> `DateSessionManager.lastState` 取代 `lastCommand`。（详见 `TEXT_SYSTEM.md` §7 层级③/规划）


### 2.1 指令串形态解析（`parseState`）
一条指令串由三部分构成：
- **体位**（可选）：`传教士位（主动）`；体位转换 `A（标记）到B（标记）`
- **动作段**（最多 2）：`亲吻X` / `亲吻X到Y` / `爱抚X` / `爱抚X到Y`
- 段与段用 **`并`**（`MARK`）连接；`拔出` / `射精` 为特殊停止指令

解析优先级：体位转换 → 纯体位 → 无体位动作段组合。

### 2.2 类别路由
- `getCurrentCommand(categoryIndex, categoryItem, optionParts, level=1)` 按类别分发：
  - **操干** → `derivePostureState`（体位确立/转换，重置动作段）
  - **亲吻 / 爱抚** → `deriveActionState`（动作段派生）
- `level` 为情欲专精等级（玩家 `lustLevel`），参与派生**降级**（见 §2.6），不影响类别分发。
- **非法候选拒绝**：`deriveCandidate` 产出的指令必须通过 `candidateLegal` 全量校验（§2.6 降级后的形态仍须通过），否则不入押单并打警告。

### 2.3 动作段派生状态机（`deriveActionState`）

**核心概念：重点动作 = 末段动作（最新执行的动作）。**

1. **目标合法**：目标必须落在「当前体位 × 对应动作层」词集内（亲吻层/爱抚层独立），否则 `null`。
2. **原地判定**：同动作且落点与停留点相同 → `null`（无法派生新指令）。
3. **同动作（重点动作）延续**：从「停留点」（末段 `end` 优先，否则 `start`）延伸——
   - `canReach(stay, new)` 可达 → 扩为 `亲吻[停留点]到[新目标]`（例 `亲吻额头到耳廓 + 亲吻额头` → `亲吻耳廓到额头`）
   - 不可达 → **重置为单段新动作**（丢弃前段）
4. **异动作（重点切换）**：
   - 仅 1 段 → 追加为新末段；前置段**收敛为单目标**（有延伸取落点 `Y`）
   - 已达 2 段 → **顶掉 index 0**（非末段），新动作置末段；保留段同样收敛为单目标
5. **部位唯一**：一个部位在一个指令中只被动作一次（`segmentTargetOverlaps` / `candidateLegal` 双重校验）。

### 2.4 硬约束总校验（`candidateLegal`）
- 体位合法（转换态直接取 B，纯体位须在词表）
- 各段目标 ∈ 词集；延伸 `X到Y` 须 X、Y 均在同层词集 **且** `(X,Y)` 在可达表
- 一个部位只被动作一次

| 约束 | 上限 |
|---|---|
| 动作段数 | 最多 2（亲吻/爱抚各最多 1） |
| 单个部位被动作次数 | 1 |
| 可延伸段 | 仅末段（前段单目标） |

> 可达表（`reachability.json`）为亲吻/爱抚**共用**、与体位解耦的单套表；词集随体位与动作层变化（见 `TEXT_SYSTEM.md` §2 的静态约束与指令空间统计）。

### 2.4.1 体位转换态（A到B）+ 动作段：体位落定规则（⚠️ 纠偏记录，避免重复理解）

> **背景**：曾出现 `instant: 传教士位（主动）到背后抱操（主动）你爱抚脖颈`、`sustain: 传教士位（主动）到背后抱操（主动）` 的错误——转换态串被当成当前体位/持续体位，导致：
> 1. 识别亲吻/爱抚目标时用转换态串作 `optionPartsData` 键 → 词集为空 → 所有部位被判「不在指令集」；
> 2. `renderState` 输出转换态串 + 动作段；
> 3. `sustainPosture` 误设为转换态串（而 sustain 应恒为 10 个单体位之一）。
>
> **已确立规则**（`CommandSystem.ets`）：
> - **`postureStay(posture)`**：取体位串的「停留体位」= 最后一个「到」之后的落点；非转换态返回自身。
> - **目标词集以落点（末段体位 B）为准**：`isTargetIn` 内部先 `postureStay` 再查 `optionPartsData` 词集。故「转换态 A到B 下亲吻/爱抚某部位」用 **B 的词集**识别。
> - **带动作的指令仅允许一段体位**：`deriveActionState` 追加动作段时，`next.posture = postureStay(state.posture)`（落定为单体位 B）。一旦动作段存在，当前指令体位即落定为 B，不再是转换态串。
> - **sustain 恒为单体位**：`syncSustainCommand` 的 `sustainPosture = postureStay(currentState.posture)`，恒为 10 个单体位之一（落点 B），绝不出现转换态串。
> - **纯体位 / 体位转换**（`segments.length === 0`）仍以整串（`renderState`）作为转换事件文本 `A（标记）到B（标记）`；追加动作段后才落定为 B。
>
> **附带影响**：`parseLustInfo` 对「转换态+动作」指令会命中 `lustRates.postures[B]` → 用**体位倍率**结算（此前误用动作倍率，属隐性数值偏差，已修正）。

### 2.5 UI 预判：置灰机制（`CommandPanel` 实现层，✅ 已留档）

> 本节固化「指令合法性校验 → UI 置灰」的**完整实现链路**。引擎侧校验真源见 §2.2~§2.4（`deriveCandidate`/`candidateLegal`）；本节聚焦 **UI 层 `CommandPanel` 如何消费引擎判定做置灰**，避免重复拆解。
> 关联：**按情欲专精等级解锁/降级指令**的设计见 [`LUST_LEVEL_SYSTEM.md`](LUST_LEVEL_SYSTEM.md)（v2）。等级走「派生时降级」，`canDerive` 不再含等级闸门，故等级不足**不**复用本置灰链路；本置灰仅剩冷却拦截 + 基础非法（词集/可达/部位唯一）。

**职责分层（关键认知）**：
- **展示全集、校验裁量**：`CommandPanel.getCurrentOptions()` 的候选选项**恒取 `optionPartsData['']`**（`option_parts.json` 的空键"全部位全表"，见该文件 `L276`）——UI 展示全部候选部位；
- **引擎侧裁量**：某部位在当前体位下是否**可达/合法**，由 `isTargetIn`（当前体位词集）+ `deriveCandidate` 判定，UI 不重复实现 → **展示全量 + 校验兜底**的干净分层。

#### 2.5.1 置灰状态容器：`enabledMap`
- `@State enabledMap: Record<string, boolean> = {}`：每个部位按钮的真/假。
- 渲染时驱动：`.enabled(enabledMap[part] ?? true)` + `.opacity(灰色 ? 0.35 : 1.0)`。
- **`?? true` 兜底**：`enabledMap` 中尚无该 key 时默认「可点」，避免首帧/数据未就绪误置灰。

#### 2.5.2 判定入口 `isOptionDerivable(part)`：**双层拦截**
```
1) 冷却拦截：ejacCools > 0 且 currentCategoryIndex 类别 === '操干' → 该类别全体置灰
2) 派生拦截：onCanDerive(index, item, part) → 引擎 canDerive → (deriveCandidate !== null)
```
- `ejacCools` 由父级 `GameMain` 从 `DateSessionSnapshot.partnerEjacCools` 注入（默认 `EJAC_COOL_DURATION=5`），冷却期整个「操干」类别置灰。
- 回调链路（解耦后）：`CommandPanel.onCanDerive` → `GameMain.handleCanDerive` → `TameDataManager.canDerive` → `CommandSystem.canDerive`。UI 真执行（`onExecuteCommand`）与预判走**同一 `deriveCandidate`**，同源无双逻辑。

#### 2.5.3 刷新时机 `refreshEnabled()`（重算整个 `enabledMap`）
在四类时机触发：**(1)** 点击顶部类别条目、**(2)** 切换类别滚轮 `CategoryWheel.onChange`、**(3)** 确认指令后 `onConfirmCommand`、**(4)** 数据就绪初始化 `initialize`。

#### 2.5.4 默认项逃生机制（防「点确认报非法」）
- `getDefaultOptionPart()`：默认只选**第一个可派生**选项，从源头避免默认值非法。
- `refreshEnabled()` 内兜底：若当前选中项已被置灰，自动切到第一个可派生项（`opts.find(o => map[o])`）。

#### 2.5.5 确认后的冷却闭环
确认指令后 `handleCommandExecute` 经 `DateSessionManager.executeCommand` 结算（含射精触发 → `ejacCools=5`）→ `applySnapshot` 写回 `ejacCools` → `refreshEnabled()` 用新冷却重算 `enabledMap` → 冷却期体位按钮即时置灰。结算层另有防御：`DateSessionManager.handleStatsSettle` 用 `wasPostureAllowed`（指令开始前 `ejacCools<=0`）判定本次体位是否扣体，**即使 UI 被绕过，冷却期体位指令也不误算体力**。双层防御。

### 2.6 情欲专精等级对指令派生的约束（V2 降级派生，✅ 已落地）

> 关联：本系统设计的完整推导见 [`LUST_LEVEL_SYSTEM.md`](LUST_LEVEL_SYSTEM.md)（v2：**派生降级，不置灰**）。
> 本节固化**该约束在数值/派生层的实现形态**，是本档（派生状态机唯一源）与等级系统文档的衔接处。

**一句话**：按玩家情欲专精等级 `lustLevel` 限制派生指令的**复杂度形态**；等级不足时**不拒绝、不置灰**，而是**降级产出**——`deriveActionState`/`derivePostureState` 在派生内部按等级把超越档位的形态生产为「当前等级可执行的较简形态」（保留体位+末段动作）。

#### 2.6.1 等级信号与来源（接口即真源）
- `CommandSystem` 保持**无角色引用**，`level` 作为入参透传：`getCurrentCommand(..., level=1)` / `canDerive(..., level=1)` → `deriveCandidate(..., level)` → 分派到 `derivePostureState(..., level)` / `deriveActionState(..., level)`。
- 门面 `TameDataManager` 同形透传（默认 1）；页层由 `GameMain.playerLevel()` 读取「指令发出者（玩家）」的 `lustLevel`（session/player 缺失时兜底 1）。
- **默认 1 = 最低档**：未取到等级时按 Lv1 降级，最保守不会跑出超等级形态。

#### 2.6.2 等级 → 复杂度档（判定规律，不需枚举指令名）
| 等级 | `segments.length` 上限 | 允许延伸段（`end != ''`） | 允许体位转换（posture 含「到」） | 语义 |
|---|---|---|---|---|
| **Lv1** | ≤ 1 | ❌（单目标） | ❌（仅体位确立） | 单动作·单目标 |
| **Lv2** | ≤ 1 | ✅（`X到Y`） | ✅（`A到B`） | 单动作·可延伸 |
| **Lv3** | ≤ 2 | ✅ | ✅ | 双动作并存（亲吻并爱抚） |

> `candidateLegal`（§2.4 硬约束）**零改动**；等级只影响派生产出形态，不动静态合法性。

#### 2.6.3 三档降级规则（实现于派生分支内）
1. **① 延伸降级（需 Lv2）—— Lv1 去延伸**：同动作 `canReach(stay,new)` 时，Lv2+ 产 `亲吻[停留点]到[新目标]`；**Lv1 改产单段 `亲吻[新目标]`**（丢弃前缀，只保留新落点）。不可达分支本就重置为单段新动作，无需改。
2. **② 体位转换降级（需 Lv2）—— Lv1 直接确立新体位**：`derivePostureState` 改动体位且 `from != newPosture` 时，Lv2+ 产 `from到newPosture`；**Lv1 产 `newPosture`**（无「到」转换事件）。
3. **③ 双段降级（需 Lv3）—— Lv<3 保留「体位+末段」**：异动作分支（追加/顶掉段）原本产出 2 段；**Lv<3 改产单段 `[新动作]`**（丢弃旧段，保留体位）。例：`亲吻X`+爱抚Y → `爱抚Y`；`体位+亲吻X`+爱抚Y → `体位+爱抚Y`。**防御守卫**：若现状态已有 2 段而玩家 < Lv3（历史/加载/局内降级），强制降为「体位+新动作」单段。

#### 2.6.4 与 UI 置灰的关系（§2.5 更新）
- **不再因等级置灰**：等级受限目标经降级派生 `deriveCandidate` 仍非 null → `enabledMap[part]=true` → 可点。
- §2.5 置灰仅剩：**冷却拦截**（射精冷却期禁体位）+ **基础非法**（目标不在词集 / 不可达 / 部位唯一冲突，`deriveActionState` 返回 null）。
- `canDerive`（预判）与 `getCurrentCommand`（真执行）走**同一 `deriveCandidate(..., level)`**，对同一目标产**同一**降级形态，同源无双逻辑。

#### 2.6.5 等级升级来源（计数/升级，见 `LUST_LEVEL_SYSTEM.md` §4）
`lustLevel` 全局独立属性，由 `CharacterManager.upgradeLustLevelOn`/`recordDateSession`（进局计数 + `LUST_MASTERY_UPGRADE_ROUNDS=[100,500]` 阈值）驱动；升级后 `GameMain.playerLevel()` 立即读到新等级，下一指令降级档随之放行。数值侧**不直接改公式**，仅该指令 `lustBaseValue` 按 `LUST_BASE_BY_LEVEL` 变化。

---

## 3. 数值基础数据（`resources/rawfile/lust_stats.json`）

指令基础倍率全部来自该文件，是数值公式的**第一数据源**：

| 乘区 | 来源字段 | 值 |
|---|---|---|
| 亲吻 base / sync | `categories.亲吻` | **1.0 / 0.2** |
| 爱抚 base / sync | `categories.爱抚` | **2.0 / 0.3** |
| 体位 baseRate | `postures`（10 种） | **主动 3.0~4.0**（火车便当主动 4.0 最高）；**被动 2.8~3.8** |
| 停止指令 | `stop` | 拔出 0.5 / 射精 1.5 |

> 体位倍率：主动五档 = 传教士 3.0 → 侧躺 3.2 → 背后抱操 3.5 → 骑乘 3.8 → 火车便当 4.0；
> 被动同名位 → 各 -0.2。敏感度部位与 LustProfile 数据按主体独立（见 §4）。

其余配置常量集中在 `configs/GameConfig.ets`：

| 常量 | 值 | 备注 |
|---|---|---|
| `EJAC_COOL_DURATION` | 5 | 射精后禁体位指令条数 |
| `DEFAULT_LUST_BASE_VALUE` | 10 | 情欲基础值（无 profile 兜底） |
| `LUST_BASE_BY_LEVEL` | {1:10, 2:15, 3:20} | 情欲专精基础值按等级取（占位，见 §9） |
| `LUST_MASTERY_UPGRADE_ROUNDS` | [100, 500] | 升级进局阈值（升 Lv2=100 / Lv3=500，占位口径，见 §2.6） |
| `DEFAULT_PLEASURE_BAR_CAP` | 100 | 欢愉条上限 |
| `DEFAULT_ENERGY_CAP` | 10 | 精力上限 |
| `DEFAULT_STAMINA_CAP` | 300 | 体力上限 |
| `DEFAULT_BODY_SENSITIVITY` | 0.05 | 20 部位同值占位 |
| `LUST_MULTIPLIER_PER_FILL` | 0.1 | 欢愉条每打满一次提升的倍率 |
| `MAX_TRAIT_COUNT` | 6 | 角色词条上限 |

---

## 4. 五条核心数值公式

全部位于 `managers/CommandSystem.ets`，双主体共用指令倍率，但**敏感度部位与 LustProfile 各自独立**。

### 3.1 欢愉值（`calculateLustValueFor`，主公式）
```
欢愉值 = lustBaseValue × cmdTerm × bodyTerm × multiTerm

cmdTerm   = 1 + baseRate × (1 + syncRate + traitBonus)      # 指令乘区
bodyTerm  = 1 + baseSens × (1 + syncSens  + bodyBonus)      # 身体乘区
multiTerm = 1 + lustMultiplier                              # 倍率乘区（性交内循环）
```
- `traitBonus` 按指令类型取：体位指令 → `getPostureBonus`；亲吻 → `kiss`；爱抚 → `stroke`。
- 敏感度部位由 `resolveLustBody(target, info)` 按主体解析（见 §4）。

### 3.2 精力值（`calculateEnergyValueFor`，射精进度）
```
精力值 = 性器官敏感度.base × (1 + baseRate) × (1 + lustMultiplier) × (1 + energyBonus)
```
- 性器官解析 `resolveEnergyOrgan`：亲吻/爱抚对**玩家**无性器官 → 敏感度自然为 0；体位决定取「鸡巴/后穴」。
- `energyBonus` 为**独立乘区**（词条精力增伤）。

### 3.3 体位扣体力（`staminaCostByPosture`）
```
体位扣体 = 体位baseRate × (1 + lustMultiplier + staminaBonus)
```
- 仅**真实体位指令**（非 `A到B` 转换态，经 `isPostureCommand` 判定）扣除。

### 3.4 射精扣体力（`ejacStaminaCostFor`）
```
射精扣体 = 性器官敏感度.base × (1 + lustMultiplier + sexBonus)
```

### 3.5 性交内循环（`BattleEngine.settleLustBar`）
```
条满 pleasureBarCap → 倍率 + (LUST_MULTIPLIER_PER_FILL × 打满次数) → 归零重来，可多次打满
```

> 其余 `BattleEngine` 纯函数：`settleEnergy`（打满：对象射精归零 / 玩家封顶）、`settleStamina`（扣体下限 0 + 耗尽判定）、`settleCooldown`（口令递减）、`buildProfile`（词条快照构造，见 §6）。

---

## 5. 双主体敏感度部位解析

数值上双方共用 `lust_stats` 倍率，但各自的「影响器官」不同，由 `resolveLustBody` / `resolveSyncBodies` / `resolveEnergyOrgan` 解析：

| 指令类型 | 约会对象（partner） | 玩家（player） |
|---|---|---|
| 亲吻 | 目标部位 `baseBody` | 嘴唇 |
| 爱抚 | 目标部位 `baseBody` | 手指 |
| **主动**体位 | 后穴 | 鸡巴 |
| **被动**体位 | 鸡巴 | 后穴 |

- 亲吻/爱抚对玩家无「性器官」→ 精力计算敏感度置 0。
- 同调段（第 2 段）`syncBodies`：partner 取段目标部位；player 按同调段动作换器官（爱抚→手指 / 亲吻→嘴唇）。

---

## 6. 指令解析：`parseLustInfo(cmd)` → `LustCommandInfo`

`LustCommandInfo` 是数值公式的结构化输入，包含：`baseKind / baseRate / syncRate / baseBody / syncBodies / syncActions`。

解析优先序：
1. `stop` 表命中（拔出/射精）→ 取 stop 倍率
2. 体位转换 `A（标记）到B（标记）` → 取 B 的体位倍率
3. `postures` 表命中（纯体位）→ 体位倍率
4. 动作指令 → `baseKind` = 有体位则体位、否则首段动作；`baseRate` 对应取体位/类别基础倍率

**同调倍率**（`syncRate`）计算：段1之后动作的 `categorySyncRate` 之和 ——
- 双段：取第 2 段动作的 sync（爱抚 0.3 / 亲吻 0.2）
- 单段有延伸（`X到Y`）：取自身动作的 sync，`syncBodies` 纳入落点 Y

---

## 7. 词条系统如何注入数值

### 6.1 数据 → 聚合
- `LustProfile` 只持词条**名称** `traits`；数值由 `managers/TraitResolver.sumTraitsDetailed` 按工作注册表（`configs/TraitConfig` 默认 + 运行时覆盖）即时聚合。
- **语义**：无词条即 0 增量（不做默认兜底）；同名维度**相加**。
- 聚合产出 `TraitGains`（各维度增益）与 `TraitSource`（各维度来源词条名，供数值日志回显）。

### 6.2 注入时机（`BattleEngine.buildProfile`）
每次结算按键前按当前定义聚合一次，填入 `traitGains` / `traitSource`（**结算瞬时缓存，非固化**写入角色对象）→ 定义编辑/新建即时生效，「一次结算 = 每方一次聚合」。

### 6.3 词条影响维度 → 对应公式位置
| 词条维度 | 影响的公式乘区 |
|---|---|
| `kissBonus` / `strokeBonus` | 指令乘区 `cmdTerm` |
| `postureBonuses`（按 10 体位） | 指令乘区 `cmdTerm` |
| `bodyBonuses`（按 20 部位） | 身体乘区 `bodyTerm` |
| `energyBonus` | 精力独立乘区 `(1 + energyBonus)` |
| `staminaBonus` | 体位扣体力 `(1 + lustMultiplier + staminaBonus)` |
| `sexBonus` | 射精扣体力 `(1 + lustMultiplier + sexBonus)` |

### 6.4 内置词条（`TraitConfig.DEFAULT_TRAITS`）
**内置基础 8 种**：吻技高超(+0.08吻)、抚触精通(+0.08爱抚)、体位大师(骑乘/火车便当+0.10)、被动达人(被动全位+0.12)、敏感体质(乳粒/后穴/鸡巴/嘴唇+0.06)、情欲贯通(精力+0.10)、体力充沛(体位扣体-0.06)、激烈冲刺(射精+0.05)。

**词条库（TRAIT_LIBRARY.md 全量，已接入）**：已将 eraQueenA+ 采风素质/称号按 [`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md) **全部扩入 `DEFAULT_TRAITS`**（含负向，以负值表达；「all 20 部位/all 10 体位」均已按 `BODY_PART_NAMES`/`POSTURE_NAMES` 展开；§3.2 纯趣味/梗称号为无数值标签）。词条可在「挂载词条」界面选择、在「编辑词条」界面编辑。

> 词条上限 `MAX_TRAIT_COUNT=6`，创建/挂载页勾选拦截。

> **删除**：词条（含内置默认词条）可在「编辑词条」（`TraitEditor`）表单底部「删除词条」彻底隐藏，管理端经 `TraitDefinitionManager.removeTrait` + 持久化 `deletedIds` 实现（见 [`TRAIT_DELETE_FEATURE.md`](TRAIT_DELETE_FEATURE.md)）。

---

## 8. 业务编排：`DateSessionManager.executeCommand`

每执行一条指令的固定结算顺序（进局后写 `cloneCharacter` 的工作副本，离开即丢弃）：

```
体位扣体（非冷却期，双主体）→ 冷却递减
→ [约会对象] 欢愉 / 精力（打满→射精：额外扣射精体力 + 精力归零 + 进入 5 条体位冷却）
→ [玩家]     欢愉 / 精力（封顶到 cap，不射精）
```

- **射精冷却**：`partner.ejacCools`，冷却期体位指令被 UI 置灰（`handleStatsSettle` 另作防御）。
- **体力耗尽**：约会对象体力归 0 触发退出检查。
- 结算结果以 `DateSessionSnapshot` 一次性交给 UI 层刷 `@State`（`GameMain` 只做「调一次、拿结果、刷新」）。
- 门面 `managers/TameDataManager.ets`：持有 `CommandSystem`，向上层暴露 `calculateLustValueFor` / `calculateEnergyValueFor` / `calculateStaminaCostByPosture` / `calculateEjacStaminaCostFor` / `isPostureCommand` 等；每次调用都用传入的 LustProfile 构造 `LustProfileProvider`。

---

## 9. PersonaProvider（可插拔人物参数接口）

`CommandSystem` 不直接读角色对象，经 `PersonaProvider` 桥接：

- `LustProfileProvider`（默认实现）封装 `LustProfile`，`get*Bonus` 优先复用结算缓存 `traitGains`（缺则懒算一次 `sumTraits`），`getTraitSource` 回显来源词条。
- 接口预留 `setPersona`，供未来人物系统替换。

---

## 10. 占位辨析（⚠️ 非真实平衡设计）

以下数值属**尚未实现系统**的占位，勿当作平衡参考（推进系统的标志是「让占位变真实逻辑」，非调占位值）：

| 占位数值 | 所属占位系统 | 现状 |
|---|---|---|
| `DEFAULT_BODY_SENSITIVITY = 0.05` | 人物/词条系统 | 20 部位同值占位，待部位敏感度定制 |
| `LUST_BASE_BY_LEVEL = {1:10, 2:15, 3:20}` | 情欲专精系统 | 按等级取基础值占位；升级触发已接入（进局计数 `recordDateSession`，见 [§2.6](#26-情欲专精等级对指令派生的约束v2-降级派生-已落地) 与 `LUST_LEVEL_SYSTEM.md`） |
| `DEFAULT_ENERGY_CAP / STAMINA_CAP` | 精力/体力系统 | 仅上限/扣减，无回复/消耗闭环 |
| `lustBaseValue`（情欲专精属性） | 情欲专精系统 | 全局独立，**不在词条影响范围** |

---

## 11. 端到端数据流

```
结构化状态(CommandState / currentState)   // 真源；字符串仅文本查键/日志时经 renderState() 瞬时生成
  └─ parseLustInfo(state) ──► LustCommandInfo(baseRate/syncRate/baseBody/syncBodies/syncActions)
        │  经 PersonaProvider（封装 LustProfile + traitGains/traitSource）
        ├─ calculateLustValueFor ──► 双主体欢愉增益
        ├─ calculateEnergyValueFor ─► 精力增益（→射精判定）
        ├─ staminaCostByPosture ───► 体位扣体
        └─ ejacStaminaCostFor ─────► 射精扣体
DateSessionManager 用 BattleEngine 纯函数落账 → DateSessionSnapshot → GameMain 刷 @State → UI
```

---

## 12. 维护约定

- 本文档是**数值系统唯一理解源**；改数值公式/调参/新增词条前先读此文档。
- 有新增决策（如新公式、新乘区、部位敏感度接入）在此追加，避免重复理解。
- 指令**合法性校验 + UI 置灰**的完整链路见 §2.5（引擎侧校验 §2.2~§2.4，UI 实现层 §2.5）；改 `CommandPanel`/`canDerive` 相关逻辑前先读此节。
- 指令派生的**情欲专精等级约束（降级派生）**见 §2.6（设计推导见 [`LUST_LEVEL_SYSTEM.md`](LUST_LEVEL_SYSTEM.md)）；改 `deriveActionState`/`derivePostureState`/`getCurrentCommand`/`canDerive` 增删等级分支前先读此节。
- 占位系统落地时，同步在 §9 勾除并从 [`PROJECT_STATUS.md`](PROJECT_STATUS.md) 占位清单登记移除。
- 状态标记随实现推进勾除。

## 13. 数值 / 词条系统待办

> 本文档是数值系统唯一理解源，以下为本系统相关待办（全局路线见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4）。

| 待办 | 说明 | 状态 |
|---|---|---|
| **部位敏感度定制落地** | 20 部位默认 `0.05` 占位 → 人物/词条定制敏感度。**已提供只读展示页**（`BodySensitivityDisplay`：基础倍率 `baseSens×(1+bodyBonus)` + 同调倍率 `syncSens`，常态入口）+ **手动编辑 UI**（`BodySensitivityEditor`，base/sync 分编，写回 `lustProfile.bodySensitivity`）；`DEFAULT_BODY_SENSITIVITY=0.05` 仍为默认占位，待数据化推导替换 | ◐ 手动已落地 / 自动未完成 |
| **扩充词条定义表** | 在 `TraitConfig.DEFAULT_TRAITS`（当前 8 个）基础上增补。**✅ 词条库已建立**：eraQueenA+ 采风素质/称号已内化至 [`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)（含数值，负向为负值）；采风原文与迁移映射见 [`../references/eraQueenA+_词条_采风记录.md`](../references/eraQueenA%2B_词条_采风记录.md)。**待办**：把词条库接入 `TraitConfig.DEFAULT_TRAITS`（当前仅数据清单，未接入） | ◐ 库已建 / 未接入 |
| **删除词条功能 + 页面（✅ 已完成）** | 新增「删除词条」能力并绑定 `TraitEditor` 表单底部（设计/实现规范见 [`TRAIT_DELETE_FEATURE.md`](TRAIT_DELETE_FEATURE.md)）：表单态原「清理非法词条」按钮改为「删除词条」，弹窗确认后删除本条词条；**新建态置灰禁用**；`TraitDefinitionManager` 新增 `deletedIds` 持久化，内置/自定义词条删除后一律从工作注册表彻底隐藏，`resetToDefaults` 同时清删除标记；选择列表态保留「清理非法词条」（已挂载残留词条可沿用该链路清理） | ✅ |
| **词条接入部位敏感度定制** | `bodyBonuses` 与部位敏感度联动。**迁移参考**：eraQueenA+ 的 C/V/A/B 敏感/钝感词条（快乐部位 ×2.0 / ×0.5 乘区）见 [`../references/eraQueenA+_词条_采风记录.md`](../references/eraQueenA%2B_词条_采风记录.md) §2.7/§3.3 | ☐ |
| **玩家专属数值** | 玩家与约会对象同构 → 玩家独立职业/词条/成长（跨系统，见 PROJECT_STATUS） | ☐ 依赖玩家系统 |

## 14. 相关文档

- 项目总览（入口/导航）：[`../README.md`](../README.md)
- 情欲专精等级解锁/降级指令（v2 已实现）：[`LUST_LEVEL_SYSTEM.md`](LUST_LEVEL_SYSTEM.md)（本档 §2.6 为其派生层实现）
- 删除词条功能（设计/实现规范，✅ 已实现）：[`TRAIT_DELETE_FEATURE.md`](TRAIT_DELETE_FEATURE.md)
- 文本系统（指令文本组合）：[`TEXT_SYSTEM.md`](TEXT_SYSTEM.md)（§2.4.1 体位转换态落点规约在本档 §2.4.1，见上）
- 文本库结构化 Schema（方案二，当前实现）：[`REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)
- 文本库适配层（方案一，历史归档）：[`../archive/REFACTOR_TEXT_ADAPTER.md`](../archive/REFACTOR_TEXT_ADAPTER.md)
- 分层架构与依赖方向：[`ARCHITECTURE.md`](ARCHITECTURE.md)
- 进度与占位辨析：[`PROJECT_STATUS.md`](PROJECT_STATUS.md)
