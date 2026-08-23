# 解耦合与重构架构（Decoupling Roadmap)

> 目标：让「页面 pages / 组件 components / 管理层 managers / 模型 models / 配置 configs」
> 各司其职、依赖方向单向清晰，消除 UI↔引擎、引擎↔配置 的多向环耦合。
> 本文档是渐进式重构的路标：每步小步、可构建、行为零变化。
> 状态标记：`☐ 待做` · `◐ 进行中` · `✅ 已完成`。

---

## 0. 分层职责（目标态）

| 层 | 目录 | 职责 | 允许依赖 |
|---|---|---|---|
| **页面** | `ets/pages` | 编排（拿模型、调 Manager、刷 @State、路由）；存档页只做领域视图的「取数→调 SaveManager.buildPlayerViews→刷 @State→渲染 SavePlayerZone」 | models, managers, components |
| **组件** | `ets/components` | 纯展示 / 纯交互输入，通过 props + 回调进退；如 `SavePlayerZone`（存档分区）、`SaveNote`（备注）——不 import 任何 manager/单例，数据类型只读 | models(只读), 不做业务单例 |
| **管理** | `ets/managers` | 领域业务、数据门面、结算编排；如 `SaveManager` 除持久化外，还导出领域视图类型 `PlayerSaveView` 并承担 `buildPlayerViews` / 归属可写判定 | models, configs, utils |
| **模型** | `ets/models` | 纯领域类型与领域实体（只读状态） | 仅类型自身 / 无业务依赖 |
| **配置** | `ets/configs` | 纯数值/定义常量 | 仅 models 类型（尽量避免） |
| **工具** | `ets/utils` | 跨层通用工具（无领域知识） | 系统能力 |

**依赖方向铁律**：`pages → components/managers`；`managers → models/configs/utils`；
`components` **不依赖** managers 的运行期单例（一律经回调上抛）；仅可**只读引用** manager 导出的领域类型（如 `PlayerSaveView`）。禁止 `models/configs` 反向依赖上层。

---

## 1. 现状耦合清单（已鉴定的问题点）

| # | 问题 | 危害 | 涉及文件 |
|---|---|---|---|
| C1 | `CommandPanel`(UI) 直接持 `TameDataManager`/`BattleEngine`/`Character` 单例并跑结算 | 组件与引擎强耦合，组件不可复用/不可测（B1 已把结算上移至 GameMain；组件现只为拼单/置灰持有 TameDataManager 查询门面，已不再指引擎结算） | `CommandPanel` |
| C2 | `CommandSystem`、`BattleEngine` 直接 `import configs/TraitConfig`；`TraitConfig` 反向 import `models/Character` | 引擎↔配置↔模型多向环（Config→Model 环已由 A2a 解除；引擎仍依赖 config 的聚合入口待 C1 处理） | `CommandSystem`,`BattleEngine`,`TraitConfig` |
| C3 | `GameMain` 单页 import 6 个业务/配置模块 + 内联文件写入 | 编排与副作用混在页面（已由 B2 收敛：副作用→NovelExporter，查找→GameStateManager.resolveDateCharacter；GameMain 现聚焦编排） | `GameMain` |
| C4 | 全局单例(`GameStateManager` 等)被各页直接 new，无注入边界 | 改实现/测试要动所有调用点；对象引用共享 | 各 pages |
| C5 | `TameDataManager` 同时是数据门面 + CommandSystem 代理 | 职责混淆（已由 A2b 拆分：加载→GameDataLoader，代理→TameDataManager） | `TameDataManager` |
| C6 | `configs/TraitConfig` 承担过量业务（清理、聚合），超出「配置」范畴 | config 层语义不清 | `TraitConfig` |
| C7 | 持久化样板在 `SaveManager`/`TraitDefinitionManager` 重复 | 重复代码、底座不统一 | 两 Manager |

---

## 2. 分阶段执行计划

### A 档：低风险快速整理（✅ 部分完成）
- [x] **A1 持久化抽象**：新增 `utils/DataStore.ets`(JsonStore)，`SaveManager`/`TraitDefinitionManager` 改用共享底座。
- [x] **A2a 词条业务迁出 configs**：聚合(`sumTraits`/`sumTraitsDetailed`)与清理(`cleanTraits`/`cleanCharacterTraits`)自 `configs/TraitConfig` 迁至 `managers/TraitResolver`；`configs/TraitConfig` 变为纯数据叶节点（零 import），同时切断 Config→Model 依赖。
- [x] **A2b 拆分 TameDataManager**：数据加载(`rawfile→CommandSystemContext`)迁至 `managers/GameDataLoader`；`TameDataManager` 变为纯 `CommandSystem` 门面（对外 API 不变）。
- [x] **A3 依赖入口收敛**：新增 `utils/Runtime.ets`(contextOf)，收敛 7 文件 14 处 `getHostContext()+getInstance` 样板；`Context` 获取平台细节集中一处。

### B 档：UI 与逻辑分离
- [x] **B1 CommandPanel 瘦身**：数值结算（buildProfile/calculateLust/Energy）自组件迁至 `GameMain.handleCommandExecute`；组件改为纯 UI 输入（只上报 `onExecuteCommand(cmd)` + `onConfirm` 文本），移除 `BattleEngine`/`LustProfile` 依赖及 4 个 gain 回调。
- [x] **B2 GameMain 编排收敛**：内联 `writeToTxt` 副作用抽到 `utils/NovelExporter`；角色查找回退链收敛到 `GameStateManager.resolveDateCharacter`（注入 CharacterManager 查询）。

### C 档：引擎与词条解耦（结构性重点）
- [x] **C1 聚合依赖归属确认**：A2a 已让引擎依赖从 `configs/TraitConfig` 迁至 `managers/TraitResolver`（合法 manager→manager 分层）；`CommandSystem`/`BattleEngine` 不再触碰 config。后续如需进一步纯化可用 Persona 注入聚合结果，但当前分层已无违规。
- [x] **C2 断 Config↔Model 环**：`configs/TraitConfig` 已不再依赖 `models/Character`（零 import 纯数据叶节点）。

### D 档：全局状态与数据层
- [x] **D1 持久化统一**（并入 A1，JsonStore）。
- [x] **D2 全局单例收敛（分层归位）**：会话状态服务自 `models/GameState.ets` 迁至 `managers/GameStateManager.ets`；`models` 层仅留纯类型(`GameState`/枚举)，所有运行期可变状态归位 managers，9 处页面 import 同步更新（机械、grep 可核）。
- [x] **D3 存档深拷贝**：`SaveManager.saveSlot` 写前经 `CharacterManager.deepCopyCharacter` 生成 `player/dateList` 快照；`CharacterManager` 抽出共享 `copyCharacter(src, idSuffix)`（`cloneCharacter` 行为不变）。

### E 档：约会会话与组件彻底解耦（本次新增）
- [x] **E1 新增 `DateSessionManager`**（`managers/DateSessionManager.ets`）：约会会话管理器。
  - 持有约会对象 + 玩家工作副本，统一 `executeCommand(state)` 完成双主体结算编排。
  - 管理射精冷却、体力耗尽检测。
  - 暴露 `DateSessionSnapshot` 状态快照，GameMain 只需「调一次、拿快照、刷 @State」。
  - 不 import 任何 UI 组件/页面，依赖方向仅 managers/models/configs/utils。
- [x] **E2 CommandPanel 彻底解耦**（方案C）：
  - 移除 `TameDataManager` / `Runtime` 的直接 import 与 `getInstance`。
  - 数据（`categoryList` / `categoryParts` / `optionPartsData` / `ejacCools` / `character`）全部由父级通过 @Prop 注入。
  - 操作（`onExecuteCommand` / `onCanDerive` / `onOrganizeLanguage` / `onChange` / `onConfirm`）全部经回调上抛。
  - 完全满足 ARCHITECTURE.md「组件不依赖 managers」铁律。
- [x] **E3 GameMain 瘦身**：
  - 移除直接 import：`BattleEngine`、`TameDataManager`、`GameStateManager`、`TraitDefinitionManager`、`EJAC_COOL_DURATION`。
  - 双主体结算/冷却/射精业务全部收敛到 `DateSessionManager`。
  - 页面职责回归「拿 session 快照 → 刷 @State → 展示 UI」。
  - `applySnapshot(snapshot)` 单一入口刷新全部状态条。
  - CommandPanel 数据经页面注入、操作经页面转交 session 处理。

### G 档：指令系统结构化真源（`20260821.1.029`）
- [x] **G1 结构化 `CommandState` 为唯一真源**：`CommandSystem` 以 `currentState`（`kind: none | normal | withdraw | ejaculate` + `posture` + `segments[]`）与 `sustainPosture` 承载派生 / 校验 / 数值状态，替代字符串 `instantCommand` / `sustainCommand`；字符串仅在文本查键 / 日志时经 `renderState()` 瞬时生成，消除「序列化 ↔ 反序列化」往返。
- [x] **G2 指令/数值接口一步到位改 `CommandState`**：`CommandSystem` / `TameDataManager` / `DateSessionManager` 的指令/数值接口（`executeCommand` / `calculateLustValueFor` / `calculateEnergyValueFor` / `staminaCostByPosture` / `ejacStaminaCostFor` / `isPostureCommand` / `parseLustInfo` 等）统一直接消费结构化状态；`DateSessionManager.lastState` 取代 `lastCommand`。
  - 影响文件：`CommandSystem.ets`、`TameDataManager.ets`、`DateSessionManager.ets`、`GameMain.ets`。
  - 理解文档：指令数值（乘区公式 / 双主体结算 / 词条注入 / 占位辨析）见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)；文本系统（指令空间硬约束 / 文本库 / 组合规划）见 [`TEXT_SYSTEM.md`](TEXT_SYSTEM.md)。

---

## 3. 每步原则（验收标准）

1. 一次只动一个关注点，保持其余不动。
2. 改动后**可构建、行为零变化**（可用 `git diff` 核对仅目标文件变化）。
3. UI 层不再持有「可执行结算逻辑」的单例引用。
4. `models` 层**零业务 import**；`configs` 层只留纯常量。
5. 每完成一项，把本节对应 `[x]` 勾除，并在 [`PROJECT_STATUS.md`](PROJECT_STATUS.md) 进度快照中同步登记。

> **当前状态**：A/B/C/D 全部完成。`models` 层仅剩指向 `./Character` 的纯类型 import；`configs` 层零 import。分层已达标（见 §0 铁律）。E/F/G 档已完成（G 档 = 指令系统结构化真源）。后续可选深化：进一步接口化/依赖注入容器。
>
> **F 档：存档页解耦合 SaveSlotSelect（✅ 完成，见 [`../archive/REFACTOR_SAVE_SLOT_SELECT.md`](../archive/REFACTOR_SAVE_SLOT_SELECT.md)）**
> - F1 存档领域视图下沉：`PlayerSaveView` 类型 + `buildPlayerViews` 移入 `SaveManager`；归属/可写判定 `isCurrentPlayerOwner`/`canSaveInto` 以 `playerId` 入参进 manager（不碰 UI 单例），消除页内 `playerIdOf`/`refreshViews` 领域重复。
> - F2 存档 UI 抽组件：新增 `components/SavePlayerZone`（分区标题 + 展开收起 + 4 格卡片），全经 props+回调上抛，**不 import 任何 manager 单例**；`SaveNote` 复用不变。
> - 页面 `SaveSlotSelect` 收敛为「init → getSlots → buildPlayerViews → 刷 @State → 渲染 SavePlayerZone + 回调转发」纯编排；仅 `loadSlot`/`doStore` 触 manager。

---

## 4. 相关文档
- 进度与占位辨析（唯一真源）：[`PROJECT_STATUS.md`](PROJECT_STATUS.md)
- 项目总览（入口/导航）：[`../README.md`](../README.md)
- 存档页解耦合方案（历史方案）：[`../archive/REFACTOR_SAVE_SLOT_SELECT.md`](../archive/REFACTOR_SAVE_SLOT_SELECT.md)
- 数值/指令系统理解：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)
- 词条系统（数值注入/功能/UI/待办唯一源）：[`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md)；词条库数据真源：[`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)
- 删除词条功能（历史实现流水账，已归档）：[`../archive/TRAIT_DELETE_FEATURE.md`](../archive/TRAIT_DELETE_FEATURE.md)
- 词条展示/编辑/挂载 v2 交互流（历史设计论证，已归档）：[`../archive/TRAIT_VIEW_REFACTOR.md`](../archive/TRAIT_VIEW_REFACTOR.md)
- 文本系统理解与规划：[`TEXT_SYSTEM.md`](TEXT_SYSTEM.md)
- 文本库结构化 Schema（方案二）：当前结论已并入 [`TEXT_SYSTEM.md`](TEXT_SYSTEM.md) §4；原始稿已归档 [`../archive/REFACTOR_TEXT_SCHEMA.md`](../archive/REFACTOR_TEXT_SCHEMA.md)
- 文本库适配层（方案一，历史归档）：[`../archive/REFACTOR_TEXT_ADAPTER.md`](../archive/REFACTOR_TEXT_ADAPTER.md)

---

## 5. 架构自身待办与维护

**当前状态**：A/B/C/D/E/F/G 全部完成，分层达标（见 §0 铁律）。架构待办主要是「进一步深化」，不阻塞功能开发：

| 待办 | 说明 | 归属 |
|---|---|---|
| **接口化 / 依赖注入容器** | 消除页面 `new 单例`，注入边界统一，进一步可测（含 `SaveManager` IoC） | 架构层 |
| **各系统后续深化** | `@Observed` 替换 `reloadTick`、`doStore` 快照组装下沉等，属各系统文档待办 | 见 [`archive/REFACTOR_SAVE_SLOT_SELECT.md`](../archive/REFACTOR_SAVE_SLOT_SELECT.md) §8、[`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4 |

> 维护铁律：任何「页面新增 import manager 单例」「configs/models 反向 import 上层」都是架构违规，须先读本文档 §0。每次重构小步、可构建、行为零变化。
