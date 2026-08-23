# 旅客自动化 · 落地硬化（TRAVELER_AUTOMATION_IMPL）

> **状态：`⸙ 实现级硬化规范 / 待立项`**（决策已足够，可照文落地）
> 本文档是 `TRAVELER_AUTOMATION.md`（设计稿）+ **本轮落地决策（场景/搭讪/双向约会发起）** 的实现级硬化：给出**数据契约**、**现有类型精确改造面**、**详细落地步骤**与**里程碑验收标准**，实现者可照此直接写代码。
> **设计规则（冻结点、命名、模块划分）以 [`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md) 为唯一源**；本文只做"把它变成可落地形状"，并明确标注**需您（工作负责人）占位决策或确切执行的关键节点**（见 §1 / §9）。
> 验收口径：与本项目其他系统一致，**DevEco/hvigor 编译验证 + 真机抽查行为正确**（不强求纯函数单测，能抽成纯函数的尽力）。
> 关联：指令派生状态机见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2；约会会话见 [`ARCHITECTURE.md`](ARCHITECTURE.md) §E；词条数值见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md)；休闲页见 `pages/GameRelax.ets`。

---

## 0. 一句话

**把约会从「玩家单方驱动」演进为「场景社交 + 回合闭环」**：
- **进局前（场景/搭讪）**：玩家身临场景（如酒吧）→ 选择旅客搭讪 → 发起**预设约会动作**（双向：旅客也可搭讪玩家）→ 对方配合则**进入局内**、拒绝则到场结果；玩家侧配合/拒绝一律**弹窗占位**。
- **局内（回合闭环）**：严格一对一交替，旅客每回合**自主发起一次**（词条偏好生成器）+ 玩家对旅客指令配合/拒绝（弹窗占位）。

贯通机制：① `enumCommandCandidates`(旅客生成器基础) ② 预设动作 `→CommandState` 映射(场景动作进数值) ③ `DateSessionManager` 回合调度 ④ 弹窗占位响应。

---

## 1. 落地决策基线（本轮已拍板，写代码时以本节为准）

| # | 决策点 | 结论 | 决定性理由 |
|---|---|---|---|
| D1 | 落地节奏 | **一步到全量**（不先做地基隔离）；但**内部仍需"小步、可构建、可回滚"**（见 §9 子步） | 工作负责人选定全量落地 |
| D2 | 局内回合语义 | **严格一对一交替**（设计稿 Q1） | 设计稿冻结 + 已确认 |
| D3 | 旅客发起 | 每回合旅客**自主发起一次** | 已确认 |
| D4 | 场景归属 | 场景系统挂在 **`GameRelax`（休闲页）**，酒吧等场景为入口；`GameBattle` 暂不动 | 已确认 |
| D5 | 玩家场景动作 | 场景中玩家用**预设动作库**（下拉/列表选，如 亲吻嘴唇/轻抚脸颊…），初版不接自由派生 | 已确认 |
| D6 | 局内与场景关系 | 场景只负责**进局前**；局内沿用 `CommandPanel` 自由派生 + 旅客自主发起/响应 | 已确认 |
| D7 | 玩家响应 UI | 玩家侧配合/拒绝（**局外+局内**）一律**弹窗占位**，不动现有约会 UI | 已确认 |
| D8 | 旅客反搭讪动作 | 场景中旅客搭讪玩家，**复用规则生成器按词条挑**（与局内生成同一套） | 已确认 |
| D9 | 预设动作入数值 | 预设动作**直接映射 `CommandState`**，接受后复用 `executeCommand` 双主体复账（真正结算） | 已确认 |
| D10 | 进局计数 | **只有「场景约会动作被接受→实际进局」才 `recordDateSession`**；拒绝/场景逗留不计 | 设计稿冻结 + 已确认 |
| D11 | 文档组织 | 本套落地计划**并入本文档**，不另建场景社交文档 | 已确认 |

> ⚠️ **关键节点说明**：D1/D2/D3/D4/D5/D7/D8/D10 均已确认；**D6（局内是否也接预设）与 D9（预设是否真结算）为核心节点，已按推荐确认**。若后续觉得局内也想用预设、或预设想先不结算做纯文案，属**推翻 D6/D9**，需回到本节改。

---

## 2. 实现前置缺口（已核对代码，非猜测）

### 2.1 `CommandSystem` 缺「枚举当前全部合法候选」API —— 必补
- **现状**（已核实 `CommandSystem.ets`）：仅单目标原子派生 `private deriveCandidate(categoryIndex, categoryItem, optionParts, level): CommandState | null`；`deriveActionState/derivePostureState` 基于 `currentState` 单向产出，**无一次性罗列全部合法形态入口**；数据源 `categoryList/optionPartsData/reachability/validPostures` 已齐备。
- **新接口**（放 `CommandSystem`，派生函数保持纯、复用）：
```
enumCommandCandidates(level: number): Candidate[]
interface Candidate { categoryIndex: number; categoryItem: string; optionParts: string; nextState: CommandState }
```
实现要点：遍历 `categoryList` × 当前体位对应词集（`optionPartsData[postureStay(posture)]` 各动作层 / `validPostures`），对每个 `(categoryItem, optionParts)` 调 `deriveCandidate`，非 null 即候选；**不含「拔出/射精」**（旅客候选池只放动作）；`candidateLegal` 为最终闸门。

### 2.2 `DateSessionManager` 是「原子结算」，无回合调度 —— 必改
- **现状**（已核实 `DateSessionManager.ets`）：`executeCommand(state)` 一次性双主体结算（体位扣体→冷却→双主体欢愉/精力，含 `handlePartnerEnergyGain` 内嵌射精→冷却）；`create()` 即建会话、无局外/场景态；`run` 仅 `lastState/ejacTriggered`。
- **复用点**：旅客发起的指令**同样走 `executeCommand` 复账**（发射/冷却天然支持），只是"谁发起、谁响应"变了——**不需新结算逻辑**。
- **需新增**：`turn/sessionPhase/history/refusalStats` 状态 + 方法（见 §6）。

### 2.3 `CommandPanel` 纯「玩家主动选→确认」单向 UI
- **现状**（已核实 `components/gameMainComponents/CommandPanel.ets`）：数据 `@Prop categoryList/categoryParts/optionPartsData`、回调 `onExecuteCommand/onCanDerive/onOrganizeLanguage/onConfirm`、`@State enabledMap` 置灰。
- **本方案不改 CommandPanel**：场景动作走预设库、局内玩家照旧用 CommandPanel、旅客响应/场景回应走**弹窗占位**（D7）。

---

## 3. 数据契约（新增类型集中定义）

> 前缀 `TRAVELER_` 避免混淆；全部新增不动现有类型。建议放 **`models/TravelerAutomation.ets`**（纯类型，零 import）。场景相关可放同文件或 `models/Scene.ets`。

```ts
// 回合持有者 / 阶段
export type TurnOwner = 'player' | 'traveler'
export type SessionPhase = 'pregame' | 'in_round' | 'ended'

// 旅客生成器产出的候选（复用于 局内自主发起 + 场景反搭讪）
export interface TravelerCandidate {
  action: '亲吻' | '爱抚' | '操干'
  target: string                 // 部位 / 体位名（对齐 optionParts）
  weight: number                 // 词条偏好权重
  nextState: CommandState        // 复用 CommandState
}

// 场景预设动作库条目（D5 / D9）
export interface ScenePresetAction {
  key: string                    // 稳定 id，如 'kiss_lips'
  label: string                  // UI 显示，如 亲吻嘴唇
  description: string            // 场合文案（可走文本库）
  state?: CommandState           // 预设直接映射的 CommandState（接受后复账）
}

// 搭讪请求 / 场景互动结果
export interface SceneInvite {
  initiator: 'player' | 'traveler'
  presetKey?: string             // 玩家发起的预设动作 key
  travelerState?: CommandState   // 旅客反搭讪时，生成器产出的动作
}

export interface SceneInviteResult {
  accepted: boolean
  phase: SessionPhase            // pregame→接受→in_round / 拒绝→ended
  reason?: RefusalReason
  text: string                   // 演绎文本（配合→开场文本 / 拒绝→拒绝文本）
}

// 玩家侧响应（弹窗占位，D7）
export type PlayerResponse = 'accept' | 'refuse'   // 弹窗里二选一

// 拒绝原因标签（初版占位，见设计稿 §5.3/Q8）
export type RefusalReason =
  | 'posture_conflict' | 'part_shame' | 'oral_concern'
  | 'orientation_mismatch' | 'state_exhausted'

// 拒绝统计（设计稿 §5.4）
export interface TravelerRefusalStats { consecutive: number; total: number }

// 旅客偏好（由词条推导，§7）
export interface TravelerPreference {
  postureWeights: Record<string, number>
  bodyWeights: Record<string, number>
}
```

> **决策点（偏好权重来源）**：**复用 `TraitDef` 既有维度**（`postureBonuses`→体位、`bodyBonuses`→部位、`kiss/stroke/sexBonus`→动作系数），不新增字段；备选：新增 `TraitDef.travelerPreference`。见 §7.2。**如需您拍板可忽略（推荐复用）**。

---

## 4. 场景 / 搭讪 / 双向约会发起（进局前，挂 `GameRelax`）

> 定位：D4/D5/D8/D9/D10。这是本系统**进局的唯一入口形态**（取代原 `GameHub`「约会」直进 `GameMain`）。

### 4.1 场景系统（`GameRelax` 落成场景入口）
- `GameRelax`（休闲占位页）改造成**场景列表**：初版提供「酒吧」一个场景（占位场景数据放 `configs`/`rawfile`），可后续扩。
- 场景内展示**在场可搭讪旅客**（取自 `GameStateManager` 的 `dateList`/`currentCharacter`）。
- 反向：旅客也出现在场景中、可搭讪玩家（D8）。

### 4.2 玩家搭讪流程（玩家主动 → 旅客回应）
```
GameRelax 场景 → 点选旅客 → 「搭讪」→ 弹窗选「预设约会动作」（ScenePresetAction 下拉/列表）
  → 构造 SceneInvite{initiator:'player', presetKey} → DateSessionManager.openScene(invite)
      → 旅客按规则判定配合/拒绝（resolveFromTraveler，规则见 §7.3）
         配合 → accepted=true → 进局（in_round）+ 开场文本 + recordDateSession（D10）
         拒绝 → accepted=false → SceneInviteResult.accepted=false → 停留场景（不 recordDateSession）
```

### 4.3 旅客反搭讪流程（旅客主动 → 玩家回应，弹窗占位）
```
场景中，规则触发（可 random / 词条偏好高时）→ 生成器 actor：traveler 挑一个合法动作（复用 §7 生成器，D8）
  → SceneInvite{initiator:'traveler', travelerState}
  → 弹窗展示「旅客想{动作}」→ 玩家 配合/拒绝（PlayerResponse，D7）
     配合 → 复用 executeCommand 复账 + 视同建立约会/进局（口径同 D10 讨论，见 §9 步骤 E4 关键节点）
     拒绝 → 拒绝惩罚 + 停留场景
```

> ⚠️ **关键节点（需您确切执行/占位）**：**旅客反搭讪"被配合"是否进局**——旅客搭讪玩家成功，是直接建立约会进局（对称 D10），还是仅算一次友好互动不入局？**初版建议对称：旅客搭讪成功也进局**（否则双向不对称）。见 §9 步骤 E4。

### 4.4 弹出 UI（D7，玩家侧）
- 玩家**配合/拒绝**交互统一用**弹窗占位**（`showAlertDialog` 或其封装，对齐现有 `SaveSlotSelect` 删除确认款）。
- 弹窗展示文案 + 两个按钮「配合/拒绝」，回调上抛给 GameMain/GameRelax,不引入新页面、不动现有约会 UI。

---

## 5. 预设动作库 → CommandState 映射（D5/D9）

> 场景预设动作要真正入数值（D9），必须能映射成现有结算消费的 `CommandState`。

### 5.1 映射规则
- 每条 `ScenePresetAction.key` → 一条 `CommandState`（对齐 `NUMERIC_SYSTEM.md` §2 结构）：
  - 亲吻类（如 `kiss_lips`）→ `{ kind:'normal', posture:'', segments:[{action:'亲吻', start:'嘴唇', end:''}] }`
  - 爱抚类（如 `stroke_cheek`）→ 同理 `start:'脸颊'`
  - 体位类（如 `posture_missionary`）→ `{ kind:'normal', posture:'传教士位（主动）', segments:[] }`
- **合法性校验**：映射出的 `CommandState` 须经 `candidateLegal`/`isTargetIn` 校验后才可入账（脚本/静态预校验，避免非法预设）。
- **数据源**：预设库放 `configs`（纯常量）或 `rawfile`;初版数量 ~5–10 条覆盖亲吻/爱抚/体位三类。

### 5.2 预设与自由派生的关系
- 场景用预设（简洁、场合化）;局内用自由派生（现有 CommandPanel,丰富）。两者最终都归一到 `CommandState` → `executeCommand` 复账,机制统一。

---

## 6. 局内回合循环（严格交替，D2/D3/D6）

> 局内沿用 `CommandPanel` 自由派生（D6），叠加「旅客自主发起一次/回合 + 玩家弹窗响应」。

### 6.1 状态与方法（`DateSessionManager` 新增）
```
turn: TurnOwner = 'player'            // 初始玩家
sessionPhase: SessionPhase = 'pregame'
history: CommandState[] = []
refusalStats: TravelerRefusalStats = { consecutive: 0, total: 0 }

// 场景互动（§4）入口
openScene(invite: SceneInvite): SceneInviteResult

// 玩家发起阶段：照旧走现有 CommandPanel → 玩家 executeCommand(state)
//   → 结算后，turn→'traveler'，进入旅客自主发起（§6.2）

// 旅客自主发起：从候选池按词条挑一条（§7）作为 travelerState，等待玩家响应
beginTravelerTurn(): TravelerCandidate

// 玩家对旅客指令响应（弹窗 D7）
acceptAsPlayer(): DateSessionSnapshot   // 配合：executeCommand(travelerState) 复账 → turn→'player'
refuseAsPlayer(): DateSessionSnapshot   // 拒绝：resetCommandState 清空 + 拒绝惩罚 → turn→'player'

// 旅客对玩家指令的配合/拒绝判定（玩家 executeCommand 前由规则判定，见 §7.3）
resolveTravelerResponse(state: CommandState): { accepted: boolean, reason?: RefusalReason }
```

### 6.2 单回合流程
```
[玩家阶段] CommandPanel 选动作 → 玩家 executeCommand(state) 复账 → resolveTravelerResponse 判旅客配合/拒绝
   ├ 配合 → 继续，turn→traveler
   └ 拒绝 → 拒绝惩罚 + 拒绝统计；仍 turn→traveler（旅客仍自主发起）
[旅客阶段] beginTravelerTurn() 挑 travelerState → 弹窗「旅客想{动作}」
   ├ 配合 → acceptAsPlayer() 复账（含可能的射精/冷却）→ turn→player
   └ 拒绝 → refuseAsPlayer() 清空+惩罚 → turn→player
→ 循环；拒绝统计达阈值（占位5）→ 提前结束回场景/大厅
```

> 「拒绝」承接设计稿 §5.3：**打断当前全部指令清空**（对应 `TameDataManager.resetCommandState()`）。

---

## 7. 旅客指令生成器（规则占位版，D8 复用）

> 场景反搭讪与局内自主发起**共用同一生成器**（D8）。初版只铺词条层（性格/职业空转占位）。

### 7.1 生成流程
```
1. CommandSystem.enumCommandCandidates(playerLevel) → 全部合法候选
2. 按 TravelerPreference（由旅客 traits 聚合）给候选加权（§7.2）
3. 会话状态过滤（初版仅历史去重）
4. 按权重 + 固定轮换抑制 , 选出 travelerState
5. 走 局内 beginTravelerTurn 或 场景反搭讪（D8）
```

### 7.2 偏好权重来源（复用 `TraitDef` 维度）
- 聚合旅客 `traits`（`TraitResolver.sumTraits`，对齐 `TRAIT_SYSTEM.md` §2）：`postureBonuses`、`bodyBonuses`、`kiss/stroke/sexBonus`。
- `postureWeights[位] = postureBonuses[位]`；`bodyWeights[部] = bodyBonuses[部]`；`kissBonus`→亲吻、`strokeBonus`→爱抚、`sexBonus`→操干 动作系数。
- 实现：把 `sumTraits` 映射成 `TravelerPreference` 的纯函数放新 manager；轮换抑制因子等进 `GameConfig`。

### 7.3 配合/拒绝判定（初版占位）
- 默认 `accepted=true`：拒绝仅命中占位规则时触发（如旅客精力低下 `state_exhausted`）。阈值进 `GameConfig`。
- 拒绝原因表最终来源：设计稿 Q8 —— 从词条/性格/职业设计后按底层规则定，**初版只留 `RefusalReason` 枚举 + 占位判定函数**，不空想数值。

---

## 8. 现有类型精确改造面（清单）

| 文件 | 现有能力 | 本轮落地改动 |
|---|---|---|
| `managers/CommandSystem.ets` | 单目标原子派生 | 新增 `enumCommandCandidates(level)`（§2.1），复用派生，零改派生逻辑 |
| `managers/TameDataManager.ets` | CommandSystem 门面 | 透传 `enumCommandCandidates`；「拒绝清空」触点（调 `resetCommandState`） |
| `managers/DateSessionManager.ets` | 原子 `executeCommand` | 加 `turn/sessionPhase/history/refusalStats` + `openScene/beginTravelerTurn/acceptAsPlayer/refuseAsPlayer/resolveTravelerResponse`（§6.1）；`executeCommand` 复账逻辑**复用不改** |
| `managers/TraitResolver.ets` | `sumTraits` | 新增 `sumTraits → TravelerPreference` 纯函数（§7.2） |
| `managers/BattleEngine.ets` | 纯函数结算 | 复核把「拒绝惩罚」做成纯函数（初版用）；坚持消耗留 M3 |
| `pages/GameRelax.ets` | 休闲占位页 | 改造为**场景入口**：场景列表 + 在场旅客 + 搭讪（§4.1） |
| `pages/GameMain.ets` | 进局编排 | 回合切换：玩家阶段照旧 + 旅客阶段弹窗响应（D7）；进局首屏若无 scene 需含预设入口？——见 §9 步骤 E2 关键节点 |
| `components/gameMainComponents/CommandPanel.ets` | 玩家主动发指令 | **不改**（D6） |
| `pages/GameHub.ets` | 「约会」直进 GameMain | 改为**进场景**（`GameRelax`）；或保留但作为快捷路径 — §9 步骤 E1 关键节点 |
| 新增 `models/TravelerAutomation.ets` | — | 集中新增类型（§3） |
| 新增 `managers/TravelerAutomationManager.ets` | — | 旅客生成器 + 偏好映射 + 配合/拒绝/拒绝统计 |
| `configs/GameConfig.ets` / `configs/ScenePresets.ets` | 配置常量 | 拒绝统计阈值 5、提前结束概率、预设动作库、权重轮换抑制因子 |

---

## 9. 详细落地步骤（每个关键节点标注「决策需您确认」）

> 节奏：D1 选定**一步到全量**，但每步保持**可构建、可回滚、行为可控**。分 A→F 六个阶段，每阶段末为自然同步点。

### A. 地基（不接 UI，先跑通机制）—— 纯新增、零改现有行为
- **A1** 新增 `enumCommandCandidates(level)`（§2.1）+ `TameDataManager` 透传。**验收**：编译通过 + 真机打印候选全过 `candidateLegal`。
- **A2** 新增 `models/TravelerAutomation.ets`（§3 全部类型）。纯类型, 零逻辑。
- **A3** `TraitResolver` 新增 `sumTraits → TravelerPreference` 纯函数（§7.2）。
- **A4** 审阅 `BattleEngine`,如无「拒绝惩罚」纯函数则新增一个 `settleRefusalPenalty`（初版取欢愉/精力小额扣减,数值进 `GameConfig`）。
  > 🔑 **关键节点（决策）**：拒绝惩罚数值口径由您定（初版建议：欢愉 -5、精力 -2，可后续调）——确认后写死进 `GameConfig`。

### B. 会话调度（`DateSessionManager`，不接 UI）
- **B1** 加 `turn/sessionPhase/history/refusalStats` + 访问器,**不改 `executeCommand` 现有逻辑**,真机确认旧进局行为零变化。
- **B2** 实现 `resolveTravelerResponse`（§7.3 占位判定）+ `acceptAsPlayer/refuseAsPlayer`（复账/清空）。
- **B3** 实现 `openScene`（场景互动入口,接受 `SceneInvite`,返回 `SceneInviteResult`）。
- **B4** 实现 `beginTravelerTurn`（生成器挑一条,暂存 `travelerState`）。

### C. 旅客生成器（纯 manager）
- **C1** 新建 `managers/TravelerAutomationManager.ets`:偏好映射 + 候选加权 + 轮换抑制 + 拒绝/配合判定 + 拒绝统计。
- **C2** 接入 D8：场景反搭讪与局内自主发起**共用** generateTravelerAction()。
  > 🔑 **关键节点（决策）**：生成器触发时机——**局内**是"玩家每发一条指令后必触发一次旅客自主发起"（D3），**场景反搭讪**触发频率由您定（初版建议：进场景后 ~3 秒或有词条偏好时触发一次）——确认后把触发参数进 `GameConfig`。

### D. 场景系统（`GameRelax`）
- **D1** `GameRelax` 改造为场景入口:场景列表(初版仅「酒吧」)+ 展示在场旅客。
- **D2** 玩家搭讪:选旅客 → 弹窗预设动作选择(`ScenePresetAction` 列表) → 构造 `SceneInvite` → `openScene`。
- **D3** 预设动作库落 `configs/ScenePresets.ets`,每条含 `CommandState` 映射 + `candidateLegal` 预校验(§5)。
- **D4** 旅客反搭讪:场景内规则触发 → 弹窗「旅客想{动作}」→ 玩家配合/拒绝。
  > 🔑 **关键节点（决策，最终确认 D9）**：场景动作被接受**是否真正进局**。已共识=进局+复账（D9）；这里锁定进局后的下场:进局直接进入「严格交替回合」?还是先播一段开场?**初版建议:进局即进入回合循环（开场文本并入）**。见 E。
- **D5** `GameHub` 调整入口:`约会`按钮改为进 `GameRelax`（场景）。
  > 🔑 **关键节点（决策）**：`GameHub` 是否保留直接进 `GameMain` 的旧入口?建议**移除旧直进**,统一走场景。确认后 D5 落地。

### E. 局内回合闭环 + 弹窗响应
- **E1** `GameMain` 接入 `turn` 切换:玩家阶段照旧;`turn==='traveler'` 时进入旅客自主发起,等待玩家弹窗响应。
- **E2** 玩家弹窗响应(局内):「旅客想{动作}」→ 配合/拒绝(`acceptAsPlayer`/`refuseAsPlayer`)。
  > 🔑 **关键节点（决策）**：旅客发起动作的**显示**——旅客动作文本如何渲染?建议复用现有 `organizeLanguage`/文本库渲染 `CommandState`(会得到"你亲吻X"——需转为"旅客亲吻X"主语)。**初版建议：先直接展示动作+部位文本,主语替换工作单独小步做**。确认后 E1/E2 落地。
- **E3** 拒绝统计累计 + 达阈值(占位5)提前结束回场景。
- **E4** 场景反搭讪成功进局:衔接 D4→E1(旅客搭讪玩家被配合→建立会话进回合)。
  > 🔑 **关键节点（决策，交叉 §4.3）**：**旅客反搭讪成功是否进局**——初版建议**对称进局**（与 D9 玩家发起对称）。确认后 E4 落地。

### F. 收尾 / 硬化
- **F1** `GameConfig` 参数集中(阈值/概率/轮换抑制/拒绝惩罚)。
- **F2** 全链路真机复测(场景→搭讪→进局→回合→拒绝→提前结束)。
- **F3** 更新设计稿 §12 勾除里程碑、`PROJECT_STATUS.md` §1.2/§4.2 登记移除占位。

---

## 10. 里程碑验收标准（沿「编译 + 真机」口径）

> 每阶段验收 = DevEco/hvigor 编译通过 + 真机逐项抽查行为正确。

### A 阶段（地基）
- [ ] 编译通过,无新增 import 违反 `ARCHITECTURE.md` §0。
- [ ] `enumCommandCandidates` 真机抽查:指定等级与状态,返回候选 `nextState` 全部过 `candidateLegal`(不产非法形态)。
- [ ] `TravelerPreference` 映射正确(给词条→期望权重)。

### B 阶段（会话调度）
- [ ] 旧进局/结算行为**零变化**(对照现有玩法复测)。
- [ ] `resolveTravelerResponse` 默认配合、占位拒绝可触发。
- [ ] `acceptAsPlayer/refuseAsPlayer` 复账/清空正确。

### C 阶段（生成器）
- [ ] 生成器能挑出合法 `travelerState`(词条偏好生效)。
- [ ] 局内旅客每回合自主发起一次;轮换抑制生效(不连续重复同一动作)。

### D 阶段（场景）
- [ ] `GameRelax` 显示酒吧场景 + 在场旅客。
- [ ] 玩家搭讪:预设动作弹窗可选 → `openScene` → 旅客配合进局(recordDateSession 计) / 拒绝停留场景(不计)。
- [ ] 旅客反搭讪弹窗出现,玩家配合/拒绝正确。
- [ ] 预设动作 `candidateLegal` 全部通过,非法预设被拦。

### E 阶段（局内闭环）
- [ ] 回合严格 player→traveler→player 交替。
- [ ] 玩家配合旅客动作→复账正确(含射精/冷却);拒绝→清空+惩罚。
- [ ] 拒绝统计累计正确,达阈值提前结束回场景。

### F 阶段（收尾）
- [ ] 参数集中,调参生效。
- [ ] 全链路真机复测通过。
- [ ] 文档同步(设计稿勾除 + PROJECT_STATUS 登记)。

---

## 11. 落地顺序速览表

| 阶段 | 内容 | 涉及文件 | 关键节点（需您确认） |
|---|---|---|---|
| A | 地基(枚举/类型/偏好/惩罚) | CommandSystem, models, TraitResolver, BattleEngine | 🔑 拒绝惩罚数值 |
| B | 会话调度 | DateSessionManager | — |
| C | 旅客生成器 | 新 TravelerAutomationManager | 🔑 场景反搭讪触发时机 |
| D | 场景系统 | GameRelax, ScenePresets, GameHub | 🔑 GameHub 旧入口去留；D9 锁定进局 |
| E | 局内闭环 + 弹窗 | GameMain, 弹窗组件 | 🔑 旅客动作文本主语；E4 反搭讪进局 |
| F | 收尾/硬化 | GameConfig, 文档 | — |

---

## 12. 相关文档

- 设计稿（规则/冻结/模块划分唯一源）：[`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md)
- 指令派生状态机（枚举候选复用）：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2
- 约会会话/组件解耦：[`ARCHITECTURE.md`](ARCHITECTURE.md) §E
- 词条聚合与权重来源：[`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md) §2
- 人物面板/旅客字段：[`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md)
- 全局进度与占位登记：[`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4.2
