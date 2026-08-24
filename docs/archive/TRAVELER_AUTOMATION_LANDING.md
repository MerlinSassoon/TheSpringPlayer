# 旅客自动化 · 落地记录（阶段 A–E · 历史归档）

> ⚠️ **历史归档文档**：本文档记录旅客自动化系统**初版按 阶段 A–E 落地的核心机制与文件映射**（交付快照），随后系统经多轮修正与代码复盘重构，**当前实现现状已收敛至
> [`../current/TRAVELER_AUTOMATION.md`](../current/TRAVELER_AUTOMATION.md)（设计）与
> [`../current/TRAVELER_AUTOMATION_IMPL.md`](../current/TRAVELER_AUTOMATION_IMPL.md)（实现现状）**。本文只作演进参考，不再更新。

> 原交付计划 `git b0d1807` `feat(traveler-automation): 旅客自动化系统核心机制落地 (阶段A-E)`。

---

## 1. 已交付内容（按阶段）

### Stage A 地基（纯新增 / 零改现有行为）
| 改动 | 文件 | 说明 |
|---|---|---|
| 枚举候选 API | `managers/CommandSystem.ets` | 新增 `enumCommandCandidates(level)`（遍历 categoryList × 词集，对每个 (categoryItem, optionParts) 派生非 null 且非拔出/射精的合法候选，复用小步纯 `deriveCandidate`）+ `CommandCandidate` 接口 |
| 门面透传 | `managers/TameDataManager.ets` | 透传 `enumCommandCandidates(level)` |
| 类型集中 | `models/TravelerAutomation.ets` | `TurnOwner`/`SessionPhase`/`TravelerCommandState`/`ScenePresetAction`/`SceneInvite`/`SceneInviteResult`/`PlayerResponse`/`RefusalReason`/`TravelerRefusalStats`/`TravelerPreference` 等（models 层零业务 import，Command 形状自包含以避免反向依赖 managers） |
| 词条偏好映射 | `managers/TraitResolver.ets` | 新增 `sumTraitsToPreference(gains, coeff)` 纯函数（复用 `TraitDef` 维度） |
| 拒绝惩罚 | `managers/BattleEngine.ets` | 新增 `settleRefusalPenalty` 纯函数 + `RefusalPenaltySettle` |
| 参数集中 | `configs/GameConfig.ets` | 拒绝惩罚/阈值/概率/轮换抑制/反搭讪触发延时入配置 |

### Stage B 会话调度（`managers/DateSessionManager.ets`）
- 新增状态：`turnOwner` / `phase` / `history` / `refusalStats` / `travelerState` / `travelerPreference`。
- 新增方法：`openScene` / `resolveTravelerResponse` / `beginTravelerTurn` / `acceptAsPlayer` / `refuseAsPlayer` / `playerExecuteCommand` / `shouldEarlyEnd` / `setTravelerPending` / `setPhaseInRound` 及访问器。
- 快照 `DateSessionSnapshot` 扩展 `turn` / `sessionPhase` / `refusalConsecutive` / `refusalTotal`。
- 复账逻辑（`executeCommand`）保持不变。

### Stage C 旅客生成器（新 `managers/TravelerAutomationManager.ets`）
- 候选加权（动作系数 + 部位/体位偏好 + 轮换抑制）、加权随机挑取、配合/拒绝占位判定（默认配合，体力耗尽触发 `state_exhausted` 拒绝）、拒绝统计（连续/累计）、提前结束判定（达阈值 5 + 概率）。

### Stage D 场景系统
- 新 `configs/ScenePresets.ets`：预设动作库（亲吻/爱抚/体位，8 条，映射 `TravelerCommandState`）。
- `pages/GameRelax.ets` 改造为**场景入口**：酒吧场景 + 在场旅客列表 + 玩家搭讪（选预设动作弹窗）+ 旅客反搭讪（配合/拒绝弹窗）。
- `pages/GameHub.ets`：「约会」入口改走 `GameRelax`。

### Stage E 局内回合闭环（`pages/GameMain.ets`）
- 接入回合切换：玩家阶段照旧（`CommandPanel`），`turn===traveler` 时触发旅客自主发起（`beginTravelerTurn`）并弹窗「旅客想{动作}」配合/拒绝。
- 场景带入初始指令经 `playerExecuteCommand` / `acceptAsPlayer` 复账。
- 拒绝统计展示 + 提前结束（回大厅）/ 体力耗尽。

### Stage F 文档同步
- `docs/current/TRAVELER_AUTOMATION.md`：状态头标注「进入落地」，§12 勾除 M1、M2/M3 相关已完成项。
- `docs/current/PROJECT_STATUS.md`：§1.2 / §4.2 登记旅客自动化核心已落地（待验收）。

---

## 2. 待人工验收（真机）
1. DevEco/hvigor 编译通过，无新 import 违反 `ARCHITECTURE.md` §0。
2. `enumCommandCandidates` 真机抽查：候选 `nextState` 全部过 `candidateLegal`。
3. 场景 → 搭讪 → 进局 → 回合严格 player→traveler→player 交替 → 拒绝 → 提前结束 全链路。

## 3. 后续轮次待办（M2/M3，不在本轮）
- 衣物/暴露/已解锁部位会话态（**M2**）→ ✅ 已加`DateSessionManager.getUnlockedParts/getExposureLevel` + `recordExposure` 会话态骨架（暴露度 `TRAVELER_EXPOSURE_STEP` 进配置）；接合法性/可达性为后续
- 坚持规则 + 软/硬拒绝按词条/性格/职业定义（**M3**）→ ✅ 已加占位：`TravelerAutomationManager.isHardRefusal/persistenceAllowed/persistSucceeds` + `DateSessionManager.attemptPersistence`（`PERSISTENCE_ENERGY_COST/PERSISTENCE_MAX_ATTEMPTS` 进配置）；完整词条/性格/职业的软硬拒绝表待扩展
- 完整词条>性格>职业 权重分层（**M3**）→ ✅ 已加 `TravelerAutomationManager.personalityWeights`（性格/职业占位层）+ `buildPreference` 合并 词条>性格>职业；完整标签表待扩展
- AI 润色接口（**M3**）→ ✅ 已加占位：`utils/TextPolisher.ets`（`PolishedResult` + `AiPolishProvider` 注入接口 + `polishResult` 模板兜底），`DateSessionManager.polishResponse` 透传；真实 AI 接入为未来版本
- `recordDateSession` 进局口径细化（拒绝不计，M2）→ 现流程仅在场景配合后进 `GameMain` 才计进局，语义已对齐，待显式断言
