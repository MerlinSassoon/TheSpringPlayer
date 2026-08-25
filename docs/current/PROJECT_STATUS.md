# 项目进度与规范化说明（唯一真源）

> 本项目「已实现 vs 占位系统」的**唯一进度真源**。架构分层与模块职责见 [`ARCHITECTURE.md`](ARCHITECTURE.md)（另一真源），本文件不再重复罗列。
> 每个已落地系统的**理解与待办**分散在各系统文档（数值/文本/文本库），本文件只保留「全局进度快照 + 占位辨析 + 推进路线」。

---

## 0. 重要认知：魔法数值 = 未来系统的占位

**当前代码里的多数「硬编码数值」并非真实平衡设计，而是「尚未实现的系统」留出的占位。** 规范化时请严格区分：

| 占位数值 | 所属占位系统 | 当前表现 | 未来何时替换 |
|---|---|---|---|
| `traitCommandBonus` / `traitBodyBonus` = `0.03` | ~~词条系统~~ | ✅ **已落地**：见 §1.1「词条系统」 | 由 `TraitConfig` 按所选词条推导，不再占位 |
| 20 部位敏感度默认 `0.05` | 人物系统/词条系统 | 所有部位默认同值占位；**已提供敏感度展示（`BodySensitivityDisplay`，base×(1+bodyBonus) 与 sync）** + **编辑 UI（`BodySensitivityEditor`「基础/同调」）** | 人物/词条数据化推导敏感度后（手动编辑已是真实逻辑的落点之一） |
| `lustBaseValue` 等级表 `10/15/20` | ~~情欲专精系统~~ | 升级触发已接入（`recordDateSession` 按 `LUST_MASTERY_UPGRADE_ROUNDS=[100,500]`，见 §1.1）；`10/15/20` 仍为平衡占位 | 数值平衡调参（成长机制已实现，占位仅剩数值基线） |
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

> 含下方能力的**数值公式**详见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)，**词条系统（功能/UI/待办）**详见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md)（词条库数据见 [`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)），**文本生成逻辑**详见 [`TEXT_SYSTEM.md`](TEXT_SYSTEM.md)（含文本库结构化 §4），**角色数据/面板定制**详见 [`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md)。

- **指令系统**：`CommandSystem.ets`（`20260821.1.029` 结构化真源；`20260821.1.031` 文本定位与组合）
  - 结构化 `CommandState`（`kind: none|normal|withdraw|ejaculate` + `posture` + `segments[]`）为唯一真源，替代字符串 `instantCommand` / `sustainCommand`；字符串仅在文本查键/日志时经 `renderState()` 瞬时生成。
  - 体位转换、亲吻/爱抚动作段组合（≤2 段）、可达性校验、部位唯一性（`deriveActionState`/`derivePostureState`/`candidateLegal`/`canDerive`）。
  - 转换态落点规约 `postureStay`（取落点 B），见 `NUMERIC_SYSTEM.md` §2.4.1。
  - 文本生成（`organizeLanguage` B 阶段）：结构化定位器 `lookupScenario` + 级联五档（整串精写→单段→双段口/手双轨→纯体位/转换直取→通用降级句），**永不空屏**。
- **文本库适配（`utils/TextLibrary.ets`）** ✅：收敛「程序拼键」为唯一规约，`CommandSystem` 查表全部改走适配层。
- **文本库结构化 Schema（方案二）** ✅（`scenarios_interaction.json` schema 2.0.0，774 载荷）：
  - 三维寻址三段式：`sustains`(10) · `converts`(90) · `action_texts`(674，按 `(posture, action, from, to)` 维度)。
  - D1 废弃部位 `发丝/大腿根` 删 110 键；D2 转换键入 `converts`；D3 按运行时规则剔死键 121。
  - 迁移脚本 `tools/migrate_text_scenario.py`（可复现，审计零丢失，`.bak` 备份）。
  - **调用方替换完成**（`.036`）：`TextLibrary` 改 `TextSchema` 三维索引，`CommandSystem` 文本逻辑零改动；`tools/verify_text_library.py` 核验 PASS。
  - **残留清理**（`.037`）：移除 `scenarioInteraction` 字段、`getScenarioInteraction()` 门面、未用常量。
- **文本库覆盖率基线** ✅：合法指令 **9857** → 库覆盖 **8256（83.7%）**，未覆盖 1611（落通用降级句）。双段组合器是覆盖率主力（7300 from 双段）。`操干-体位转换` 真实合法=90（旧生成器误计 100 含 10 条非法同位 `A到A`，已归正，非数据漂移）。
- **双主体数值结算**：`calculateLustValueFor` / `calculateEnergyValueFor` / `ejacStaminaCostFor` / `staminaCostByPosture`（接口统一 `CommandState` 入参）；约会对象与玩家各用独立 `LustProfile`。
- **词条系统**：`TraitConfig.ets` + `LustProfile.traits` + `TraitDefinitionManager.ets` —— `sumTraits` 即时聚合（不固化）、结算缓存、来源回显、编辑/新建/挂载/非法清理、局内解析兜底。精力独立乘区 `(1+energyBonus)`。
- **结算引擎抽象**：`BattleEngine.ets`（`settleLustBar`/`settleEnergy`/`settleStamina`/`settleCooldown`/`buildProfile`，无状态可测）。
- **局内工作副本**：`CharacterManager.cloneCharacter()` —— 局内结算写副本，离开即丢弃。
- **射精冷却**：`ejacCools` + `EJAC_COOL_DURATION`，冷却期屏蔽体位指令。
- **三状态条 UI**：`HpBars`/`StatusBar`，欢愉/精力/体力独立进度条（约会对象 + 玩家双条）。
- **大厅 Hub + 横滑轮盘**：`GameHub` + `PortraitCarousel`，四入口导航。
- **角色双模式创建**：`CharacterCreate` 的 `mode=player|date`。
- **部位敏感度展示 + 编辑** ✅：
  - **展示**：新建 `pages/BodySensitivityDisplay.ets`，玩家/旅客面板词条下方「敏感度展示」**常态入口**（不受编辑态控制），卡片复刻编辑器布局（面庞/身躯/手足/阳物四类折叠栏），每部位只读两列——**基础倍率 `baseSens×(1+bodyBonus)`**（`bodyBonus`=词条聚合 `sumTraits(...).bodyBonuses[part]`）+ **同调倍率 `syncSens`**；无滑条、数值无边框。底部「修改敏感度」按钮**仅编辑态可用，非编辑态置灰**，`pushUrl BodySensitivityEditor`；`onPageShow` 重读角色与词条增益，从编辑页返回即时刷新展示。
  - **编辑**：`pages/BodySensitivityEditor.ets` 对 20 部位逐一编辑 `base/sync`，写回目标角色 `lustProfile.bodySensitivity`（仅内存，跨局由手动存档经 `deepCopyCharacter` 快照承载）。数值编辑用**圆形 Slider + 旁侧可点击数值**：点击数值唤出修改框、回车确定、越界夹取最值（范围 0~1，步长 0.01）。
- **编辑模式（共享）** ✅：新增 `managers/EditModeManager.ets` 共享单例承载「编辑状态」开关；玩家面板设置区的开关同时控制玩家/旅客面板的编辑项显示。「挂载词条」按目标（玩家/旅客，`TraitMount` 增 `mode` 参数）分对象；词条编辑/新建入口链与「清理非法词条」见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md) §4。玩家/旅客面板主体区已包 `Scroll`，避免编辑项溢出屏幕底部。
- **词条数值编辑（滑块 + 点击改值）** ✅：`TraitEditor` 单值维度（kiss/stroke/energy/stamina/sex）用圆形 Slider（-0.5~0.5）、体位/部位增伤用同样滑块（0~0.5，步长 0.01）；数值文本直读 `@State` 实时刷新并支持点击唤出修改框逐一改值（越界夹取最值）。
- **词条展示 / 编辑 / 挂载重构（v2）** ✅：`TraitEditor` 拆分（仅保留正式编辑区）、新增 `pages/TraitViewPage` 词条只读详情页、`TraitMount` 挂载页 v2（已加载网格 + 全词条网格单击挂载/双击进详情）、`PlayerPanel` 双击看详情与「清理非法词条」入口——**交互流当前结论见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md) §4**（历史论证已归档 `../archive/TRAIT_VIEW_REFACTOR.md`）。
- **体力耗尽退出局内**：`GameMain.checkStaminaExit`。
- **情欲专精等级系统（v2，范围 A+B）** ✅（`20260822.1.040` 真机抽查通过）：`CommandSystem`/`TameDataManager` 的 `getCurrentCommand`/`canDerive` 增 `level` 入参（默认 1），`deriveCandidate`/`derivePostureState`/`deriveActionState` 按 `LUST_LEVEL_SYSTEM.md` §2.2 三档**降级派生**（延伸降级 / 体位转换降级 / 双段降级，保留体位+末段），不再因等级置灰；`GameMain.playerLevel()` 读玩家 `lustLevel` 透传（兜底 1）；`candidateLegal` 硬约束未改动。**范围 B（计数/升级）**：`CharacterInstance.dateCount?` + `GameConfig.LUST_MASTERY_UPGRADE_ROUNDS=[100,500]` + `CharacterManager.upgradeLustLevelOn/recordDateSession`（直接改实例、不经注册表），`DateSessionManager.create` 进入会话时写回源玩家并复制工作副本使局内降级档及时反映；`dateCount` 经 `copyCharacter`/`deepCopyCharacter` 进出存档。**DevEco 真机抽查已通过**（降级 / 升级 / 存读档均符合 §7）。
- **存档系统** ✅（`20260816.1.027/028`）：Preferences 持久化 + 内存权威缓存；固定 3 角色槽 × 4 存档格；认领归属规则；领域视图下沉 `SaveManager`、UI 抽 `SavePlayerZone`（见 [`../archive/REFACTOR_SAVE_SLOT_SELECT.md`](../archive/REFACTOR_SAVE_SLOT_SELECT.md)）。

### 1.2 占位系统（未实现，只有骨架/占位）

| 系统 | 位置 | 现状 |
|---|---|---|
| **玩家系统** | `PlayerPanel`、玩家结算 | 玩家与约会对象同构，无专属特性 |
| **战斗 / 休闲** | `GameBattle` / `GameRelax` | `GameRelax` 已改造为**场景入口**（酒吧 + 在场旅客 + 搭讪/反搭讪）；`GameBattle` 仍占位 |
| **时间系统** | `GameHub` 顶部卡片 | `Day`/时段仅可点，不推进 |
| **Buff/运势** | `GameHub` 顶部卡片 | 纯占位 |
| **设置系统** | `Index`、`GameState` 枚举 | 有 UI/枚举但未接入逻辑 |
| **精力/体力规则** | `GameConfig` | 仅上限与扣减，无回复/消耗闭环 |
| **难度/文本速度** | `GameState` | 枚举占位 |
| **旅客自动化系统** | 约会流程原为「玩家单方驱动」；设计稿 + 落地硬化已形成。**核心机制已落地（待真机验收）**：局外场景开场（`GameRelax` 场景入口 + 弹窗占位响应）、局内回合严格交替、旅客自主发起（词条>性格>职业 分层偏好生成器，性格/职业为占位层）、配合/拒绝与拒绝惩罚、拒绝统计与提前结束、会话态（已解锁部位/暴露度骨架）；见 `TRAVELER_AUTOMATION.md` §12 / `TRAVELER_AUTOMATION_IMPL.md` §9 | `DateSessionManager`/`CommandSystem`/`TameDataManager`/新 `TravelerAutomationManager`，文档见 `TRAVELER_AUTOMATION.md` + `TRAVELER_AUTOMATION_IMPL.md` |
| **双主体双指令（拼贴）四问题修复** | 真机复盘四问题修复已按 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §11/§12 落地（**待真机验证**）：① 单一文本来源（去 `onConfirmCommand` 双通道写文本 + 射精导出事件化）；② 口径 A 主体（`{origin}`→你 / `{target}`→首现名+其余他，视角按令收发方）；③ 回合严格交替 + 玩家回合后台配合合并句 + 旅客回合弹窗；④ 合并成一句（「同时」连接）+ 配合/拒绝衔接文本 | `CommandSystem`/`TameDataManager`/`DateSessionManager`/`GameMain`/`CommandPanel`/`TextTemplates` |
| **双主体双指令（拼贴）第二轮修正** | §12 落地后功能测试四问题修复已按 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §13 落地（**待真机验证**）：① 反搭讪延时泄漏（`GameRelax` 存 id + 进局/卸载清除）；② 局外带入参与首回合（`stageSceneActionX` 暂存 X 基准 + 首句入对话流）；③ 同拍双生成→两拍时序（`handleCommandExecute` 拆拍，B 只生成一次；`executeDualCommand` 拍1 只结算玩家侧、拍2 配合才结算旅客 B / 拒绝不并 B）；④ `{origin}`/`{target}` 口径已由工作负责人解决 | `GameRelax`/`GameMain`/`DateSessionManager` |
| **双主体双指令（拼贴）第三轮修正** | §14 落地后功能测试二问题修复已按 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §15 落地（**待真机验证**）：① 进局首回合旅客「拒绝/接受 B」弹窗（`beginEntryTravelerTurn` 生成首个 B + `GameMain.tryApplySceneAction` 弹窗）；② 双指令拼贴「体位唯一」渲染（`buildDualMergedText` + `withoutPosture`，旅客侧剥离体位仅取动作段） | `DateSessionManager`/`GameMain` |
| **双主体双指令（拼贴）第四轮修正** | §15 落地后第四轮功能测试三问题修复已按 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §16 落地（**待真机验证**）：① 带入令写入 `currentState`（`CommandSystem.setCurrentCommand` + `stageSceneActionX`，修复玩家侧派生断连）；② 旅客候选池只提单段（`beginTravelerTurnDual` 丢弃带延伸复合令）；③ `dual_reach` 双向约束（选项 A：键名 `traveler_*`→`peer_*` + 玩家侧经 `isPlayerCandidateSpatiallyAllowed`/`applyPlayerDualReach` 过滤 + 删除 `reachability.json.dual_reach` 死数据收敛单一数据源） | `CommandSystem`/`TameDataManager`/`DateSessionManager`/`GameMain`/`DualReach`/`reachability.json` |
| **双主体双指令（拼贴）第五轮打磨修正** | §16 落地后第五轮功能测试四点打磨已按 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §17/§18 落地（**待真机验证**）：① 句号归一（`composeDualText` 前段 `a` 去末句号 + 防御清理，后段收尾）；② 前段去 result（`organizeParagraph`/`renderParagraphFor` 增 `withoutResult`，双指令前段 `{a}` 用、后段 `{b}` 与单玩家预览保留）；③ 双 Span 分槽保留两段（`ScenarioInteractionArea` 单 Text 双 Span + `DateSessionManager` 持久 `displayPlayerText`/`displayTravelerText` + 拍1 旅客段不覆盖；历史/导出仍合成一句）；④ 旅客后续自由选择放开（`beginTravelerTurnDual` 仅对偶一次 + `lastOppositeCarriedPosture` 承载态 + `freeMode` 候选池放开换体位/亲吻/爱抚） | `DateSessionManager`/`CommandSystem`/`TameDataManager`/`GameMain`/`ScenarioInteractionArea` |
| **双主体双指令（拼贴）第五轮第二批** | §18 第一批真机复盘后重申/暴露五点已按 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §19 落地（**待真机验证**）：① 双段口/手前段缺 body（`composeDualTrack` 的 `{kiss}`/`{stroke}` 改拼 action+body，新 `dualTrackClause`）；② 词句归一只在合并通道（分槽展示前段 `displayPlayerText` 也做 `stripTrailingSentence`）；③ 双 Span 硬编码「且」→ `AND_TRACK_TEMPLATES` 随机连接词（`pickAndConnector` + `@Link connector` + 快照 `dualConnector`）；④ 旅客体位不生效 → 体位回写为双主体共享基准（`applySharedPosture` 写回玩家 `currentState/sustainPosture`/`dualBase`）；⑤ 候选池重组（不再产「A到B」体位转换令；纯体位指令入池但受体位冷却门控 `TRAVELER_POSTURE_COOLDOWN_ROUNDS=20`） | `CommandSystem`/`DateSessionManager`/`TameDataManager`/`ScenarioInteractionArea`/`GameMain`/`GameConfig` |

---

## 2. 架构分层与模块职责

👉 分层铁律、模块清单、数据流**唯一真源**见 [`ARCHITECTURE.md`](ARCHITECTURE.md)。本文件不重复。

---

## 3. 已完成的主要规范化工作

1. **结算逻辑收敛**：`GameMain` 手写 handler → `BattleEngine` 纯函数（无状态、可单测）。
2. **快照构造收敛**：`effProfile`/`playerEffProfile` → `BattleEngine.buildProfile`。
3. **魔法数值集中**：新增 `configs/GameConfig.ets` 单一来源。
4. **可观察性修复**：`itemsCache` 改 `@State`；高频标量顶层 `@State` 传入。
5. **代码/构建小步收敛**：每次重构可构建、行为零变化。
6. **架构解耦达标**：A~G 档完成（详见 `ARCHITECTURE.md`）。
7. **文本库方案一→方案二迁移**：字符串键适配层 → 结构化 `TextSchema` 三维索引（详见 `TEXT_SYSTEM.md` §4，原始稿已归档 `REFACTOR_TEXT_SCHEMA.md`）。

---

## 4. 推进路线（按系统分待办）

> 每个系统的**详细待办**见对应系统文档；本表是全局路线一览与先后依赖。已完成项标记 ✅。

### 4.1 当前生效系统的后续待办

| 系统 | 待办 | 归属文档 |
|---|---|---|
| **文本系统** | 数值联动反应句（按欢愉/精力选句 + 先押后写）；层级② 双轨兜底；层级① 语素原子化（暂缓） | `TEXT_SYSTEM.md` |
| **文本库（方案二）** | 调用方替换已完成；后续补 `option_parts` 有而文本库缺的部位文本（`后穴/臀部`） | `TEXT_SYSTEM.md` §4 |
| **词条系统** | **✅ 词条库已建立并接入**（[`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)：eraQueenA+ 采风素质/称号内化，含数值、负向为负值，已全量扩入 `TraitConfig.DEFAULT_TRAITS`）；**✅ 删除词条功能**（`removeTrait` + `deletedIds` 持久化，内置/自定义词条删除后彻底隐藏）；**✅ 展示/编辑/挂载 v2 重构**（`TraitViewPage` + `TraitEditor` 拆分 + `TraitMount` 单击/双击 + `PlayerPanel` 清理入口）——**功能/UI/待办唯一源见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md)**；待办：词条联动部位敏感度定制（当前为手动编辑，尚未由词条自动推导） | `TRAIT_SYSTEM.md` |
| **数值系统** | 部位敏感度已提供**只读展示页**（`BodySensitivityDisplay`，基础倍率 base×(1+bodyBonus) + 同调倍率 sync）+ **手动编辑 UI**（`BodySensitivityEditor`）；`DEFAULT_BODY_SENSITIVITY=0.05` 仍为默认占位，待人物/词条数据化推导后替换 | `NUMERIC_SYSTEM.md` |
| **存档系统** | 接入 `SaveSlot.timeData`/`buffData` 把时间与运势纳入跨局持久 | `../archive/REFACTOR_SAVE_SLOT_SELECT.md` |

> ✅ **DevEco/hvigor 编译验证与运行期抽查已通过**（`20260822.1.040`；此前 `20260821.1.039`）：`1.031` 文本 B 阶段、`1.036/037` 方案二迁移与部位敏感度定制均完成真机构建验证，本轮情欲专精等级系统 v2（范围 A 派生降级 + 范围 B 计数/升级）亦完成真机抽查，先前「仅静态核对 + 脚本核验、无真机构建」的风险项已清除。

### 4.2 占位系统（变真实逻辑）

| 系统 | 待办 | 位置 |
|---|---|---|
| **精力/体力规则** | 补回复、消耗与体力作为资源约束的闭环 | `GameConfig`/`BattleEngine` |
| **设置系统** | 难度、文本速度等从枚举占位变为可用（含偏好持久化） | `Index`/`GameState` |
| **时间系统** | `Day`/时段随玩法推进，作为运势时间基座 | `GameHub` |
| **玩家系统** | 从「与约会对象同构」演进到独立玩家职业/词条/成长 | `PlayerPanel` |
| **战斗 / 休闲** | 从占位页落地为独立玩法 | `GameBattle`/`GameRelax` |
| **旅客自动化系统** | ✅ **核心机制已落地（待真机验收）**：局外场景开场、局内回合严格交替、旅客词条>性格>职业 分层偏好生成器（后两层占位）、配合/拒绝与拒绝惩罚、拒绝统计与提前结束、会话态（已解锁/暴露度）、坚持规则与 AI 润色接口占位（`GameRelax`/`GameMain`/`DateSessionManager`/`TravelerAutomationManager`/`utils/TextPolisher`）；✅ **双指令四问题修复（§11）已落地（待真机验证）**；✅ **第二轮修正（§13）已落地（待真机验证）**：反搭讪延时泄漏清除、局外带入参与首回合（X 基准）+ 首句入对话流、双指令两拍时序（B 只生成一次）、拍2接受/拒绝分别结算/不并 B——见 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §13/§14；✅ **第三轮修正（§15）已落地（待真机验证）**：进局首回合旅客 B 弹窗 + 体位唯一渲染——见 §15/§15.5；✅ **第四轮修正（§16）已落地（待真机验证）**：带入令写入 currentState + 旅客候选只提单段 + `dual_reach` 双向约束（选项 A）——见 §16/§16.6；待办：接 `recordDateSession` 进局口径细化、软/硬拒绝与性格/职业完整标签表 | `DateSessionManager`/`CommandSystem`/新 `TravelerAutomationManager` |

> ✅ **情欲专精等级系统已落地（§1.1）**：派生降级（范围 A）+ 进局计数/升级（范围 B）均已实现；可选后续为 `PlayerPanel` 追加「进局 X / 下档阈值」进度提示（见 `LUST_LEVEL_SYSTEM.md` §4.3）。

> ⚠️ **双指令真机复盘修复（代码已落地，待真机验证）**：真机日志发现的四问题（① 前台文本来源双通道→显示整串精写、② 主体代词 `{origin}` 应补「你」、③ 回合并弹窗、④ 双指令合并句视角统一）已按口径 A（玩家视角恒「你」+ 保留拒绝/配合弹窗、配合后合并）修复并落地代码，详见 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §11–§12（状态=✅ 待真人编译/真机验证）；实施清单与验收见 §12。

> ⚠️ **双指令第二轮修正（代码已落地，待真机验证）**：§12 落地后功能测试暴露四点新问题（① 反搭讪延时泄漏进局内、② 局外带入指令未参与首回合合并、③ 一次玩家操作同拍双生成旅客动作、④ `{origin}`/`{target}` 口径已由工作负责人解决）已按 §13 两拍时序修复落地代码：反搭讪延时存 id + 进局/卸载清除、局外带入走 `stageSceneActionX` 暂存 X 基准并把首句入对话流、`handleCommandExecute` 拆两拍（拍1 结算玩家侧 + 弹窗、拍2 配合才结算旅客 B / 拒绝不并 B）。详见 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §13–§14（状态=✅ 待真人编译/真机验证）。

> ⚠️ **双指令第三轮修正（代码已落地，待真机验证）**：§14 落地后功能测试暴露两点新问题（① 进局首回合缺少旅客「拒绝/接受 B」弹窗、② 双指令拼贴文本体位渲染两次）已按 §15 修复落地代码：进局带入令 X 后 `beginEntryTravelerTurn` 立即生成旅客 B 并弹窗（配合后拼首个 XA+B）；合并文本经 `buildDualMergedText` 体位唯一化（凡玩家令带体位：体位仅由玩家前主体令渲染一次，旅客侧经 `withoutPosture` 剥离体位只取亲吻/爱抚动作段并入；纯体位对偶位则不产旅客句）。详见 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §15–§15.6（状态=✅ 待真人编译/真机验证）。

> ⚠️ **双指令第四轮修正（代码已落地，待真机验证）**：§15 落地后第四轮功能性测试再曝三点——① 玩家侧派生断连（带入「爱抚胸肌」未设入 currentState，选「乳粒」应派生 `爱抚胸肌到乳粒` 却独立 `爱抚乳粒`）；② 旅客候选池含突兀长延伸复合令（应只提单段、延伸交后续状态机）；③ `dual_reach` 双向约束未落实（`dualReachableParts` 只在 `beginTravelerTurnDual` 单向用一次、只约束旅客），已拍板**选项 A（对称 cross-actor）**。已按 §16 落地：`CommandSystem.setCurrentCommand` + `stageSceneActionX` 把带入令写入 `currentState`（问题①）；`beginTravelerTurnDual` 过滤带延伸候选（问题②）；键名 `traveler_*`→`peer_*` + 玩家侧 `isPlayerCandidateSpatiallyAllowed`/`applyPlayerDualReach` 过滤 + 删除 `reachability.json.dual_reach` 死数据收敛单一数据源（问题③）。修复方案与谬误勘清（P1–P5）见 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §16（状态=✅ 待真人编译/真机验证，落地记录 §16.6 / 验收清单 §16.7）。

> ⚠️ **双指令第五轮打磨修正（代码已落地，待真机验证）**：§16 落地后进入文本打磨阶段，第五轮功能性测试再曝四点——① 双指令拼贴拼接处「句号后接逗号/分号」（方案A：前段去末 `。`）；② 前段 `{a}` 含 `result` 反应语素（应去 result）；③ 拍1 玩家新指令展示丢弃上一条已揭示旅客段（应双 Span 分槽保留两段）；④ 玩家体位指令后旅客后续仍每回合强制对偶（应只对偶一次、后续自由选）。已按 §17/§18 落地：`composeDualText` 前段 `a` 尾句号归一（`stripTrailingSentence`）；`organizeParagraph`/`renderParagraphFor` 增 `withoutResult` 供前段 `{a}` 用（`GameMain`/`beginEntryTravelerTurn`/`stageSceneActionX` 玩家段去 result）；`ScenarioInteractionArea` 单 Text 双 Span（新增 `@Link travelerText`）+ `DateSessionManager` 持久 `displayPlayerText`/`displayTravelerText`（拍1 只更新玩家段、旅客段不覆盖，历史/导出仍 `textList` 合成一句）；`beginTravelerTurnDual` 增 `lastOppositeCarriedPosture` 承载态 + `freeMode` 放开换体位/亲吻/爱抚（对偶数值不变）。落地记录与验收清单见 [`DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) §18.1/§18.3（状态=✅ 待真人编译/真机验证）。

> ⚠️ **旅客自动化代码复盘重构 · 续作（[`REVIEW_TRAVELER_AUTOMATION.md`](../archive/REVIEW_TRAVELER_AUTOMATION.md) 意见，代码已改待编译/真机）**：续作完成四项——**① 双类型统一**：`CommandState`/`CommandKind`/`LustSegment` 单类型真源迁至 `models/CommandTypes.ets`（models 层零业务 import）；`CommandSystem` import+export 重导出（消费方 `from './CommandSystem'` 零改动）；删 `TravelerCommandState`/`TravelerCommandKind`/`TravelerLustSegment` 双份漂移类型（`ScenePresetAction.state`/`SceneInvite.travelerState` 改用单类型）。**② A7 补完**：`ScenarioInteractionArea` 按钮文案迁 `app.string.ScenarioArea_btn_leave/confirm`（`circularButton` 入参类型放宽 `string | Resource`）、边框色 `#EFCCC6` 迁 `app.color.Card_embedded_border_color`。**③ S3 尾部**：`CommandSystem.optionPartsOfCategory` 层下标改按 `categoryToLayerIndex(category)`（亲吻=0/爱抚=1/操干=2）由类别名推导，不再直接取 `categoryIndex`/硬编码 `allTable[2]`，解耦「层」与 `categoryList` 排序。**④ A2 死代码移除**：`DateSessionManager.openScene`（grep 零调用）已删除，`SceneInvite`/`SceneInviteResult`/`PlayerResponse` 现为未调用契约类型保留在 models；场景配合/拒绝判定统一走 `confirmPlayerInvite`→`TravelerAutomationManager.resolveTravelerResponse`，场景动作入场统一走 `GameMain.tryApplySceneAction → stageSceneActionX/beginEntryTravelerTurn`。剩余大项（S1 其余 3 聚簇派生/文本/数值拆分、A5 状态私有化、TravelerAutomationManager 拆三件、`GameRelax.presetLabel` 待 TameDataManager 异步接线）均与 CommandSystem 实例状态强耦合，需真人编译 + 真机回归确认。

> ⚠️ **旅客自动化 S1 数值引擎拆出（`LustCalculator`）**：将 `CommandSystem` 的数值聚簇拆至 **`managers/LustCalculator.ets`**——纯计算类，构造注入 `LustCalcContext`（`lustRates` + `renderState` 日志回调，避免 import CommandSystem 成环）；`CommandSystem` 构造时实例化，并保留 `parseLustInfo`/`calculateLustValueFor`/`calculateEnergyValueFor`/`ejacStaminaCostFor`/`isPostureCommand`/`postureRateOf`/`staminaCostByPosture` 委托门面（签名不变，TameDataManager/DateSessionManager 零改动）。前置下沉：魔法串常量 `KISS`/`STROKE`/`TO_MARK`/`WITHDRAW`/`EJACULATE`/`ACTIVE_MARK`/`KISS_ORGAN`/`STROKE_ORGAN`/`SEX_CAT` → **`configs/CommandKeys.ets`**；数值类型 `CalcTarget`/`CategoryRate`/`LustRates`/`LustCommandInfo` → **`models/CommandTypes.ets`**（`CommandSystem` import+export 保持既有 `from './CommandSystem'` 消费零改动）。待真人编译/真机验证。

> ⚠️ **旅客自动化 S1 文本组合拆出（`CommandTextComposer`）**：将 `CommandSystem` 的文本组合/定位聚簇拆至 **`managers/CommandTextComposer.ets`**——纯文本生成类，构造注入 `TextComposerContext`（`textLibrary` + `parseState`/`renderState`/`postureStay` 回调 + `currentState`/`sustainPosture` 读取 + `resetCommandState` 变更，避免 import CommandSystem 成环）；`CommandSystem` 构造实例化，保留 `organizeLanguage`/`organizeParagraph`/`renderParagraphFor`/`parseInstantCommand` 委托门面（签名不变，TameDataManager/GameMain/DateSessionManager 零改动）；`afterCommit` 改走 `textComposer.lookupScenario`/`hasAnyLocatedText`。文本类型 `ScenarioPart`/`ScenarioLookup`/`CommandParseResult`/`RenderOptions` 下沉至 `models/CommandTypes.ets`；移除 `CommandSystem` 不再使用的 `DUAL_TRACK_TEMPLATES`/`travelerTrace` import。结合上轮数值引擎，`CommandSystem` 由原 1363 行降至约 730 行（减 711）。待真人编译/真机验证。

> ⚠️ **旅客自动化 S1 派生状态机拆出（`CommandDeriver`），S1 CommandSystem 拆分完成**：将 `CommandSystem` 的派生 + 状态机校验聚簇拆至 **`managers/CommandDeriver.ets`**——纯派生/校验类，构造注入 `DeriverContext`（`categoryList`/`categoryParts`/`optionPartsData`/`validPostures`/`validTargets`/`reachability` + `currentState()` 只读回调，不写回状态）；`CommandSystem` 保留状态落盘（`getCurrentCommand` 经 `deriver.deriveCandidate` → 写 `currentState` → `afterCommit`）与对外门面（`canDerive`/`deriveCandidateState`/`enumCommandCandidates`/`postureStay`/`isValidPosture` 委托，签名不变）；`CommandCandidate` 类型下沉 `models/CommandTypes.ets`；移除 CommandSystem 词集访问死方法（`layerIndexOf`/`postureWords`/`canReach`/`isTargetIn`）。**至此 `CommandSystem` 五聚簇（Persona/词表构建/数值引擎 LustCalculator/文本组合 CommandTextComposer/派生 CommandDeriver）全部拆出，`CommandSystem` 由 1363 行降至 426 行**。待真人编译/真机验证。

> ⚠️ **旅客自动化 TravelerAutomationManager 拆三件 + A5 部分落地**：将 `TravelerAutomationManager` 拆为三件——**`TravelerPreferencePicker`**（偏好加权/挑选/性格职业映射）、**`TravelerResponseResolver`**（配合拒绝判定/坚持规则）、**`TravelerRefusalTracker`**（拒绝统计/提前结束）；原 `TravelerAutomationManager.ets` 保留为组合门面（持有三件并转发，DateSessionManager/GameRelax import 与调用零改动）；`TravelerResponseDecision` 迁 `models/TravelerAutomation` 并重导出。**A5 状态私有化**：`TameDataManager.currentCommand` 改 `copy-on-read`（`CommandSystem.copyCurrentCommand()` 返回结构化副本，外部不可经引用改写内部状态；写回仍走 getCurrentCommand/setCurrentCommand）；`afterCommit` 与 `CommandDeriver` 的告警改走 `utils/DebugLog.warnLog`（新增 `LOG_DETAIL_WARN` 开关，不再裸 `console.warn`）。待真人编译/真机验证。

> ⚠️ **旅客自动化代码复盘重构（[`REVIEW_TRAVELER_AUTOMATION.md`](../archive/REVIEW_TRAVELER_AUTOMATION.md) 意见，代码已改待编译/真机）**：按复盘意见逐项修正——**P1 正确性**：R1 initiator 穿透动作分支 + `handleEjac` 透传（修复旅客发起动作的器官方向反转）；R2 `applyPlayerDualReach` 冲突降级返回 `dualBase`（原为空操作）；R3 `isKnownTrait` 镜像 name/id 双查找（防 id 形态词条被误删）；R4 `setCurrentCommand` 增 `bypassValidation` 轻量守卫 + `applySharedPosture` 显式放行（防非法体位+段导致面板置灰）；R5 `clause` 空头不再泄漏 result。**P2 结构债**：S2 动作系数从 `__action_*__` 魔法键改为 `TravelerPreference.actionWeights` 显式字段；S4 动作类型不再依赖 `categoryIndex` 下标、改从 `segments[0].action` 取；S3 收敛多处重复——拒绝惩罚统一为 `DateSessionManager.applyRefusalPenalty`（3 处）、`CommandSystem.stateLabel` 单一真源、`postureStay`/`isValidPosture` 收敛至 CommandSystem 单一真源、`beginTravelerTurn`/`beginTravelerTurnDual` 枚举加权挑选收敛为 `pickFromCandidates`、`buildTravelerPrompt`/`layerIndexOf` 收敛；S1 起始——`PersonaProvider`/`LustProfileProvider`/`emptyTraitSource` 拆至 `managers/PersonaProvider.ets`，`buildVocabulary`+`StringListDict`/`ReachabilityTable`/`CommandVocabulary` 拆至 `managers/CommandVocabulary.ets`（为后续聚簇拆分奠基）。**P3 架构合规**：A1 `utils/TextPolisher` 的 reason→中文映射迁 `configs/RefusalTexts.ets`（且 `DateSessionManager.reasonName` 收敛到 `refusalReasonText` 单一真源，修复 `state_exhausted`「精力低下/体力不支」口径不一致）；A2 部分（`confirmPlayerInvite` 判定经 `TravelerAutomationManager.resolveTravelerResponse`）；A4 `GameMain.onConfirm` 只 seed 展示 @State、不再把未执行预览句 push 进 `textList` 历史；A6 `enumCommandCandidates` 注释订正（旅客指令生成单点收敛于 `beginTravelerTurnDual`）；A7 `ScenarioInteractionArea` 三个 `@Link`→`@Prop`。**P4 Medium**：M1 `derivePostureState` 弃段显式注释；M3 `oppositePosture` 支持 A到B 转换态；M4 `dualReachableParts` 白名单亲吻/爱抚；M6 `pickWeighted` 增形状/有限性校验；M7 `CommandRouter` 编解码场景进局指令（去手拆 router 参数 + 删 `presetKey` 死参数）；M8 `refreshTurnState` 收敛为纯快照渲染（删死代码 `beginTravelerTurn()` 调用与会失步的 else 分支，由 `applySnapshot` 单一入口驱动）；M9 `GameRelax` 抽 `armPickupTimer()`；M10 移除写一读零的 `energySettleCount` 死状态。（M2 已核实无需改）。**M5**：`stripYou` 空操作已注释化（{origin} 化库下为防御性兜底）；主体首现代入语义已在 `DUAL_ACTOR_COMMAND` §11–§14 由真人核验口径 A，不改行为。**Low**：删死类型 `TravelerCandidate`、`GameMain` 用 `isPlayerTurn` 判旅客回合、射精小说导出抽 `onEjacTriggered` 独立回调 + `.catch`、`reasonName` 收敛、`countChar` 简化为 `split().length-1`、`CommandSystem` 魔法串收敛（新增 `TO_MARK`/`WITHDRAW`/`EJACULATE`/`ACTIVE_MARK`/`SEX_CAT`，`亲吻/爱抚` 比较改用 `KISS/STROKE`）、`GameRelax` 场景名迁 `configs/ScenePresets.SCENE_BAR_NAME`、`CommandSystem.afterCommit` 状态更新日志改走门控 `numericLog`。剩余项（S1 巨文件拆分、A2 `openScene` 全重路由、A4/A5、M5、双类型统一等）留待后续轮次。**编译/真机验证由真人执行**，依据各条目 `✅ 已修` 标注回归。

> ⚠️ **旅客自动化复盘重构·本轮收尾（代码已改待编译/真机）**：按 [`REVIEW_TRAVELER_AUTOMATION.md`](../archive/REVIEW_TRAVELER_AUTOMATION.md) 补齐剩余可独立落地项——**① S3 `GameRelax.presetLabel` 收敛**：随双类型统一，`GameRelax` aboutToAppear 异步接线 `TameDataManager` 实例（`Runtime.contextOf` 取宿主 Context），`presetLabel` 委托 `TameDataManager.stateLabel` 单一真源（实例未就绪时保持等价兜底输出），与 `GameMain.sceneLabel`/`DateSessionManager.stateLabel` 三处 label 重复全部消除；**② Low `selectTraveler` 副作用收敛**：选中仅设页内 `selected`，删冗余 `gameStateManager.setCurrentCharacter`（与 `refreshTravelers` 只设 `selected` 口径一致；currentCharacter 实际写入收敛在进局前 `confirmPlayerInvite` 配合 / `acceptPickup` 两处）。**剩余大项 `DateSessionManager` 拆分（1135 行）与 `GameMain.handleCommandExecute` 双句渲染折叠至 `session.runPlayerRound`、页内文案细项**均与局内会话/回合状态强耦合，需真人编译 + 真机回归确认后推进。

> ✅ **旅客体位主动/被动口径修正（两处，`DateSessionManager`，真机日志复现后修）**：
> ① **共享体位回写取对偶**（`applySharedPosture`）：旅客选「火车便当（主动）」后被配合时，原把该**主动**体位直接写回为玩家共享基准 → 玩家下一次派生从主动体位续，其文本用该主动体位键渲染（origin=你）错叙「你主动抱住/插入」，与数值侧（旅客持主动位、玩家被动）相反（真机日志：玩家共享体位=火车便当（主动）而非被动）。已改为 `oppositePosture(dest)` 把玩家共享体位设为**被动**（§3.1 配合侧自动取对偶），玩家文本/派生即以被动接受者叙事。
> ② **严格交替路径补 initiator**（`acceptAsPlayer`）：`executeCommand(this.travelerState)` 缺省 `initiator='player'`，会把旅客发起的体位按「玩家主动」结算（`resolveLustBody`/`resolveEnergyOrgan` 主动/被动器官分配判反）。已改为 `executeCommand(this.travelerState, 'partner')`，与双指令拍2 分支 `executeCommand(bState, 'partner')` 对齐。两处均已编译通过，待真机验证。

**演进原则**：
- 每步小步、可构建、行为可控。
- 「推进一个系统」= 让占位变成真实逻辑，而非只调占位数值。
- 每个未来系统接入时，优先替换其对应 `GameConfig` 占位常量，并在 `§0` 表中登记移除。

---

*维护提示：每当有占位系统开始实现、或有占位数值被替换真实逻辑时，请同步更新本表（§0、§1.2），保持文档与代码一致。*
