# 日志说明（LOG_GUIDE）

> 本文件是**日志分类 / 开关 / 用途**的说明真源。目的是避免反复"读代码猜日志意图"——把「数值系统日志」与「旅客自动化日志」的标签、含义、开启方式集中在此。
> 当前进度与系统归属见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)；数值公式见 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md)；旅客自动化见 [`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md) / [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md)。

---

## 1. 统一门面与开关

所有「可开关日志」统一走 `utils/DebugLog.ets` 门面，开关集中在 `configs/GameConfig.ets`：

| 门面函数 | 用途 | 对应开关 | 默认值 |
|---|---|---|---|
| `numericLog(msg)` | 数值系统结算细节（乘区拆分 / 敏感度 / 词条来源回显） | `LOG_NUMERIC_DETAIL` | `false`（**隐藏**） |
| `travelerTrace(msg)` | 旅客自动化行为跟踪（指令流向 / 配合拒绝 / 权重及来源） | `LOG_TRAVELER_TRACE` | `true`（开启，便于真机验证） |
| `warnLog(msg)` | 告警日志（[REVIEW A5] 合法但无文本 / 非法输入等，统一走门面而非裸 `console.warn`） | `LOG_DETAIL_WARN` | `true`（开启） |

> 关键事件日志（情欲专精升级、坚持成功/失败、角色解析等）**不走门面**、始终输出，因为它们属于会话/系统事件而非可隐藏的细节。

**使用方式**：真机调试 / 验证时，把 `GameConfig.ets` 中对应开关置 `true` 即可恢复全部相应日志；不需改业务代码。置回 `false` 即再次隐藏。

---

## 2. 数值系统日志（`numericLog`，默认隐藏）

结算公式的各步拆分日志。开启 `LOG_NUMERIC_DETAIL` 后可见，格式与含义如下（公式推导见 `NUMERIC_SYSTEM.md`）。

### 2.1 指令结算（`managers/CommandSystem.ets`）

| 标签前缀 | 触发点 | 含义 |
|---|---|---|
| `[数值/欢愉][约会对象\|玩家]` | `calculateLustValueFor` | 欢愉值结算：基础类别/体位、基础倍率 `baseRate`、同调倍率 `syncRate`、词条指令增伤 `traitBonus` 及其来源词条列表 |
| `[数值/欢愉][...]`（多行续行） | 同函数 | 指令乘区 `cmdTerm`、敏感度部位与 `baseSens`/`syncSens`、词条部位增伤与身体乘区 `bodyTerm`、情欲基础值 `lustBase` 与欢愉倍率、最终 `欢愉值 = lustBase*cmdTerm*bodyTerm*multiTerm` |
| `[数值/精力][约会对象\|玩家]` | `calculateEnergyValueFor` | 精力值：精力敏感度部位（性器官，亲吻/爱抚为 0）、词条精力增伤及来源、基础倍率来源（体位/类别）、`精力值 = 敏感度*(1+baseRate)*(1+欢愉倍率)*(1+精力词条)` |
| `[数值/射精体力][约会对象\|玩家]` | `ejacStaminaCostFor` | 射精扣体力：性器官敏感度、欢愉倍率、射精词条，`扣体力 = 敏感度*(1+欢愉倍率+射精词条)` |
| `[数值/体位体力]` | `staminaCostByPosture` | 体位扣体力：体位倍率、欢愉倍率、体位词条，`扣体力 = rate*(1+欢愉倍率+体位词条)` |

### 2.2 会话结算（`managers/DateSessionManager.ets`）

| 标签前缀 | 触发点 | 含义 |
|---|---|---|
| `[DateSession][约会对象] 欢愉` | `handlePartnerLustGain` | 约会对象欢愉条：增加值、当前条值/上限、倍率 |
| `[DateSession][约会对象] 精力` | `handlePartnerEnergyGain` | 约会对象精力：增加值、当前值/上限 |
| `[DateSession][玩家] 欢愉` | `handlePlayerLustGain` | 玩家欢愉条 |
| `[DateSession][玩家] 精力` | `handlePlayerEnergyGain` | 玩家精力 |
| `[DateSession][体力]` / `[DateSession][玩家体力]` | `deductPartnerStamina` / `deductPlayerStamina` | 体位/射精扣体：扣减额、当前值/上限 |
| `[DateSession] 射精触发！进入 N 条体位冷却` | `handleEjac` | 射精事件：进入体位冷却 |

---

## 3. 旅客自动化日志（`travelerTrace`，默认开启）

用于真机验证「旅客自动化」的行为闭环（见 [`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md) 设计 · [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md) 实现现状 §10 验收/待办）。产出点分布在 `managers/DateSessionManager.ets`（会话/判定/结算）、`managers/CommandSystem.ets`（文本检索）、`pages/GameMain.ets`（局内双指令编排）、`pages/GameRelax.ets`（场景搭讪/反搭讪）。日志按时间顺序即可还原一场完整交互的数据流动（操作 → 指令 → 文本 → 结算）。

| 标签前缀 | 触发点 | 含义 |
|---|---|---|
| `[玩家操作] 面板选中 …→ 玩家令：…` | `GameMain.handleCommandExecute` | 玩家从指令面板选中的原始项，经等级派生后的结构化玩家令（`category/action/部位` + `renderState`） |
| `[玩家指令] {玩家} 发起了：{指令}` | `playerExecuteCommand` | 玩家提交了什么指令（渲染串）（严格交替回退路径） |
| `[文本检索] {分支}：{指令} → {文本}` | `CommandSystem.organizeParagraph` | **实际调取的文本**：按指令产出的文本 + 命中的检索分支（整串精写/单段命中/双段口手双轨/纯体位直取/通用降级），覆盖玩家/旅客任一令的文本产出 |
| `[文本产出] 玩家句「…」· 旅客句「…」` | `GameMain.handleCommandExecute` | 双指令两令各自产出的单句（完成主体注入后） |
| `[双指令] 玩家令：… → 玩家句「…」` | `DateSessionManager.executeDualCommand` | 双指令拼贴的玩家令渲染串与其完成文本 |
| `[双指令] 旅客令：… → 旅客句「…」` | `DateSessionManager.executeDualCommand` | 双指令拼贴的旅客令渲染串与其完成文本 |
| `[双指令] 拼贴生效文本：「…」` | `DateSessionManager.executeDualCommand` | 以「且」连接模板拼贴后的最终生效文本（进对话流前） |
| `[双指令/结算] 结算令：…（发起方=…）` | `DateSessionManager.settleDualCommand` | 双指令各令（player/partner）分别做双主体结算的入口 |
| `[单指令执行] …（发起方=…）` | `DateSessionManager.executeCommand` | 严格交替/回退的单指令执行入口（记录指令与发起方） |
| `[旅客判定] {旅客} 配合/拒绝了玩家的「{指令}」` | `playerExecuteCommand` | 旅客对该玩家指令的响应；拒绝附 `reasonName`（如 体位冲突/部位羞耻/口唇顾虑/攻受不符/精力低下） |
| `[旅客判定/计数] 拒绝计数 连续/累计` | `playerExecuteCommand`(拒绝分支) | 拒绝统计（对齐 `REFUSAL_THRESHOLD_COUNT`） |
| `[旅客指令] {旅客} 发起：{指令}（权重=…）` | `beginTravelerTurn` | 旅客自主发起选中的指令及**该候选的加权权重** |
| `[旅客指令] 偏好来源：词条=[…] 性格=[…] 职业=[…]` | `beginTravelerTurn` | 旅客指令偏好的**来源**（词条层 + 性格/职业占位层） |
| `[旅客指令] 偏好 postureWeights=… bodyWeights=…` | `beginTravelerTurn` | 偏好权重明细（体位/部位/动作系数） |
| `[旅客指令] 候选池=N 条，权重合计=…` | `beginTravelerTurn` | 加权候选池规模与总权重（供验证加权随机） |
| `[旅客指令] …无可派生指令（候选池为空）` | `beginTravelerTurn` | 候选池为空时的回退 |
| `[旅客指令/对偶] …配合体位：… → …` | `beginTravelerTurnDual` | 双指令路径下旅客对玩家体位令作「对偶体位」配合 |
| `[旅客指令/双] …发起：…（空间兼容过滤后=…）` | `beginTravelerTurnDual` | 双指令路径下旅客经空间兼容过滤后加权挑中的指令 |
| `[玩家判定] {玩家} 配合/拒绝了旅客的「{指令}」` | `acceptAsPlayer` / `refuseAsPlayer` | 玩家对旅客指令的响应；拒绝附带拒绝计数 |
| `[场景/玩家搭讪] {旅客} 收到邀约动作「…」：待判配合` | `GameRelax.confirmPlayerInvite` | 玩家在场景（酒吧）发起搭讪、所选预设动作 |
| `[场景判定] {旅客} 配合/拒绝了玩家的邀约：『…』` | `GameRelax.confirmPlayerInvite` | 旅客对场景搭讪的响应 + 场景提示文本（体力不支/接受） |
| `[场景/旅客反搭讪] {旅客} 主动发起：想「…」：『…』` | `GameRelax.maybeTravelerPickup` | 旅客场景内反搭讪：想做的动作与弹窗文本 |
| `[场景判定] {玩家} 配合/拒绝了{旅客}的反搭讪…` | `GameRelax.acceptPickup` / `refusePickup` | 玩家对旅客反搭讪的响应（配合进局 / 拒绝惩罚停留） |
| `[旅客自动化] 提前结束判定命中` | `shouldEarlyEnd` | 拒绝连续达阈值 + 概率命中，触发提前结束 |

### 3.1 验证一条完整链路（对照 IMPL §9）

按时间顺序，一场完整交互的数据流日志大致如下：

1. **场景→进局**（若走场景开场）：`[场景/玩家搭讪]` → `[场景判定] 配合`（或 `[场景/旅客反搭讪]` → `[场景判定] 配合/拒绝`）。
2. **局内双指令主路径**（一次点面板确认）：
   `[玩家操作] 面板选中…→ 玩家令` → `[旅客指令/对偶]`（体位）或 `[旅客指令/双]`（动作空间兼容）派出旅客令
   → `[文本检索] 玩家令文本` + `[文本检索] 旅客令文本` → `[文本产出] 玩家句·旅客句`
   → `[双指令] 玩家令/旅客令…` → `[双指令] 拼贴生效文本` → `[双指令/结算] 结算令（各令分别双主体结算）`。
3. **严格交替回退路径**：`[玩家指令]` → `[旅客判定] 配合` → `[旅客指令]`（含偏好来源/权重）→ `[玩家判定] 配合/拒绝`；每次指令同样经 `[文本检索]` 产出文本。
4. 持续拒绝：`[旅客判定/计数]` 累计增长 → 达阈值后 `[旅客自动化] 提前结束判定命中`。
5. 旅客反搭讪/场景进场走 `[场景/*]` 打权重与来源，便于核对偏好分层（词条>性格>职业）。

---

## 4. 关键事件日志（始终输出，不走门面）

| 标签前缀 | 触发点 | 含义 |
|---|---|---|
| `[DateSessionManager] 角色实例获取结果` | `create` | 约会对象解析成功/失败 |
| `[DateSession] 情欲专精升级！…` | `create` | 进局计数达阈值，玩家 `lustLevel` 升级 |
| `[DateSession] 坚持失败/成功` | `attemptPersistence` | [M3 占位] 坚持规则：拒绝被突破与否（`PERSISTENCE_*` 配置） |

> 若后续需关停这些事件日志，同样可迁入 `travelerTrace` 或其他门面，并在此表更新。
