# 删除词条功能（Delete Trait · 设计/实现规范）

> 状态：`✅ 已实现`（绑定 `TraitEditor` 表单底部「删除词条」按钮；内置/自定义词条删除后一律彻底隐藏）
> 本文档是「删除词条」功能的**唯一理解源**。
> 关联：词条定义管理见 [`managers/TraitDefinitionManager.ets`](../../entry/src/main/ets/managers/TraitDefinitionManager.ets)；词条编辑页见 [`pages/TraitEditor.ets`](../../entry/src/main/ets/pages/TraitEditor.ets)；词条数值/公式见 [`NUMERIC_SYSTEM.md`](../current/NUMERIC_SYSTEM.md) §6~§7；全局进度与占位登记见 [`PROJECT_STATUS.md`](../current/PROJECT_STATUS.md)。

---

## 0. 需求一句话

**在词条编辑页提供「删除本条词条」的能力**：
- 表单底部原「清理非法词条」按钮改为 **「删除词条」**，点击后删除当前正在编辑的这一条词条。
- **新建（create）状态下删除按钮置灰禁用**；仅编辑已有词条时可点。
- 删除后无论内置/自定义词条，一律**从列表彻底隐藏**（不再依赖「恢复默认」回炉）。
-「词条选择列表」状态（未选中具体词条）那一个按钮**保留「清理非法词条」**功能不变。

---

## 1. 需求 vs 旧语义的差异（关键反转）

| 维度 | 旧语义（`removeTrait` 重构前） | 新语义 |
|---|---|---|
| 内置默认词条删除 | `removeTrait` 只删「覆盖」，合并后仍回默认 → **无法真正删除** | 记入 `deletedIds` → 合并时**彻底隐藏** |
| 纯新增词条删除 | 删覆盖 → 彻底移除 | 删覆盖 + 记入 `deletedIds`（双保险） |
| 删除后再保存同一词条 | — | 从 `deletedIds` 移除 → **重新可见/重建** |
| 重置还原默认 | `resetToDefaults` 清覆盖 | 同时清覆盖 + 清 `deletedIds` |

> **决策依据（需求方）**：内置词条不再因「代码里定义了静态基线」而不可删——删除是「用户在列表里看到即有权移除」，默认词条一经删除同自定义一样彻底隐藏。

---

## 2. 管理层的删除语义（`managers/TraitDefinitionManager.ets`）

### 2.1 新增持久化字段：删除标记 `deletedIds`
- 独立 key：`KEY_DELETED = 'trait_deleted'`（与覆盖表 `trait_overrides` 并存于同一 `JsonStore`）。
- 与 `overrides` 一并 `reload()` 载入、`persist()` 落盘。

### 2.2 `applyMerge()` 合并时剔除已删除词条
```
合并 = 默认(剔除 deleted) + 覆盖(剔除 deleted，且非默认的重定向)
```
- 默认词条：`deleted.has(d.id)` → `continue`（不进入注册表）。
- 覆盖词条：`deleted.has(o.id)` → `continue`。
- 已删除词条从 `getAllTraits()` / `getTraitByName` / `getTraitById` 全部不可见（因为它们都读工作注册表）。

### 2.3 API 变更
| 方法 | 行为 |
|---|---|
| `removeTrait(id)` | 删覆盖（若有） + 记入 `deletedIds` → `persist()` |
| `saveTrait(def)` | 保存时从 `deletedIds` 剔除该 id（**删除后保存 = 重建/恢复**） |
| `resetToDefaults()` | `overrides` 与 `deletedIds` 一并清空 → 全部默认回归 |
| `isDeleted(id)`（新增） | 查询某 id 是否已被删除 |

> `isCustom(id)` 仍以 `getDefaultTraits()`（静态基线）判定「纯新增」，**不受删除影响**（删除只改注册表可见性，不动静态基线）。

---

## 3. UI 层（`pages/TraitEditor.ets`）

### 3.1 按钮改造（表单状态底部）
- 表单 `Row` 的第二个按钮文本 `清理非法词条` → `删除词条`。
- **新建状态禁用**：`.enabled(this.mode !== 'create')` + `.opacity(create ? 0.6 : 1)` + 灰色字体/底色（`Card_shadow_color` / `Card_border_color`）。
- 编辑状态可点 → 调用 `confirmDelete()`。

> 「词条选择列表」状态（`showForm=false`）底部的「清理非法词条」按钮**保持不变**（clean 逻辑未删），仅表单态改造。

### 3.2 确认弹窗 `confirmDelete()`
- 用项目既有的 `this.getUIContext().showAlertDialog(...)`（与 `SaveSlotSelect` 删除存档同款回调式弹窗）。
- `title=删除词条`，`message=确定删除词条「名称」吗？删除后将从列表彻底移除，无法恢复。`
- `primaryButton=取消` → 不操作；`secondaryButton=删除` → 执行 `doDelete()`。

### 3.3 执行 `doDelete()`
- 校验 `traitId` 非空（新建态无词条可删，虽按钮已禁用仍兜底提示）。
- 确保 `traitDefManager` 已初始化 → `await removeTrait(this.traitId)`。
- toast `词条「名称」已删除` → `getRouter().back()` 返回上一层。

---

## 4. 数据流与联动

```
TraitEditor.confirmDelete → 弹窗确认(secondaryButton=删除)
  → doDelete → TraitDefinitionManager.removeTrait(id)
      → 删覆盖 + deletedIds.push(id) → persist() → applyMerge()
          → 工作注册表剔除该词条 → getAllTraits() 即时不再含它
  → toast + back()
```

### 4.1 已挂载词条的残留处理
- 删除的词条若已被挂载到角色 `character.traits` / `lustProfile.traits`（按**名称**引用），删除后该名称为「未知词条」，`sumTraits` 会忽略其数值（仅保留为标签，见 [`managers/TraitResolver.ets`](../../entry/src/main/ets/managers/TraitResolver.ets)）——**不会报错，但数值不再贡献**。
- 彻底清除残留沿用既有「清理非法词条」链路（`cleanInvalidTraits` / `cleanCharacterTraits`，仍在选择列表状态按钮可触发）。

---

## 5. 边界与注意

- `mode` 取值：进入时 `'edit'`（默认）或路由参数 `mode='create'`；创建态进入时已 `traitId = 'custom_<时间戳>'`（非空），**但仍置灰禁用**删除——判断只依赖 `this.mode`。
- 删除内置词条 = 永久隐藏（除非再保存同一 id 重建）；`resetToDefaults` 可一键全量还原。
- 数组/空值安全：`deletedIds` 默认 `[]`，写入/读取均容错，不影响旧存档升级。

---

## 6. 相关文档

- 词条系统理解（公式/聚合/注入）：[`NUMERIC_SYSTEM.md`](../current/NUMERIC_SYSTEM.md)
- 进度与占位登记（唯一真源）：[`PROJECT_STATUS.md`](../current/PROJECT_STATUS.md)
- 项目总览（入口/导航）：[`../README.md`](../README.md)
- 分层架构与依赖方向：[`ARCHITECTURE.md`](../current/ARCHITECTURE.md)
