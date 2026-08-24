# 旅客自动化 · 代码复盘重构意见（历史归档）

> ⚠️ **历史归档文档**：本文档是旅客自动化（含双主体双指令）代码复盘的重构意见终稿，全部意见已落地且结论收敛至
> [`../current/TRAVELER_AUTOMATION.md`](../current/TRAVELER_AUTOMATION.md)（设计）与
> [`../current/TRAVELER_AUTOMATION_IMPL.md`](../current/TRAVELER_AUTOMATION_IMPL.md)（实现现状）。本文只作演进参考，不再更新。

> **归档时点状态快照**（`20260821.2.03x`）：P1 正确性 R1–R5 全部 `✅ 已修`；P2 结构债 S2/S4 全修、S3 收束 7 处重复 + 层下标按类别名推导已修、**S1 CommandSystem 五聚簇全部拆出 + TravelerAutomationManager 拆三件**（共享常量 `configs/CommandKeys` + 类型 `models/CommandTypes` 已下沉，`CommandSystem` 1363→426 行）；P3 架构 A1/A2/A3/A4/A6/A7 已修、**A5 已修（currentCommand copy-on-read + afterCommit/CommandDeriver 告警走 DebugLog.warnLog）**；P4 Medium M1/M3/M4/M6/M7/M8/M9/M10 全修、M2 核实、**M5 已评估**；**双类型已统一**；Low 可独立落地项基本清完。**本轮续作**：`GameRelax.presetLabel` 已随双类型统一接入 `TameDataManager.stateLabel` 单一真源（aboutToAppear 异步接线 + 未就绪兜底）、`selectTraveler` 副作用收敛为页内局部。**剩余项（DateSessionManager 拆分、GameMain.runPlayerRound 折叠与页内文案细项）需真人编译 + 真机回归确认**。
> **关联系统文档**：设计源 [`../current/TRAVELER_AUTOMATION.md`](../current/TRAVELER_AUTOMATION.md) · 实现现状 [`../current/TRAVELER_AUTOMATION_IMPL.md`](../current/TRAVELER_AUTOMATION_IMPL.md) · 双主体双指令流水账 [`DUAL_ACTOR_COMMAND.md`](DUAL_ACTOR_COMMAND.md) · 进度真源 [`../current/PROJECT_STATUS.md`](../current/PROJECT_STATUS.md)。

> 状态标记：`☐ 待修` · `◐ 修改中` · `✅ 已修`（每项修改完成即勾除，全勾 ✅ 后归档）。

> 本意见 = 对全部核心源码的逐行审查 + 三份并行深度审查（①生成器/配置层 ②CommandSystem 层 ③UI 集成层）合并终稿。
> 三份审查相互交叉印证、与源码直接对齐。

---

## 0. 复核范围与涉及文件

| 层 | 文件 | 行数 |
|---|---|---|
| 引擎 | `managers/CommandSystem.ets` | 1363 |
| 会话编排 | `managers/DateSessionManager.ets` | 1282 |
| 生成器/决策 | `managers/TravelerAutomationManager.ets` · `managers/TraitResolver.ets` | 147/180 |
| 门面 | `managers/TameDataManager.ets` · `managers/BattleEngine.ets` | 127/126 |
| 配置/数据 | `configs/DualReach.ets` · `configs/ScenePresets.ets` · `configs/TextTemplates.ets` | 128/23/21 |
| 页面 | `pages/GameMain.ets` · `pages/GameRelax.ets` · `components/.../ScenarioInteractionArea.ets` | 603/392/84 |
| 工具/模型 | `utils/TextPolisher.ets` · `models/TravelerAutomation.ets` | 78/69 |

---

## 1. ⛔ 第一优先级：确认为真实错误的项（建议最先修）

### R1 【双团队命中 · 真 Bug】亲吻/爱抚动作令的 `initiator` 器官翻转缺失
- **定位**：`CommandSystem.resolveLustBody`(L1144-1157)、`resolveSyncBodies`(L1160-1169)、`resolveEnergyOrgan`(L1173-1188)
- **问题**：`((target===initiator)===active) ? '鸡巴' : '后穴'` 的翻转只存在于**体位分支**；动作分支无视 `initiator`，`resolveSyncBodies` 甚至没有该参数。而 `DateSessionManager.acceptAsPlayer` 用 `executeCommand(bState,'partner')`(L656) 结算旅客动作令 —— 旅客发起的「亲吻脸颊」会把 **partner 的 lustBody 算成 脸颊、player 算成 嘴唇**，与 `DUAL_ACTOR_COMMAND.md` §5.1「方向主体随之反转」正好相反。`handleEjac`(L1191,1194) 调 `calculateEjacStaminaCostFor` 也**漏传 initiator**。
- **修复**：initiator 穿透到动作分支（发起方=自己接触器官 嘴唇/手指，接收方=baseBody）；`resolveSyncBodies` 加 initiator；补 `(initiator, 体位主动/被动, target) × 动作/体位` 的表格测试（§9 文档只做过体位 8 组，需扩到动作）；`handleEjac` 透传触发令的 initiator。
- 状态：`✅ 已修`（动作分支 `target===initiator` 判定发起方自己；`resolveSyncBodies` 增 `initiator`；`calculateLustValueFor` 透传；`handlePartnerEnergyGain`/`handleEjac` 透传 initiator）

### R2 【已核实 · 真 Bug】`applyPlayerDualReach` 的「降级」是空操作
- **定位**：`DateSessionManager.applyPlayerDualReach`(L920-933)
- **问题**：空间冲突分支 `return this.cloneState(playerCmd)` 与可达分支逐字节相同 —— 玩家侧空间兼容约束在**执行路径从不生效**，只作用于 `handleCanDerive` 置灰（`GameMain:308`）。`DUAL_ACTOR_COMMAND.md` §16.4 宣称的「降级为重复当前指令」未实现。
- **修复**：冲突时返回上一指令基准（`dualBase`），或返回 null/阻止标志，真正实现 §2.3「重复当前指令」语义。
- 状态：`✅ 已修`（冲突时返回 `dualBase` 基准实现「重复当前指令」；无基准时退化为原 playerCmd）

### R3 【① · 真 Bug】`isKnownTrait` 与 `sumTraitsDetailed` 判定不一致
- **定位**：`TraitResolver.ets`(L102 按名或 id 聚合；L163 `isKnownTrait` 只查名）
- **问题**：`cleanTraits`/`cleanCharacterTraits` 会误删 **id 形态**的词条，同一角色清理结果取决于走哪条路径，聚合前/后不一致。
- **修复**：`isKnownTrait` 镜像双查找（name 或 id）。
- 状态：`✅ 已修`

### R4 【② · 真 Bug】`setCurrentCommand` 绕过 `candidateLegal`，可安装非法体位+段
- **定位**：`CommandSystem.setCurrentCommand`(L937-944)；`DateSessionManager.applySharedPosture`(L629-642)
- **问题**：`setCurrentCommand` 不校验；`applySharedPosture` 直接写 `{posture: 落点, segments: 旧玩家段}` —— 旧段在新体位词集未经验证，可能令后续 `deriveCandidate`→`candidateLegal` 全返回 null（**面板整屏置灰**）。
- **修复**：`commit` 走与 `getCurrentCommand` 一致的校验策略，或显式 `bypassValidation`（仅共享体位路径用 + 注释）。
- 状态：`✅ 已修`（`setCurrentCommand` 增 `bypassValidation` 轻量守卫；`applySharedPosture` 显式传 `true` 并注释）

### R5 【② · 小但确错】`withoutResult` 空头泄漏 result
- **定位**：`CommandSystem.clause`(L862)
- **问题**：head 为空时 `return result`，无视 `withoutResult` 契约（§17.2）。
- **修复**：`withoutResult` 为 true 时即使 head 空也不返回 result。
- 状态：`✅ 已修`

---

## 2. 🔴 第二优先级：结构债

### S1 巨文件 ×2 + 上帝类 ×1
- `CommandSystem.ets`（原 1363 行，5 责任聚簇）：
  1. Persona 层 `PersonaProvider`/`LustProfileProvider`（+ `emptyTraitSource`）→ **`managers/PersonaProvider.ets`（✅ 已拆）**：`CommandSystem` 经 import+export 重导出，消费方零改动；`CommandSystemContext` 仍留 CommandSystem
  2. 词表构建 `buildVocabulary` + 类型 `StringListDict`/`ReachabilityTable`/`CommandVocabulary` → **`managers/CommandVocabulary.ets`（✅ 已拆）**：`CommandSystem` 经 import+export 重导出，GameDataLoader 等消费方零改动；`postureWords`/`canReach`/`isTargetIn`/`optionPartsOfCategory` 实例方法仍留 CommandSystem（依赖实例状态）
  3. 派生+状态机 → **`managers/CommandDeriver.ets`（✅ 已拆）**：纯派生/校验类，构造注入 `DeriverContext`（`categoryList`/`categoryParts`/`optionPartsData`/`validPostures`/`validTargets`/`reachability` + `currentState()` 只读回调）；`CommandSystem` 构造实例化，`getCurrentCommand` 保留状态落盘（deriver.deriveCandidate → 写 currentState → afterCommit），`canDerive`/`deriveCandidateState`/`enumCommandCandidates`/`postureStay`/`isValidPosture` 委托之（签名不变）；`CommandCandidate` 类型下沉 models/CommandTypes；移除 CommandSystem 词集访问死方法（layerIndexOf/postureWords/canReach/isTargetIn）
  4. 文本组合 → **`managers/CommandTextComposer.ets`（✅ 已拆）**：纯文本生成/定位类，构造注入 `TextComposerContext`（`textLibrary` + `parseState`/`renderState`/`postureStay` 回调 + `currentState`/`sustainPosture` 读取 + `resetCommandState` 变更），`CommandSystem` 构造实例化并保留委托门面（`organizeLanguage`/`organizeParagraph`/`renderParagraphFor`/`parseInstantCommand`）签名不变；`afterCommit` 改走 `textComposer.lookupScenario`/`hasAnyLocatedText`；文本类型 `ScenarioPart`/`ScenarioLookup`/`CommandParseResult`/`RenderOptions` 下沉至 `models/CommandTypes.ets`
  5. 数值引擎 → **`managers/LustCalculator.ets`（✅ 已拆）**：纯计算类，构造注入 `LustCalcContext`（`lustRates` + `renderState` 日志回调），`CommandSystem` 构造时实例化并保留「委托门面」方法（`parseLustInfo`/`calculateLustValueFor`/`calculateEnergyValueFor`/`ejacStaminaCostFor`/`isPostureCommand`/`postureRateOf`/`staminaCostByPosture`）签名不变；前置：魔法串常量 `KISS`/`STROKE`/`TO_MARK`/`WITHDRAW`/`EJACULATE`/`ACTIVE_MARK`/`KISS_ORGAN`/`STROKE_ORGAN`/`SEX_CAT` 下沉至 **`configs/CommandKeys.ets`**，数值类型 `CalcTarget`/`CategoryRate`/`LustRates`/`LustCommandInfo` 下沉至 **`models/CommandTypes.ets`**
- `DateSessionManager.ets`（1282 行）。
- `TravelerAutomationManager` → **✅ 拆三件**：`TravelerPreferencePicker`（偏好加权/挑选/性格职业映射）· `TravelerResponseResolver`（配合拒绝判定/坚持规则）· `TravelerRefusalTracker`（拒绝统计/提前结束）；原 `TravelerAutomationManager.ets` 保留为「组合门面」（持有三件并转发，既有 DateSessionManager/GameRelax 的 import/方法调用零改动）；`TravelerResponseDecision` 迁至 `models/TravelerAutomation` 并重导出。
- 状态：`◐ 部分已修`（**CommandSystem 五聚簇全部拆出 + TravelerAutomationManager 拆三件已完成**，共享常量/类型已下沉；DateSessionManager 拆分待真人编译后推进）

### S2 `TravelerPreference` 魔法键 `'__action_kiss__'` 等塞进 `bodyWeights`
- **定位**：`models/TravelerAutomation.ets`(L82-85) + `TraitResolver` + `TravelerAutomationManager` + `DateSessionManager.buildPreference`(L954-964)
- **问题**：动作系数经 `'__action_kiss__'/'__action_stroke__'/'__action_sex__'` 在 3+ 文件交换，破坏「20 部位」不变式，魔法串重复、模型类型未记录。
- **修复**：加显式字段 `actionWeights?: {kiss?;stroke?;sex?}`，删魔法字面量。
- 状态：`✅ 已修`（`TravelerPreference` 增 `actionWeights`；`sumTraitsToPreference`/`personalityWeights`/`weightCandidate`/`buildPreference` 全切换）

### S3 重复逻辑块
- **拒绝惩罚 ×4**：`DateSessionManager` L717-728 / L748-759 / L789-800 + `GameRelax.refusePickup` 手写；stamina 三处硬传 `0`（假参数）。→ 抽 `applyRefusalPenalty` 统一落账。（**已修**：`DateSessionManager` 3 处已收敛为私有 `applyRefusalPenalty`；`GameRelax.refusePickup` 改走 `BattleEngine.settleRefusalPenalty` 单一路径。）
- **CommandState→label ×3**：`GameRelax.presetLabel` / `GameMain.sceneLabel` / `DateSessionManager.stateLabel`。→ 收敛单 `stateLabel`（`TameDataManager`/`CommandSystem` 暴露）。（**已修**：`CommandSystem.stateLabel` 新增为单一真源 + `TameDataManager.stateLabel` 透传；`DateSessionManager.stateLabel`/`GameMain.sceneLabel` 委托之；`GameRelax.presetLabel` 已随双类型统一后委托 `TameDataManager.stateLabel`（aboutToAppear 异步接线实例，未就绪时兜底等价输出），三处重复全部收敛）
- **「旅客想X」句**：`GameMain` 3 处 `${name}想${sceneLabel}`、`GameRelax` L144、`openScene` L430 → 快照 `travelerPromptText` 承载。（**部分已修**：`GameMain` 抽 `buildTravelerPrompt(state)` 单一构造，3 处重复收敛；`GameRelax`/`openScene` 场景侧句与快照承载仍待）
- **枚举→加权→挑选 ×2**：`DateSessionManager` L469-478 / L585-592。→ 并入 `picker.pickCandidate`。（**已修**：抽 `DateSessionManager.pickFromCandidates` 帮手，`beginTravelerTurn` 与 `beginTravelerTurnDual` 均委托之，消重复）
- **`postureStay`/`isValidPosture` 跨文件重复**：`CommandSystem` 与 `DateSessionManager`。（**已修**：`CommandSystem.postureStay`/`isValidPosture` 提升为 public 单一真源 + `TameDataManager` 透传；`DateSessionManager.isValidPosture`/`postureDestination` 委托之，消除重叠实现）
- **词集逻辑 ×3**：`buildVocabulary`/`postureWords`/`optionPartsOfCategory`，`categoryKeys`/layer 下标两套约定。（**✅ 已修**：`CommandSystem` 抽 `layerIndexOf(action)` 统一「亲吻=layer0/爱抚=layer1」层级约定并用于 `postureWords`；`optionPartsOfCategory` 改按 `categoryToLayerIndex(category)`（亲吻=0/爱抚=1/操干=2）由类别名推导层下标，不再直接取 `categoryIndex`/硬编码 `allTable[2]`，解耦「层」与 `categoryList` 排序）
- 状态：`✅ 已修`（拒绝惩罚统一 + stateLabel 收敛 + postureStay/isValidPosture 收敛 + 枚举加权挑选收敛 + buildTravelerPrompt + layerIndexOf + optionPartsOfCategory 层下标按类别名推导）

### S4 `weightCandidate` 硬编码类别下标 0/1
- **定位**：`TravelerAutomationManager.ets`(L29-41)
- **问题**：`cat===0`/`cat===1` 依赖 `categoryList` 顺序（`CommandSystem` 自己用 `KISS`/`STROKE` 具名常量）。词表重排/插入即静默错配。
- **修复**：从 `nextState.segments[0].action` 取动作，去魔法下标。
- 状态：`✅ 已修`（`weightCandidate` 与 `DateSessionManager.beginTravelerTurnDual` 均改从 `segments[0].action` 取动作）

---

## 3. 🟠 第三优先级：架构合规（ARCHITECTURE.md §0）与一致性

- **A1** `utils/TextPolisher` 越层：import `RefusalReason` + 持有 reason→中文映射（`reasonTextOf`）。→ 映射迁 configs，或调用方传格式化串。状态：`✅ 已修`（新增 `configs/RefusalTexts.ets` 承载 reason→中文映射 + `refusalReasonText`，`TextPolisher` 改用之，只留类型 import；`DateSessionManager.reasonName` 亦收敛到 `refusalReasonText` 单一真源，消除 `state_exhausted`「精力低下/体力不支」口径不一致）
- **A2** `pages/GameRelax` 越层 + **`openScene` 死代码**【③重点】：`DateSessionManager.openScene`/`SceneInvite`（grep **零调用**，真死代码）；`confirmPlayerInvite`(L117-133) 内联重复 `TravelerAutomationManager.resolveTravelerResponse` 的体力拒约规则与文案（L124/L129）；`SceneInviteResult.text` 从未被用。→ 场景流程路由到 `openScene`，删页面内联规则/文案。状态：`✅ 已修`（`confirmPlayerInvite` 配合/拒绝判定已改经 `TravelerAutomationManager.resolveTravelerResponse` 单一规则，删页内手写体力拒约；`openScene` 死代码已移除并经注释说明场景入场径统一走 `GameMain.tryApplySceneAction → stageSceneActionX/beginEntryTravelerTurn`——`SceneInvite`/`SceneInviteResult`/`PlayerResponse` 现为未调用契约类型保留在 models）
- **A3** `GameRelax.refusePickup` 直接改 `getDateList()` 活对象 + 重写 `BattleEngine.settleRefusalPenalty`(L178-185)。`refuseAsPlayer`(L717-728) 已有同逻辑。→ 经 manager/BattleEngine 单一路径，页面只重读状态。状态：`✅ 已修`（`refusePickup` 改走 `BattleEngine.settleRefusalPenalty` 单一路径）
- **A4** `GameMain.onConfirm` 残留直写 `textParagraph`+`textList`(L479-485)，绕过 `applySnapshot` 与去重(L359)；`CommandPanel.initialize` 预览通道。scene-entry 时序会把未执行预览句入历史。→ 只 seed 展示 @State 或独立 preview 通道。状态：`✅ 已修`（`onConfirm` 仅 seed `textParagraph` 展示 @State，不再 `textList.push` 未执行预览句；执行文本统一经 `applySnapshot` merged 句入 list 含去重）
- **A5** `CommandSystem` 状态副作用：公有 `currentState` + `TameDataManager.currentCommand` 返回活引用；`organizeLanguage`(L791-803) 在 withdraw/ejaculate 时 **reset 状态**（潜在时序危害）；`afterCommit`(L742-754) 每提交查库+warn+log（隐藏耦合）。→ 状态私有化（copy-on-read）、`commit` 与纯派生分离、warn 改可注入 logger。状态：`✅ 已修`（`TameDataManager.currentCommand` 改经 `CommandSystem.copyCurrentCommand()` 返回结构化副本（copy-on-read），外部不可经引用改写内部状态，写回一律走 `getCurrentCommand`/`setCurrentCommand`；`commit` 与纯派生分离已由 S1 `CommandDeriver` 拆分承载；`afterCommit` 与 `CommandDeriver` 的告警改走 `utils/DebugLog.warnLog`（`LOG_DETAIL_WARN` 开关，不再裸 `console.warn`））
- **A6**【②】`enumCommandCandidates`(L465-490) 注释「旅客候选只放动作」但体位 + **A到B 转换令**进池（§19.4 过滤在 `beginTravelerTurnDual` 而非此处）；双生成器并存（`GameMain.refreshTurnState` L172 兜底仍走旧 `beginTravelerTurn`）。→ 单点强制或统一走 `beginTravelerTurnDual`。状态：`✅ 已修`（`enumCommandCandidates` 注释已订正为「返回全部合法候选，单段/体位冷却细化在 beginTravelerTurnDual」；且 M8 已删 `refreshTurnState` 的旧 `beginTravelerTurn` 死调用——现旅客指令生成单点收敛于 `beginTravelerTurnDual`）
- **A7**【③】`ScenarioInteractionArea` 用 `@Link` 承载只读展示串（L12-19）；按钮文案 `离开/确定`(L91-92)、边框色 `#EFCCC6`(L86) 硬编码。→ 展示串改 `@Prop`；文案/颜色迁资源或 config。状态：`✅ 已修`（`textParagraph/travelerText/connector` 三处 `@Link` → `@Prop` 单向只读；按钮文案迁 `app.string.ScenarioArea_btn_leave/confirm`（含标题注释）；边框色迁 `app.color.Card_embedded_border_color`（=#EFCCC6）；`circularButton` 入参类型放宽为 `string | Resource`）

---

## 4. 🟡 第四优先级：Medium 一致性

| # | 定位 | 问题 |
|---|---|---|
| M1 ✅ | `CommandSystem.derivePostureState`(L545-561) | 选体位总是丢 `segments`（丢弃已有亲吻/爱抚段），与 `setCurrentCommand`「体位+段共存」语义不一致；弃段应显式化或透传。（**已修**：面板选体位「有意清空段」已显式注释说明；如需保留段走 `setCurrentCommand/bypassValidation` 共享体位路径） |
| M2 已核实 | `CommandSystem.parseLustInfo`(L1102-1116) | 双段时丢 `segments[0].end`（延伸接触不进公式）。（**核实无需改**：派生约束保证仅末段可延伸、前段 `end` 恒空；单段含 `end` 已入 `syncBodies`，延伸接触已进公式） |
| M3 ✅ | `DualReach.oppositePosture`(L147-158) | 未处理 "A到B" 转换态；`String.replace` 只翻首处标记，语义错。（**已修**：`oppositePosture` 拆出落点体位段（最后一个「到」后），`flipPostureMark` 只翻转落点标记，正确支持转换态） |
| M4 ✅ | `DualReach.dualReachableParts`(L128) | 非「亲吻」动作静默当爱抚→**误判可达**；应白名单 `亲吻\|爱抚` 否则返回 `[]`。（**已修**：白名单 `亲吻/爱抚`，其它动作返回 `[]`） |
| M5 ◐ | `CommandSystem.injectSubjects`(L1008-1062) | 首现替代是整段顺序依赖，多子句拼接时"首现"可能属从句；`stripYou`(L914) 对已 `{origin}` 化库是**空操作**。（**部分已修/已评估**：`stripYou` 空操作已加注释说明（{origin} 化库下为防御性兜底）；首现替代在 §11–§14 已由真人核验口径 A 正确（左起首个 {origin}=发起者），故注入语义不作行为改动，待真人确认剩余子句拼接边界） |
| M6 ✅ | `TravelerAutomationManager.pickWeighted`(L74-94) | 无形状校验：权重未对齐→`r -= NaN`→恒返回末项无报错。（**已修**：权重与候选数量未对齐或非有限/负值→退化为均匀随机，杜绝 NaN 静默错） |
| M7 ◐ | 场景路由（GameRelax L200-215 / GameMain L111-152） | `CommandState` 手拆 6 个 router 参数再重组，脆弱；`presetKey`(L214) 写入但从未读（**死参数**）。→ `SceneRouterCodec` 编解码，删 presetKey。（**已修**：移除 `presetKey` 死参数 + 新增 `managers/CommandRouter.ets`（`encodeSceneAction`/`decodeSceneAction`/`sceneInitiatedByTraveler` + 路由键常量单一真源），`GameRelax.pushGameMain` 写 / `GameMain.tryApplySceneAction` 读 均收敛经之） |
| M8 ✅ | 回合 UI 态（GameMain L350-352/L164-169/L130-149/L181-183） | `turnLabel/isPlayerTurn/refusalInfo` 在 3 处求值；`refreshTurnState` else 分支(L181-183) 置玩家 UI 却不翻 session `turnOwner`→**UI 与 session 失步**；其 `beginTravelerTurn` 在两拍流程中基本死代码。（**已修**：`refreshTurnState` 收敛为纯快照渲染器——删除死代码 `beginTravelerTurn()` 调用与会造成失步的 else 分支，改由 `applySnapshot`（数值/回合单一刷新入口）统一驱动；双指令两拍本就由 `beginTravelerTurnDual` 在 `handleCommandExecute` 生成旅客指令） |
| M9 ✅ | 反搭讪定时器（GameRelax L56-59/L75-77） | `clearTimeout` 逻辑**正确**；但只在 `aboutToAppear` 武装，`onPageShow` 不重武装→违反 `DUAL_ACTOR_COMMAND.md` §14.4 准则 2（返回酒吧不再触发）。→ 抽 `armPickupTimer()`，两处调用。（**已修**：抽出 `armPickupTimer()`，`aboutToAppear` 与 `onPageShow` 均调用） |
| M10 ✅ | `CommandSystem.energySettleCount`(L1293/1328) | 纯计算改共享可变状态；返回 `{value,settled}` 或移入调用方。（**已修**：`energySettleCount` 为写一读零的死状态，已在纯计算中移除） |

---

## 5. ⚪ 第五优先级：Low / 清理

- **命名**：`getCurrentCommand`(L419) 实为 setter；`organizeParagraph` vs `organizeLanguage`（纯/副作用 footgun 对）；`deriveCandidateState` vs `deriveCandidate`。→ `commitCommand`/`renderCurrentParagraph` 等。
- **调试残留**：`console.log` L753；`console.warn` 当控制流（L433/532/594/750）。→ 走 `numericLog/travelerTrace/DebugLog`。（**部分已修**：`CommandSystem.afterCommit` 的状态更新 `console.log` 改走门控 `numericLog`；`console.warn` 为非法输入时信息性告警，保留）
- **魔法串**：`'到'/'拔出'/'射精'/'操干'/'（主动）` 6+ 处重复，应复用 `TextLibrary.TO/MARK` 或共享 `CommandKeys`。（**多为已修**：`CommandSystem` 新增共享常量 `TO_MARK`/`WITHDRAW`/`EJACULATE`/`ACTIVE_MARK`/`SEX_CAT`，`'亲吻'/'爱抚'` 分支比较改用既有 `KISS`/`STROKE`；仅 `fallbackParagraph` 的多余三目（输出类强制）保留）
- **词集/正则重复**：`categoryKeys` L285/L331 两处；layer 下标耦合 categoryIndex；`parseState`/`parseSegmentsInto`/`parseLustInfo` 正则与 `TextLibrary`(L81-83) 重复三份；`postureStay` 在 CommandSystem 与 DateSessionManager 重复。（**部分已修**：`postureStay`/`isValidPosture` 已收敛至 CommandSystem 单一真源；正则/词集重复仍待做）
- **小项**：`countChar`(L570-578)→`split(...,'到').length-1`（**已修**）；零注入随机（L895/getHoldingRandom）`TextLibrary` 薄透传(L946-956)；`fallbackParagraph` 冗余三目(L922)；`getCurrentCommand` 面板生成本就经 `deriveCandidateState` 查询过（双派生）。
- **UI 细节**【③】：
  - `GameRelax` L30 `sceneName='酒吧'` + L105/L124/L129/L186 页内文案；→ 迁 config 或来自 `SceneInviteResult.text`（**场景名已迁 `configs/ScenePresets.SCENE_BAR_NAME`**；页内其余文案仍硬编码待迁）
  - `selectTraveler`(L95-100) 选中即 `setCurrentCharacter`（`refreshTravelers` 只设 `selected`）→ 副作用不一致；选中应页内局部。（**已修**：`selectTraveler` 仅设页内 `selected`，删冗余 `setCurrentCharacter`；currentCharacter 实际写入收敛在进局前 `confirmPlayerInvite` 配合 / `acceptPickup` 两处）
  - `GameMain` L544 `if (this.turnLabel === '旅客的回合')` 用展示串做逻辑；→ 用 `isPlayerTurn`/枚举。（**已修**：改 `if (!this.isPlayerTurn)`）
  - `GameMain` L270-271 `handleCommandExecute` 重复渲染双句（manager `beginEntryTravelerTurn` L405-406 已渲）→ `session.runPlayerRound` 折叠两拍
  - `GameMain` L380-387 `NovelExporter.writeTxt` 在 `applySnapshot` 内 fire-and-forget 无错误处理→ 独立 `onEjacTriggered`。（**已修**：抽 `onEjacTriggered()` 独立回调 + `.catch` 错误处理）
  - `GameMain` L359 `textList` 去重只比**末元素**（有意避免紧邻重复，非末元素重复为罕见，保留）
  - `GameRelax` L38 `pickupState` 非响应式普通成员驱动决策
- **类型**：`TravelerCandidate`（`models/TravelerAutomation.ets`）已移除（生成器实际用 `CommandCandidate`，纯死类型）；双类型 `TravelerCommandState`/`CommandState` 逐字段复制（防漂移应统一单类型，**已完成**：`CommandState`/`CommandKind`/`LustSegment` 单类型真源迁至 `models/CommandTypes.ets`，`CommandSystem` import+export 重导出（消费方零改动），`ScenePresetAction.state`/`SceneInvite.travelerState` 改用之，`TravelerCommandState`/`TravelerCommandKind`/`TravelerLustSegment` 已删除）。

---

## 6. ✅ 健康项（保留，勿改）

- `ScenarioInteractionArea` 无 manager 单例 import，纯 `@Link/props + callbacks`；双 Span 用快照 `dualConnector`（§19 已修，非硬编码「且」）。
- `TextTemplates.ets` 纯零 import 叶节点；`AND_TRACK_TEMPLATES` 是连接词唯一源（`pickAndConnector→snapshot.dualConnector→GameMain→component`）。
- `GameMain` 已不直接 import `GameStateManager/BattleEngine/TameDataManager`；`applySnapshot` 是数值刷新**单一入口**。
- 反搭讪 `clearTimeout` 逻辑正确（守卫+复位+导航/卸载均清除）。
- models 层零业务 import；configs 层纯叶节点。

---

## 7. 📋 建议落地顺序（修改期间对照）

1. **正确性小改**：R1 → R4 → R2 → R3 → R5（每项独立成 PR、可孤立的 unit test）。
2. **重复消除**：S3（拒绝惩罚×4 → `applyRefusalPenalty`、label×3 → 单 `stateLabel`、句子×5 → 快照 `travelerPromptText`）、S2、S4。
3. **大拆并**：CommandSystem 拆 5 模块（Persona 零风险先做 → 数值引擎连 R1 测试 → Deriver+状态最后）、TravelerAutomationManager 拆三件、统一双类型。
4. **架构合规 + UI 收敛**【③建议 H1/H2 优先】：A2/A3（GameRelax 走 `openScene`，删内联惩罚）→ M8 → A4/M9。
5. 全程**小步可构建行为可控**，`git diff` 只动目标文件；配 DevEco 编译 + 真机回归（双指令回合、体位回写/冷却、拒绝统计、空间兼容降级）。

> **最高价值首两件**：R1（initiator 穿透+测试，一处修复当前确实错误）与 A2/A3（GameRelax 场景业务归位 manager：复活死代码 `openScene` + 删内联惩罚）——后者是跨分量最大的架构债（三份报告共同指向）。

---

## 8. 归档操作提示

> **归档动作仅在下方 `[x]` 全部勾除后执行**（当前剩余勾除项均需真人编译+真机回归后确认，已完成项见上方各优先级状态）：
- [x] R1–R5（第一优先级）全部 → `✅ 已修`
- [ ] S1–S4（结构债）全部处理完毕（S2/S4 已修、S3 已修[惩罚统一/stateLabel/postureStay/isValidPosture/枚举加权挑选/buildTravelerPrompt/layerIndexOf/categoryToLayerIndex 层下标]、**S1 CommandSystem 五聚簇全部拆出 + TravelerAutomationManager 拆三件，双类型已统一**；DateSessionManager 拆分待真人编译后推进）
- [ ] A1–A7（架构合规）与 M1–M10（Medium）处理完毕（A1/A2/A3/A4/A6/A7 已修、**A5 已修[currentCommand copy-on-read + afterCommit/CommandDeriver 告警走 DebugLog.warnLog]**；M1/M3/M4/M6/M7/M8/M9/M10 已修、M2 核实、M5 已评估[stripYou 空操作注释化/主体语义待真人复核]）
- [~] Low 清单按需清理（基本完成：`TravelerCandidate`/`presetKey`/`energySettleCount`/`openScene` 删、`isPlayerTurn` 逻辑、`onEjacTriggered`、`reasonName`、`countChar`、魔法串收敛、日志门控、场景名迁 config、按钮文案/边框色迁资源）
- [x] `PROJECT_STATUS.md` §4.2 登记本轮重构移除项

> 归档时：本文件移至 `docs/archive/REVIEW_TRAVELER_AUTOMATION.md`，并把头部状态标记改为「历史工程文档（已完成）」，在与 DOCS 导航（`docs/README.md`）中对应登记或归档索引。本「归档操作提示」节在移动时删除或更新为归档说明。

---

*维护提示：本文档为临时工作文档，修改期间每完成一项即勾除；全部完成并登记 `PROJECT_STATUS.md` 后按 §8 归档。*
