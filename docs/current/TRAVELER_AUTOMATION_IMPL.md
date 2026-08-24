# 旅客自动化系统 · 实现现状（Traveler Automation · IMPL）

> **状态：`✅ 已落地（核心机制代码已实现，待真人编译 + 真机验收）`** —— 本文件 + [`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md)（设计）是旅客自动化系统的**实现现状唯一源**。
> **本文（实现现状）** 描述**现在代码里实际存在的系统**：落地模块与文件、数据契约、双主体双指令拼贴、旅客生成器、配合/拒绝判定、拒绝统计、会话态、坚持规则、AI 润色接口、日志、当前待办（重点：真机验收项）。
> **设计（[`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md)）** 定「做不做、做到哪」，本文定「现在代码里就是这样的」。新决策先在设计篇追加，再同步本文。
> 演进历史归档于 [`../archive/`](../archive/)（`TRAVELER_AUTOMATION_LANDING.md` 初版落地快照 · `DUAL_ACTOR_COMMAND.md` 双指令 5 轮修正流水账 · `REVIEW_TRAVELER_AUTOMATION.md` 代码复盘重构意见）。
>
> 关联：指令派生状态机见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2；约会会话见 [`ARCHITECTURE.md`](ARCHITECTURE.md) §E；词条数值见 [`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md)；日志见 [`LOG_GUIDE.md`](LOG_GUIDE.md)；进度与占位登记见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)。

---

## 0. 一句话

**把约会从「玩家单方驱动」演进为「场景社交 + 回合闭环」**：
- **进局前（场景/搭讪）**：玩家身临场景（酒吧）→ 选旅客搭讪发起预设动作 / 旅客反搭讪 → 对方配合则**进入局内**、拒绝则回场景。
- **局内（双主体双指令回合）**：玩家面板发起 + 旅客后台配合/自主发起 → 双指令拼贴为一句 → 配合进入下次、拒绝伴随惩罚与统计。

贯通机制：① `enumCommandCandidates`（旅客生成器基础）② 预设动作 `→CommandState` 映射（场景动作进数值）③ `DateSessionManager` 回合调度 ④ 弹窗占位响应。

---

## 1. 落地模块与文件（代码现状）

| 文件 | 角色 | 当前职责 |
|---|---|---|
| `managers/DateSessionManager.ets` | **会话编排（核心）** | 双主体结算 + 回合调度 + 双指令拼贴 + 拒绝统计 + 会话态；快照 `DateSessionSnapshot` 单入口 |
| `managers/TravelerAutomationManager.ets` | 组合门面 | 持有三件并转发配合/拒绝/偏好/统计（对旧方法调用零改动） |
| `managers/TravelerPreferencePicker.ets` | 偏好挑选 | 候选加权/挑选/性格职业映射/轮换抑制 |
| `managers/TravelerResponseResolver.ets` | 响应决策 | 配合/拒绝判定（初版占位：默认配合，精力低下触发 `state_exhausted` 拒绝）+ 坚持规则 |
| `managers/TravelerRefusalTracker.ets` | 统计 | 拒绝统计（连续/累计）+ 提前结束判定 |
| `managers/CommandSystem.ets` | 指令引擎门面（435 行） | 保留结构化 `CommandState` 真源 + 状态落盘；派生/文本/数值/词表已拆为委托 |
| `managers/CommandDeriver.ets` | 派生状态机（304 行） | 派生/校验/枚举 `enumCommandCandidates` |
| `managers/CommandTextComposer.ets` | 文本组合（252 行） | `organizeLanguage`/`organizeParagraph`/`renderParagraphFor` 主体注入 |
| `managers/LustCalculator.ets` | 数值引擎（294 行） | 双主体欢愉/精力/射精体力/体位体力公式 |
| `managers/PersonaProvider.ets` / `CommandVocabulary.ets` | Persona / 词表 | 从 CommandSystem 拆出的聚簇 |
| `managers/TraitResolver.ets` | 词条聚合 | `sumTraitsToPreference` → 旅客偏好权重 |
| `managers/BattleEngine.ets` | 纯函数结算 | 拒绝惩罚 `settleRefusalPenalty` 等纯函数 |
| `managers/CommandRouter.ets` | 场景路由编解码 | `encodeSceneAction`/`decodeSceneAction` 编解码进局动作 |
| `configs/DualReach.ets` / `configs/ScenePresets.ets` | 配置 | 空间兼容表 + `oppositePosture`；预设动作库 |
| `configs/GameConfig.ets` | 配置 | 拒绝惩罚/阈值/概率/轮换抑制/体位冷却/暴露步进/日志开关 |
| `utils/TextPolisher.ets` | AI 润色接口 | `PolishedResult` + `AiPolishProvider` + 模板兜底 |
| `utils/DebugLog.ets` | 日志门面 | `numericLog`/`travelerTrace`/`warnLog` + 开关 |
| `models/TravelerAutomation.ets` | 纯类型 | 回合/阶段/预设/搭讪/拒绝/偏好类型（见 §3） |
| `models/CommandTypes.ets` | 纯类型 | `CommandState`/`CommandKind`/`LustSegment` 单类型真源 + 共享类型 |
| `pages/GameRelax.ets` | 场景入口 | 酒吧场景 + 在场旅客 + 搭讪/反搭讪 + 弹窗占位 |
| `pages/GameMain.ets` | 局内编排（599 行） | 快照驱动回合 + 双指令两拍 + 弹窗响应 + 射精导出 |
| `components/gameMainComponents/ScenarioInteractionArea.ets` | 文本展示 | 单 Text 双 Span 分槽展示玩家段/旅客段 + 连接词 |

> 架构合规：`models` 层零业务 import（`TravelerAutomation.ets` 同层 import 纯类型 `CommandTypes` 不违反 §0）；`configs` 层纯叶节点；`CommandSystem` 由五聚簇拆分后降至 **435 行**。

---

## 2. 数据契约（`models/TravelerAutomation.ets`，纯类型）

```ts
import { CommandState } from './CommandTypes'

export type TurnOwner = 'player' | 'traveler'
export type SessionPhase = 'pregame' | 'in_round' | 'ended'

export interface ScenePresetAction {
  key: string; label: string; description: string; state?: CommandState
}
export interface SceneInvite { initiator: 'player'|'traveler'; presetKey?: string; travelerState?: CommandState }
export interface SceneInviteResult { accepted: boolean; phase: SessionPhase; reason?: RefusalReason; text: string }

export type PlayerResponse = 'accept' | 'refuse'
export type RefusalReason =
  | 'posture_conflict' | 'part_shame' | 'oral_concern'
  | 'orientation_mismatch' | 'state_exhausted'

export interface TravelerRefusalStats { consecutive: number; total: number }
export interface TravelerPreference {
  postureWeights: Record<string, number>
  bodyWeights: Record<string, number>
  actionWeights?: TravelerActionWeights   // [S2] 亲吻/爱抚/操干 大类系数，独立字段
}
export interface TravelerActionWeights { kiss?: number; stroke?: number; sex?: number }
export interface TravelerResponseDecision { accepted: boolean; reason?: RefusalReason }
```

> 指令相关形状统一复用 `models/CommandTypes.ets` 的 `CommandState` **单类型真源**（`TravelerCommandState` 等双份漂移类型已删除）。

---

## 3. 局外场景 / 搭讪（进局前，挂在 `GameRelax`）

> 定位：本系统进局的唯一入口形态（`GameHub`「约会」统一改走 `GameRelax` 场景）。

**玩家搭讪**：场景选旅客 → 弹窗选预设动作（`ScenePresetAction`）→ 构造 `SceneInvite{initiator:'player'}` → 旅客按规则判定（`TravelerAutomationManager.resolveTravelerResponse`）→ 配合：进局 + `recordDateSession`（D10）；拒绝：停留场景（不计进局）。

**旅客反搭讪**：场景内规则触发（`TRAVELER_ANTI_PICKUP_DELAY_MS` 延时 + 词条偏好）→ 生成器挑动作 → 弹窗「旅客想{动作}」→ 玩家配合进局 / 拒绝惩罚停留。反搭讪定时器进局/卸载即清除（防延时泄漏进局内）。

**场景入场路径**（`GameMain.tryApplySceneAction`）：
- 玩家带入令 X → `CommandSystem.setCurrentCommand(state)`（写入 `currentState`，修复派生断连）→ `stageSceneActionX`（暂存双指令玩家基准 `dualBase` + 数值复账 + X 首句入对话流）→ `beginEntryTravelerTurn(X)`（立即生成旅客首个 B + 弹窗「旅客想B」）。
- 旅客反搭讪动作 → 玩家弹窗响应用途的 `travelerState` 暂存。

> 预设动作库映射与合法预校验见 `configs/ScenePresets.ets`。

---

## 4. 局内回合：双主体双指令拼贴

> **核心机制**：局内一次生效指令 = **玩家单指令「且」旅客单指令**，两条独立指令各自约束/过滤/降级/算数值/产文本，以「且」连接拼贴为一句。**体位存在主动/被动联动**：玩家选体位（主动）时，旅客配合侧取「对偶体位」（`oppositePosture`，被动）。

### 4.1 关键部件（`DateSessionManager` + `CommandSystem`）
- **派生 / 状态机**：`CommandSystem`（`CommandDeriver`）提供 `deriveCandidateState`（派生但不 commit，供空间过滤）、`setCurrentCommand`（带入令写入 `currentState`）、`enumCommandCandidates`（枚举全部合法候选，供生成器挑权重）。
- **空间兼容双向约束（选项 A：对称 cross-actor）**：`configs/DualReach.ets` 的 `dualReachableParts`/`canDualReach` 用**中性键 `peer_kiss`/`peer_stroke`**（谁占位即 my、另一方查 peer 可达），两侧对称复用同一查询。
  - 旅客侧：`beginTravelerTurnDual` 对旅客候选做 `dualReachableParts` 前置过滤（无可达候选降级为「重复当前玩家指令」）。
  - 玩家侧：`isPlayerCandidateSpatiallyAllowed`（`handleCanDerive` 置灰）+ `applyPlayerDualReach`（执行路径冲突降级）。
  - 单一数据源：`DEFAULT_DUAL_REACH`（`configs/DualReach.ets`）为唯一真源，`reachability.json` 无 `dual_reach` 死数据。
- **体位唯一渲染**：本回合玩家令带体位时，体位只由玩家前主体令渲染一次；旅客经 `withoutPosture` 剥离体位只取亲吻/爱抚动作段并入（纯体位对偶位不产旅客句，退化为仅玩家句）。
- **体位回写（共享体位基准）**：`applySharedPosture(bState)` —— 旅客体位令被配合后，取其落点体位写回玩家 `currentState/sustainPosture`/`dualBase`（防止旅客体位只影响自己）。并启动体位冷却。

### 4.2 回合时序（玩家恒为面板发起方，两拍）
```
回合 T：
  ① 进局带入 X：stageSceneActionX 数值复账 + X 首句入对话流 + 写入 currentState
  ② 玩家面板确认 A：handleCommandExecute 读 tdm.currentCommand
  ③ 拍1 executeDualCommand：旅客后台配合、只结算玩家侧 A、展示玩家句（X+A 首拍）
  ④ 旅客 B：beginTravelerTurnDual(A) 生成一次并暂存 travelerState → 弹「旅客想 B」
  ⑤ 玩家配合/拒绝（弹窗）
  ⑥ 配合 → acceptAsPlayer 拍2分支：结算旅客 B（initiator='partner'）+ 拼贴 XA+B 完整句 + applySharedPosture
     拒绝 → refuseAsPlayer 拍2分支：不并 B，仅惩罚 + 统计
  ⑦ 下一回合：dualBase = 本回合玩家令 A
```
- **每回合旅客动作 B 只生成一次**（`beginTravelerTurnDual`），消灭同拍双生成噪音。
- **数值分步**：拍1 结算玩家动作 A、拍2 结算旅客动作 B，各算各、不合并；物理动作（cool / 体位体力）只结算一次（以玩家主令为准）。
- **旅客后续自由选择**：仅玩家体位指令触发「对偶一次性承载」（`lastOppositeCarriedPosture`）；之后旅客自主回合按权重自由选（换体位 / 亲吻 / 爱抚），对偶数值不变。
- **体位冷却**：旅客体位指令生效（玩家配合）后 `TRAVELER_POSTURE_COOLDOWN_ROUNDS=20` 回合不主动选体位，只选单段亲吻/爱抚。

### 4.3 文本打磨规则（双 Span 展示）
- **双 Span 分槽保留两段**：`ScenarioInteractionArea` 单 `Text` 内嵌两个 `Span`（玩家段 + 旅客段），经快照 `playerText`/`travelerText` 携带；拍1 只更新玩家段、旅客段不覆盖（保留上一条已揭示旅客动作）。历史栈 `textList` 与小说导出**仍合成一句**。
- **连接词**：`AND_TRACK_TEMPLATES`（`configs/TextTemplates.ets`）随机取，经 `pickAndConnector` → 快照 `dualConnector` → 组件 `@Link connector` 承载（非硬编码「且」）。
- **句号归一**：拼接前对前段 `{a}` 做 `stripTrailingSentence` 去末句号，后段 `{b}` 以句号收尾。
- **前段去 result**：`organizeParagraph`/`renderParagraphFor` 增 `withoutResult`，双指令前段 `{a}`（玩家段）渲染用它；后段 `{b}` 与单玩家预览保留 result。
- **双段口/手前段补 body**：`dualTrackClause` = 动作 +（有 body ? `，body` : ''），不再只拼动作。

---

## 5. 旅客指令生成器（规则占位版）

> 场景反搭讪与局内自主发起**共用同一生成器**。初版只铺词条层（性格/职业为占位层）。

1. `CommandSystem.enumCommandCandidates(level)` → 全部合法候选。
2. 按 `TravelerPreference`（`TraitResolver.sumTraitsToPreference` 由旅客 traits 聚合：`postureBonuses`→体位、`bodyBonuses`→部位、`kiss/stroke/sexBonus`→动作系数）给候选加权，叠加性格/职业占位层。
3. 会话状态过滤（历史去重；双指令路径走空间兼容 + 体位冷却）。
4. 加权随机挑取（`TravelerPreferencePicker`，轮换抑制 `TRAVELER_ROTATION_SUPPRESSION`），`pickFromCandidates` 统一收敛挑选。
5. 双指令路径只提单段动作（丢弃带「A到B」延伸的复合令；纯体位放开但受体位冷却门控）。

---

## 6. 配合 / 拒绝 / 拒绝统计 / 坚持

- **配合 = 接受原指令**，生成原指令演绎文本，进入响应方回合。
- **拒绝**：**只有明确选择拒绝才是拒绝**；配合失败（合法层面不可达）≠ 拒绝。拒绝清空当前指令，并施**拒绝惩罚**（`REFUSAL_PLEASURE_PENALTY`/`REFUSAL_ENERGY_PENALTY` 进 `GameConfig`，统一经 `applyRefusalPenalty`）。
- **拒绝统计与提前结束**：`TravelerRefusalTracker` 维护连续/累计拒绝次数；达 `REFUSAL_THRESHOLD_COUNT=5` + `EARLY_EXIT_PROBABILITY=0.5` 概率 → 提前结束回大厅。
- **坚持规则（占位）**：`attemptPersistence`，软拒绝可经坚持成功、硬拒绝无效；`PERSISTENCE_ENERGY_COST`/`PERSISTENCE_MAX_ATTEMPTS` 进配置。
- **会话态**：`getUnlockedParts`/`getExposureLevel`/`recordExposure` + `TRAVELER_EXPOSURE_STEP` —— 已解锁部位/暴露度骨架，接合法性/可达性为后续。

---

## 7. 双主体双指令数值口径

- 两令各自 `calculateLustValueFor`/`calculateEnergyValueFor`（`initiator` 参数显式化主体：playerCmd='player'、travelerCmd='partner'），**不合并**。
- `resolveLustBody`/`resolveEnergyOrgan` 按 **`((target===initiator)===active) ? 鸡巴 : 后穴`** 统一的 `initiator` 推导分配主动/被动器官，旅客发起动作的器官方向不反转（[R1] 已修）。
- 双指令作为「一次物理动作」：体位扣体力/冷却只结算一次（以玩家主令为准），避免双扣。

---

## 8. AI 润色接口（占位，`utils/TextPolisher.ets`）

- `PolishedResult` 结构化输入 + `AiPolishProvider` 注入接口 + `polishResult`（未接 AI 恒走模板兜底）。
- `DateSessionManager.polishResponse` 透传。AI 只润色文本、不参与决策判定。

---

## 9. 日志（详见 `LOG_GUIDE.md`）

`utils/DebugLog.ets` 门面 + `configs/GameConfig.ets` 开关：
| 门面 | 用途 | 开关 | 默认 |
|---|---|---|---|
| `numericLog` | 数值结算细节 | `LOG_NUMERIC_DETAIL` | false |
| `travelerTrace` | 旅客自动化行为跟踪（指令流向/配合拒绝/权重来源/提前结束） | `LOG_TRAVELER_TRACE` | true |
| `warnLog` | 告警（[A5] 合法但无文本/非法输入） | `LOG_DETAIL_WARN` | true |

关键事件日志（情欲专精升级、坚持成功/失败、角色解析）不走门面、始终输出。日志标签与「还原一场完整交互」的链路见 `LOG_GUIDE.md` §3/§4。

---

## 10. 当前待办（需真人编译 + 真机验收后推进）

> ⚠️ **首要风险项**：旅客自动化 + 双指令机制均**代码已落地，待真人编译 + DevEco 真机验收**（截至 `20260821.2.036` 编译第三轮通过，真机行为验证待收尾）。

> **模拟器 UI 驱动路径（替代真机，无签名也可验收）**：本系统验收可改在 **HarmonyOS 模拟器**（Pura 90 · API 24，`127.0.0.1:5555`）上执行——模拟器**放行未签名 hap**，绕开真机签名/`devecocli auth login` 堵点。操作手册与进入局内的指定路径（**继续游戏→玩家槽「林安」→第一个存档槽(2026-8-24 15:29)→约会→搭讪→亲吻嘴唇→进局**）见 [`UI_DRIVE_ACCEPTANCE.md`](UI_DRIVE_ACCEPTANCE.md)。下方清单即该路径要逐步断言的项。

**验收清单（交真人）**：
1. DevEco/hvigor 编译通过，无新增 import 违反 `ARCHITECTURE.md` §0。
2. 场景→搭讪→进局：玩家带入令 X 入对话流；进局首回合立即弹「旅客想 B」；配合 → `XA+B` 合并句。
3. 双指令两拍时序：一次玩家操作**只生成一个旅客动作**（无同拍双生成）；拒绝不并 B、仅惩罚+统计。
4. 空间兼容双向约束：旅客侧/玩家侧空间冲突降级/置灰正确；单数据源 `DEFAULT_DUAL_REACH`。
5. 体位：旅客体位配合后回写玩家共享体位基准；体位唯一渲染；体位冷却 20 回合生效。
6. 视角（口径 A）：玩家令「你…」/旅客令以旅客名发起、玩家为「你」；双 Span 分槽保留两段 + 连接词。
7. 拒绝统计/提前结束、坚持规则、存读档回归。

**剩余大项（代码待推进，与局内会话/回合状态强耦合）**：
- `DateSessionManager`（原 1135~1222 行）继续拆分。
- `GameMain.handleCommandExecute` 双句渲染折叠至 `session.runPlayerRound`。
- 页内文案细项；`recordDateSession` 进局口径显式断言；软/硬拒绝与性格/职业完整标签表；暴露度接合法性/可达性。

> 维护铁律：任何「页面新增 import manager 单例」「configs/models 反向 import 上层」都是架构违规，须先读 [`ARCHITECTURE.md`](ARCHITECTURE.md) §0。每步重构「小步、可构建、行为零变化」。

---

## 11. 相关文档

- 设计（规则/冻结/模块划分/路线）：[`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md)
- 指令派生状态机（枚举候选复用）：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2
- 约会会话/组件解耦：[`ARCHITECTURE.md`](ARCHITECTURE.md) §E
- 词条聚合与权重来源：[`TRAIT_SYSTEM.md`](TRAIT_SYSTEM.md) §2
- 人物面板/旅客字段：[`CHARACTER_SYSTEM.md`](CHARACTER_SYSTEM.md)
- 日志分类与开关：[`LOG_GUIDE.md`](LOG_GUIDE.md)
- 全局进度与占位登记：[`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4.2
- 演进历史（归档）：[`../archive/TRAVELER_AUTOMATION_LANDING.md`](../archive/TRAVELER_AUTOMATION_LANDING.md) · [`../archive/DUAL_ACTOR_COMMAND.md`](../archive/DUAL_ACTOR_COMMAND.md) · [`../archive/REVIEW_TRAVELER_AUTOMATION.md`](../archive/REVIEW_TRAVELER_AUTOMATION.md)
