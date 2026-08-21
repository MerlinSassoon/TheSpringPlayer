# StringPlayer（弦之弹奏者 · The String Player）

一款基于 **HarmonyOS（OpenHarmony / ArkTS · ArkUI）** 开发的成人向互动约会游戏。核心是「指令 + 数值」引擎：玩家扮演弹奏者，以可派生指令与**异界旅客（约会对象）**展开性爱互动，并同步管理玩家与约会对象**双主体的独立数值链路**。

> 灵感来源：`高维俯视者途径（爱潜水的乌贼）` 与 `eraQueenA+ 楼兰汉化版`。

---

## 一、项目目标

| 维度 | 内容 |
|---|---|
| **形式** | HarmonyOS 手机应用（`deviceTypes: ["phone"]`），ArkTS + ArkUI 声明式 UI |
| **玩法核心** | 指令串驱动的性爱互动：每条指令 = 体位 + 动作段（亲吻/爱抚），经**派生 / 校验 / 数值结算 / 文本渲染**闭环 |
| **数值追求** | 玩家与约会对象**双主体独立数值**：欢愉值 / 精力值 / 体力值 三状态条各自结算，性器官敏感度差异决定实际感受 |
| **世界观** | 玩家为「弦之弹奏者」，约会对象为被捕获的「异界旅客」，通过大厅横滑轮盘管理与进行约会 |
| **开发原则** | 小步、可构建、行为可控；每一项推进都是「让占位系统变成真实逻辑」，而非仅调整占位数值 |

所有占位魔法数值及归属辨析见 [`docs/PROJECT_STATUS.md`](PROJECT_STATUS.md)。

---

## 二、当前进度快照（版本 `20260821.1.033`）

### 2.1 已实现的真实机制

- **指令系统**（`CommandSystem.ets`）**✅ 已重构为「结构化真源」（`20260821.1.029`）**，文本定位与组合（B 阶段）完成于 `20260821.1.031`
  - **结构化 `CommandState` 为唯一真源**：`currentState`（`kind: none | normal | withdraw | ejaculate` + 体位 + 动作段）承载派生 / 校验 / 数值状态，替代原字符串 `instantCommand`；`sustainPosture` 替代 `sustainCommand`。字符串仅在文本查键 / 日志时经 `renderState()` 瞬时生成，无「序列化 ↔ 反序列化」往返。
  - **接口一步到位改 `CommandState`**：`executeCommand` / `parseLustInfo` / `calculateLustValueFor` / `calculateEnergyValueFor` / `staminaCostByPosture` / `ejacStaminaCostFor` / `isPostureCommand` 等均直接消费结构化状态。
  - 体位转换、亲吻/爱抚动作段组合（最多两段）、可达性校验、部位唯一性（`deriveActionState` / `derivePostureState` / `candidateLegal` / `canDerive`）。
  - 文本生成（`organizeLanguage`：**B 阶段**改结构化定位器 `lookupScenario` + 级联组合——整串精写→单段→双段(口/手双轨连接模板池 `configs/TextTemplates`)→**纯体位/转换整串直取**→通用降级句，**永不空屏**；withdraw 取 end，ejaculate 射精句，none 开场句 + `{target}` 占位替换；转换态落点规约 `postureStay` 见 `NUMERIC_SYSTEM.md` §2.4.1）。
  - **专项理解文档**：指令数值（乘区公式 / 双主体 / 词条注入 / 占位辨析）→ [`docs/NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)；指令空间硬约束 / 文本库 / 组合规划 → [`docs/TEXT_SYSTEM.md`](TEXT_SYSTEM.md)；**文本库适配层（方案一）** → [`docs/REFACTOR_TEXT_ADAPTER.md`](REFACTOR_TEXT_ADAPTER.md)。
- **文本库适配层（方案一）**（`utils/TextLibrary.ets`）**✅ 已实现并验证成功**（`20260821.1.033`）：
  - 把散落在 `CommandSystem` 的裸 `scenarioInteraction[key]` 拼键查表收敛为**唯一键规约 + 纯字符串键级查表**适配层（`TextLibrary`：`segmentKey` / `combineSegments` / `combinePostureActions` / `actionCandidates` / `getStart` / `getHoldingRandom` / `getEndRaw` / `has` / `partParagraph` / `endParagraph`）。
  - **键规约集中**：`你` / `并` / `到` / 体位标记由 TextLibrary 唯一持有；`renderState` / `getStartParagraph` / `getHoldingParagraph` / `getEndParagraph` / `posturePartOf` / `lookupSegment` / `lookupScenario` 全部改走适配层。
  - **纯适配、只读、无单例、不 import manager**（行为零变化；为方案二「结构化寻址」预留唯一替换入口，详见 `REFACTOR_TEXT_ADAPTER.md`）。
- **双主体数值结算**（`CommandSystem`）
  - 约会对象（partner）与玩家（player）各有独立的 `LustProfile`，各自解析性器官敏感度。
  - 欢愉值 = `lustBase × cmdTerm × bodyTerm × multiTerm`；精力值 / 射精体力有独立公式。
- **词条系统**（`TraitConfig.ets` · `LustProfile.traits`）**✅ 已上线**
  - 词条不再只是标签：每个词条声明它对数值各维度的影响，经 `sumTraits()` 聚合。
  - **解耦**：人物系统（`LustProfile`）只持有词条**名称** `traits`，不固化聚合结果；结算时由 `PersonaProvider` 按当前词条工作注册表即时索要数值，定义编辑/新建即时生效。
  - **结算缓存**：`buildProfile` 每次结算按键按当前定义算一次聚合填入 `LustProfile.traitGains`（瞬时缓存，非固化），本结算内复用 → 「一次结算 = 每方一次聚合」。
  - **来源回显**：`sumTraitsDetailed` 聚合各维度「来源词条名」`TraitSource`；数值结算日志标注每个增伤来自哪些词条。
  - **非法词条清理**：`TraitEditor` 页「清理非法词条」全局扫描内存与存档，移除旧词条名并同步两份 traits。
  - **局内解析兜底**：`GameMain` 约会对象解析改为内存表 → 当前约会对象 → dateList 依次回退，修复存档角色进局内被默认替换的问题。
  - 效果维度：亲吻增伤 / 爱抚增伤 / 体位增伤（按 10 体位）/ 身体增伤（按 20 部位）/ 精力增伤（独立乘区）/ 体位行动扣体 / 射精扣体；无词条 = 0 增量。
  - 词条上限 `MAX_TRAIT_COUNT = 6`；创建页勾选拦截、选项表驱动自 `TraitConfig`。
  - 精力公式新增独立乘区 `(1 + energyBonus)`；体位/射精扣体改由 per-trait 推导。
- **结算引擎抽象**（`BattleEngine.ets` · 纯函数层）
  - `settleLustBar` / `settleEnergy` / `settleStamina` / `settleCooldown` / `buildProfile`，无状态、可单测。
- **局内状态封闭**（`CharacterManager.cloneCharacter`）
  - 局内结算写「工作副本」，离开即丢弃，不污染主角对象。
- **射精冷却**：`ejacCools` + `EJAC_COOL_DURATION`，冷却期屏蔽体位指令。
- **三状态条 UI**：`StatusBar` / `HpBars` 欢愉 / 精力 / 体力独立进度条（约会对象 + 玩家双条）。
- **大厅 Hub + 横滑轮盘**：`GameHub` + `PortraitCarousel`（对象列表 + 尾部创建槽）、四入口导航。
- **角色双模式创建**：`CharacterCreate` 的 `mode = player | date`；性格 / 职业 / 词条（含自定义词条）三网格折叠选择。
- **体力耗尽退出局内**：`GameMain.checkStaminaExit`。
- **存档系统**（`SaveManager` / `SaveSlot`）**✅ 已上线**
  - 基于 Preferences + JSON 序列化的进度存档（一玩家多进度）；新增**内存权威缓存**，覆盖/删除后本页即时刷新，无需退出重进。
  - **固定 3 角色槽 × 每槽 4 存档格**：`playerSlot` 定槽、`cellIndex` 定格位；创建即定死、覆盖沿用、删除留空洞、不等重排，支持「12空4」「空空3空」稀疏固定布局。
  - 认领规则：空角色槽对任意角色开放可认领，认领后整槽归该角色（含其空格，他人不可写）；有主槽仅归属角色可写，跨角色覆盖由 SaveManager 兜底 + UI 置灰；一角色可认领多个空槽（最多 3）。容量：每角色槽 ≤4 格、不同角色总数 ≤3。
  - 存档内容 = 玩家快照 + 约会对象列表快照；预留时间 / 运势接口字段。
  - 创建玩家自动建立初始进度；提供「存档选择（按玩家区展开折叠、载入/删除）」与「新建进度表单」。

### 2.2 占位系统（仅有骨架 / 占位数值）

| 系统 | 位置 | 现状 |
|---|---|---|
| **人物成长（情欲专精）** | `upgradeLustLevel` | 方法存在但无触发点 |
| **玩家系统** | `PlayerPanel`、玩家结算 | 玩家与约会对象同构，无专属职业/词条/成长 |
| **战斗 / 休闲** | `GameBattle` / `GameRelax` | 纯占位页 |
| **时间系统** | `GameHub` 顶部卡片 | Day/时段仅可点、不推进 |
| **Buff / 运势** | `GameHub` 顶部卡片 | 纯占位 |
| **设置系统** | `Index` / `PlayerPanel` / `GameState` 枚举 | 难度、文本速度等有 UI/枚举但未接入逻辑 |
| **精力/体力规则** | `GameConfig` | 仅上限与扣减，无回复/消耗闭环 |

---

## 三、功能模块梳理

### 3.1 页面路由（`entry/src/main/resources/base/profile/main_pages.json`）

| 页面 | 文件 | 职责 |
|---|---|---|
| 主菜单 | `pages/Index.ets` | 标题 / 开始新游戏 / 继续游戏 / 创建玩家 / 设置 / 制作人员；拦截返回键退出确认 |
| 角色创建 | `pages/CharacterCreate.ets` | 双模式（玩家 / 约会对象），性格职业词条网格折叠 + 自定义词条；创建玩家自动建初始进度 |
| 游戏大厅 | `pages/GameHub.ets` | 时间卡片 + 运势占位卡片、横滑轮盘对象列表 + 创建槽、四入口导航（约会/战斗/休闲/玩家） |
| 约会主界面 | `pages/GameMain.ets` | 指令面板 + 场景文本 + 双三状态条 + 双主体结算；射精冷却；体力耗尽退出 |
| 玩家 / 旅客面板 | `pages/PlayerPanel.ets` | 仿个人页风格，展示姓名/三状态条/性格/职业/词条；含编辑词条 + 存档入口与设置栏（仅玩家面板） |
| 挂载词条 | `pages/TraitMount.ets` | 把已定义词条挂载/卸载到玩家（上限 6），写回 `traits` 与 `lustProfile.traits`，同步存档 |
| 编辑词条 | `pages/TraitEditor.ets` | 编辑词条的全部分值与维度（亲吻/爱抚/体位 10/身体 20/精力/体位扣体/射精扣体），支持新建词条，运行时写入覆盖层持久 |
| 存档选择/新建 | `pages/SaveSlotSelect.ets` | 读档/存档整合页：底部两按钮切换；固定 3 玩家槽 × 每槽 4 数据档（展开/收起）；读档载入进 Hub，存档可就地编辑备注并覆盖/新建；容量每位玩家 ≤4 档、全玩家 ≤3。领域视图/可写判定下沉 `SaveManager`，UI 抽为 `SavePlayerZone` 组件 |
| 战斗占位 | `pages/GameBattle.ets` | 「战斗系统（开发中）」占位页 |
| 休闲占位 | `pages/GameRelax.ets` | 「休闲系统（开发中）」占位页 |

### 3.2 管理层（`managers/` · 业务逻辑）

| 模块 | 职责 |
|---|---|
| `CharacterManager` | 人物模板注册、创建实例、深拷贝（局内副本/存档快照）、情欲专精升级、三状态条更新 |
| `CommandSystem` | 指令 + 数值合一的引擎：词集构建、派生状态机、文本生成、双主体数值公式 |
| `GameDataLoader` | 游戏数据加载器：从 rawfile 读取/解析 JSON，组装 `CommandSystemContext` |
| `TameDataManager` | 指令/数值门面：持有 `CommandSystem`，向上层暴露统一接口；`currentCommand: CommandState` / `sustainPosture` 取代字符串 `instantCommand` / `sustainCommand`（数据加载已分离到 `GameDataLoader`） |
| `BattleEngine` | 纯结算引擎：欢愉 / 精力 / 体力 / 冷却 / 快照构造，无 UI、无状态 |
| `DateSessionManager` | 约会会话管理器：持有双主体工作副本，统一 `executeCommand` 结算编排，暴露状态快照 |
| `SaveManager` | 存档读 / 写 / 删（Preferences + JSON）；`getInstance(context)` 惰性初始化；并导出 `PlayerSaveView` 领域视图类型与 `buildPlayerViews`/`isCurrentPlayerOwner`/`canSaveInto`（领域视图投影 + 归属/可写规则） |
| `GameStateManager` | 会话状态管理（单例）：维护 player / currentCharacter / dateList / gamePhase；与 `models/GameState` 纯类型分离 |
| `TraitResolver` | 词条领域业务（纯函数）：`sumTraits` / `sumTraitsDetailed` 聚合、`cleanTraits` / `cleanCharacterTraits` 清理 |
| `TraitDefinitionManager` | 词条定义覆盖管理（单例）：用户运行时编辑/新建的词条持久化 + 合并工作注册表 |

### 3.3 领域模型（`models/`）

| 模块 | 内容 |
|---|---|
| `Character.ets` | `CharacterTemplate` / `CharacterInstance` / `LustProfile` / `BodySensitivity` / `VitalStats` / `TraitGains` / `TraitSource`（欢愉/精力/体力） |
| `GameState.ets` | 纯类型：`GameState` 接口 + `GamePhase` 枚举；预留 `DifficultyLevel` / `TextSpeed` 枚举（不承载可执行状态逻辑） |
| `SaveSlot.ets` | 进度存档模型 + 预留 `TimeSaveData` / `BuffSaveData` |

### 3.4 配置与资源

- `configs/GameConfig.ets`：集中数值配置（射精冷却、专精基础值、默认三状态条上限、20 部位默认敏感度、词条上限等）。
- `configs/TraitConfig.ets`：词条系统「纯数据层」—— `TraitDef` schema、默认词条定义表（静态基线）、工作注册表、10 体位名 / 20 部位名常量；聚合与清理业务已迁至 `managers/TraitResolver.ets`，本文件保持零 import 纯数据叶节点。
- `utils/DataStore.ets`：通用轻量持久化辅助（封装 HarmonyOS Preferences），`SaveManager` / `TraitDefinitionManager` 共享底座。
- `utils/NovelExporter.ets`：对局文本导出工具（写文件副作用抽离）。
- `utils/Runtime.ets`：运行时环境工具（统一「UI 上下文 → 宿主 Context」获取）。
- `utils/AppExit.ets`：系统返回键拦截 + 退出确认。
- `utils/TextLibrary.ets`：文本库适配层（方案一）—— 唯一键规约（`你`/`并`/`到`/体位标记）+ 纯字符串键级查表（`getStart`/`getHoldingRandom`/`getEndRaw`/`has` 等），收敛 `CommandSystem` 散落的 `scenarioInteraction[key]` 拼键，行为零变化。详见 `docs/REFACTOR_TEXT_ADAPTER.md`。
- `resources/rawfile/`：游戏数据 JSON
  - `option_parts.json`：各体位下亲吻层 / 爱抚层目标词集（最大，约 9.7 KB）。
  - `reachability.json`：亲吻/爱抚共用可达表，约束「X到Y」延伸。
  - `category_config.json`：`categoryList = [亲吻, 爱抚, 操干]` 与各层分类。
  - `lust_stats.json`：类别倍率 / 体位倍率 / 停止倍率。
  - `scenarios_interaction.json`：场景文本库（约 290 KB，字库最大）。
- `tools/`：`gen_legal_commands.py` 根据数据文件枚举全部合法指令，输出到 `legal_commands.txt`。
- `components/gameMainComponents/`：`StatusBar`、`HpBars`、`ScenarioInteractionArea`、`CommandPanel`、`CategoryWheel`、`PortraitCarousel`（`CurrentCommandArea` 为 `GameMain` 页内私有 builder，非独立组件文件）。
- `components/`：`SavePlayerZone`（存档玩家分区：标题/展开收起/数据格卡片，纯 props+回调）、`SaveNote`（备注展示/编辑，纯 props+回调）。

---

## 四、数据流（约定）

```
CommandPanel 拼单
   → 回调 GameMain
   → GameMain 经 TameDataManager.getCurrentCommand 生成结构化状态（currentState: CommandState）
   → DateSessionManager.executeCommand(currentState) 统一双主体结算编排
   → 拿到 DateSessionSnapshot → GameMain.applySnapshot 刷新 @State
   → StatusBar / 指令区 / 文本区展示
```

关键点：`CommandState` 是派生 / 校验 / 数值消费的唯一真源（`TameDataManager.currentCommand`）；`DateSessionManager` 组合 `CommandSystem` 走数值公式；`GameMain` 只负责「调一次、拿快照、刷 @State」。局内结算写 `cloneCharacter` 出的工作副本，避免污染全局主角对象。

---

## 五、架构分层

```
pages/         @Entry 页面（Index / CharacterCreate / GameHub / GameMain /
               GameBattle / GameRelax / PlayerPanel / SaveSlotSelect /
                TraitMount / TraitEditor）
components/     复用 UI 组件（gameMainComponents/*）
managers/       业务逻辑（CharacterManager / CommandSystem / TameDataManager /
                GameDataLoader / BattleEngine / DateSessionManager / SaveManager / GameStateManager /
                 TraitResolver / TraitDefinitionManager）
models/         领域模型纯类型（Character / GameState / SaveSlot）
configs/        纯数值/定义常量（GameConfig / TraitConfig）
utils/          跨层通用工具（DataStore / NovelExporter / Runtime / AppExit / TextLibrary）
resources/      资源与配置数据（rawfile JSON、media、element、profile）
tools/          指令合法性校验脚本（Python）
```

> 详细分层职责与依赖方向铁律见 [`docs/ARCHITECTURE.md`](ARCHITECTURE.md)。
> 文本库/指令组合/约束文件/生成工具的理解与文本优化规划见 [`docs/TEXT_SYSTEM.md`](TEXT_SYSTEM.md)。
> 指令数值系统（乘区公式/双主体结算/词条注入/占位辨析）的完整理解见 [`docs/NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)。

---

## 六、项目推进方向

> 详细占位辨析、演进原则与维护提示见 [`docs/PROJECT_STATUS.md`](PROJECT_STATUS.md)。以下按价值 / 依赖排序：

1. ✅ ~~**词条系统落地**~~ —— **已完成**：`traits` 经 `TraitConfig` 即时聚合（不固化），覆盖指令（亲吻/爱抚/体位）、身体（20 部位）、精力（独立乘区）、体位扣体、射精扣体；词条定义可运行时编辑/新建并持久。后续可扩充定义表词条、接入部位敏感度定制。
2. ✅ ~~**指令系统结构化真源**~~ —— **已完成（`20260821.1.029`）**：`CommandState` 作为唯一真源，派生 / 校验 / 数值 / 文本统一消费结构化状态；字符串仅 `renderState` 瞬时生成。理解见 [`docs/NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)。
3. ◐ **文本系统 B 阶段** —— **已编码完成并提交（`20260821.1.031`），待编译验证**（`docs/TEXT_SYSTEM.md` §B）：结构化定位器 + 复合段组合 + 永不空屏。B5-1~B5-7 均已实现：定位器(`lookupScenario`) → 降级句 → 单段/双段组合 → 连接模板池(`configs/TextTemplates`) → 清理；含纯体位/转换整串直取档。核心决策：按「口 / 手身体工具」双轨连接（**放弃动词提炼**）。**待 DevEco/hvigor 编译验证 + 运行期抽查**。
4. ✅ ~~**文本库适配层（方案一）**~~ —— **已完成并验证成功（`20260821.1.033`）**：收敛「程序拼键」为单一规约，新增 `utils/TextLibrary.ets`（唯一键规约 + 纯字符串键级查表），`CommandSystem` 文本查表全部改走适配层，行为零变化；**文本库暂不改、精写优先**。设计详见 `docs/REFACTOR_TEXT_ADAPTER.md`（后续方案二可在 TextLibrary 内替换）。
5. **情欲专精成长触发** —— 给 `upgradeLustLevel` 接上真实触发点，使「专精升级」成为可玩机制。
6. **精力 / 体力规则完善** —— 目前仅上限与扣减，需补回复、消耗与体力作为资源约束的闭环。
7. **设置系统生效** —— 把 `Index` / `GameState` 中的难度、文本速度、音效、音乐等从枚举 / UI 占位变为可用逻辑（含偏好持久化）。
8. **时间系统推进** —— `Day` / 时段真正随玩法变化，作为后续（如运势）系统的时间基座。
9. **玩家系统** —— 从「与约会对象同构」演进到独立玩家职业 / 词条 / 成长。
10. **战斗 / 休闲玩法** —— 从占位页落地为独立玩法系统。
11. **存档扩展** —— 接入 `SaveSlot.timeData` / `buffData`，把时间与运势纳入跨局持久。

**演进原则**：小步、可构建、行为可控；每接入一个未来系统，优先替换对应 `GameConfig` 占位常量，并在 `docs/PROJECT_STATUS.md` 的占位清单中同步登记移除。

---

## 七、构建与运行

- 目标平台：HarmonyOS（DevEco Studio / OpenHarmony SDK）。
- 工程为标准 Stage 模型 entry module：入口 `EntryAbility` → `pages/Index`。
- 单元测试框架：`@ohos/hypium` + `@ohos/hamock`（见 `oh-package.json5`，测试位于 `entry/src/test`）。
- 构建产物：`oh_modules`、`entry/.preview`（预览缓存）等为自动生成目录，勿手动编辑。

> 版本记录采用 `YYYYMMDD.1.NNN` 格式（日期 + 递增序号），由 git 提交注释维护，详见 `git log`。

---

*维护提示：每当有占位系统开始实现、或有占位数值被真实逻辑替换，请同步更新本文件「当前进度快照」与 [`docs/PROJECT_STATUS.md`](PROJECT_STATUS.md)，保持文档与代码一致。*
