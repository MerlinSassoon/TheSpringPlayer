# 词条展示 / 编辑 / 挂载重构（TraitView · v2）

> ⚠️ **历史归档文档**：本文档记录「词条展示 / 编辑 / 挂载」v2 交互流的**设计与实现流水账**（已实现完成）。**当前生效结论已收敛至 [`../current/TRAIT_SYSTEM.md`](../current/TRAIT_SYSTEM.md) §4**，本文只作演进参考。
> 关联：词条定义管理见 [`managers/TraitDefinitionManager.ets`](../../entry/src/main/ets/managers/TraitDefinitionManager.ets)；词条数据/聚合见 [`configs/TraitConfig.ets`](../../entry/src/main/ets/configs/TraitConfig.ets) 与 [`managers/TraitResolver.ets`](../../entry/src/main/ets/managers/TraitResolver.ets)；删除词条语义见 [`TRAIT_DELETE_FEATURE.md`](TRAIT_DELETE_FEATURE.md)；数值公式见 [`../current/NUMERIC_SYSTEM.md`](../current/NUMERIC_SYSTEM.md)；全局进度与占位登记见 [`../current/PROJECT_STATUS.md`](../current/PROJECT_STATUS.md)。

---

## 0. 重构动机（一句话）

**原 `TraitEditor` 页面同时混了「全词条列表（选择器）」与「正式编辑区」两种状态，职责不清、入口混乱**。v2 把展示与编辑拆开、把「选词条」的负担交给「详情只读页」，并统一「已有词条的再编辑入口」为带 `id` 的直达跳转。

---

## 1. 需求要点（对应原需求编号）

| 编号 | 内容 | 落地 |
|---|---|---|
| 一 | 新增「词条静态展示页」`TraitViewPage`：完全复刻 `TraitEditor` 编辑区 UI 但不带可编辑控件 | ✅ |
| 一·1.1 | 词条名称去掉输入框，改居中静态文本 | ✅ |
| 一·1.2 | 去掉 Slider，仅保留数值文本且不套边框 | ✅ |
| 一·1.3 | 底部按钮改为「编辑词条」（需求原文含「新建词条」，经确认**仅保留「编辑词条」**） | ✅ |
| 一·1.4 | 点「编辑词条」→ 跳 `TraitEditor?mode=edit&id=...` 进入编辑 | ✅ |
| 一·1.5 | 作词条「详情/只读预览」页，供双击进入 | ✅ |
| 二·2.1/2.2 | 拆分 `TraitEditor`：**表单主体仅保留正式编辑区**，原「全词条列表 Scroll」弃用移除 | ✅ |
| 二·2.3 | 「清理非法词条」入口迁移至 `PlayerPanel` 玩家页编辑态（替换原「词条编辑」入口） | ✅ |
| 三·3.1 | `TraitMount` 顶部「已加载词条」网格（当前角色已挂载词条） | ✅ |
| 三·3.2 | 已加载网格下方分隔文本「词条列表」 | ✅ |
| 三·3.3 | 词条列表文本下方继续展示原全词条网格 | ✅ |
| 三·3.4~3.6 | 全词条卡片**单击 = 挂载/卸载**、**双击 = 进入详情页** | ✅ |
| 四·4.1~4.3 | `PlayerPanel` 已挂载词条网格**仅响应双击**进详情页，单击无操作 | ✅ |

> **需求确认项**：
> - (Q1) 玩家面板编辑态原「词条编辑」入口 → **替换为「清理非法词条」入口**（不再进入全词条列表）。
> - (Q2) `TraitViewPage` 底部**仅保留「编辑词条」**；「新建词条」入口改放到 `TraitMount` 底部，与「保存挂载」并列。
> - (Q3) 玩家与旅客面板的已挂载词条网格**都响应双击**跳转（一致）。

---

## 2. 页面分工与路由

| 页面 | 职责 | 新路由 |
|---|---|---|
| `pages/TraitViewPage`（**新增**） | 词条静态展示 / 只读预览 | `pushUrl TraitViewPage?id=<词条id>` |
| `pages/TraitEditor` | 仅「正式编辑区」：编辑某条（带 `id`）或新建（`mode=create`） | `pushUrl TraitEditor?mode=edit&id=<id>`（编辑）/ `TraitEditor?mode=create`（新建） |
| `pages/TraitMount` | 挂载 / 卸载到目标角色 + 已加载网格 + 新建入口 | `pushUrl TraitMount?mode=player\|traveler` |
| `pages/PlayerPanel` | 玩家/旅客面板：已挂载词条网格双击看详情；玩家编辑态「清理非法词条」 | 承接双击与清理 |

- **路由注册**：`TraitViewPage` 已加入 `entry/src/main/resources/base/profile/main_pages.json` 的 `src` 列表。

### 2.1 进入编辑的入口链（重构后）

- **编辑某条已有词条**：`TraitViewPage`（详情页）底部「编辑词条」→ `TraitEditor?mode=edit&id=<id>`（带 id 直达，表单直接加载该词条）。
- **新建词条**：`TraitMount` 底部「新建词条」→ `TraitEditor?mode=create`（空表单）。
- `TraitEditor` 编辑态若**缺 `id` 或找不到词条**：仅 toast「请选择要编辑的词条」，不显示表单——不再有无 id 时的「词条选择列表」状态。

---

## 3. `pages/TraitViewPage`（新增详情页）

### 3.1 数据结构
- 路由参数：`id`，经 `getTraitById(id)` 取词条定义；找不到则 toast 后不渲染主体。
- 只读展示数据由定义同步为 `@State`：单值五维 `kissBonus / strokeBonus / energyBonus / staminaBonus / sexBonus`；体位 `postureValues[]`（按 `POSTURE_NAMES`）、部位 `bodyValues[]`（按 `BODY_PART_NAMES`）；折叠态 `postureExpanded / bodyExpanded`（默认收拢）。

### 3.2 只读 UI 规约
- **词条名称**：居中静态 `Text`（20 号加粗），无输入框。
- **单值行**：Label + 数值文本；**无 Slider、数值不套边框**。值为 0（未声明）显示 `—` 灰色，非 0 显示橙色数值。
- **体位/部位块**：分段名 + 「展开 ▼ / 收起 ▲」折叠 + 行（只读版）。折叠行为与 `TraitEditor` 一致（体位折叠只显 1 项、部位折叠不显示）。
- **底部**：`createButtonModifier` 的「编辑词条」按钮 → `pushUrl TraitEditor?mode=edit&id=<id>`。

### 3.3 数据流
```
TraitViewPage.aboutToAppear(id) → getTraitById → loadFromDef → 填充 @State（只读展示）
点「编辑词条」→ TraitEditor?mode=edit&id → 进入编辑模式
```

---

## 4. `pages/TraitEditor`（拆分后：仅正式编辑区）

- **移除**：原「全词条列表」`buildPicker`、`traitList`、`selectTraitToEdit`、pickHolder 状态；以及旧列表态底部「新建词条」「清理非法词条」按钮。
- **保留**：正式编辑表单（名称输入 + 5 单值 + 体位/部位折叠块 + 其他增伤）、`doSave`、`doDelete`/`confirmDelete`（删除词条，见 [`TRAIT_DELETE_FEATURE.md`](TRAIT_DELETE_FEATURE.md)）。
- **入口**：`mode=edit` 需 `id`；`mode=create` 空表单（`traitId='custom_<时间戳>'`）。
- **清理非法词条逻辑迁出** → 移至 `PlayerPanel.cleanInvalidTraits`。

---

## 5. `pages/TraitMount`（挂载页 v2）

### 5.1 布局（自上而下）
```
Column (layoutWeight=1, padding 15)
├─ Text「已挂载(N / MAX_trait_count)」
├─ 已加载词条网格  buildMountedGrid()   ← 只读展示当前已挂载词条
├─ Text「词条列表」（分隔文本）
├─ （可折叠）「展开 ▼/收起 ▲」按钮（全词条选项超 2 行时显示）
└─ 全词条网格  buildTraitGrid()         ← 可挂载/卸载 + 双击看详情
底部固定：Row（「新建词条」+「保存挂载」）
```

### 5.2 已加载词条网格（`buildMountedGrid`）
- 展示 `selectedTraits`（当前已挂载词条名），只读，用选中橙色底。
- **⚠️ 高度修复（重要）**：`Grid` 作为 `Column` 子节点默认「撑满剩余高度」，会把下方词条列表顶出屏幕。为此按真实内容行数显式约束高度：
  ```ts
  mountedGridHeight() = rows * 30 + (rows - 1) * 5   // rows = ceil(count / 3)，按钮高 30 + 行距 5
  ```
  未挂载时显示「（未挂载词条）」空态文本，不触发高度逻辑。

### 5.3 全词条网格（`buildTraitGrid`）
- 每个卡片 **单击 + 双击共存**，用 `GestureGroup(GestureMode.Exclusive, ...)`：
  ```ts
  .gesture(GestureGroup(GestureMode.Exclusive,
    TapGesture({ count: 2 }).onAction(() => this.openTraitView(trait)),   // 双击 → 详情页
    TapGesture({ count: 1 }).onAction(() => this.toggleTrait(trait))      // 单击 → 挂载/卸载
  ))
  ```
  > 实现注记：早期用 `.gesture(TapGesture(2))` 绑定 + `.onClick()` 的组合，后调整为显式 `GestureGroup` 双 TapGesture 方案，语义更清晰。
- 选中态以橙色底区分（`selectedTraits.indexOf(trait)>-1`）。

### 5.4 底部按钮
- 「新建词条」→ `TraitEditor?mode=create`（Q2：新建入口迁移至此）。
- 「保存挂载」→ `doSave()` 写回目标角色 `traits` / `lustProfile.traits`（仅内存）。

---

## 6. `pages/PlayerPanel`（玩家/旅客面板 v2）

### 6.1 已挂载词条网格双击（`buildTraitsGrid`）
- 玩家/旅客统一的 `buildTraitsGrid`，每个词条卡片**仅绑定 `TapGesture({ count: 2 })`** 进详情页。
- **单击不绑定 → 无任何操作**（满足「仅响应双击」）。
- `openTraitView(trait)`：`getTraitByName(trait)` 解析 id → `pushUrl TraitViewPage?id=<id>`（找不到则原样传名称；网格默认两行折叠、超两行可展开）。

### 6.2 清理非法词条入口（编辑态，仅玩家面板）
- 设置区底部编辑态下，原「词条编辑」入口 → **改为「清理非法词条」**。
- 逻辑为从 `TraitEditor` **迁入**的 `cleanInvalidTraits()`：扫描内存 `GameState`（player + dateList）与所有持久化存档，用 `cleanCharacterTraits` 移除不在当前词条注册表中的非法词条名并同步 `lustProfile.traits`，返回 toast 汇总（`已清理 N 个（内存+M 个存档）` / `未发现非法词条`）。
- 依赖注入：`SaveManager`（`initSave` 惰性初始化）、`Runtime`、`TraitResolver.cleanCharacterTraits`。

---

## 7. 数据流串联（词条 展示/编辑/挂载/清理）

```
PlayerPanel 已挂载网格 双击 ─┐
TraitMount  全词条网格 双击 ─┴→ TraitViewPage?id=<id>（只读详情）
                              └─「编辑词条」→ TraitEditor?mode=edit&id=<id>
TraitMount 底部「新建词条」→ TraitEditor?mode=create
TraitMount（单击）→ toggleTrait 挂载/卸载 → doSave 写回角色 traits
PlayerPanel 编辑态「清理非法词条」→ cleanInvalidTraits 扫内存+存档清理非法词条名
```

---

## 8. 相关文档

- 词条系统当前唯一理解源：[`../current/TRAIT_SYSTEM.md`](../current/TRAIT_SYSTEM.md)
- 删除词条语义（`deletedIds` / `removeTrait`）：[`TRAIT_DELETE_FEATURE.md`](TRAIT_DELETE_FEATURE.md)
- 词条数值/聚合公式：[`../current/NUMERIC_SYSTEM.md`](../current/NUMERIC_SYSTEM.md)
- 人物系统（面板/敏感度上下文）：[`../current/CHARACTER_SYSTEM.md`](../current/CHARACTER_SYSTEM.md)
- 进度与占位登记（唯一真源）：[`../current/PROJECT_STATUS.md`](../current/PROJECT_STATUS.md)
- 项目总览（入口/导航）：[`../README.md`](../README.md)
