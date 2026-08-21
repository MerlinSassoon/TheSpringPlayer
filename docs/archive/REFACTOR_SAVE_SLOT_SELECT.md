# SaveSlotSelect 解耦合重构方案（A + B）· 存档系统档案

> ⚠️ **历史工程文档（已完成的方案记录）**：本文记录的 A（领域视图下沉 SaveManager）+ B（拆出 SavePlayerZone/SaveNote 组件）重构**已全部完成**（见 [`../current/ARCHITECTURE.md`](../current/ARCHITECTURE.md) F 档），存档系统已落地。本文件保留为**存档系统的设计与演进档案**，供后续维护存档功能时参考。
> **存档系统当前进度**见 [`../current/PROJECT_STATUS.md`](../current/PROJECT_STATUS.md) §1.1；**其余未在本文的待办**见文末「存档系统后续待办」。

> 目标：遵循 [`../current/ARCHITECTURE.md`](../current/ARCHITECTURE.md) §0 分层铁律，把 `SaveSlotSelect.ets`（710 行全栈单页）瘦身为
> 「拿 slits → 调 manager 算视图 → 刷 @State → 渲染」的纯编排页。
> 原则：**小步、可构建、行为零变化**（对齐项目一贯演进原则）。
>
> 状态标记：`☐ 待做` · `◐ 进行中` · `✅ 已完成`
>
> **范围**：A（领域视图/规则下沉到 SaveManager）+ B（拆出槽位卡片/玩家分区 UI 组件）。
> 不含 C（@Observed 替换 reloadTick），C 列为后续可选优化。

---

## 1. 现状问题（已鉴定的耦合点）

| # | 问题 | 危害 |
|---|---|---|
| S1 | 页内 `refreshViews` 携带整块「旧档兼容补全 + 锚点/格位分配」纯领域数据逻辑 | 领域规则埋在页面，不可测、不可复用 |
| S2 | 页内 `playerIdOf`（`L182`）与 `SaveManager.playerIdOf`（`L309`）逻辑重复 | 单点改造需动两处，易漂移 |
| S3 | 认领/归属权限规则 `isCurrentPlayerOwner` / `canSaveInto` 是**玩法规则**却埋在 UI | 规则不可测；且与 SaveManager 内 `playerIdOf` 语义分处两处 |
| S4 | 页内 7 个 @State（mode/slots/playerViews/expandedIds/editingCellKey/noteDraft/pendingNotes）互相关联，`reloadTick` 靠整树重建规避 @State 嵌套不刷新 | 状态面过大、`reloadTick` 为技法性 workaround |
| S5 | `buildCell` 内覆盖/载入/删除按钮 + 备注全内联，与组件复用为零 | 无法复用，页面越胀越大 |
| S6 | `doStore` 页内拼装快照语义，与 SaveManager 的 `toSnapshot`/容量校验边界模糊 | 组装与校验职责分散 |

---

## 2. 目标分层（改动后）

```
SaveSlotSelect(pages)          —— 编排：init → 拿 slots → 调 SaveManager.buildPlayerViews
                                         → 刷 @State → 渲染组件（SavePlayerZone / SaveNote）
                    │ 经 props + 回调
                    ▼
SavePlayerZone/components      —— 纯展示 + 交互（模式、可写性、按钮、备注编辑全上抛）
SaveNote/components            —— 已有，不动（已是纯 props+回调 ✅）
                    ▲ 经传参（slots / playerId / view 领域类型）
                    │
SaveManager(managers)          —— 领域视图构建(PlayerSaveView) + 归属/容量规则（新增方法）
```

**铁律满足**：`SavePlayerZone` **不依赖** SaveManager / GameStateManager，一律经回调上抛；
页面只留「拿模型、调 manager、刷 @State、路由」。

---

## 3. 方案 A：领域视图/规则下沉到 SaveManager

**改动文件**：`managers/SaveManager.ets`

### 3.1 新增导出领域视图类型 `PlayerSaveView`

把页内 `interface PlayerSaveView`（页内 `L20-26`）移到 `SaveManager.ets` 并 `export`：

```ts
// SaveManager.ets
export interface PlayerSaveView {
  slotKey: string      // 固定角色槽锚点（player_1/2/3），位置不随数据变动
  playerId: string     // 该槽当前归属角色身份 id（空槽为空串）
  playerName: string
  isEmpty: boolean     // 该角色槽当前无任何存档
  cells: (SaveSlot | null)[] // 长度固定 4
}
```

> 类型放 managers 而非 models 的原因：`cells` 组装依赖 `SaveSlot`（models）与 `PLAYER_SLOT_KEYS`（configs/managers 常量），且它在 managers 层是「视图投影」而非持久化模型。若严格坚持「models 零业务」，放 managers 也符合 [`ARCHITECTURE §0`](../current/ARCHITECTURE.md)（managers → models 单向依赖）。

### 3.2 新增 `buildPlayerViews(slots: SaveSlot[]): PlayerSaveView[]`

把页内 `refreshViews`（`L77-140`）整段逻辑**原样搬迁**，仅把 `this.slots` 改为入参 `slots`：

- 旧档兼容补全（缺 `playerSlot` / `cellIndex`）
- 锚点分配（`pidAnchor` / `freeIter` / `anchorUsed`）
- 固定 3 槽 × 4 格落位
- 组装 `PlayerSaveView[]`

`anchorUsed` 转为 private 成员（或在方法内闭包）。

### 3.3 新增权限判定方法

```ts
// 该角色槽是否归某 players 所有（view.playerId === playerId）
isCurrentPlayerOwner(view: PlayerSaveView, playerId: string): boolean

// 该角色槽是否可被某 playerId 写入（空槽任意；有主槽仅归属）
canSaveInto(view: PlayerSaveView, playerId: string): boolean

// 统一玩家身份标识（复用现有 private playerIdOf，消除页内重复）
// （playerIdOf 已是 private，保留）
```

> 两方法签名把 `playerId` 作为入参，**不读取 GameStateManager**，保持 manager 无 UI/无状态。
> 页面负责 `currentPlayerId()` 后传入。

### 3.4 不改动项（关键）
- **`saveSlot` / `getSlots` / `deleteSlot` 接口与语义保持不变** —— `CharacterCreate`/`TraitMount`/`TraitEditor` 依赖它们，不可破坏。
- **`playerIdOf` private 保留**，仅顺带复用，删除页内重复实现。

---

## 4. 方案 B：拆出槽位 UI 组件

**新增文件**：`components/SavePlayerZone.ets`（一个文件内两个 struct 或拆两个文件）

### 4.1 `SavePlayerZone`（玩家分区：标题 + 展开/收起 + 4 格卡片）

对应页内 `buildPlayerView`（`L549-582`）+ `buildCell`（`L409-545`）+ 标题辅助。

**Props（全部经 @Prop 注入，不 import 任何 manager）：**

```ts
@Prop mode: 'load' | 'save'
@Prop view: PlayerSaveView          // 领域视图（由页面算好传入）
@Prop isExpanded: boolean
@Prop writable: boolean             // = 页面 isWritable(view)
@Prop editingCellKey: string
@Prop noteDraft: string
@Prop pendingNotes: Record<string, string>
```

> 说明：`PlayerSaveView` 类型从 SaveManager 导出，组件 import 它只是「读类型」，不触 manager 单例 —— 符合「models/managers 类型可读、实例不接触」。

**Callbacks（一律上抛，由页面持有状态与动作）：**
```ts
onToggleExpand: () => void
onLoadCell: (cell: SaveSlot) => void          // 载入
onDeleteCell: (cell: SaveSlot) => void        // 删除
onStoreCell: (cell: SaveSlot | null, idx: number) => void  // 覆盖/新建
onNoteEdit: (key: string, current: string) => void
onNoteSubmit: (key: string) => void
onNoteDraftChange: (value: string) => void
```

### 4.2 抽取页内辅助（页面保留或随组件携带）
- `fmtTime` / `travelerSummary` / `shortId` / `headerOf` / `headerColor` / `cellKey`：这些是纯展示，随组件迁移到 `SavePlayerZone`（组件内私有方法），进一步给页面瘦身。
- `effectiveNote` 逻辑可保留页面（因为依赖 `pendingNotes` 状态在页面持有）或传入组件；建议**页面算好 `content` 传给 SaveNote**，组件不再触碰取数。

### 4.3 `SaveNote` 组件不动
已是纯 props+回调（`L22-68`），复用即可。

---

## 5. 页面瘦身后的最终形态（目标）

`pages/SaveSlotSelect.ets` 保留职责：

| 保留 | 说明 |
|---|---|
| `aboutToAppear` / `init` / `loadSlots` | 拿 data → 调 `buildPlayerViews` → 刷 @State |
| `@State` | slot / playerViews / mode / expandedIds / editingCellKey / noteDraft / pendingNotes（reloadTick 暂留） |
| `loadSlot` | 写 GameStateManager + 路由（唯一保留 GameStateManager 处） |
| `doStore` / `doDelete` / `confirm*` / `openEditor` / `confirmNote` / `clearPending` / `switchMode` | 业务动作，转发给 SaveManager 与回调，经组件上抛 |
| `currentPlayerId()` / `isWritable()` | 取身份并算可写性，传给组件 |
| `buildModeBar` / `build` | 页面骨架 |

**移除/下沉**：`PlayerSaveView` 接口、`refreshViews` 领域逻辑、`playerIdOf` 重复、内联 `buildCell`/`buildPlayerView` 及其展示辅助。

---

## 6. 实施顺序（每步可构建、行为零变化）

1. **Step A1**：`PlayerSaveView` 类型 + `buildPlayerViews(slots)` + `anchorUsed`、`isCurrentPlayerOwner`/`canSaveInto` 移/加到 `SaveManager`，页面改为调用（`refreshViews` 删除）。
   - 验收：`git diff` 仅 SaveManager + SaveSlotSelect；构建通过；行为不变。 ✅
2. **Step A2**：页内 `playerIdOf` 删除，改用 SaveManager（消除 S2 重复）。 ✅
3. **Step B1**：新增 `components/SavePlayerZone.ets`（含分区 + 卡片 + 展示辅助），页面 `buildPlayerView`/`buildCell` 改为渲染该组件。 ✅
4. **Step B2**：页面删除内联按钮/卡片/辅助方法，只留编排与回调转发。 ✅
5. **收尾**：清掉页面内不再使用的 import（`Runtime` 若仅 init 用仍保留；确认无残留）；更新 [`../README.md`](../README.md) 与 [`../current/ARCHITECTURE.md`](../current/ARCHITECTURE.md) 涉及 `SaveSlotSelect`/`SaveManager` 分工的描述；**移除存档功能诊断日志**（`[存档]`/`[存档诊断]` 前缀的 info/log/warn 打印，含 `SaveManager.logSlots` 与 saveSlot/deleteSlot、`SaveSlotSelect.loadSlots`/`refreshViews`/`doDelete`/`doStore`、`SavePlayerZone.headerOf`、`CharacterCreate.createInitialSave`、`TraitMount` 存档同步的日志；保留 `console.error` 错误路径日志）。 ✅

---

## 7. 验收标准

1. 一次只动一个关注点，保持其余不动。
2. 每步改动后**可构建、行为零变化**（`git diff` 核对仅目标文件变化）。
3. `components/SavePlayerZone` **不 import 任何 manager/单例**，类型仅可读。
4. 页内仅 `doStore`/`loadSlot` 触 SaveManager/GameStateManager，其余规则在 manager。
5. 更新文档：[`ARCHITECTURE.md`](../current/ARCHITECTURE.md) `SaveManager` 职责补述「视图构建」，[`PROJECT_STATUS.md`](../current/PROJECT_STATUS.md) 存档系统说明同步。

---

## 8. 存档系统后续待办

> 本文对应的重构（A+B）已完成。存档系统仍在维护，其**继续待办**以本表为准，全局路线见 [`../current/PROJECT_STATUS.md`](../current/PROJECT_STATUS.md) §4.1。

| 待办 | 说明 | 状态 |
|---|---|---|
| **接入 `timeData` / `buffData`** | 把时间与运势纳入跨局持久（`SaveSlot` 预留字段） | ☐ |
| **`@Observed/@ObjectLink` 替换 `reloadTick`** | 让 @State 深层刷新生效，降低状态面（回归风险中） | ☐ 可选深化 |
| **`SaveManager` 接口化（IoC）** | 彻底消除页面 `new 单例` | ☐ 可选深化 |
| **`doStore` 快照组装下沉** | `SaveManager.composeUpdate(...)`，需确认与现有调用方不冲突 | ☐ 可选深化 |

- C 后续可深化（原 §8 列表对应项已在 ARCHITECTURE.md §5 归档）
