# 情欲专精等级解锁指令系统（Lust Mastery Level · 设计规范 v2）

> 状态：`✅ v2 已实现并真机抽查通过`（`20260822.1.040`，派生降级 + 计数/升级，见 §7b）
> 本文档是**「按情欲专精等级解锁 / 降级指令组合」功能的设计与唯一理解源**。
> 关联：等级数据 `lustLevel` 属人物系统（[`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md)）；指令派生状态机见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2；全局进度与占位登记见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)。

---

## 0. 需求一句话（v2 反转）

**给玩家增加「情欲专精等级」（Lust Mastery Level），按等级解锁更复杂度的指令形态**。
等级不足时**不使用 UI 置灰提前限制**，而是在**指令派生时提前拦截并降级**：玩家点击某个目标/体位，引擎不跑出超越当前等级的复杂形态，而是跑出**该形态降级后、当前等级可执行的形态**（如「亲吻额头到脸颊」在 Lv1 派生为「亲吻脸颊」）。

- 默认等级 = 1。
- 升级占位口径：玩家 **进局次数** 达 100 → Lv2、达 500 → Lv3（暂定，见 §5 留档项）。

> **为什么反转**：v1 采用「canDerive 判非法 → UI 置灰」。实测「亲吻额头」后，额头的可达集内部位全部被置灰（因若点击会派生 Lv1 非法的 `亲吻X到Y`，`canDerive` 返回 false）。体验差：玩家无法表达"想往哪走"。v2 改为**派生降级**——可达目标仍可点，点了按当前等级派生为合规形态，玩家始终能连续操作。

---

## 1. 等级 → 指令组合映射（核心规则，本版保留）

> **指令形态以现有结构化 `CommandState`（`posture` + `segments[]`）为唯一承载**；「操干」= 体位相关形态，「亲吻/爱抚」= 动作段。

### 1.1 等级明细（需求形态 ↔ 结构化表达）

| 需求指令形态 | CommandState 表达 | Lv1 | Lv2 | Lv3 |
|---|---|---|---|---|
| 亲吻（亲吻X） | `segments=[亲吻X]` | ✅ | ✅ | ✅ |
| 爱抚（爱抚X） | `segments=[爱抚X]` | ✅ | ✅ | ✅ |
| 操干（体位确立） | `posture=传教士位（主动）`, `segments=[]` | ✅ | ✅ | ✅ |
| 操干并亲吻 | `posture=体位`, `segments=[亲吻X]` | ✅ | ✅ | ✅ |
| 操干并爱抚 | `posture=体位`, `segments=[爱抚X]` | ✅ | ✅ | ✅ |
| 亲吻到亲吻（亲吻X到Y） | `segments=[亲吻X到Y]` | ⛔ | ✅ | ✅ |
| 爱抚到爱抚（爱抚X到Y） | `segments=[爱抚X到Y]` | ⛔ | ✅ | ✅ |
| 操干到操干（体位转换） | `posture=A到B`, `segments=[]` | ⛔ | ✅ | ✅ |
| 操干并亲吻到亲吻 | `posture=体位`, `segments=[亲吻X到Y]` | ⛔ | ✅ | ✅ |
| 操干并爱抚到爱抚 | `posture=体位`, `segments=[爱抚X到Y]` | ⛔ | ✅ | ✅ |
| 亲吻并爱抚 | `segments=[亲吻X, 爱抚Y]` | ⛔ | ⛔ | ✅ |
| 爱抚并亲吻 | `segments=[爱抚Y, 亲吻X]` | ⛔ | ⛔ | ✅ |
| 操干并亲吻并爱抚 | `posture=体位`, `segments=[亲吻X, 爱抚Y]` | ⛔ | ⛔ | ✅ |
| 操干并爱抚并亲吻 | `posture=体位`, `segments=[爱抚Y, 亲吻X]` | ⛔ | ⛔ | ✅ |

### 1.2 结构化判定规律（实现依据，本版保留）

> **关键结论**：三级 = 三个「复杂度解锁」档，可用 `segments.length` 与 `segment.end` 两维精确判定，不需枚举指令名。

| 等级 | segments.length 上限 | 允许延伸段（`end != ''`） | 允许体位转换（posture 含「到」） | 语义 |
|---|---|---|---|---|
| **Lv1** | ≤ 1 | ❌（单目标） | ❌（仅体位确立） | 单动作·单目标 |
| **Lv2** | ≤ 1 | ✅（`X到Y`） | ✅（`A到B`） | 单动作·可延伸 |
| **Lv3** | ≤ 2 | ✅ | ✅ | 双动作并存（亲吻并爱抚） |

> ✅ 等级提升后低级形态保留：上层等级自动放行所有更低等级形态（Lv3 覆盖 Lv1+Lv2+Lv3 全部）。

---

## 2. 派生拦截 + 降级（v2 核心机制）

### 2.0 核心转变：由「判非法拒绝」改为「派生降级」

| | v1（已废弃） | v2（本版） |
|---|---|---|
| 等级受限形态的处理 | `deriveCandidate` 返回 null → `canDerive` false → **UI 置灰** | `deriveCandidate` **产出降级后的合规形态** → 仍可执行 |
| `canDerive` 的语义 | 反映"是否等级合法" | 反映"是否**基础可达/合法**"（体位词集+可达+部位唯一），不再含等级闸门 |
| 玩家感受 | 高级目标点不了（置灰） | 都能点，点了跑出当前等级能做的形态 |

### 2.1 接入点（复用派生状态机，改造「生产」而非新增「拒绝」）

现有链路：`CommandSystem.getCurrentCommand / canDerive → deriveCandidate → deriveActionState / derivePostureState → candidateLegal`。

**沿现有状态机生产，为 `deriveCandidate → deriveActionState / derivePostureState` 增加 `level` 入参**，在各派生分支内**依照 §1.2 判定规律降级**，跑出的 `nextState` 恒为玩家当前等级可执行形态；`candidateLegal` 不变，只是对降级后的形态再行硬约束校验。

```ts
// deriveCandidate 增 level 透传（CommandSystem 保持纯，level 作入参，同 §2.3）
private deriveCandidate(categoryIndex, categoryItem, optionParts, level): CommandState | null {
  const category = this.categoryList[categoryIndex]
  let nextState = (category === '操干')
    ? this.derivePostureState(cur, optionParts, categoryItem, level)
    : this.deriveActionState(cur, category, optionParts, level)   // 亲吻/爱抚
  if (nextState === null) return null
  if (!this.candidateLegal(nextState)) return null                 // 硬约束不变，仅校验降级后的形态
  return nextState
}
```

> **硬约束与等级解耦**：`candidateLegal`（体位词集/可达/部位唯一）**不改**，等级只影响派生产出形态。`canDerive` 与 `getCurrentCommand` 都走 `deriveCandidate`（同源），UI 不再因等级置灰，仅基础不可达仍置灰（见 §3）。

### 2.2 降级规则（按 §1.2 三条约束逐档拦截）

> 通用规律：**降级保留「末段（最新动作）+ 体位」**；能保留更低等级的完整形态就保留（体位 Lv1 即合法的，降级不丢体位，只砍动作段/延伸/转换）。

**① 延伸（`X到Y`，需 Lv2）—— Lv1 时去延伸**（用户例：亲吻额头到脸颊 → 亲吻脸颊）
- 现有 `deriveActionState` 同动作可达分支：`{action, start: stay, end: optionParts}`（`亲吻X到Y`）。
- Lv1 改为跑**重置单段**分支：`{action, start: optionParts, end:''}`（`亲吻Y`），即丢弃前缀只保留新目标。
- 不可达分支本就重置为单段新动作，无需改。

**② 体位转换（`A到B`，需 Lv2）—— Lv1 时直接确立 B（去"到"）**
- `derivePostureState`：改动前位且 `from !== newPosture` 时 Lv2 产出 `from到newPosture`；**Lv1 产出 `newPosture`**（直接确立目标体位，无转换事件）。

**③ 双段（`亲吻X并爱抚Y` / 体位+双段，需 Lv3）—— Lv1/Lv2 时保留「体位+末段动作」**
- 体位保留：若已落位体位则**保留体位**（操干 Lv1 即合法），只砍动作段组合。
- 动作段保留**末段（最新动作）**：`亲吻X并爱抚Y` → `爱抚Y`；`体位+亲吻X并爱抚Y` → `体位+爱抚Y`。
  - 用户例：`操干并亲吻并爱抚` 在 **Lv1 与 Lv2** 都降为 `操干并爱抚Y`（体位 + 单段爱抚，已达 Lv1 合法且最完整）。
  - 无体位 `亲吻并爱抚` → `爱抚Y`（单段）。
- 现有 `deriveActionState` 异动作分支目前 `count<2` 时产出 `[collapseToSingle(only), 新段]`（2 段）；**Lv<3 改为只产出 `[新段]`**（丢弃旧段）。

> ⚠️ 若 `currentState` 因历史/加载出现 2 段而玩家不足 Lv3（防御），同③降为单段（保留体位+末段）。

### 2.3 等级来源注入：以「玩家（指令发出者）」为准

- **结论**：指令合法性等级 = **玩家 `lustLevel`**（用户确认：以指令发出者的 lustLevel 为准）。
- **数据来源**：`CharacterInstance.lustLevel`（见 [`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md) §1）。玩家实例经 `DateSessionManager.getPlayer().lustLevel` 获取。
- **校验层取数方式（推荐 A）**：`CommandSystem` **保持无角色引用**，等级作为**入参**传入。

```
调用链（推荐，改动最小且保持 CommandSystem 纯）：
  GameMain.handleCommandExecute(idx, item, part)   // 真执行
    → 读 this.playerRef.lustLevel（或 session.getPlayer().lustLevel）
    → TameDataManager.getCurrentCommand(..., level) → CommandSystem.getCurrentCommand(...) → deriveCandidate(..., level) → 降级派生
  GameMain.handleCanDerive(idx, item, part)        // 预判（不再含等级闸门，仅基础可达）
    → 同走 deriveCandidate(..., level) 判 null（降级后恒合法，仅基础非法为 null）
```

> **备选 B**：把 `level` 并入 `PersonaProvider`（`getLustLevel()`）。**推荐 A**：避免改造数值缓存链路、`canDerive` 无 persona 时零成本；若后续「约会对象也发指令」落地（§5.2），A 的逐调用传级更便于双主体各自传等级。

---

## 3. UI（无置灰策略；仅硬非法保留置灰）

- **不再因等级置灰**：`CommandPanel` 走 `onCanDerive → canDerive`，等级受限目标经降级派生 `deriveCandidate` 仍非 null → `enabledMap[part]=true`，**可点**。
- **基础非法仍置灰**：仅当目标不在当前体位词集 / 不可达 / 部位唯一冲突（`deriveActionState` 返回 null）才置灰（`.opacity(0.35)`，见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2.5）。本质是"真非法"而非"等级不足"。
- `getDefaultOptionPart` 逃生机制：仍会跳开基础非法的默认项，不影响等级降级（降级项本就合法）。
- **确认链路**：`GameMain.handleCommandExecute` 传同等级执行 `getCurrentCommand`，跑出的即降级后形态（防御与预判同源）。

> 置灰时序细节（`enabledMap`/`refreshEnabled`/双层拦截）见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2.5，本版不重复；差异仅在「等级不足不再置灰」。

---

## 4. 升级与计数（进局次数口径，暂定占位）

> 派生降级（范围 A）与计数/升级（范围 B）**均已实现**（`20260822.1.040`）。计数口径仍为**占位口径**（进局次数），严格口径（§5.1）留待后续。

### 4.1 计数口径（用户已确认概念，暂定）
- **「约会轮次」= 进局次数**。默认：调用 `DateSessionManager.create` 完成一次会话创建计一次。
- 阈值：进局 **100** 次 → Lv2；进局 **500** 次 → Lv3。
- **留档（未来改为严格口径）**：见 §5.1（玩家与约会对象各自局内欢愉等级 >10 且至少射精 1 次才算一局，提前退出不算局）。

### 4.2 数据落点（跨局持久，设计建议）
- 当前 `SaveSlot` 已含 `player: CharacterInstance`（含 `lustLevel`），用于**等级持久**。
- **进局计数**：设计建议落为玩家 `CharacterInstance.dateCount?: number`（缺省 0）——经 `SaveSlot.player` 与 `deepCopyCharacter` 自动进出存档，持久化零额外接线（与 `lustLevel` 一致，仅手动存档时落盘）。
- **升级写回玩家 `lustLevel`/`lustBaseValue`**：复用 `CharacterManager.upgradeLustLevel`（`NUMERIC_SYSTEM.md`/`CHARACTER_SYSTEM.md` 已具备，见 `CharacterManager.ets L226`）。

### 4.3 挂载点与模块划分（已按此落地，参照）

| 关注点 | 归属 | 说明 |
|---|---|---|
| **计数递增** | `DateSessionManager.create` 成功创建后 | 每次进局 +1（写玩家 `dateCount`） |
| **阈值判定/升级** | 递增后判定：`dateCount` 达 100/500 且 `lustLevel` 未达 → 调 `CharacterManager.upgradeLustLevel` | 复用现有升级方法（`lustLevel += 1` + `lustBaseValue` 更新） |
| **等级展示** | `PlayerPanel` 已有 `情欲专精 LV${lustLevel}` 显示 | 可补充「进局 X / 下档阈值」进度提示（可选） |
| **回游戏即时生效** | 升级后 `GameMain` 读新 `lustLevel` → 下一指令降级档位按新等级放行 | 因派生每次读 `player.lustLevel` 即时生效 |

---

## 5. 留档项（本次不实现，仅记录）

### 5.1 「约会轮次」严格口径（未来变更）
- **将来**：一局 = 玩家与约会对象各自局内欢愉等级超 10 级、且至少射精 1 次；提前退出不算一局。
- 本次：暂按「进局次数」占位，便于先打通链路。

### 5.2 约会对象（partner）也可发出指令（未来功能，押后）
- 将来 partner 也可发指令，校验等级主体按「指令发出者」，partner 以其 `lustLevel` 为准。**本次不深入**；§2.3 选项 A 的逐调用传级便于双主体分别传级。

### 5.3 v1 置灰方案（废弃留档）
- v1 曾实现 `masteryLegal` 判定 + `canDerive` 等级闸门 + UI 置灰。实测导致可达目标全置灰（见 §0），**已废弃**，仅留档避免重蹈。

---

## 6. 实现改动清单（v2 已落地，参照）

| 文件 | 改动 |
|---|---|
| `configs/GameConfig.ets` | 新增 `LUST_MASTERY_UPGRADE_ROUNDS = [100, 500]`（占位阈值）；（若实现 v2 升级） |
| `managers/CommandSystem.ets` | `deriveActionState`/`derivePostureState`/`deriveCandidate` 增 `level` 入参，按 §2.2 三档降级派生；`canDerive`/`getCurrentCommand` 增 `level` 透传（默认 1）。**注意**：降级保留「体位+末段」，`candidateLegal` 不改 |
| `managers/TameDataManager.ets` | `canDerive`/`getCurrentCommand` 增 `level` 透传（默认 1） |
| `pages/GameMain.ets` | `handleCanDerive`/`handleCommandExecute` 读 `player.lustLevel` 传 level |
| `models/Character.ets` | `CharacterInstance` 增 `dateCount?: number`（若实现升级计数） |
| `managers/CharacterManager.ets` | `createCharacter`/`copyCharacter` 携带 `dateCount`；新增计数器/升级用例（若实现升级） |
| `managers/DateSessionManager.ets` | `create` 挂载进局计数/升级（若实现）；暴露 `getPlayer()` 供读 level |

> ⚠️ 本项目开发铁律：小步、可构建、行为可控；`git diff` 核对仅目标文件。实现 v2 前建议先以「仅派生降级、不接升级」落地，确认行为后再接计数/升级。

---

## 7. 验收标准（v2，实现后）

正常态（Lv3 无降级）：
1. **Lv3**：亲吻/爱抚/操干确立/操干并亲吻/操干并爱抚、亲吻X到Y、爱抚X到Y、体位转换、亲吻并爱抚、操干并亲吻并爱抚 全部按需求形态派生，无降级。

降级态：
2. **Lv1 延伸降级**：亲吻X 后点可达 Y → 派生 **亲吻Y**（非 `亲吻X到Y`、非置灰）；点不可达 target → 重置为 `亲吻Y`。
3. **Lv1 体位转换降级**：体位A 后点体位B → 派生 **体位B**（直接确立，无"到"转换）。
4. **Lv1/Lv2 双段降级**：亲吻X 后点爱抚Y → `爱抚Y`；体位+亲吻X 后点爱抚Y → `体位+爱抚Y`（操干并亲吻并爱抚降为操干并爱抚Y）。
5. **无等级置灰**：上述降级目标在 UI 均**可点**（`enabledMap[part]=true`）；仅基础非法（不在词集/不可达/部位唯一冲突）置灰。
6. **同源**：`canDerive`（预判）与 `getCurrentCommand`（真执行）对同一目标跑出**同一**降级形态。
7. **硬约束不变**：`candidateLegal` 无改动；降级形态仍经过硬约束校验，不产出非法指令。
8. **升级（若实现计数）**：进局 100/500 后 `lustLevel` 提升，对应高复杂度形态不再降级；`lustBaseValue` 按 `LUST_BASE_BY_LEVEL` 更新；跨局存读档后等级与计数保持。

---

## 7b. 交付边界与 Revision 记录

- **v1（已废弃）**：校验+置灰已实现，因 UX 缺陷（可达目标全置灰）反转，git 已回退，代码无残留。
- **v2（本版，实现完成）**：设计规范**（派生降级，不置灰；降级保留「体位+末段」；计数/升级为占位口径）**已全部实现并**真机抽查通过**（`20260822.1.040`）。
  - **范围 A（派生降级）**：`CommandSystem`/`TameDataManager` 的 `getCurrentCommand`/`canDerive` 增 `level` 入参（默认 1），`deriveCandidate`/`derivePostureState`/`deriveActionState` 按 §2.2 三档降级派生；`GameMain` 经 `playerLevel()` 读取玩家 `lustLevel`（兜底 1）透传。`candidateLegal` 硬约束未改动。
  - **范围 B（计数/升级）**：`CharacterInstance` 新增 `dateCount?`；`GameConfig` 新增 `LUST_MASTERY_UPGRADE_ROUNDS=[100,500]`；`CharacterManager` 新增 `upgradeLustLevelOn(character)`（直接改实例，不经注册表）与 `recordDateSession(player)`（进局+1 + 按阈值升级）；`DateSessionManager.create` 在进入会话时写回**源玩家**（`stateManager.getPlayer()`）并复制工作副本使局内降级档反映最新 `lustLevel`。`dateCount` 经 `copyCharacter`/`deepCopyCharacter` 进出存档。
  - ✅ **真机抽查通过**（`20260822.1.040`，用户确认）：降级行为 / 进局升级 / 存读档后等级与计数保持均符合 §7。

---

## 8. 相关文档

- 项目总览：[`../README.md`](../README.md)
- 进度与占位：[`PROJECT_STATUS.md`](PROJECT_STATUS.md)
- 指令派生状态机（`deriveActionState`/`derivePostureState` 层）：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2
- 指令合法性校验与 UI 置灰（实现层，本版仅硬非法置灰）：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2.5
- 人物系统（lustLevel / 情欲专精 / upgradeLustLevel）：[`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md) §1~§2、§6
- 架构分层与依赖方向：[`ARCHITECTURE.md`](ARCHITECTURE.md)
