# 项目进度与规范化说明

> 本文档用于在项目推进过程中理清「已实现机制」与「占位系统」，避免把未来系统的占位数值误当成真实设计，也避免规范化工作时遗忘「这只是一处占位」。

## 0. 重要认知：魔法数值 = 未来系统的占位

**当前代码里的多数「硬编码数值」并非真实平衡设计，而是「尚未实现的系统」留出的占位。** 规范化时请严格区分：

| 占位数值 | 所属占位系统 | 当前表现 | 未来何时替换 |
|---|---|---|---|
| `traitCommandBonus` / `traitBodyBonus` = `0.03` | ~~词条系统~~ | ✅ **已落地**：见 §1.1「词条系统」 | 由 `TraitConfig` 按所选词条推导，不再占位 |
| 20 部位敏感度默认 `0.05` | 人物系统/词条系统 | 所有部位同值占位 | 人物/词条定制敏感度后 |
| `lustBaseValue` 等级表 `10/15/20` | **情欲专精系统** | 按等级取固定占位值 | 情欲专精成长规则确定后 |
| `LUST_MULTIPLIER_PER_FILL = 0.1` | **性交内循环** | 打满一次 +0.1 | 数值平衡调参 |
| `DEFAULT_ENERGY_CAP = 10` / `DEFAULT_STAMINA_CAP = 300` | **精力/体力系统** | 固定上限 | 精力/体力规则完善后 |
| 玩家系统占位（`PlayerPanel`、玩家倍率等） | **玩家系统** | 玩家数据与约会对象同构，仅局部结算 | 玩家专属职业/词条/成长实现后 |
| 时间系统 `Day1`/早中晚、Buff「运势」 | **时间系统 / Buff 系统** | 仅占位卡片 | 时间推进与运势 buff 实现后 |
| 难度/文本速度 | **设置系统** | `Index`/`GameState` 有枚举定义但未逻辑生效 | 设置系统接入后 |
| 战斗 / 休闲 / 玩家面板 入口 | **战斗 / 休闲 / 玩家面板系统** | 独立占位页 | 对应玩法实现后 |

> ⚠️ **占位数值不是平衡参考**，仅保证机制链路能跑通。改动占位值没问题，但不要把「优化占位数值」当作「推进系统」。**推进系统的标志是：让对应系统从占位变成真实逻辑。**

---

## 1. 当前项目进度快照

### 1.1 已实现的机制（真实逻辑，非占位）

- **指令系统**：`CommandSystem.ets`（`20260821.1.029` 已重构为「结构化真源」；`20260821.1.031` 完成文本定位器与级联组合）
  - **结构化 `CommandState` 为唯一真源**：`currentState`（`kind: none|normal|withdraw|ejaculate` + `posture` + `segments[]`）承载派生/校验/数值状态，替代字符串 `instantCommand`；`sustainPosture` 替代 `sustainCommand`。字符串仅在文本查键/日志时经 `renderState()` 瞬时生成，无「序列化 ↔ 反序列化」往返。
  - 体位转换、亲吻/爱抚动作段组合（最多两段）、可达性校验、部位唯一性（`deriveActionState` / `derivePostureState` / `candidateLegal` / `canDerive`）。
  - 转换态落点规约 `postureStay`（取转换串落点 B，sustain/词集/动作段均以 B 为准），见 `NUMERIC_SYSTEM.md` §2.4.1。
  - 文本生成（`organizeLanguage`：**B 阶段**结构化定位器 `lookupScenario` + 级联五档——整串精写→单段→双段(口/手双轨模板池 `configs/TextTemplates`)→纯体位/转换整串直取→通用降级句，**永不空屏**；withdraw 取 end，ejaculate 射精句，none 开场句 + `{target}` 占位替换）。
  - 专项理解文档：指令数值（乘区公式/双主体/词条注入/占位辨析）→ [`docs/NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)；文本库/指令空间硬约束/组合规划 → [`docs/TEXT_SYSTEM.md`](TEXT_SYSTEM.md)；**文本库适配层（方案一）** → [`docs/REFACTOR_TEXT_ADAPTER.md`](REFACTOR_TEXT_ADAPTER.md)；**文本库结构化 Schema（方案二）** → [`docs/REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)。
- **文本库适配层（`utils/TextLibrary.ets`）** **✅ 已实现并验证成功（`20260821.1.033`）**：收敛「程序拼键」为唯一键规约 + 纯字符串键级查表（`segmentKey`/`combineSegments`/`combinePostureActions`/`actionCandidates`/`getStart`/`getHoldingRandom`/`getEndRaw`/`has`/`partParagraph`/`endParagraph`）；`CommandSystem` 的 `renderState`/`getStartParagraph`/`getHoldingParagraph`/`getEndParagraph`/`posturePartOf`/`lookupSegment`/`lookupScenario` 全部改走适配层，`scenarioInteraction[key]` 不再裸拼接。纯适配、只读、无单例、不 import manager，行为零变化（为方案二「结构化寻址」预留唯一替换入口）。
- **文本库结构化 Schema 迁移（方案二）** **✅ 数据层已落地（`scenarios_interaction.json` schema 2.0.0，774 载荷）**：
  - 从「字符串键 `Record<string, ScenarioMap>`」重排为**维度寻址三段式**：`sustains`（10 体位持续）· `converts`（90 体位转换，`from→to`）· `action_texts`（674 动作，按 `(posture, action, from, to)` 维度）。
  - **D1** 废弃部位 `发丝/大腿根` 彻底删除（110 键），以 `option_parts` 20 部位为准；**D2** 转换键一并迁移；**D3** 以 option_parts/reachability 约束为准剔除**运行时不可触发死键 121 条**（复刻 `CommandSystem` 派生/校验规则；reachability 为引擎单表 `actions['亲吻']`，亲吻/爱抚共用）。
  - 迁移脚本 `tools/migrate_text_scenario.py`（`--dry-run` / `--write` 可复现，审计报告 `tools/migrate_text_report.json`，原文案逐字段比对零丢失）；原扁平库备份在 `.bak`。
  - 设计见 [`docs/REFACTOR_TEXT_SCHEMA.md`](REFACTOR_TEXT_SCHEMA.md)。**调用方替换已完成（本次）**：`TextLibrary` 已改三段维度索引寻址（`TextSchema` + `index(action_texts, posture, action, from, to)` + sustains/converts），`CommandSystem` 文本逻辑零改动；`tools/verify_text_library.py` 引用核验 PASS。
- **文本库覆盖率基线（当前适配规则）** **✅ 已量化（`tools/analyze_text_coverage.py`，报告 `tools/text_coverage_report.json`）**：
  - 合法指令 **9857**（旧基线 9867 系旧生成器多计 10 条非法同位转换，本次已修正生成器归正，与提交快照一致）→ **库覆盖（非通用降级句）8256（83.7%）**，未覆盖 1611（落通用降级句，永不空屏）。
  - 按形态：单段 856/71 · 双段复合 7300/1528 · 体位确立 10/0 · 体位转换 90/10。
  - 结论：双段组合器是覆盖率主力（83.7% 中 7300 来自双段组合）。「体位转换 90/10」的 10 条未覆盖，**非约束漂移**——是旧生成器 `gen_legal_commands.py` L126 按全集 `A到B`(10×10) 枚举出 10 条**非法同位自我转换**（如`传教士位（主动）到传教士位（主动）`）所致，引擎 `derivePostureState`（`CommandSystem.ets` L470-482）同位直接返单体位、永不产生 `A到A`，库 `converts`=90 且同位为 0。**真实合法转换=90，10 条差异是生成器枚举缺陷，非数据漂移**（早期文档误记为漂移，已纠正）。**本次已修正**：新增 `Vocabulary.posture_transitions()`（第 2 层授权 ∪主动/被动 + 标记 + 同位去重），`操干-体位转换` 归正 90，与库零差异。
- **双主体数值结算**：`CommandSystem` 的 `calculateLustValueFor` / `calculateEnergyValueFor` / `ejacStaminaCostFor` / `staminaCostByPosture`（接口统一改 `CommandState` 入参）。
  - **约会对象（partner）** 与 **玩家（player）** 各用自己的 `LustProfile`、各自解析性器官敏感度。
- **词条系统**：`TraitConfig.ets` + `LustProfile.traits` + `TraitDefinitionManager.ets`
  - 词条不再只是标签：每个词条声明它对数值各维度的影响，经 `sumTraits()` 聚合。
  - **解耦**：人物系统（`LustProfile`）只持有词条**名称** `traits`，不固化聚合结果；结算/计算时由 `PersonaProvider` 按当前工作注册表即时 `sumTraits(traits)` 索要数值，使定义编辑/新建即时生效。
  - **结算缓存**：`BattleEngine.buildProfile` 每次结算按键按当前定义算一次 `sumTraits` 填入 `LustProfile.traitGains`（结算瞬时缓存，非固化），本结算内多次 `get*Bonus` 复用 → 「一次结算 = 每方一次聚合」。
  - **来源回显**：`sumTraitsDetailed` 同时聚合各维度「来源词条名」`TraitSource`；数值结算日志（欢愉/精力/射精体力/体位体力）标注每个增伤数值来自哪些词条，便于定位。
  - 效果维度：亲吻增伤 / 爱抚增伤 / 体位增伤（按 10 体位）/ 身体增伤（按 20 部位）/ 精力增伤（独立乘区）/ 体位行动扣体 / 射精扣体；无词条 = 0 增量（不做默认兜底）。
  - 词条上限 `MAX_TRAIT_COUNT = 6`，创建页勾选拦截。
  - 精力值新增独立乘区 `(1 + energyBonus)`；体位/射精扣体由 per-trait `staminaBonus`/`sexBonus` 推导。
  - **编辑/新建**：`TraitEditor` 页编辑词条全部分值/维度并新建；覆盖层经 `TraitDefinitionManager` 持久化到 Preferences，覆盖默认静态定义，工作注册表（默认+覆盖）驱动全部查询/聚合。
  - **挂载**：`TraitMount` 页把已定义词条挂载/卸载到角色。
  - **非法词条清理**：`TraitEditor` 页「清理非法词条」按钮，全局扫描内存 GameState(玩家+约会对象) 与所有存档，移除不在当前注册表的旧词条名并保持 `traits`/`lustProfile.traits` 同步。
  - **局内解析兜底**：`GameMain` 约会对象解析改为内存表 → 当前约会对象 → dateList 依次回退，修复「从存档加载的角色进局内被默认竹青替换」。
- **结算引擎抽象**：`BattleEngine.ets`（纯函数层）
  - `settleLustBar`（欢愉条打满 → 倍率）、`settleEnergy`（精力打满 → 射精判定）、`settleStamina`（扣体+封底）、`settleCooldown`（射精冷却递减）、`buildProfile`（快照构造）。
- **局内工作副本**：`CharacterManager.cloneCharacter()` —— 局内结算写副本，离开即丢弃，不污染主角对象。
- **射精冷却**：`ejacCools` + `EJAC_COOL_DURATION`，冷却期屏蔽体位指令。
- **三状态条 UI**：`HpBars` / `StatusBar`，欢愉/精力/体力独立进度条。
- **大厅 Hub + 横滑轮盘**：`GameHub` + `PortraitCarousel`（对象列表 + 创建槽）、四入口导航。
- **角色双模式创建**：`CharacterCreate` 的 `mode=player|date`。
- **体力耗尽退出局内**：`GameMain.checkStaminaExit`。

### 1.2 占位系统（未实现，只有骨架/占位）

| 系统 | 位置 | 现状 |
|---|---|---|
| **人物成长（情欲专精）** | `upgradeLustLevel` | 方法存在但无触发点 |
| **玩家系统** | `PlayerPanel`、玩家结算 | 玩家与约会对象同构，无专属特性 |
| **战斗 / 休闲** | `GameBattle` / `GameRelax` | 占位页 |
| **时间系统** | `GameHub` 顶部卡片 | `Day`/时段仅可点，不推进 |
| **Buff/运势** | `GameHub` 顶部卡片 | 纯占位 |
| **设置系统** | `Index`、`GameState` 枚举 | 有 UI/枚举但未接入逻辑 |
| **存档系统** | `SaveManager` / `SaveSlot` | ✅ **已实现**：Preferences 持久化 + 内存权威缓存（读写即时生效，免重进刷新）。**固定 3 角色槽 × 每槽 4 存档格**：`playerSlot` 定槽、`cellIndex` 定格位，创建即定死、覆盖沿用、删除留空洞、不等重排（支持「12空4」「空空3空」稀疏占用）。空角色槽对任意角色开放可认领，认领后整槽归该角色（含其空格）；一角色可认领多个空槽（最多 3）；有主槽仅归属角色可写，跨角色覆盖由 SaveManager 兜底。容量：每角色槽 ≤4 格、不同角色总数 ≤3。**解耦**：领域视图(`PlayerSaveView`/`buildPlayerViews`)与归属可写判定已下沉到 `SaveManager`；`SaveSlotSelect` 页收敛为纯编排，UI 抽为 `SavePlayerZone` 组件（见 `docs/REFACTOR_SAVE_SLOT_SELECT.md`） |
| **难度/文本速度** | `GameState` | 枚举占位 |

---

## 2. 当前架构分层

```
pages/            @Entry 的页面（Index / CharacterCreate / GameHub / GameMain /
                   GameBattle / GameRelax / PlayerPanel / SaveSlotSelect /
                   TraitMount / TraitEditor）
components/       复用 UI 组件（gameMainComponents/*：CommandPanel、StatusBar、HpBars、
                  CategoryWheel、ScenarioInteractionArea、PortraitCarousel；
                  另：SavePlayerZone、SaveNote）
                  （CurrentCommandArea 为 GameMain 页内私有 builder，非独立组件）
managers/         业务逻辑（单例 Manager）
                  ├─ CharacterManager       —— 人物模板/创建/深拷贝/升级
                  ├─ CommandSystem          —— 指令+数值引擎（结构化 CommandState 真源）
                  ├─ TameDataManager        —— 指令/数值门面，组合 CommandSystem
                  ├─ GameDataLoader         —— 数据加载（rawfile → CommandSystemContext）
                  ├─ BattleEngine           —— 纯结算引擎（无 UI/无状态）
                  ├─ DateSessionManager     —— 约会会话：统一 executeCommand 双主体结算编排
                  ├─ SaveManager            —— 存档读/写/删 + 领域视图（PlayerSaveView）
                  ├─ GameStateManager       —— 会话状态管理
                  ├─ TraitResolver          —— 词条聚合/清理（纯函数）
                  └─ TraitDefinitionManager —— 词条定义覆盖管理
models/           领域模型纯类型（Character、GameState、SaveSlot）
configs/          纯数值/定义常量（GameConfig、TraitConfig）
utils/            跨层通用工具（DataStore、NovelExporter、Runtime、AppExit、TextLibrary）
resources/        资源与配置数据（rawfile JSON、media 立绘、element）
```

**数据流（约定）**：
`CommandPanel` 负责拼单 → 回调 `GameMain` → `GameMain` 经 `TameDataManager.getCurrentCommand` 生成结构化状态（`currentState: CommandState`）→ `DateSessionManager.executeCommand(state)` 统一双主体结算编排 → 拿 `DateSessionSnapshot` → `applySnapshot` 刷 `@State` → 展示。`DateSessionManager` 组合 `CommandSystem`/`BattleEngine` 承担具体数值公式。

---

## 3. 已完成的主要规范化工作

1. **结算逻辑收敛**：把散在 `GameMain` 的手写 handler 收敛到 `BattleEngine` 纯函数（无状态、可单测）。
2. **快照构造收敛**：`effProfile`/`playerEffProfile` 改为 `BattleEngine.buildProfile`，消除多处重复拼 `LustProfile`。
3. **魔法数值集中**：新增 `configs/GameConfig.ets`，把跨文件 magic number 集中为单一来源（当前静态常量，后续可平滑改 JSON）。
4. **可观察性修复**：`itemsCache` 改 `@State`；`lustMultiplier`/`ejacCools` 等高频标量以 `@State` 顶层传入规避 `@Prop` 深层不同步。
5. **代码/构建小步收敛**：每次重构保证可构建、行为零变化。

---

## 4. 规范化方向与下一步路线

> **声明**：存档系统（玩家/约会对象/上次选中跨局持久）**已于 `20260816.1.027/028` 正式落地**，见 §1.2 存档系统行与 [`docs/REFACTOR_SAVE_SLOT_SELECT.md`](REFACTOR_SAVE_SLOT_SELECT.md)；下文不再重复列为占位方向。

优先推进方向（按价值/依赖排序）：

1. ✅ ~~**词条系统落地**~~ —— 已完成：`traits` 经 `TraitConfig` 聚合进 `traitGains`，覆盖指令（亲吻/爱抚/体位）/身体（20 部位）/精力（独立乘区）/体位扣体/射精扣体。后续可扩充定义表词条、接入部位敏感度定制。
2. ✅ ~~**指令系统结构化真源**~~ —— 已完成（`20260821.1.029`）：`CommandState` 为唯一真源，派生/校验/数值/文本统一消费结构化状态。理解见 [`docs/NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)。
3. ◐ **文本系统 B 阶段** —— **已编码完成并提交（`20260821.1.031`），待编译验证**（[`docs/TEXT_SYSTEM.md`](TEXT_SYSTEM.md) §B：B5-1~B5-7 已实现）。目标：让复合段（~7750 条合法指令，现 92% 无文本）产出组合文本 + 永不空屏；结构化定位器 + 单/双段组合（口/手双轨连接模板池）+ 纯体位/转换整串直取档 + 通用降级句。**待 DevEco/hvigor 编译验证 + 运行期抽查**。
4. ✅ ~~**文本库适配层（方案一）**~~ —— **已完成并验证成功（`20260821.1.033`）**：新增 `utils/TextLibrary.ets`（唯一键规约 + 纯字符串键级查表），收敛 `CommandSystem` 散落的 `scenarioInteraction[key]` 拼键；**文本库暂不改、精写优先**，行为零变化。完整设计见 [`docs/REFACTOR_TEXT_ADAPTER.md`](REFACTOR_TEXT_ADAPTER.md)。
5. ✅ ~~**文本库结构化迁移（方案二）**~~ —— **已完成（数据层 + 调用方替换）**：
   - **数据层**（先前）：`scenarios_interaction.json` 重排为 `sustains/converts/action_texts` 三段维度寻址（774 载荷，D1 废弃部位删 110、D2 转换键入 converts、D3 死键按运行时规则剔 121）。
   - **调用方替换（本次，核心）**：`utils/TextLibrary.ets` 由「字符串键规约查表」改为 **`TextSchema` + 三段维度索引寻址**——构造时对 `action_texts` 建 `index(posture, action, from, to)` + 索引 `sustains`/`converts`，运行时把「唯一键规约」解析回维度精确取数（`getStart`: 纯体位→体位转换→动作段；`getHoldingRandom`/`getEndRaw`: sustains；`has`: 三段联合）。**公开 string-key API 与方案一完全一致，`CommandSystem` 文本生成逻辑零改动**（数据接线类型 `scenarioInteraction` 由 `Record<string, ScenarioMap>` 更新为 `TextSchema`：`CommandSystemContext`/`GameDataLoader` 装载）。新增 `tools/verify_text_library.py` 引用核验 **PASS**（10 sustain + 90 convert + 674 action 全部精确命中、文案一致；双段并串/废弃部位/噪声键正确返回 null）。
   - **清理（`20260821.1.037`）**：移除方案二后残留的失效代码——`CommandSystem.scenarioInteraction` 字段与 `getScenarioInteraction()`、`TameDataManager.getScenarioInteraction()` 门面（均无对外调用方）、`TextLibrary` 未使用的 `POSTURE_ACTIVE/POSTURE_PASSIVE` 常量。文本逻辑零变化，引用核验仍 PASS。

   - **配套（先前完成）**：① 重跑 `tools/gen_legal_commands.py` 修正后 `legal_commands.txt` 归正到 **9857**（与提交快照一致，漂移消除）；② **修正生成器体位转换**（新增 `Vocabulary.posture_transitions()`：按 option_parts 第 2 层授权 ∪主动/被动 + 标记 + 同位去重），`操干-体位转换` 由误计 100 归正为 **90**，与库 `converts` 零差异——「100 vs 90」是旧生成器把 10 条**非法同位自我转换** `A到A` 计入指令空间所致，非数据漂移（见 §1.1 覆盖率纠偏说明）。
   - **待办**：DevEco/hvigor 编译验证 + 运行期抽查（本环境无 hvigor 构建，与 B 阶段一致）。
6. **情欲专精成长触发** —— 给 `upgradeLustLevel` 接上真实触发点，让「专精升级」成为可玩机制。
7. **精力/体力规则完善** —— 目前只有上限和扣减，补充回复、消耗与体力作为资源约束的闭环。
8. **设置系统生效** —— 把 `Index`/`GameState` 里的难度、文本速度从枚举占位变为可用。
9. **时间系统推进** —— `Day`/时段真正随玩法变化，作为后续系统（如运势）的时间基座。
10. **玩家系统** —— 从「与约会对象同构」演进到独立玩家特性。

**演进原则**：
- 每步小步、可构建、行为可控。
- 「推进一个系统」= 让占位变成真实逻辑，而非只调占位数值。
- 每个未来系统接入时，优先替换其对应的 `GameConfig` 占位常量，并在 `§0` 表中登记移除。

---

*维护提示：每当有占位系统开始实现、或有占位数值被替换真实逻辑时，请同步更新本表（§0、§1.2），保持文档与代码一致。*
