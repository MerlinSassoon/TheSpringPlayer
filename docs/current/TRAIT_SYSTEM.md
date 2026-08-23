# 词条系统（Trait System · 理解与汇总）

> 本文档是**词条系统唯一理解源**：数据模型、数值注入、功能（编辑/删除/挂载/展示）、UI 交互、待办方向统一收拢于此。
> 状态标记：`☐ 待做` · `◐ 进行中` · `✅ 已完成`。
> 关联：数值公式/乘区见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)；人物面板容器见 [`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md)；进度/占位登记见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)；架构分层见 [`ARCHITECTURE.md`](ARCHITECTURE.md)。

---

## 0. 一句话概括

**词条 = 可挂载到角色身上的「数值修饰」**：角色 `LustProfile.traits` 只持词条名称，数值由定义表即时聚合（`sumTraits`），注入到指令/身体/精力/体力乘区，实现「挂载即生效、编辑即时反映」。词条系统提供**编辑、新建、删除、挂载、展示/清理**的完整闭环。

---

## 1. 数据模型与聚合

### 1.1 定义表（`configs/TraitConfig.ets` → `DEFAULT_TRAITS`，✅ 已接入采风词条库）

- `TraitDef` 合法维度 == `kissBonus / strokeBonus / postureBonuses / bodyBonuses / energyBonus / staminaBonus / sexBonus`；`bodyBonuses` key ∈ `BODY_PART_NAMES`（20 部位）、`postureBonuses` key ∈ `POSTURE_NAMES`（10 体位）。
- **词条库（数据清单真源）见 [`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)**：eraQueenA+ 采风素质/称号已**全量扩入 `DEFAULT_TRAITS`**（含负向为负值、无数值标签型 `title?: true`；「all 20 部位 / all 10 体位」已按 key 展开）。`TRAIT_LIBRARY.md` 是新增/调整词条数值的唯一维护入口，须与 `DEFAULT_TRAITS` 保持一致。
- 词条上限 `MAX_TRAIT_COUNT=6`，创建/挂载页勾选拦截。

### 1.2 聚合（`managers/TraitResolver.ets`）

- `sumTraits / sumTraitsDetailed`：按**工作注册表**（`DEFAULT_TRAITS` 默认 + 运行时覆盖）即时聚合，**不固化**到角色对象。
- **语义**：无词条即 0 增量（无默认兜底）；同名维度**相加**。
- 聚合产出 `TraitGains`（各维度增益）与 `TraitSource`（来源词条名，供数值日志回显）。

---

## 2. 数值注入（对齐 `NUMERIC_SYSTEM.md` §7 乘区表）

> 词条不直接改公式——每个维度注入到一个**独立乘区**。公式细节见 `NUMERIC_SYSTEM.md`，下表仅列映射关系。

| 词条维度 | 注入乘区（`NUMERIC_SYSTEM.md`） |
|---|---|
| `kissBonus` / `strokeBonus` | 指令乘区 `cmdTerm` |
| `postureBonuses`（10 体位） | 指令乘区 `cmdTerm` |
| `bodyBonuses`（20 部位） | 身体乘区 `bodyTerm`（联动词条增伤，见敏感度展示） |
| `energyBonus` | 精力独立乘区 `(1 + energyBonus)` |
| `staminaBonus` | 体位扣体力 `(1 + lustMultiplier + staminaBonus)` |
| `sexBonus` | 射精扣体力 `(1 + lustMultiplier + sexBonus)` |

**注入时机**：每次结算按键前 `BattleEngine.buildProfile` 聚合一次并填入 `traitGains / traitSource`（结算瞬时缓存，非固化）→ 定义编辑/新建即时生效。

---

## 3. 管理端（`managers/TraitDefinitionManager.ets`）

承载词条定义的增删改查 + 持久化：

| 能力 | 说明 |
|---|---|
| **编辑/新建** | 全局词条定义（权威入口，见 UI §4.3） |
| **删除** | `removeTrait(id)` + 持久化 `deletedIds`：内置/自定义词条删除后一律从工作注册表**彻底隐藏**；`saveTrait` 时会从 `deletedIds` 剔除（删除后重存 = 重建）；`resetToDefaults` 清空覆盖与删除标记 |
| **清理非法词条** | `cleanCharacterTraits`：移除角色上不在当前注册表的「未知词条名」（数值不贡献，仅残留标签） |
| **持久化** | 覆盖表 + `deletedIds` 经 `DataStore`(JsonStore) 落盘，与覆盖一并 reload/persist |

> 删除功能的设计/实现流水账已归档：`../archive/TRAIT_DELETE_FEATURE.md`；展示/编辑/挂载 v2 交互流已归档 `../archive/TRAIT_VIEW_REFACTOR.md`。

---

## 4. UI 交互（`pages` 层，v2 现状）

> 完整的 v2 交互流（TraitViewPage / TraitEditor 拆分 / TraitMount / PlayerPanel）设计论证已归档 `../archive/TRAIT_VIEW_REFACTOR.md`；本节只保留**当前生效结论**。

页面分工与路由：

| 页面 | 职责 | 路由 |
|---|---|---|
| `pages/TraitViewPage` | 词条**只读详情**页（复刻编辑区 UI，去输入/Slider），双击进入 | `pushUrl TraitViewPage?id=<id>` |
| `pages/TraitEditor` | **仅正式编辑区**：编辑某条（带 id）或新建（`mode=create`） | `TraitEditor?mode=edit&id=<id>` / `mode=create` |
| `pages/TraitMount` | 挂载/卸载到目标角色 + 已加载网格 + 新建入口 | `TraitMount?mode=player\|traveler` |
| `pages/PlayerPanel` | 玩家/旅客面板：已挂载网格双击看详情；玩家编辑态「清理非法词条」 | 承接双击与清理 |

- **入口链**：编辑已有词条 = `TraitViewPage`→「编辑词条」→ `TraitEditor?mode=edit&id`；新建 = `TraitMount` 底部「新建词条」→ `TraitEditor?mode=create`；缺 id 仅 toast，不显示表单。
- **TraitMount（挂载页，仅编辑态显示，玩家/旅客均可）**：顶部「已加载词条」只读网格（`Grid` 按行数显式约束高度避免溢出）→ 分隔文本「词条列表」→ 全词条网格——**单击=挂载/卸载、双击=进详情**（`GestureGroup` 双层 TapGesture）；底部「新建词条」+「保存挂载」（写回角色 `traits`/`lustProfile.traits`，仅内存）。
- **PlayerPanel**：已挂载词条网格**仅响应双击**进详情；玩家编辑态原「词条编辑」入口 → **「清理非法词条」**（扫内存 `GameState` + 存档，移除非法词条名，toast 汇总）。
- **词条数值编辑**：`TraitEditor` 单值维度（kiss/stroke/energy/stamina/sex）圆形 Slider（-0.5~0.5）、体位/部位增伤（0~0.5，步长 0.01）；数值文本直读 `@State` 实时刷新、点击唤出修改框逐一改值（越界夹取最值）。

---

## 5. 与部位敏感度的联动

- **已落地（展示侧）**：`BodySensitivityDisplay` 常态只读展示**基础倍率 `baseSens×(1+bodyBonus)`**（`bodyBonus`=词条聚合 `bodyBonuses[part]`）+ **同调倍率 `syncSens`**，实现词条增益对敏感度的可视联动。编辑仍走 `BodySensitivityEditor`（手动 base/sync）。
- **待办（机制侧）**：`bodyBonuses` 尚未由词条**自动推导**部位敏感度（当前为手动编辑；采风参考 = eraQueenA+ 的 C/V/A/B 敏感/钝感 ×2.0/×0.5 乘区，见 `../references/eraQueenA+_词条_采风记录.md`）。

---

## 6. 待办与方向

| 待办 | 说明 | 状态 |
|---|---|---|
| **词条自动推导部位敏感度** | `bodyBonuses` → 部位敏感度（当前手动编辑；`DEFAULT_BODY_SENSITIVITY=0.05` 仍为占位） | ☐ |
| **词条库数据维护** | 新增/调整数值走 `TRAIT_LIBRARY.md` 并同步 `DEFAULT_TRAITS` | 持续 |
| （可选）删除入口/页面增强 | `removeTrait`/`resetToDefaults` 已具备；UI 删除入口已接入（`TraitEditor` 表单） | ✅ 基础完成 |

---

## 7. 维护约定

- 本文档是**词条系统唯一理解源**；新增词条先写 `TRAIT_LIBRARY.md`，改聚合/注入先读 `NUMERIC_SYSTEM.md` §7，改面板布局先读 `CHARACTER_SYSTEM.md` §4。
- 有系统级新决策在此追加；已完成的功能流水账（如 v2 重构、删除功能实现）建议沉淀至此摘要后归档原始细节。
- 占位落地时同步在 `PROJECT_STATUS.md` 登记移除。

## 8. 相关文档

- 词条库（数据清单真源，维护入口）：[`TRAIT_LIBRARY.md`](TRAIT_LIBRARY.md)
- 数值注入乘区/公式：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §7
- 人物面板容器与 UI 定制：[`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md) §4
- 删除词条功能（历史实现流水账，已归档）：[`../archive/TRAIT_DELETE_FEATURE.md`](../archive/TRAIT_DELETE_FEATURE.md)
- 词条展示/编辑/挂载 v2 交互流（历史设计论证，已归档）：[`../archive/TRAIT_VIEW_REFACTOR.md`](../archive/TRAIT_VIEW_REFACTOR.md)
- 采风参考：eraQueenA+ 词条系统：[`../references/eraQueenA+_词条_采风记录.md`](../references/eraQueenA%2B_词条_采风记录.md)
- 进度与占位（全局真源）：[`PROJECT_STATUS.md`](PROJECT_STATUS.md)
- 架构分层与依赖：[`ARCHITECTURE.md`](ARCHITECTURE.md)
