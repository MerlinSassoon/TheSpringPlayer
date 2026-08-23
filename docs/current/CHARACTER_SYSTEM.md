# 人物系统：数据模型、管理层与 UI 定制（理解与汇总）

> 本文档固化对「人物系统」的完整理解，作为人物系统**唯一理解源**，供后续调参、扩展、人物玩法落地时直接引用，避免重复拆解。
> 状态标记：`☐ 待做` · `◐ 进行中` · `✅ 已完成` · `⸙ 已理解/待采纳`
> 关联：数值公式见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)，全局进度/占位辨析见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)，分层依赖见 [`ARCHITECTURE.md`](ARCHITECTURE.md)。

---

## 0. 一句话概括

**玩家与约会对象（异界旅客）是同构的 `CharacterInstance` 实体**，由 `CharacterManager` 单例管理模板/实例/复制；
人物数据 = 模板身份字段 + 三状态条 `VitalStats` + 情欲上下文 `LustProfile`（含 20 部位敏感度）。
当前已完成「创建→编辑→定制（词条/部位敏感度）→进局结算→存档」的完整可玩链路；
**职业/性格仅为标签**（绑定战斗/休闲系统，与约会系统隔离，见 §5）；**情欲专精成长已接触发点**（进局计数 `recordDateSession` 按阈值升级，见 §2 管理表与 §6）。

---

## 1. 数据模型（`models/Character.ets`）

三层实体，玩家与旅客共用：

```
CharacterTemplate（模板身份）
  └─ CharacterInstance（实例 = 模板字段 + 运行态 + 情欲上下文 + 三状态条）
        ├─ LustProfile（情欲上下文：lustBaseValue + bodySensitivity[20] + traits[] + 欢愉条 + 倍率）
        └─ VitalStats（三状态条：pleasureBar / energy / stamina 各自 + cap）
```

| 类型 | 字段 | 说明 |
|---|---|---|
| `CharacterTemplate` | `id/name/personality/profession/traits` + `lustLevel/lustLevelCap/lustBaseValue` + `baseVitals` | 身份模板（词条只持名称） |
| `CharacterInstance` | `extends CharacterTemplate` + `instanceId/currentPhase` + `lustProfile` + `vitals` + `ejacCools` | 实例；`ejacCools` 射精冷却 |
| `LustProfile` | `lustBaseValue` + `bodySensitivity[20]` + `traits[]` + `pleasureBar/pleasureBarCap/lustMultiplier` | 指令引擎 PersonaProvider 消费入口；词条数值即时聚合，不固化 |
| `BodySensitivity` | `{ base, sync }` | 单部位基础 / 同调敏感度 |
| `VitalStats` | `pleasureBar/energy/stamina` 三对「当前值 + cap` | 三状态条实时值 |

> **关键解耦**：词条系统与人物系统通过 `LustProfile.traits`（仅名称）桥接，数值由 `TraitResolver.sumTraits` 即时聚合，定义编辑即时生效、不固化到角色对象。

---

## 2. 管理层（`managers/CharacterManager.ets`，单例）

| 能力 | 方法 | 说明 |
|---|---|---|
| 内置模板 | `initializeTemplates` | 2 个旅客：学者「竹青」、秘书「月影」 |
| 创建 | `createCharacter` / `createCustomCharacter` | 玩家与旅客共用；自定义支持姓名/性格/职业/词条 |
| 复制 | `cloneCharacter`(局内工作副本) / `deepCopyCharacter`(存档快照副本) / `copyCharacter` | 封闭局内状态、切断存档对象引用 |
| 情欲专精 | `upgradeLustLevel` / `upgradeLustLevelOn` / `recordDateSession` | 等级+1、按 `LUST_BASE_BY_LEVEL` 取新基础值；`recordDateSession` 进局+1 并按 `LUST_MASTERY_UPGRADE_ROUNDS` 阈值自动升级（触发点已接入，见 [`LUST_LEVEL_SYSTEM.md`](LUST_LEVEL_SYSTEM.md)） |
| 三状态条 | `updateVitals` | 同步 `vitals` 与 `lustProfile.pleasureBar` |
| 敏感度 | `createDefaultBodySensitivity` | 20 部位默认 `DEFAULT_BODY_SENSITIVITY=0.05`（占位） |
| 查询/ID | `getCharacter` / `generateInstanceId` | — |

---

## 3. 会话持有（`managers/GameStateManager.ets`）

- **玩家**：`GameState.player: CharacterInstance | null`
- **约会对象**：`GameState.currentCharacter` + `dateList[]`（`setCurrentCharacter` 会同时入列并设为当前）
- `resolveDateCharacter` 注入查找回退链（内存表 → 当前对象 → dateList），避免管理器硬依赖。

> 玩家与旅客**同构**（同一 `CharacterInstance`）；即 `PlayerPanel`/编辑页都以 `mode=player|traveler` 切换目标读取 `player` 或 `currentCharacter`。

---

## 4. 玩家 / 旅客面板 UI 与编辑定制（✅ 本轮 `20260821.1.039`）

### 4.1 编辑模式（共享单例 `managers/EditModeManager.ets`）

- 玩家面板设置区「**编辑状态**」开关 → `EditModeManager.setEnabled` 写共享单例；
  玩家/旅客面板在 `aboutToAppear`/`onPageShow` 经 `isEnabled()` 读取——**一次开关、两个页面生效**。
- 旅客面板无设置区，编辑态继承玩家页设置。

### 4.2 部位敏感度（展示 + 编辑，`pages/BodySensitivityDisplay.ets` + `pages/BodySensitivityEditor.ets`）

> 部位敏感度入口已拆为「**敏感度展示**（常态只读）→ 底部「修改敏感度」（编辑态才可用）→ **BodySensitivityEditor** 编辑」两级，替代原面板内「私密属性」单入口。

**（a）敏感度展示（`pages/BodySensitivityDisplay.ets`，只读）**
- **入口**：玩家/旅客面板词条下方「敏感度展示」行，**常态展示**（不受编辑态开关控制），`pushUrl BodySensitivityDisplay?mode=player|traveler`，目标 = `player` 或 `currentCharacter`。
- **卡片复刻** `BodySensitivityEditor` 的布局：20 部位按「面庞 / 身躯 / 手足 / 阳物」四类分组（分组常量 `BODY_PART_CATEGORIES`，见 `TraitConfig.ets`），每组可**展开/收起折叠栏**（折叠默认前两行），每个部位行展示两列倍率：
  - **基础倍率 = `baseSens × (1 + bodyBonus)`**（`baseSens` = `bodySensitivity[part].base`；`bodyBonus` = 词条聚合增益 `sumTraits(...).bodyBonuses[part]`，缺省 0）；
  - **同调倍率 = `syncSens`**（`bodySensitivity[part].sync`）。
  - 无滑条；数值为**纯文本无边框**。
- **底部「修改敏感度」按钮**：**仅编辑态可用**（`EditModeManager.isEnabled()`），非编辑态**置灰并禁用点击**；点击 `pushUrl BodySensitivityEditor?mode=...`。
- **刷新**：`onPageShow` 重新 `loadTarget()`（重读角色 `bodySensitivity` + 词条增益）并刷新编辑态，从编辑页返回后展示数值即时更新；数据仅内存，不写落。

**（b）敏感度编辑（`pages/BodySensitivityEditor.ets`，可编辑）**
- **路由**：`pushUrl BodySensitivityEditor?mode=player|traveler`，目标 = `player` 或 `currentCharacter`。
- **UI**：20 部位按四类分组折叠栏展示；每个部位行「base/sync」两列；每列 = **原生 Slider（圆形 OutSet，范围 0.00~1.00，步长 0.01）+ 可点击数值**（点击唤出修改框、回车确定、越界夹取最值）。
- **数据落点**：写回目标角色 `lustProfile.bodySensitivity[part] = { base, sync }`。
- **持久化**：仅内存；跨局由「手动到存档界面覆盖/新建」经 `deepCopyCharacter` 快照承载。

### 4.3 词条挂载（`pages/TraitMount.ets`，v2）

- 位于词条下方「敏感度展示」之后的编辑区，**仅编辑态显示**（玩家/旅客均可挂载）；增 `mode` 路由参数：`player`→玩家、`traveler`→当前旅客；读/写目标角色 `traits`/`lustProfile.traits`（词条名称，仅内存）。
- **v2 布局与单击/双击交互 = 词条系统，见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md) §4**（已加载网格 / 全词条网格单击挂载卸载、双击进详情 / 新建入口）。

### 4.4 词条展示 / 编辑（`pages/TraitViewPage` / `pages/TraitEditor.ets`，v2）

- 词条**只读详情页** `TraitViewPage`、**拆分后仅编辑区**的 `TraitEditor`、编辑/新建入口链、数值编辑（圆形 Slider + 点击改值）、「清理非法词条」入口——**全部属词条系统 UI，见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md) §4**。
- 本人物系统仅承载其**挂载点**：`TraitMount`/`TraitViewPage`/`TraitEditor` 作为玩家/旅客面板的编辑定制子页，经 `mode` 路由读写目标角色；全局词条定义编辑具权威性、仅玩家面板展示。

### 4.5 面板布局（`pages/PlayerPanel.ets`）

- 玩家/旅客面板**主体区包 `Scroll`**，避免编辑项增多后溢出底部；
- **词条网格双击**：已挂载词条卡片仅响应双击 → 进 `TraitViewPage` 详情页（玩家/旅客一致），单击无操作；
- 玩家面板编辑态原「词条编辑」入口 → **替换为「清理非法词条」**（清理内存+存档中不在注册表的非法词条名）；
- 底部仍是「存档管理」（玩家）+「设置区」（玩家，含编辑状态开关）。

---

## 5. 职业 / 性格的定位（约束，非本轮改动）

- `personality` / `profession` 目前仅作**标签展示**（PlayerPanel），无系统行为关联。
- **当前决策**：职业与性格系统绑定「战斗 / 休闲」玩法（`GameBattle`/`GameRelax` 占位页），**与约会系统隔离**——约会侧不消费这两个字段做任何机制。
- 玩家与旅客**各项维度相同**，目前无建立独立玩家模型的计划（见 `PROJECT_STATUS.md` §1.2「玩家系统」占位）。

---

## 6. 占位与待办（人物系统相关）

| 系统 | 现状 | 目标 |
|---|---|---|
| **情欲专精成长** | ✅ **已实现**（`20260822.1.040`）：`recordDateSession` 进局+1 + 按 `LUST_MASTERY_UPGRADE_ROUNDS=[100,500]` 阈值升级，`lustLevel`/`lustBaseValue` 随之抬升（见 `LUST_LEVEL_SYSTEM.md`）；派生命令按等级**降级派生** | 留档：进局计数为占位口径，「一局」严格口径（各自欢愉>10 且射精≥1）待后续替换（`LUST_LEVEL_SYSTEM.md` §5.1） |
| **部位敏感度定制** | ✅ **已提供手动编辑 UI**（§4.2，Slider+点击改值）；`DEFAULT_BODY_SENSITIVITY=0.05` 仍为默认占位 | 人物/词条数据化推导敏感度后替换占位 |
| **词条接入敏感度** | `bodyBonuses` 与部位敏感度尚未联动 | 词条维度联动敏感度 |
| **玩家系统** | 与旅客同构、无专属特性（职业/性格仅标签） | 独立玩家职业/词条/成长（依赖战斗/休闲落地） |

---

## 7. 端到端数据流（人物相关）

```
CharacterManager.createCustomCharacter → CharacterInstance(player 或 currentCharacter)
  └─ 编辑模式开启 → 敏感度展示(BodySensitivityDisplay 只读) ─ 修改敏感度(编辑态) → 敏感度编辑(BodySensitivityEditor 写 bodySensitivity) / 挂载词条(TraitMount 写 traits)
       ├─ TraitViewPage(id) 词条详情只读 ─「编辑词条」→ TraitEditor?mode=edit&id / TraitMount「新建词条」→ TraitEditor?mode=create
       └─ PlayerPanel 编辑态「清理非法词条」→ cleanInvalidTraits（见 TRAIT_SYSTEM §4）
  └─ 进局 DateSessionManager.create → cloneCharacter 局内工作副本（双主体）
       ├─ recordDateSession(玩家) 进局 +1 → 达阈值 upgradeLustLevelOn 升级 lustLevel（情欲专精，见 LUST_LEVEL_SYSTEM.md）
       └─ 指令结算 BattleEngine 读 LustProfile.bodySensitivity/traits（PersonaProvider 桥接）
  └─ 手动存档 → SaveManager.saveSlot → deepCopyCharacter 快照（含 bodySensitivity/traits，跨局保留）
```

---

## 8. 维护约定

- 本文档是**人物系统唯一理解源**；数值公式见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)，全局进度/占位见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)。
- 有新决策（如部位敏感度数据化推导、情欲专精触发规则、玩家专属化）在此追加，避免重复理解。
- 占位系统落地时，同步在 §6 勾除并从 `PROJECT_STATUS.md` 占位清单登记移除。

## 9. 相关文档

- 项目总览（入口/导航）：[`../README.md`](../README.md)
- 进度与占位辨析（唯一真源）：[`PROJECT_STATUS.md`](PROJECT_STATUS.md)
- 数值系统（指令/词条公式）：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)
- 情欲专精等级解锁/降级指令（v2 已实现，派生层衔接见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2.6）：[`LUST_LEVEL_SYSTEM.md`](LUST_LEVEL_SYSTEM.md)
- 词条系统（UI/功能/待办唯一源）：[`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md)；词条库数据真源：[`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)；展示/编辑/挂载 v2 历史论证：[`../archive/TRAIT_VIEW_REFACTOR.md`](../archive/TRAIT_VIEW_REFACTOR.md)
- 架构分层与依赖方向：[`ARCHITECTURE.md`](ARCHITECTURE.md)
