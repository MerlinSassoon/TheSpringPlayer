# 旅客自动化 · 代码复盘重构意见（临时文档 · 待归档）

> **状态：`📄 临时文档（待归档）`** —— 本文档是旅客自动化（含双主体双指令）代码复盘的**重构意见终稿**。
> **用途**：在「按意见逐项修改」期间作为**工作清单/真源**；**全部修改完成后归档进 `archive/`**，归档后仅作为历史工程文档留存（对齐其它 archive 文档惯例）。
> **归档目标**：`docs/archive/REVIEW_TRAVELER_AUTOMATION.md`。
> **关联系统文档**：设计源 [`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md) · 落地硬化 [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md) · 双主体双指令 [`DUAL_ACTOR_COMMAND.md`](DUAL_ACTOR_COMMAND.md) · 进度真源 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)。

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
- 状态：`☐ 待修`

### R2 【已核实 · 真 Bug】`applyPlayerDualReach` 的「降级」是空操作
- **定位**：`DateSessionManager.applyPlayerDualReach`(L920-933)
- **问题**：空间冲突分支 `return this.cloneState(playerCmd)` 与可达分支逐字节相同 —— 玩家侧空间兼容约束在**执行路径从不生效**，只作用于 `handleCanDerive` 置灰（`GameMain:308`）。`DUAL_ACTOR_COMMAND.md` §16.4 宣称的「降级为重复当前指令」未实现。
- **修复**：冲突时返回上一指令基准（`dualBase`），或返回 null/阻止标志，真正实现 §2.3「重复当前指令」语义。
- 状态：`☐ 待修`

### R3 【① · 真 Bug】`isKnownTrait` 与 `sumTraitsDetailed` 判定不一致
- **定位**：`TraitResolver.ets`(L102 按名或 id 聚合；L163 `isKnownTrait` 只查名）
- **问题**：`cleanTraits`/`cleanCharacterTraits` 会误删 **id 形态**的词条，同一角色清理结果取决于走哪条路径，聚合前/后不一致。
- **修复**：`isKnownTrait` 镜像双查找（name 或 id）。
- 状态：`☐ 待修`

### R4 【② · 真 Bug】`setCurrentCommand` 绕过 `candidateLegal`，可安装非法体位+段
- **定位**：`CommandSystem.setCurrentCommand`(L937-944)；`DateSessionManager.applySharedPosture`(L629-642)
- **问题**：`setCurrentCommand` 不校验；`applySharedPosture` 直接写 `{posture: 落点, segments: 旧玩家段}` —— 旧段在新体位词集未经验证，可能令后续 `deriveCandidate`→`candidateLegal` 全返回 null（**面板整屏置灰**）。
- **修复**：`commit` 走与 `getCurrentCommand` 一致的校验策略，或显式 `bypassValidation`（仅共享体位路径用 + 注释）。
- 状态：`☐ 待修`

### R5 【② · 小但确错】`withoutResult` 空头泄漏 result
- **定位**：`CommandSystem.clause`(L862)
- **问题**：head 为空时 `return result`，无视 `withoutResult` 契约（§17.2）。
- **修复**：`withoutResult` 为 true 时即使 head 空也不返回 result。
- 状态：`☐ 待修`

---

## 2. 🔴 第二优先级：结构债

### S1 巨文件 ×2 + 上帝类 ×1
- `CommandSystem.ets`（1363 行，5 责任聚簇）：
  1. Persona 层 `PersonaProvider`/`LustProfileProvider`/`CommandSystemContext`(L123-225) → `managers/PersonaProvider.ets`
  2. 词表构建 `buildVocabulary`/`postureWords`/`canReach`/`isTargetIn`/`optionPartsOfCategory`(L276-349+495-518) → `managers/CommandVocabulary.ets`
  3. 派生+状态机(派生/枚举/合法/`afterCommit`/`setCurrentCommand`/状态字段)(L353-735+737-754+927-944) → `managers/CommandDeriver.ets`
  4. 文本组合 `organizeLanguage`/`organizeParagraph`/`renderParagraphFor`/`composeDualTrack`/`injectSubjects`(L789-924+1008-1062) → `managers/CommandTextComposer.ets`
  5. 数值引擎(解析/器官/欢愉/精力/射精体力)(L1064-1362) → `managers/LustCalculator.ets`
  - `CommandSystem` 变薄门面，公有 API/签名**字节级不变**（避免改 ~10 个外部调用点）。
- `DateSessionManager.ets`（1282 行）：双指令编排 + 结算 + 会话态 + 快照 + 文本拼贴 + 辅助器混杂。
- `TravelerAutomationManager`：偏好映射+挑选+判定+统计+坚持 五职责（混用 static/instance）→ 拆 `TravelerPreferenceBuilder`/`TravelerActionPicker`/`TravelerRefusalEngine`。
- 状态：`☐ 待修`

### S2 `TravelerPreference` 魔法键 `'__action_kiss__'` 等塞进 `bodyWeights`
- **定位**：`models/TravelerAutomation.ets`(L82-85) + `TraitResolver` + `TravelerAutomationManager` + `DateSessionManager.buildPreference`(L954-964)
- **问题**：动作系数经 `'__action_kiss__'/'__action_stroke__'/'__action_sex__'` 在 3+ 文件交换，破坏「20 部位」不变式，魔法串重复、模型类型未记录。
- **修复**：加显式字段 `actionWeights?: {kiss?;stroke?;sex?}`，删魔法字面量。
- 状态：`☐ 待修`

### S3 重复逻辑块
- **拒绝惩罚 ×4**：`DateSessionManager` L717-728 / L748-759 / L789-800 + `GameRelax.refusePickup` 手写；stamina 三处硬传 `0`（假参数）。→ 抽 `applyRefusalPenalty` 统一落账。
- **CommandState→label ×3**：`GameRelax.presetLabel` / `GameMain.sceneLabel` / `DateSessionManager.stateLabel`。→ 收敛单 `stateLabel`（`TameDataManager`/`CommandSystem` 暴露）。
- **「旅客想X」句 ×5**：`GameMain` L128/146/175/290 + `GameRelax` L144（`openScene` 本就产同形状 L430）。→ 快照 `travelerPromptText` 承载。
- **枚举→加权→挑选 ×2**：`DateSessionManager` L469-478 / L585-592。→ 并入 `picker.pickCandidate`。
- **`postureStay`/`isValidPosture` 跨文件重复**：`CommandSystem` 与 `DateSessionManager`。
- **词集逻辑 ×3**：`buildVocabulary`/`postureWords`/`optionPartsOfCategory`，`categoryKeys`/layer 下标两套约定。
- 状态：`☐ 待修`

### S4 `weightCandidate` 硬编码类别下标 0/1
- **定位**：`TravelerAutomationManager.ets`(L29-41)
- **问题**：`cat===0`/`cat===1` 依赖 `categoryList` 顺序（`CommandSystem` 自己用 `KISS`/`STROKE` 具名常量）。词表重排/插入即静默错配。
- **修复**：从 `nextState.segments[0].action` 取动作，去魔法下标。
- 状态：`☐ 待修`

---

## 3. 🟠 第三优先级：架构合规（ARCHITECTURE.md §0）与一致性

- **A1** `utils/TextPolisher` 越层：import `RefusalReason` + 持有 reason→中文映射（`reasonTextOf`）。→ 映射迁 configs，或调用方传格式化串。状态：`☐ 待修`
- **A2** `pages/GameRelax` 越层 + **`openScene` 死代码**【③重点】：`DateSessionManager.openScene`/`SceneInvite`（grep **零调用**，真死代码）；`confirmPlayerInvite`(L117-133) 内联重复 `TravelerAutomationManager.resolveTravelerResponse` 的体力拒约规则与文案（L124/L129）；`SceneInviteResult.text` 从未被用。→ 场景流程路由到 `openScene`，删页面内联规则/文案。状态：`☐ 待修`
- **A3** `GameRelax.refusePickup` 直接改 `getDateList()` 活对象 + 重写 `BattleEngine.settleRefusalPenalty`(L178-185)。`refuseAsPlayer`(L717-728) 已有同逻辑。→ 经 manager/BattleEngine 单一路径，页面只重读状态。状态：`☐ 待修`
- **A4** `GameMain.onConfirm` 残留直写 `textParagraph`+`textList`(L479-485)，绕过 `applySnapshot` 与去重(L359)；`CommandPanel.initialize` 预览通道。scene-entry 时序会把未执行预览句入历史。→ 只 seed 展示 @State 或独立 preview 通道。状态：`☐ 待修`
- **A5** `CommandSystem` 状态副作用：公有 `currentState` + `TameDataManager.currentCommand` 返回活引用；`organizeLanguage`(L791-803) 在 withdraw/ejaculate 时 **reset 状态**（潜在时序危害）；`afterCommit`(L742-754) 每提交查库+warn+log（隐藏耦合）。→ 状态私有化（copy-on-read）、`commit` 与纯派生分离、warn 改可注入 logger。状态：`☐ 待修`
- **A6**【②】`enumCommandCandidates`(L465-490) 注释「旅客候选只放动作」但体位 + **A到B 转换令**进池（§19.4 过滤在 `beginTravelerTurnDual` 而非此处）；双生成器并存（`GameMain.refreshTurnState` L172 兜底仍走旧 `beginTravelerTurn`）。→ 单点强制或统一走 `beginTravelerTurnDual`。状态：`☐ 待修`
- **A7**【③】`ScenarioInteractionArea` 用 `@Link` 承载只读展示串（L12-19）；按钮文案 `离开/确定`(L91-92)、边框色 `#EFCCC6`(L86) 硬编码。→ 展示串改 `@Prop`；文案/颜色迁资源或 config。状态：`☐ 待修`

---

## 4. 🟡 第四优先级：Medium 一致性

| # | 定位 | 问题 |
|---|---|---|
| M1 | `CommandSystem.derivePostureState`(L545-561) | 选体位总是丢 `segments`（丢弃已有亲吻/爱抚段），与 `setCurrentCommand`「体位+段共存」语义不一致；弃段应显式化或透传 |
| M2 | `CommandSystem.parseLustInfo`(L1102-1116) | 双段时丢 `segments[0].end`（延伸接触不进公式） |
| M3 | `DualReach.oppositePosture`(L147-158) | 未处理 "A到B" 转换态；`String.replace` 只翻首处标记，语义错 |
| M4 | `DualReach.dualReachableParts`(L128) | 非「亲吻」动作静默当爱抚→**误判可达**；应白名单 `亲吻\|爱抚` 否则返回 `[]` |
| M5 | `CommandSystem.injectSubjects`(L1008-1062) | 首现替代是整段顺序依赖，多子句拼接时"首现"可能属从句；`stripYou`(L914) 对已 `{origin}` 化库是**空操作** |
| M6 | `TravelerAutomationManager.pickWeighted`(L74-94) | 无形状校验：权重未对齐→`r -= NaN`→恒返回末项无报错 |
| M7 | 场景路由（GameRelax L200-215 / GameMain L111-152） | `CommandState` 手拆 6 个 router 参数再重组，脆弱；`presetKey`(L214) 写入但从未读（**死参数**）。→ `SceneRouterCodec` 编解码，删 presetKey |
| M8 | 回合 UI 态（GameMain L350-352/L164-169/L130-149/L181-183） | `turnLabel/isPlayerTurn/refusalInfo` 在 3 处求值；`refreshTurnState` else 分支(L181-183) 置玩家 UI 却不翻 session `turnOwner`→**UI 与 session 失步**；其 `beginTravelerTurn` 在两拍流程中基本死代码 |
| M9 | 反搭讪定时器（GameRelax L56-59/L75-77） | `clearTimeout` 逻辑**正确**；但只在 `aboutToAppear` 武装，`onPageShow` 不重武装→违反 `DUAL_ACTOR_COMMAND.md` §14.4 准则 2（返回酒吧不再触发）。→ 抽 `armPickupTimer()`，两处调用 |
| M10 | `CommandSystem.energySettleCount`(L1293/1328) | 纯计算改共享可变状态；返回 `{value,settled}` 或移入调用方 |

---

## 5. ⚪ 第五优先级：Low / 清理

- **命名**：`getCurrentCommand`(L419) 实为 setter；`organizeParagraph` vs `organizeLanguage`（纯/副作用 footgun 对）；`deriveCandidateState` vs `deriveCandidate`。→ `commitCommand`/`renderCurrentParagraph` 等。
- **调试残留**：`console.log` L753；`console.warn` 当控制流（L433/532/594/750）。→ 走 `numericLog/travelerTrace/DebugLog`。
- **魔法串**：`'到'/'拔出'/'射精'/'操干'/'（主动）/(被动)'` 6+ 处重复，应复用 `TextLibrary.TO/MARK` 或共享 `CommandKeys`；`'亲吻'/'爱抚'` 字面量在正则/分支重复（L391/890/922/1154/1166）。
- **词集/正则重复**：`categoryKeys` L285/L331 两处；layer 下标耦合 categoryIndex；`parseState`/`parseSegmentsInto`/`parseLustInfo` 正则与 `TextLibrary`(L81-83) 重复三份；`postureStay` 在 CommandSystem 与 DateSessionManager 重复。
- **小项**：`countChar`(L570-578)→`split(...,'到').length-1`；零注入随机（L895/getHoldingRandom）；`TextLibrary` 薄透传(L946-956)；`fallbackParagraph` 冗余三目(L922)；`getCurrentCommand` 面板生成本就经 `deriveCandidateState` 查询过（双派生）。
- **UI 细节**【③】：
  - `GameRelax` L30 `sceneName='酒吧'` + L105/L124/L129/L186 页内文案；→ 迁 config 或来自 `SceneInviteResult.text`
  - `selectTraveler`(L95-100) 选中即 `setCurrentCharacter`（`refreshTravelers` 只设 `selected`）→ 副作用不一致；选中应页内局部
  - `GameMain` L544 `if (this.turnLabel === '旅客的回合')` 用展示串做逻辑；→ 用 `isPlayerTurn`/枚举
  - `GameMain` L270-271 `handleCommandExecute` 重复渲染双句（manager `beginEntryTravelerTurn` L405-406 已渲）→ `session.runPlayerRound` 折叠两拍
  - `GameMain` L380-387 `NovelExporter.writeTxt` 在 `applySnapshot` 内 fire-and-forget 无错误处理→ 独立 `onEjacTriggered`
  - `GameMain` L359 `textList` 去重只比**末元素**
  - `GameRelax` L38 `pickupState` 非响应式普通成员驱动决策
- **类型**：死类型 `TravelerCandidate`（`models/TravelerAutomation.ets:35`，生成器实际用 `CommandCandidate`）；双类型 `TravelerCommandState`/`CommandState` 逐字段复制（防漂移应统一单类型）。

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

> **归档动作仅在下方 `[x]` 全部勾除后执行**：
- [ ] R1–R5（第一优先级）全部 → `✅ 已修`
- [ ] S1–S4（结构债）全部处理完毕
- [ ] A1–A7（架构合规）与 M1–M10（Medium）处理完毕
- [ ] Low 清单按需清理
- [ ] `PROJECT_STATUS.md` §4.2 登记本轮重构移除项

> 归档时：本文件移至 `docs/archive/REVIEW_TRAVELER_AUTOMATION.md`，并把头部状态标记改为「历史工程文档（已完成）」，在与 DOCS 导航（`docs/README.md`）中对应登记或归档索引。本「归档操作提示」节在移动时删除或更新为归档说明。

---

*维护提示：本文档为临时工作文档，修改期间每完成一项即勾除；全部完成并登记 `PROJECT_STATUS.md` 后按 §8 归档。*
