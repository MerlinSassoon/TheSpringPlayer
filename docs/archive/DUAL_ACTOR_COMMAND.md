# 双主体双指令 · 拼贴方案（DUAL_ACTOR_COMMAND · 历史归档）

> ⚠️ **历史归档文档**：本文档记录「双主体双指令拼贴」从设计到 5 轮修正的完整演进流水账（含设计决策、谬误订正、落地记录）。**当前生效机制已收敛至
> [`../current/TRAVELER_AUTOMATION_IMPL.md`](../current/TRAVELER_AUTOMATION_IMPL.md) 的「双主体双指令拼贴」章节**，本文只作演进参考，不再更新。

> **归档时点状态**：双指令完整链路已按 §8–§19 落地（数据/文本/派生约束/持有/结算/生成/UI 回合接入均已实现），待真人编译/真机验证。
>
> **⚠️ 真机复盘修复**：据真机日志发现的四个问题（前台文本来源、主体代词口径、回合并弹窗、双指令合并句）已按 **§11/§12** 修复落地（状态＝✅ 已落地，待真人编译/真机验证）。实施后已更新 §11–§12 与 §9。
>
> **⚠️ 第二轮修正（当前准绳）**：§12 落地后功能测试暴露四点新问题（①延时泄漏进局内 ②局外带入未合并 ③同拍双生成 ④`{origin}`/`{target}` 已由工作负责人修改解决）。**§13 是当前唯一有效时序/修复方案**，并含前几轮谬误与正确结论记录（§13.1）。落地前请以 §13 为准，勿以 §11/§12 判读。**§13 四点已按 §14 落地（代码已改，状态＝✅ 待真人编译/真机验证）**。」
>
> **⚠️ 第三轮修正（本轮新增，未落地）**：§14 落地后功能性测试再曝两点——① 进局首回合缺少旅客「拒绝/接受 B」弹窗；② 双指令拼贴文本体位渲染两次（需体位唯一）。修复方案与谬误订正见 **§15**（状态＝方案待落地，未动代码）。落地前请以 §15 为准。
>
> **⚠️ 第四轮修正（本轮已落地）**：§15 落地后第四轮功能性测试再曝三点——① 玩家侧派生断连（带入令未设入 currentState，应 `爱抚胸肌到乳粒` 却独立 `爱抚乳粒`）；② 旅客候选池含突兀长延伸复合令（只需提单段）；③ `dual_reach` 双向约束未落实（只约束旅客、单向），已拍板**选项 A（对称 cross-actor）**，键名中性化 + 双侧查询 + 数据源收敛。修复方案与谬误勘清见 **§16**（状态＝✅ 已落地，待真人编译/真机验证）。
> **一句话**：把「旅客阶段 + 玩家阶段」从「严格交替、单主体单指令」演进为**局内一次双主体双指令拼贴**——两条各自独立的指令（分别约束/过滤/降级/算数值/产文本），以「且」关系拼贴为一条当前生效指令。
> 关联：指令派生状态机 [`../current/NUMERIC_SYSTEM.md`](../current/NUMERIC_SYSTEM.md) §2；文本系统 [`../current/TEXT_SYSTEM.md`](../current/TEXT_SYSTEM.md)；旅客自动化 [`../current/TRAVELER_AUTOMATION.md`](../current/TRAVELER_AUTOMATION.md) / [`../current/TRAVELER_AUTOMATION_IMPL.md`](../current/TRAVELER_AUTOMATION_IMPL.md)；部署路线 [`../current/PROJECT_STATUS.md`](../current/PROJECT_STATUS.md) §4.2。

---

## 0. 决策脉络（本方案从何而来）

初始讨论曾考虑「把双主体双动作合并成一条 `CommandState`（段加 `actor` 字段），再统一算数值/文本」。工作负责人否定了合并式，改为**拼贴式**，理由：既然两条单指令已各自独立，就各自算数值、各自产文本，无需合并再计算，改动面大幅降低。

+ 结论：**采用拼贴式（两条独立单指令 + 「且」连接）**，放弃段加 `actor`、放弃状态机产出单条双主体指令的方案。

---

## 1. 核心模型：两条单指令，各算各的，拼贴合并

```
[局内一条生效指令] = 玩家单指令 且 旅客单指令
   ├─ 玩家单指令：现有 CommandState（selections：亲吻/爱抚 + 部位 + 延伸）——沿用现有 CommandPanel 派生
   ├─ 旅客单指令：独立 CommandState——由 TravelerAutomationManager 生成器产出
   └─ 「且」：两条独立指令，彼此互不合并；各自受各自约束、各自降级、各自算数值、各自产文本
```

- 「且」与「并」**明确区分**：
  - **并**（`MARK='并'`）：同主体、同一条指令内的双段复合（亲吻并爱抚，现有 `composeDualTrack` 覆盖）。
  - **且**（本方案新增）：**两条不同主体的独立指令**并行发生的连接关系，如 `你亲吻脸颊 且 旅客爱抚胸肌`。
- 数值：`DateSessionManager` 分别对两条单指令做双主体结算（各自 `calculateLustValueFor/calculateEnergyValueFor/...`），**不合并**。
- 文本：两条单指令各自走现有 `organizeLanguage`，产出两句后以「且」连接模板（`configs/TextTemplates.ets` 新增 `AND_TRACK_TEMPLATES`，与现有 `DUAL_TRACK_TEMPLATES` 并列）拼接；主体代词注入见 §5。

---

## 2. 空间兼容表：双向约束 + 引擎前置拦截降级

### 2.1 数据结构（新增，放 `configs` 或并入 `reachability.json` 第二层）
```
my_action       ：我这一方在该指令中的动作（亲吻/爱抚）
my_part         ：我这一方接触的部位
traveler_kiss   ：对方（旅客）在此空间占用下可亲吻的身体部位集
traveler_stroke ：对方（旅客）在此空间占用下可爱抚的身体部位集
```
```jsonc
// reachability.json 增补（保留原单主体延伸表 actions 不动）
"dual_reach": {
  "亲吻": {
    "脸颊": { "traveler_kiss": ["额头","鼻梁","脖颈"], "traveler_stroke": ["手臂","胸肌"] },
    "……": {}
  },
  "爱抚": { "……": {} }
}
```

### 2.2 双向约束（已确认）
> 不只要约束游客，**双向约束旅客或玩家的候选过滤**；指令状态派生机**提前拦截不可达指令使其降级**。

- 玩家侧候选过滤也纳入本表：不仅旅客动作受空间兼容约束，玩家自己选的部位也受「与该体位/该空间占用」兼容与否过滤。
- 拦截与降级**统一前移**到指令状态派生机（`CommandSystem` / 新解析层），由引擎在派生入口先行判定，不做「事后报非法」。

### 2.3 让「一侧无动作可行」时的降级语义（已确认，占位）
> 当玩家的选择使旅客侧因空间兼容表而无动作可行时，**降级为「重复当前指令」**。

- 即旅客侧无可达部位 → 本回合旅客不产新动作，改为「重复当前玩家指令」（语义：无新动作，仅延续）。
- 「重复指令的文本要特意匹配」——**押后**（见 §9 待办），初版先落通用占位文本。

### 2.4 旧系统补丁 + 新系统规则更新（已确认）
> 旧系统补丁：玩家当前已选亲吻脸颊时，**无法再选亲吻脸颊**（原地重复拦截）。新系统更新时**仅放宽「原地连续重复」**，允许同一主体对同一部位连续重复动作。

- **旧系统现值**（`CommandSystem.deriveActionState` L602-606）：连续选同一部位且与停留点 `stay` 完全一致时 `return null`（原地不可派生）。另有 `candidateLegal`（L699-709）的 `used` 集合做"一个部位全指令只被动作一次"的**双段部位唯一**闸门。
- **新系统放宽范围（严格区分，务必分开理解）：**
  - ✅ **放宽「原地连续重复」**：仅改 `deriveActionState` 的 `optionParts === stay` 分支（L602-606），取消"连续选同一部位原地不可派生"的拦截——即"亲吻脸颊"后可再选"亲吻脸颊"。这是 §2.3「旅客侧无动作可行 → 降级为重复当前指令」用例的直接承载。
  - ⛔ **保留「双段 `used` 部位唯一」**：`candidateLegal` 的 used 闸门、以及辅助的 `segmentHasPart`/`segmentTargetOverlaps` **严格保留、不放宽**。即一条指令内（双段）同一个部位**仍只被动作一次**，不允许「亲吻脸颊 并 爱抚脸颊」这种同部位双段。
  - 语义厘清：放宽只作用于**同动作的连续重复**（原地重要点选），**不**作用于**同指令内不同段的部位重叠**。
- ⚠️ 该放宽是**派生约束 + 提前置灰**层面的规则（`deriveActionState` 原地拦截 + `CommandPanel` 置灰），**与覆盖率工具/文本库无关**（见 §9 澄清）；落地时回归 `gen_legal_commands.py` 派生计数与 `CommandPanel` 置灰，而非文本覆盖率。

---

## 3. 派生状态机：两条指令各自产出，非合并成一条

> 确认：**不由指令派生状态机产出双主体双动作指令**，而是分别产出当前格式指令，只是预先受新表（§2）约束过滤、降级，然后拼贴为当前生效指令。

- `CommandSystem` / `TameDataManager` 现有 `getCurrentCommand` / `canDerive` / `enumCommandCandidates` **不改结构**；只在其上叠加「空间兼容表前置过滤 + 降级」。
- 玩家侧：`CommandPanel` 照旧选（亲吻/爱抚 + 部位 + 延伸），派生时遇空间不可达 → 降级（§2.3/§2.4）。
- 旅客侧：`DateSessionManager.beginTravelerTurn` 原先生成器从 `enumCommandCandidates` 加权挑——**新方案下无需等玩家确认后再挑**，而是与玩家指令**同一拍**各自产出，拼贴为当前生效指令。
- 落点：新增解析/拼贴层应放 `managers`（架构铁律不变），把「两条单指令 → 生效指令（内含两单令）」作为会话层的一个持有结构（见 §4）。

### 3.1 联动派生规则：体位主动 / 被动成对（✅ 新增规则，工作负责人确认）
> **重要认知：玩家与旅客的指令并非完全独立的关系。** 拼贴式「各算各」不代表两令完全解耦——**体位存在主动/被动联动**。

- 当玩家选择「传教士位（主动）」指令、且旅客选择**配合**时，**旅客侧执行的恰是「传教士位（被动）」指令**（配合=站到被动位接应）。
- 规则：主动 ⇄ 被动**成对生成**（传教士位「主动」↔「被动」……），配合侧自动取**相反的体位标记**。
- 影响：
  - **派生**：配合侧体位不是自由挑选，而是由发起侧体位推导的「对偶体位」（发散侧动作/部位仍各自约束）。
  - **数值**（§5.1）：主动位 vs 被动位决定 `resolveLustBody/resolveEnergyOrgan` 的鸡巴/后穴分配（见 `NUMERIC_SYSTEM.md` §5），配合侧按对偶体位结算，避免把主动/被动器官算反。

---

## 4. 局内一次双指令的构成与时机

> 确认：**局外主体选出单段指令后，局内的全部指令（除非拒绝打断）都自然翻成双段**，即自动补上配合者的动作。

- **第一段主体取决于局外谁发起搭讪**（确认）：
  - 玩家发起：局外首条 = 单段「玩家亲吻脸颊」；进局内 → 「玩家亲吻脸颊 **且** 旅客爱抚胸肌」。
  - 旅客发起（反搭讪）：局外首条 = 单段「旅客亲吻脸颊」；进局内 → 「旅客亲吻脸颊 **且** 玩家爱抚胸肌」。
- **除非拒绝打断**：玩家/旅客某一方明确「拒绝」（现有 `refuseAsPlayer` / `resolveTravelerResponse` 拒绝分支）时，该回合不产生双指令拼贴，走拒绝流程（文本先占位，§6）。
- 这条双指令是**会话层的持有结构**，不再是单一 `CommandState`：建议在 `DateSessionManager` 维护 `currentDual: { playerCmd: CommandState, travelerCmd: CommandState }`（或一个轻量 `DualCommand` 容器），`executeCommand` 对两令分别结算，`organizeLanguage` 对两令分别产文本后「且」拼。

---

## 5. 数值与文案的「各算各」原则

### 5.1 数值（确认：两条单指令各自算数值）
- `playerCmd` → 玩家主体对 `partner` 的结算路径（玩家是发起方、partner 是被作用方）。
- `travelerCmd` → 旅客主体对「玩家/对方」的结算路径。
- **注意**：现有 `executeCommand(state)` 的语义是「一条指令同时算 partner + player 两个 `LustProfile`」。双指令拼贴后，**每条单指令自身的 `resolveLustBody/resolveEnergyOrgan` 方向主体随之反转**（发起方 vs 被作用方）。落地时需把「主体」与「作用方向」显式化，避免把旅客动作的欢愉误算给 player。

### 5.2 文案主体代词（✅ 已落地，工作负责人已自行替换文本库）
> 主语用**对象名**；旅客性别**固定为「他」**。文本库**已由工作负责人自行替换**为主语占位符。

**已确认 / 已执行：**
- 文本库中**「我」仅 7 处**：先统一归一为「你」（发起者视角），再按语义划分为 `{origin}`（发起者）/ `{target}`（接收者）。
- **一组文本内主语语义互斥**：`{origin}` = 指令**发起者**，`{target}` = 指令**接收者**；「你」在正文中已按语义替换为发起者 `{origin}`，「他」/接收者已替换为 `{target}`，**两者互斥、不会混乱**（一段文本里 origin 与 target 角色不重叠）。

**替换规则（结合确认的选择）：**
- 占位符作用粒度 = **整条指令串内成立**（一条指令的文本可能含体位句 + 多段，所有部分统一按同一套占位符处理）。
- 组合文本完成后替换：**仅第一个出现的 `{target}` 替换为旅客名；其余出现的 `{target}` 替换为「他」**（`{origin}` 替换为玩家/我）。

**原始核查记录（供追溯）：** `scenarios_interaction.json` 原含约 **944 处「你」、152 处「他」、「我」7 处**，且「你」除句首主语外还大量嵌句中（`你的双腿` / `压在你身上` / `在你唇下`）。因「你」既有发起者语义也能作被作用/归属，工作负责人已按「发起者 → `{origin}`、接收者 → `{target}`」逐语义替换而非全库机械替换。

### 5.3 「且」连接模板（新增，放 `configs/TextTemplates.ets`）
```ts
// 与 DUAL_TRACK_TEMPLATES 并列；{a}/{b} 为两条单指令各自产出的句子
export const AND_TRACK_TEMPLATES: string[] = [
  '{a}，与此同时{b}',
  '{a}；{b}',
  '{a}，{b}',
]
```

### 5.4 部位唯一性（确认：本方案下不成问题）
> 因为两条指令是**各自产出、再机械拼接**，两边各自生效约束、互不干扰。同一部位可同现（如「玩家亲吻脸颊」+「旅客爱抚脸颊」）。

- 每条单指令仍保留其自身的部位不重复约束（各自内部）；跨条不做部位唯一合并。与 §2.4 协同：**同主体同部位的「连续重复」**由 §2.4 放宽承托（仅原地，连续选同一部位）；**双段部位唯一**（`candidateLegal` 的 used 闸门）**仍严格保留**——同指令不同段不被同一部位重复触及。

---

## 6. 占位处理（确认：先占位，避免过度思考）

| 项 | 处理 |
|---|---|
| **射精** | 先占位（沿用现状或通用句），不设计专门双指令射精文本。 |
| **拔出** | 先占位，同上。 |
| **拒绝文本** | 先占位（现有「失去兴致」等通用占位或新增通用拒绝对话），不做精细演绎。 |

---

## 7. 界面文本刷新（第 4 点，链路确认）

- 现状缺口：旅客动作被配合/拒绝后，`acceptTraveler`/`refuseTraveler` 只 `applySnapshot(snap)` 刷数值条，**未把旅客动作演绎文本写进 `textParagraph`/`textList` 对话流**（对比玩家指令经 `CommandPanel.onConfirm` 入列）。
- 补法（放对层级）：
  1. 文本生成在 `DateSessionManager`（managers 层）产出（如 `acceptMessage()/refuseMessage()`，或复用 `polishResponse`）。
  2. `DateSessionSnapshot` 增补 `lastActionText?: string`，`GameMain.applySnapshot` 统一刷新——与数值条同入口，符合现有「一次调、拿快照、刷 @State」。
  3. 拒绝侧同样补一条衔接文本（既有 `playerExecuteCommand` 拒绝分支也未产文本）。
  4. 射精/拔出结果文本先占位（§6）。
- 采用「snapshot 事件驱动」，无需新增事件总线；`@State` 已被页面持有。

---

## 8. 涉及文件（估算改造面）

| 文件 | 改动 |
|---|---|
| `configs/TextTemplates.ets` | ✅ **已落地** `AND_TRACK_TEMPLATES`（§5.3） |
| `configs/GameConfig.ets` / 新 `configs/DualReach.ets` | ✅ **已落地** 新增 `configs/DualReach.ets`（`DualReachTable`/`DualReachNode` 类型 + `DEFAULT_DUAL_REACH` 初始占位表，§2.1）+ 导出纯函数 `dualReachableParts`/`canDualReach`（§2.2 前置查询）+ `oppositePosture`（§3.1 对偶体位） |
| `managers/CommandSystem.ets` | ✅ **已落地** 主体代词注入 `injectSubjects`（§5.2）；✅ 重复指令约束放宽（§2.4）；✅ `resolveLustBody`/`resolveEnergyOrgan` + `calculateLustValueFor`/`calculateEnergyValueFor`/`ejacStaminaCostFor` 增 `initiator`（§5.1 显式化）；✅ 抽出 `organizeParagraph(state)`/新增 `renderParagraphFor`（§4/§5.2 任意状态文本） |
| `managers/DateSessionManager.ets` | ✅ **已落地（增量）** 双指令持有结构 `currentDual` + `DualCommand`/`DualCommandText` + `getCurrentDual`/`setCurrentDual`/`clearCurrentDual` + `composeDualText`（§4/§5.3）；✅ `executeCommand` 增 `initiator`、新增 `executeDualCommand`/`settleDualCommand`（§4/§5.1）；✅ `DateSessionSnapshot` 增 `lastActionText?`/`dualText?` + `getSnapshot` 携带（§7）；✅ 空间兼容前置过滤生成器 `beginTravelerTurnDual` + `isValidPosture`（§2.2/§2.3/§3.1）；拒绝/射精占位（§6） |
| `managers/TravelerAutomationManager.ets` | 旅客单指令生成器与空间兼容交互（§3） ⏳ 后续轮次 |
| `configs/TextTemplates.ets` 主体注入 | ✅ **已落地** `CommandSystem.injectSubjects`（§5.2，见下） |
| `pages/GameMain.ets` | ✅ **已落地** `handleOrganizeLanguage` 透传玩家名作 `{origin}`（§5.2）；✅ `applySnapshot` 于快照携带 `dualText`/`lastActionText` 时统一入对话流（§7）；✅ `handleCommandExecute` 改为双指令回合驱动（`beginTravelerTurnDual` + `executeDualCommand`，§4 阶段 B） |
| `entry/src/main/resources/rawfile/reachability.json` | ✅ **已落地** 增补 `dual_reach`（§2.1，与 `DEFAULT_DUAL_REACH` 同步） |
| `entry/src/main/resources/rawfile/scenarios_interaction.json` | 主体占位改造 **✅ 已由工作负责人自行完成**（`{origin}`/`{target}`，见 §5.2） |

> 落地顺序：本方案按「数据/配置地基 → 派生约束 → 双指令持有/结算 → UI 回合接入」分轮次推进，
> 每轮保证「小步、可构建、行为可控」（见 §0 演进铁律）。当前已交付双指令完整链路：地基 + 主体注入 + 重复约束放宽 + 双指令持有/结算/生成 + UI 回合驱动（上表标注 ✅）。待办收敛为真机验证。

### §5.2 主体代词注入（本轮落地说明）
- `CommandSystem.organizeLanguage` 增 `originName?: string` 第三参，组合文本完成后统一经 `injectSubjects` 注入。
- `injectSubjects(text, originName, targetName)` 规则：`{origin}` → 发起者名（缺省"我"）；`{target}` → 首现替换为接收者名、其余替换为「他」。
- 调用链透传：`CommandPanel(onOrganizeLanguage)` → `GameMain.handleOrganizeLanguage`（注入 `playerRef.name` 为 origin）→ `TameDataManager.organizeLanguage` → `CommandSystem.organizeLanguage`。
- 行为对齐：过去 `{target}` 全量替换为对象名；现收敛为「首现名 + 其余他」。旅客性别固定「他」。

---

## 9. 待办与押后项

**落地进度（分轮次推进，逐条勾除）：**
- [x] **地基（数据/配置）**：新增 `configs/DualReach.ets`（类型 + `DEFAULT_DUAL_REACH` 初始占位表，§2.1）+ `reachability.json` 增补 `dual_reach`（§2.1，两处数据同步一致）。
- [x] **连接模板**：`configs/TextTemplates.ets` 新增 `AND_TRACK_TEMPLATES`（§5.3）。
- [x] **主体代词注入（§5.2）**：`CommandSystem.injectSubjects` + `organizeLanguage` 增 `originName` + 调用链透传（见 §8 说明）。
- [x] **重复指令约束放宽（§2.4）**：`CommandSystem.deriveActionState` 放宽 `optionParts === stay` 原地拦截——同动作同部位「原地连续重复」改为重置为单段「亲吻/爱抚X」（作为 §2.3「旅客侧无动作→重复当前指令」的承载）。⚠️ 严格保留 `candidateLegal` 的 `used` 双段部位唯一闸门与本分支只产单段，不放宽 `segmentHasPart`/`segmentTargetOverlaps`。该放宽为派生约束/置灰层，**与 `gen_legal_commands.py` 派生计数无关**（脚本按平铺状态枚举，本分支仅影响连续派生状态机），亦非文本覆盖率回归。
- [x] **空间兼容查询（§2.2 前置纯函数）**：`DualReach.ets` 新增导出纯函数 `dualReachableParts` / `canDualReach`——给定「我方动作+部位 + 对方动作」取对方可达部位集 / 判空间可达。已用 Node 对照 `reachability.json dual_reach` 验证（亲吻脸颊 → 对方可爱抚 手臂/胸肌；缺表条目返回空数组）。
- [x] **双指令持有结构 + 拼贴文本（§4/§5.3 增量）**：`DateSessionManager` 新增 `DualCommand` / `DualCommandText` 类型、`currentDual` 持有结构与 `getCurrentDual`/`setCurrentDual`/`clearCurrentDual` 访问器，以及 `composeDualText(playerText, travelerText)` 拼贴纯函数（取 `AND_TRACK_TEMPLATES` 随机一条「且」连接；单句为空时退化为另一句）。本轮为**增量落地**：仅提供结构与工具，**未替换**现有严格交替回合流的执行路径（§4 阶段 B 再接入 `executeCommand`/`beginTravelerTurn`）。
- [x] **主体与作用方向显式化（§5.1）**：`CommandSystem` 的 `resolveLustBody`/`resolveEnergyOrgan` 改用统一式 `organ = ((target===initiator)===active) ? 鸡巴 : 后穴`，新增可选参 `initiator: CalcTarget='player'`；`calculateLustValueFor`/`calculateEnergyValueFor`/`ejacStaminaCostFor`（及 `TameDataManager` 对应包装）增加 `initiator` 透传。默认 'player' 保持现有玩家发起语义零变化；旅客发起单指令传 'partner' 使器官分配翻转（主动位鸡巴归发起方）。已用 Node 对照主/被动位验证八组分配正确。
- [x] **体位主动/被动对偶（§3.1）**：`DualReach.ets` 新增 `oppositePosture(posture)` 纯函数——给定「传教士位（主动）」返回「传教士位（被动）」等对偶体位。已用 Node 对照 `option_parts.json` 全部 10 个体位变体验证对偶存在且幂等（involutive）。
- [x] **双指令拼贴执行 + 快照衔接文本（§4/§5.1/§7 增量）**：`DateSessionManager` 新增 `executeDualCommand(playerCmd, travelerCmd, playerText, travelerText)` 双指令拼贴执行路径——各令按 `initiator`（playerCmd='player'、travelerCmd='partner'）分算双主体欢愉/精力，物理动作（cool/体位体力）只结算一次（设计决策，见 §9），`composeDualText` 产拼贴文本；`executeCommand` 增可选 `initiator`；`DateSessionSnapshot` 增 `lastActionText?`/`dualText?`，`getSnapshot` 经 `pendingActionText`/`pendingDualText` 携带；`GameMain.applySnapshot` 于快照携带文本时统一入对话流（§7）。**additive**：不替换现有严格交替回合流，`executeDualCommand` 待 UI 接入调用。
- [x] **空间兼容前置过滤生成器（§2.2/§2.3/§3.1 引擎）**：`DateSessionManager` 新增 `beginTravelerTurnDual(playerCmd)` 旅客单指令生成器——玩家体位指令→取 `oppositePosture` 对偶体位（§3.1）；玩家动作段→用 `dualReachableParts` 对旅客候选做空间兼容前置过滤（§2.2），无可达候选时降级为「重复当前指令」复用玩家指令形态（§2.3）。已用 Node 对照真实 `dual_reach` 验证过滤（亲吻脸颊→旅客可吻 额头/鼻梁/脖颈、可爱抚 手臂/胸肌，嘴唇/胸肌被吻阻挡）。**additive**：`beginTravelerTurn` 保持不变，UI 回合驱动（阶段 B）用本方法替代。
- [x] **任意状态文本渲染（§4/§5.2 引擎补齐；§11 视角签名）**：`CommandSystem` 抽出 `organizeParagraph(state)`（按给定 CommandState 产句，不 mutate currentState）并新增 `renderParagraphFor(state, originValue, targetValue?)` 主体注入完成句（§11 口径 A 视角签名）；`TameDataManager` 透传。使双指令拼贴能渲染旅客令（非当前态）完成句。
- [x] **接入回合流（§4 阶段 B + §11 问题③ 修正）**：`GameMain.handleCommandExecute` 双指令回合驱动——玩家令（面板派生）「且」旅客令（`beginTravelerTurnDual`，无可派生回退为重复玩家令）→ `renderParagraphFor` 渲染两令完成句（口径 A）→ `executeDualCommand` 双结算 → 拼贴文本经快照 `dualText` 入对话流。**§11 修正**：合并展示后经 `setTurnOwnerForRound('traveler')` 翻回合 → `refreshTurnState` 触发 `beginTravelerTurn` 弹窗（严格交替；旅客回合配合/拒绝）。玩家回合合并句直接展示（非先展示玩家句）。现有单指令 `playerExecuteCommand` 路径保留供拒绝/降级场景回退。
- [ ] **真机验证（交真人）**：编译 + DevEco 真机抽查双指令驱动回合（玩家/旅客双令拼贴、空间兼容降级、对偶体位、文本入对话流、§11 四问题修复、存读档回归）。验收清单见 §12.4。
- [x] **第四轮问题① 带入令写入 currentState（§16.2）**：`CommandSystem` 新增 `setCurrentCommand(state)` + `TameDataManager` 透传；`DateSessionManager.stageSceneActionX` 把带入令 X 写入 `currentState`——使玩家面板派生与旅客候选派生的状态机基准从 X 延续，修复「爱抚胸肌」进局后选「乳粒」被独立派生为「爱抚乳粒」而非连贯延伸「爱抚胸肌到乳粒」的断连（落地记录见 §16.6）。
- [x] **第四轮问题② 旅客候选池只提单段（§16.3）**：`DateSessionManager.beginTravelerTurnDual` 过滤循环丢弃空段或带动作延伸（`segments[0].end !== ''`）的候选，旅客只提单段动作（如「亲吻嘴唇」/「爱抚乳粒」），延伸交后续回合状态机自然累进（落地记录见 §16.6）。
- [x] **第四轮问题③ `dual_reach` 双向约束（选项 A，§16.4）**：键名 `traveler_*` → `peer_*`（`DualReachNode`/`node()`/`dualReachableParts`）；**玩家侧也接入**——`DateSessionManager.isPlayerCandidateSpatiallyAllowed`（`GameMain.handleCanDerive` 置灰）+ `applyPlayerDualReach`（执行路径降级）；**数据源收敛**——删除从未加载的 `reachability.json.dual_reach` 死数据，以代码 `DEFAULT_DUAL_REACH` 为唯一真源（落地记录见 §16.6）。

**押后（工作负责人明确 record、非本次落地）：**
- [x] §2.3 / §2.4 重复指令**文本的特意匹配**（旅客侧无动作时降级为「重复当前指令」，该「重复」的文本需特意匹配——押后）。
- [x] §6 射精 / 拔出 / 拒绝的精细文本（拒绝侧已落通用占位句「你轻轻推开了{旅客名}…」，§11 问题③；射精/拔出仍占位）。

**已解决 / 澄清（工作负责人已确认）：**
- **文本库主体占位改造**：✅ 已解决。仅 7 个「我」，已手动替换为「你」；一组文本中「你/`{origin}`」只代表指令**发起者**，「他/`{target}`」只代表指令**接收者**，两者互斥、无混乱。已自行替换：发起者 → `{origin}`，接收者 → `{target}`；**仅文本中第一次出现的 `{target}` 替换为旅客名**。替换规则见 §5.2。
- **重复指令约束放宽**：✅ 澄清。放宽**与覆盖率工具无关**——这是**指令派生的约束规则**，并通过**提前置灰**的方式约束（`deriveActionState` 原地/重叠返回 `null` 的拦截属派生与置灰层，非文本生成/覆盖率层）。需作为派生约束 + 置灰机制理解，而非计入文本覆盖率回归。
- **双指令体位体力/冷却（§5.1 数值决策）**：✅ 已定（本轮落地口径）。双指令拼贴作为「一次物理动作」，`executeDualCommand` 中 cool 递减与体位扣体力**只结算一次**（以玩家主令为准），避免双扣；两令欢愉/精力各自结算。数值口径待真机验证后可按需调。

---

## 10. 相关文档
- 指令派生状态机：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2
- 文本系统 / 文本库结构化：[`TEXT_SYSTEM.md`](TEXT_SYSTEM.md) §2/§4/§5
- 旅客自动化设计与硬化：[`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md)（回合/配合拒绝冻结点）· [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md)
- 分层依赖铁律：[`ARCHITECTURE.md`](ARCHITECTURE.md) §0
- 进度与占位 → 落地后登记移除：[`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4.2

---

## 11. 真机验收复盘：四问题 + 修复方案

> **状态：`✅ 已落地（待真人编译/真机验证）`**。四问题（① 单一文本来源 / ② 口径A主体 / ③ 回退严格交替+弹窗 / ④ 合并成一句）已按 §11.3 方案 + 用户补充分支实施（见 §12），待 DevEco 编译 + 真机抽查。实施后已并 §9/§12 勾除并更新本表状态。
>
> **背景**：真机日志显示双指令链路已跑通数值与文本产出，但前台展示与机械/语义存在四个问题。工作负责人已拍板两条口径：**口径 A（主体代词：玩家视角恒为「你」）**、**回合表现：保留拒绝/配合弹窗，旅客配合后才合并双指令文本**。

### 11.1 四个问题与根因

| # | 现象 | 根因 |
|---|---|---|
| ① | 拼贴生效文本**已生成**，前台却显示整串精写 | `CommandPanel.onConfirmCommand()`（L37-44）在 `onExecuteCommand`（已经 `applySnapshot` 入拼贴文本）之后，又 `onOrganizeLanguage` 返回**整串精写**并经 `onConfirm` → `GameMain.onConfirm`（L415-426）**覆写 `textParagraph`**。一次确认**双通道写文本**，后者胜出 → 前台只见整串精写（日志里整串精写每次确认出现两次，即双调用实锤）。 |
| ② | 正文中 `{origin}` 应全替换为「你」、首个 `{target}` 替换为旅客名、其余「他」，现却填入玩家名 | `CommandSystem.injectSubjects`（L942-957）当前把 `{origin}` 填成**发起者名**（`renderParagraphFor(playerCmd, 旅客名, 玩家名)` 的 `originName=玩家名`）→ 产出「竹青亲吻陆厉…」而非「你亲吻陆厉…」。且旅客令的 `{origin}` 应为「陆厉」、`{target}` 应为「你」——**`{origin}`/`{target}` 的具体值须由"这一令的发声方/接收方"决定**，非全局永远「你/他会」。 |
| ③ | 第一个旅客指令弹窗后，后续不再有「拒绝/配合」弹窗 | **设计的必然结果**：双指令链路 `handleCommandExecute` 调 `executeDualCommand` 后 `refreshTurnState`，而 `executeDualCommand` **从不把 `turnOwner` 翻成 `traveler`**，回合恒归玩家（§9 明言「回合归玩家（无严格交替）」）。局外那次弹窗走的是场景路径（`tryApplySceneAction`/`setTravelerPending`），与局内回合无关。 |
| ④ | 双指令文本应**合并成一句**，而非两段机械「且」拼贴（且主体视角统一） | `composeDualText` 用 `AND_TRACK_TEMPLATES`（「{a}，与此同时{b}」等）把两段**各自注入完**的整句机械拼接 → 主语视角不统一（玩家句说玩家名、旅客句说旅客名）、割裂。 |

### 11.2 已拍板的设计口径

1. **主体代词（口径 A）**：玩家视角恒为「你」；`{origin}` → 你 / `{target}` → 旅客名（首现）其余「他」适用于**玩家令**；**旅客令** `{origin}` → 旅客名、`{target}` → 你。全局替换（含单指令预览）。
2. **回合并表现**：保留「旅客发起 → 拒绝/配合」弹窗；**旅客配合后**才把「玩家上一条已确认令文本」与「旅客这条配令文本」合并成一句连贯文本（统一视角 + 连接词）。

### 11.3 修复方案（按问题分组）· 已按此实施（✓）

**问题① 单一文本来源（消灭双通道写文本） ✓ 已实施（§12.1）**
- `确定` 按钮只负责「触发执行 + 进回合」，**不再并行 `onOrganizeLanguage` 返回整串精写**。
- 正文统一由会话层产出并经 `applySnapshot` 入对话流（配合/拒绝/拼接）。
- 删除 `onConfirmCommand` 里 `onOrganizeLanguage`→`onConfirm` 的兜底写文本。
- 射精小说导出改由快照事件 `ejacTriggered` 驱动（原挂在 onConfirm 双通道上）。

**问题② `{origin}`→你 / `{target}`→旅客名·其余他（口径 A，全局替换） ✓ 已实施（§12.1）**
- 改 `CommandSystem.injectSubjects`：`{origin}` → **「你」**（发声主动者第二人称），`{target}` → 首现 `targetValue`、其余「他」。
- 关键：`{origin}`/`{target}` 具体值由**这一令的发声方/接收方**决定，非全局固定。
- 落点：`renderParagraphFor(state, originValue, targetValue)` 增加视角参数；玩家令传 `(你, 陆厉)`、旅客令传 `(陆厉, 你)`。
- 副作用：玩家独立确认预览也会变「你…」，属口径 A 全局替换，已告知用户。

**问题③ 恢复每回合弹窗（回合引擎回退严格交替 + 配合后合并） ✓ 已实施（§12.1）**
- 回合引擎回退到**严格交替**：玩家确认 → turn→traveler → `beginTravelerTurn` 挑动作 → 弹窗 → 配合/拒绝。
- `handleCommandExecute` 保留玩家回合双指令合并（`beginTravelerTurnDual`+`executeDualCommand` 产合并句），`executeDualCommand` 后经新 `DateSessionManager.setTurnOwnerForRound('traveler')` 翻回合触发弹窗（§11.3 原文「移除静默拼贴作为 UI 主路径」经用户澄清修正：玩家回合的「旅客后台配合 + 合并展示」保留，仅取其「翻回合→弹窗」）。
- 数值结算走既有严格交替路径（`acceptAsPlayer`，旅客回合配合→executeCommand 复账）。

**问题④ 合并成一句（统一视角 + 「同时」连接） ✓ 已实施（§12.1）**
- 配合那一刻把「玩家上一条已确认令文本（你…陆厉…）」+「旅客配令文本（陆厉…你…）」以连接词（复用/新增模板，如「…，同时…」）合并成一句，一次性入对话流。
- 数值照旧各自/分步结算，不合并。
- 期望输出对齐示例（口径 A）：`你亲吻陆厉的脸颊，嘴唇陷进柔软的肌肤，他耳根泛红，同时陆厉轻吻你的额头，嘴唇贴住温热的皮肤，你睫毛轻颤。`（示例省略了「他耳根泛红」子句，成品按库文本含该子句，属正常差异）。

### 11.4 待确认小点（用户答复已记录，实施据此）

1. 玩家确认指令、旅客弹窗出现前的瞬间：正文**先展示玩家自己的那句**，配合后并入旅客句成合并句刷新？（建议：是）
   - **用户答复**：不打散。明确流程为——局外主动方发起单主体指令（局外，无文本）→ 进局内被动方生成指令、主动方配合 → 得「主动方令 且 被动方令」合并句直接展示；进局内主动方再生成、被动方再配合 → 仍直展合并句。玩家令回合由旅客「后台选择配合」合并展示，随后旅客发起回合弹窗、玩家配合再合并展示。 → **本文档 §12 按此实现**。
2. ③=B 下**拒绝**那侧也应产一条拒绝衔接文本（当前 `refuseAsPlayer` 无文本），对吗？（建议：是）
   - **用户答复**：先占位。 → 已落通用占位句（§6）。

### 11.5 涉及文件（预计改造面）· 全部已改

| 文件 | 改动 |
|---|---|
| `managers/CommandSystem.ets` | ✅ `injectSubjects` 改「`{origin}`→视角参数（缺省你）」；`renderParagraphFor` 增 `originValue/targetValue` 视角签名 |
| `managers/DateSessionManager.ets` | ✅ 配合时产出合并句；拒绝侧补占位衔接文本；新增 `setTurnOwnerForRound` 回合翻转 |
| `pages/GameMain.ets` | ✅ `handleCommandExecute` 玩家令合并展示 + 翻 turn→traveler；`onConfirm` 文本来源单一化（仅承载初始预览）；射精导出移 applySnapshot |
| `components/.../CommandPanel.ets` | ✅ `onConfirmCommand` 去掉 `onOrganizeLanguage`→`onConfirm` 兜底写文本（只触发执行） |
| `configs/TextTemplates.ets` | ✅ `AND_TRACK_TEMPLATES` 收紧合并连接词（含「…，同时…」） |
| `managers/TameDataManager.ets` | ✅ `renderParagraphFor` 包装同步视角签名为 `(originValue, targetValue)` |

> 实施遵循「小步、可构建、行为可控」。落地清单与逐条勾除见 §12；完成后已同步 `PROJECT_STATUS.md` §1.2/§4.2 登记（见 §12.3）。

---

## 12. §11 修复落地记录（阶段 A：四问题按口径 + 用户澄清实施）

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。按 §11.3 + §11.4 用户答复实施，符合「小步、可构建、行为可控」。真机验收清单见 §12.4。

### 12.1 逐条勾除（代码已改）

- [x] **问题① 单一文本来源**：
  - `components/gameMainComponents/CommandPanel.ets`：`onConfirmCommand() → void`；删除 `onOrganizeLanguage`→`onConfirm` 兜底写文本；`onRegisterConfirm` 处理器只调 `onConfirmCommand()`。
  - `pages/GameMain.ets`：`onConfirm` 回调仅承载「初始预览」文本（`CommandPanel.initialize`），删射精特判。
  - 射精小说导出移入 `GameMain.applySnapshot`（`s.ejacTriggered` 时 `NovelExporter.writeTxt`），保持行为不丢。
- [x] **问题② 口径 A 主体**：
  - `managers/CommandSystem.ets`：`injectSubjects` `{origin}` 注入 `originValue`（缺省「你」；原缺省「我」）、`{target}` 首现 `targetValue`（缺省「他」、其余「他」）；`renderParagraphFor(state, originValue, targetValue)` 视角签名。
  - `managers/TameDataManager.ets`：`renderParagraphFor` 包装同步签名。
  - `pages/GameMain.ets`：`handleCommandExecute` 玩家令传 `('你', partnerName)`、旅客令传 `(partnerName, '你')`；`handleOrganizeLanguage` 玩家预览传 `origin='你'`。
- [x] **问题③ 每回合弹窗（严格交替 + 玩家回合后台配合合并）**：
  - `managers/DateSessionManager.ets`：新增 `setTurnOwnerForRound(owner: TurnOwner)`（玩家回合合并处置后显式翻 `traveler`）。
  - `pages/GameMain.ets`：`handleCommandExecute` 玩家令+旅客后台配合 `beginTravelerTurnDual` → `executeDualCommand`（合并句经快照入对话流）→ `setTurnOwnerForRound('traveler')` → `refreshTurnState()` 触发 `beginTravelerTurn` 弹窗。
  - 玩家回合合并句不再「静默永不弹窗」；旅客回合弹窗复用既有 `acceptTraveler`/`refuseTraveler` 路径。
- [x] **问题④ 合并成一句 + 衔接文本**：
  - `configs/TextTemplates.ets`：`AND_TRACK_TEMPLATES` 收紧合并连接词（含「…，同时…」等）。
  - `managers/DateSessionManager.ets`：`acceptAsPlayer` 配合后渲染旅客令完成句入 `lastActionText`（口径 A：origin=旅客名、target=你）；`refuseAsPlayer` 拒绝侧补占位衔接句（§11.4 答复①「先占位」→`你轻轻推开了{旅客名}，暂时失去兴致。`）。

### 12.2 关键改动文件清单

| 文件 | 改动要点 |
|---|---|
| `configs/TextTemplates.ets` | 合并连接词模板 |
| `managers/CommandSystem.ets` | `injectSubjects`/`renderParagraphFor` 视角参数（口径 A） |
| `managers/TameDataManager.ets` | `renderParagraphFor` 签名透传 |
| `managers/DateSessionManager.ets` | `acceptAsPlayer`/`refuseAsPlayer` 衔接文本；`setTurnOwnerForRound` |
| `components/gameMainComponents/CommandPanel.ets` | `onConfirmCommand` 去重写文本 |
| `pages/GameMain.ets` | `onConfirm` 来源单一化；`handleCommandExecute` 翻回合；射精导出移 applySnapshot |

### 12.3 文档同步

- `docs/current/PROJECT_STATUS.md`：§1.2 / §4.2 已登记「旅客自动化：双指令四问题修复（§11）已落地（待真机验证）」与进度。

### 12.4 真机验收清单（待真人，依据 §11.3/§11.4 断言）

1. DevEco/hvigor 编译通过（无新违反 `ARCHITECTURE.md` §0 import）。
2. 玩家回合：「选择指令并确定」→ 旅客后台配合 → 一次确认**仅在正文入一句合并句**（无「整串精写重复出现两次」的双通道）。
3. 视角校验（口径 A）：玩家令正文以「你…」发起、旅客呼应「他」；旅客令正文以旅客名发起、玩家为「你」。
4. 回合循环：玩家令合并展示 → 旅客发起弹窗 → 配合/拒绝；配合后再展示合并句、拒绝后展示占位拒绝句（不计数打散）。
5. 射精小说导出仍触发（`applySnapshot` 事件驱动）；存读档回归。

---

## 13. §12 落地后真机复盘（功能性测试）· 第二轮修正

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。§12 落地后功能测试暴露的四点新问题已按 §13 修正（问题①延时泄漏、问题②局外带入未合并、问题③同拍双生成；问题④`{origin}`/`{target}` 已由工作负责人修改解决）。实施与勾除见 **§14**，真机验收清单见 §14.4。
>
> **背景**：§12 按初版口径落地后，真机功能性测试发现四点问题。其中**第 4 点已在讨论中确认由工作负责人修改 `{origin}`/`{target}` 规则解决（口径 A 已生效）**；第 1/2/3 点根因见 §13.2，修正见 §13.3。
>
> **重要**：以下 §13.1「前几轮谬误与正确结论」是本轮讨论的**记忆锚点**，务必先读，避免把已被纠正的理解再当现状。

### 13.1 前几轮讨论的谬误与正确结论（记忆锚点）

> 这一节记录讨论过程中被纠正/推翻的认知，防止后续重复踩坑。

| # | 曾经的（错误）理解 | 被纠正后的正确结论 | 依据 |
|---|---|---|---|
| M1 | 「双指令合并成一句」＝两张独立注入完的整句用「且/同时」**字符串机械拼接** | **否**。合并发生在"一对已定**单指令（CommandState）**之间"，各自经 `renderParagraphFor`（口径 A：`{origin}`→你/target→旅客名 或反）渲染后**拼接**；但**指令派生**（A 如何从 X 派生、体位对偶 `oppositePosture`、空间兼容过滤 `dualReachableParts`、降级 `deriveCandidate`）全在**指令状态机**层面完成，**不是堆文本** | §13.4，与你「遵循当前已落地指令派生状态机」的澄清 |
| M2 | 「旅客令的 `{origin}` 永远填玩家名、`{target}` 永远旅客名」 | **否**。`{origin}`/`{target}` 的具体值由**这一令的发声方/接收方**决定：玩家令 `origin=你、target=旅客名`；旅客令 `origin=旅客名、target=你` | 口径 A，已被你修改 `injectSubjects` 生效 |
| M3 | 双指令回合是「严格交替：玩家单令→旅客单令→各自独立落文本」 | **否**。正确是**累积式双指令对**：`X`（上一对玩家单令）→ 玩家提新令 `A` → 旅客判定配合后展示 `X+A` → 旅客后台生成 `B` → 玩家配合后 `XA+B` → 下一回合 `X=XAB`。玩家恒为面板发起方 | §13.4，你的权威时序 |
| M4 | 「选中玩家指令 A 那一拍就应立刻合并 `A+B` 并结算」（等价 §12 现状） | **否**，这是**噪音**。选中 A 只触发「旅客后台判定配合 → 展示 X+A」；**B 是之后**旅客后台生成的、需弹窗经玩家配合后才并进。合并点必须 **X+A** 与 **XA+B** 分两拍，**B 只生成一次** | §13.2 问题③ |
| M5 | 局外带入的起始指令（如「亲吻嘴唇」）只是开场背景 | **否**。它作为**进局首回合的 X**：与旅客首个令 `A` 合并成「亲吻嘴唇 且 旅客令」展示 | §13.2 问题②，你已选「首回合就合并」 |
| M6 | 局外「场景反搭讪」延时定时器无关紧要 | **否**。`GameRelax` 的 `setTimeout` 若不 `clearTimeout`，会在进局后被压栈页面仍触发回调 → 局内冒出局外反搭讪。必须进局/卸载时取消 | §13.2 问题① |

### 13.2 四点新问题与根因（对照当前 §12 已落地代码）

| # | 测试现象 | 根因（对照代码） |
|---|---|---|
| ① | 局内触发了局外反搭讪延时 | `GameRelax.aboutToAppear`（`GameRelax.ets` L53-55）`setTimeout` 无 `clearTimeout`；约 `TRAVELER_ANTI_PICKUP_DELAY_MS`（延时长于玩家搭讪→进局耗时）后，虽已跳转 `GameMain`（`GameRelax` 压栈），回调仍执行 `maybeTravelerPickup` → 局内冒出 `[场景/旅客反搭讪]`。✅ **已按 §13.3 修复**（见 §14）。 |
| ② | 局外搭讪指令未带入局内合并（进局带「亲吻嘴唇」，旅客首令「爱抚手臂」，配合后前台只见「爱抚手臂」） | `GameMain.tryApplySceneAction`（L126-127）用 `playerExecuteCommand(state)` **单独复账**带入令；旅客令在 `acceptAsPlayer` 另套入口处理。两令被拆到**不同入口分别落文本**，`亲吻嘴唇` 文本根本没进对话流，**无 X+A 合并**。✅ **已按 §13.3 修复**（见 §14）。 |
| ③ | 一次玩家操作触发两套旅客生成（如 `13:00:12`：先 `[旅客指令/双] 爱抚脖颈` 合并文本，又 `[旅客指令]…爱抚额头` 弹窗） | `handleCommandExecute`（L236-258）同一拍：`beginTravelerTurnDual` 生成 B + `executeDualCommand` 合并 + `setTurnOwnerForRound('traveler')` 后 `refreshTurnState`→`beginTravelerTurn` 又生成一条 B′ 弹窗。**同拍生成两个旅客令**（双生成噪音）。✅ **已按 §13.3 修复**（见 §14）。 |
| ④ | （已解决）`{origin}`/`{target}` 替换 | 你已修改 `CommandSystem.injectSubjects`，口径 A 已生效（日志玩家句「你…陆厉…他…」、旅客句「陆厉…你…」）。**此项不再列为问题**，仅记录结论 M2。 |

### 13.3 修复方案（按 13.4 时序修正）

> 改动集中在 `GameMain`/`DateSessionManager`/`GameRelax`；`CommandSystem.injectSubjects` 与 `TameDataManager.renderParagraphFor` 的 `{origin}`/`{target}` 口径你已改好、**不再改动**。

**问题①（延时泄漏）**
- `GameRelax` 将 `setTimeout` 返回的 id 存成员，进局跳转（`pushGameMain`）与组件卸载（`aboutToDisappear`）处 `clearTimeout`；或在回调内加「仍是休闲页」守卫标志。**推荐前者**（职责清晰：局外才允许触发）。

**问题②（局外带入参与首回合合并）**
- 首回合：将带入令视作 **X**，进局 `tryApplySceneAction` 不再用 `playerExecuteCommand` 单独复账落文本，而是把 `X`（带入 `CommandState`）暂存为会话的"当前玩家单令基准"；旅客后台判定配合后，首回合并展示 **X + A**（旅客首令 A 由 `beginTravelerTurnDual` 空间兼容/对偶生成）。首个双指令对 = {带入 X, 旅客 A}。

**问题③（同拍双生成 → 时序分离）**
- 按 §13.4 时序**拆分两拍**，删除 `handleCommandExecute` 里"同拍生成 B + 合并 + 翻回合触发另一条弹窗"的叠加：
  - **拍1（玩家选中 A）**：旅客后台判定配合 → 展示 **X+A** 合并句；此时**不生成 B、不弹窗**。
  - **拍2（旅客生成 B）**：随后旅客后台生成 **B**（`beginTravelerTurnDual` 一次），弹「旅客想 B」；玩家配合 → 展示 **XA+B** 合并句。→ 每回合 **B 只生成一次**，消灭双生成噪音。

**问题④（已在 13.2 确认解决，无改动）**

### 13.4 最终时序（你的权威版本·修复的唯一准绳）

> 每回合序列（玩家恒为面板发起方，无旅客侧自定义 UI）：

```
回合 T：
 ① 展示上一对已定的动作 X（进入该回合先看到「前一对」）
    ← 对应「前端展示玩家当前指令与前一段指令的派生文本」
 ② 当前发起方（玩家）在面板选中/确认一个新动作 A（CommandState）
    ← 「旅客要选择拒绝或同意 A」
 ③ 旅客后台判定拒绝/配合；若配合则展示 X+A 合并句（A 已与 X 合并"发生"）
 ④ 旅客后台生成它的动作 B（beginTravelerTurnDual：空间兼容 / 体位对偶 / 降级）
    并弹出「旅客想 B」的窗
 ⑤ 玩家点击配合/拒绝
 ⑥ 配合 → 展示 XA+B 合并句（B 是新增响应动作）
    拒绝 → 惩罚，不并 B
 ⑦ 下一回合：X = XAB（玩家令派生基准 = 上一条双指令对累积后的玩家单指令）
```

**贯穿规则：**
- 合并发生在"一对已定单指令之间"，用 `renderParagraphFor`（口径 A：玩家令 `origin=你,target=旅客名`；旅客令 `origin=旅客名,target=你`）分渲染两段、同视角拼接成一句。
- **合并句遵循已落地的指令派生状态机**（单指令各自派生/降级/体位对偶/空间过滤），X 只作状态机基准，**不存文本块**。
- 映射示例：X=玩家「亲吻嘴唇」、A=旅客「爱抚手臂」→ XA =「玩家亲吻嘴唇 且 旅客爱抚手臂」；XAB =「玩家传教士位（主动）且 旅客传教士位（被动）」。

### 13.5 涉及文件（预计改造面）

| 文件 | 改动 |
|---|---|
| `pages/GameRelax.ets` | 反搭讪 `setTimeout` 存 id + 进局/卸载 `clearTimeout`（问题①） |
| `pages/GameMain.ets` | `tryApplySceneAction` 带入令存为 X；`handleCommandExecute` 拆两拍（拍1 X+A 展示、拍2 B 弹窗），删同拍双生成（问题②③） |
| `managers/DateSessionManager.ets` | 首回合 X 基准持有；旅客判定配合后产 X+A 文本；B 生成单点；配合后 XA+B（问题②③） |
| `managers/CommandSystem.ets` | **不改**（`{origin}`/`{target}` 口径 A 你已改好） |

> 实施遵循「小步、可构建、行为可控」。落地后更新本表状态、并 §9/§11/§12 勾除与 `PROJECT_STATUS.md` 登记。

---

## 14. §13 第二轮修正 · 落地记录（阶段 B：问题①②③按两拍时序实施）

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。按 §13.3 + §13.4 两拍时序实施；`CommandSystem.injectSubjects`/`TameDataManager.renderParagraphFor` 的 `{origin}`/`{target}` 口径不动（§13.2 问题④已由工作负责人解决）。真机验收清单见 §14.4。

### 14.1 逐条勾除（代码已改）

- [x] **问题① 延时泄漏**：
  - `pages/GameRelax.ets`：新增成员 `pickupTimer` 存储 `setTimeout` id；`aboutToAppear` 先 `clearPickupTimer()` 再起新延时；新增 `aboutToDisappear()` 卸载时 `clearTimeout`；进局跳转 `pushGameMain` 开头也 `clearPickupTimer()`。职责清晰：局外才允许触发，进局/卸载即取消。

- [x] **问题② 局外带入参与首回合（X 基准 + 首句入对话流）**：
  - `managers/DateSessionManager.ets`：新增 `stageSceneActionX(state)` —— 把带入令暂存为 `dualBase`（玩家单令基准 X）、数值按 `executeCommand(state,'player')` 复账、并把 X 首句经 `pendingActionText` 带入对话流，最后回 `turn='player'`（首回合旅客 B 由玩家面板确认后经 `handleCommandExecute` 生成）。
  - `pages/GameMain.ets`：`tryApplySceneAction` 玩家接入分支由 `playerExecuteCommand` 改为 `stageSceneActionX(state)`（不再单独落文本，杜绝「亲吻嘴唇」没进对话流）。

- [x] **问题③ 同拍双生成 → 两拍时序分离（B 只生成一次）**：
  - `managers/DateSessionManager.ets`：
    - `executeDualCommand` **只结算玩家侧动作**（拍1，initiator='player'）、并把两令单句文本存 `dualRoundPlayerText`/`dualRoundTravelerText`、置 `dualRoundActive=true`；拍1 只展示「玩家句」（X+A 首拍，不含旅客 B 预览，避免「拒绝却已展示/结算 B」）。
    - `acceptAsPlayer` 新增**双指令拍2接受分支**：结算旅客 B（initiator='partner'）+ 以 AND_TRACK 模板拼贴成 `XA+B` 完整句入对话流；刷新 `dualBase`（下一轮 X=本回合玩家令）；清两拍暂存。
    - `refuseAsPlayer` 新增**双指令拍2拒绝分支**：不结算 B（§13.4 ⑥「拒绝 → 惩罚，不并 B」），仅拒绝惩罚 + 统计；清两拍暂存。
  - `pages/GameMain.ets`：`handleCommandExecute` **不再走 `refreshTurnState` 的 `beginTravelerTurn` 重新生成**——拍1 `executeDualCommand` 后 `setTurnOwnerForRound('traveler')` + `applySnapshot`，拍2 直接复用已生成的 `travelerState` 弹「旅客想 B」。`acceptTraveler`/`refuseTraveler` 走 acceptAsPlayer/refuseAsPlayer 双指令分支。

- [x] **问题④**：不涉及代码改动（`{origin}`→你/target 首现名·其余他 的 `injectSubjects` 口径已由工作负责人改好）。

### 14.2 两拍时序落地映射（对照 §13.4）

```
回合 T（玩家恒为面板发起方）：
 ① 进局带入 X：stageSceneActionX 数值复账 + X 首句入对话流（问题②）
 ② 玩家面板确认 A：handleCommandExecute 读 tdm.currentCommand
 ③ 拍1 executeDualCommand：旅客后台配合、只结算玩家侧 A、展示玩家句（X+A 首拍）
 ④ 旅客 B：beginTravelerTurnDual(A) 生成一次并暂存 travelerState → 弹「旅客想 B」
 ⑤ 玩家配合/拒绝（弹窗）
 ⑥ 配合 → acceptAsPlayer 拍2分支：结算 B + 拼接 XA+B 完整句
    拒绝 → refuseAsPlayer 拍2分支：不并 B，仅惩罚 + 统计
 ⑦ 下一回合：dualBase = 本回合玩家令 A
```

- **每回合旅客动作 B 只生成一次**（`beginTravelerTurnDual`），消灭 §13.2 问题③「同拍双生成」噪音。
- 数值分步：拍1 结算玩家动作 A、拍2 结算旅客动作 B，各算各、不合并（§13.4 贯穿规则；数值口径待真机核验）。

### 14.3 关键改动文件清单

| 文件 | 改动要点 |
|---|---|
| `pages/GameRelax.ets` | `pickupTimer` 存 id + `aboutToDisappear`/`pushGameMain` 清除（问题①） |
| `managers/DateSessionManager.ets` | `dualBase`/`dualRoundActive`/`dualRound*Text` 字段；`setDualBase`/`getDualBase`/`isDualRoundActive`；`stageSceneActionX`；`executeDualCommand` 改拍1只结算玩家侧；`acceptAsPlayer`/`refuseAsPlayer` 双指令拍2分支（问题②③） |
| `pages/GameMain.ets` | `tryApplySceneAction` 走 `stageSceneActionX`；`handleCommandExecute` 拆两拍、复用已生成 B、删同拍 `beginTravelerTurn`（问题②③） |

### 14.4 真机验收清单（待真人，依据 §13.4 断言）

1. DevEco/hvigor 编译通过：无新增 import 违反 `ARCHITECTURE.md` §0；重点编译 `GameMain`/`GameRelax`/`DateSessionManager`。
2. **问题①**：从酒吧搭讪进局后，等待超过 `TRAVELER_ANTI_PICKUP_DELAY_MS` 不再局内冒出「[场景/旅客反搭讪]」；返回酒吧仍能正常触发一次反搭讪延时。
3. **问题②**：进局带「亲吻嘴唇」→ 该玩家句**进入对话流**；面板选出首个局内动作 → 旅客配合 → 拍1 展示玩家句、「旅客想 B」弹窗 → 配合后展示 `XA+B` 完整拼贴句。
4. **问题③**：一次玩家操作**只生成一个旅客动作**（日志无同拍两条 `[旅客指令…]`）；拒绝时不出现被拒动作的并 B 文本/结算。
5. 视角（口径 A）与存读档回归：旅客令正文以旅客名发起、玩家为「你」；存读档后数值/文本一致。

---

*维护提示：落地时把本方案并入对应系统文档（数值/文本/旅客），并从 §9 押后项逐条勾除；保持「小步、可构建、行为可控」铁律。*

---

## 15. §14 落地后第三轮功能测试 · 二问题 + 修复方案与谬误订正

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。§14（§13 四点修复）落地后，第三轮功能性测试暴露两个新问题：① 进局首回合缺少旅客「拒绝/接受 B」弹窗；② 双指令拼贴文本中「体位」被渲染两次（对偶复制），需改为**体位唯一渲染**。本轮一并订正了讨论中出现的**对偶认识谬误**。落地记录见 **§15.5**，真机验收清单见 **§15.6**。
>
> **重要**：以下 §15.1 记录本轮讨论订正的认知，先读避免重复踩坑。

### 15.1 谬误订正（记忆锚点）

| # | 曾经的（错误）理解 | 订正后的正确结论 |
|---|---|---|
| N1 | 去掉对偶体位＝数值层也改、或删掉被动体位标记 | **否**。**数值层完全保留现状**：两主体分别计算（各用各 `.ets` `LustProfile`）、体位**取值对偶**（`beginTravelerTurnDual` 生成 `oppositePosture`）、鸡巴/后穴靠「体位标记（主动/被动）+ `initiator`」推导（`resolveLustBody`/`resolveEnergyOrgan`）。这部分不可变，否则器官结算算反。 |
| N2 | 体位文本唯一化＝把体位取对偶到另一侧再渲染 | **否**。体位文本不是"对偶取另一侧"，而是**按"前一个主体指令"自带体位标记（主动/被动）实际角色选对应体位句**渲染一次。 |
| N3 | "体位归属侧不一定是玩家、可能是旅客" | **属实**。体位归属侧 = **前一个主体指令**（局外那条指令由谁发出决定归属侧）。 |
| N4 | 体位文本的主体注入也套口径 A 的"发起/接收"约定 | **无需特殊**。体位文本就是**按前一个主体的视角正常注入**：`{origin}`=前一个主体名、`{target}`=另一侧名。与口径 A 一致，不因体位标记做 `{origin}`/`{target}` 交换。 |

### 15.2 问题① 进局首回合缺少旅客「拒绝/接受 B」弹窗（新）

**现象**：局外玩家发起搭讪（如「亲吻嘴唇」A）→ 进局 → `[单指令执行] 亲吻嘴唇` 玩家句已展示 → 但**没有旅客弹窗**，须玩家在面板再选一个新动作 `A2` 才触发 `[旅客指令/双] …`。

**根因**：`stageSceneActionX`（`DateSessionManager.ets` L339-351）把带入令暂存为 `dualBase`、数值复账、X 首句入对话流后，`turnOwner='player'`（L349），**不生成旅客 B、不弹窗**。B 的生成只在 `handleCommandExecute`（玩家面板确认新动作）时发生。

**修复**：进局带入 A 后，**立即**执行该首回合的「旅客生成 B + 弹窗」——以带入 A 为玩家动作 base，`beginTravelerTurnDual(带入A)` 生成 B → `setTurnOwnerForRound('traveler')` → 弹「旅客想 B」配合/拒绝。玩家配合后补首个 `X+A` / `XA+B` 展示。即：局外玩家发起 → 进局首回合旅客立即询问接受/拒绝 B。

### 15.3 问题② 双指令文本中体位渲染两次（对偶复制）→ 体位唯一（新）

**现象**：玩家/旅客选定纯体位后，两令分别产文本，体位句出现两次（如玩家 `传教士位（主动）` + 旅客 `传教士位（被动）` 都被渲染）。

**根因**：`beginTravelerTurnDual` 对"玩家纯体位"强制取 `oppositePosture` 作为旅客令；而双指令拼贴时两令各自的体位句都被 `renderParagraphFor` 渲染并套进 AND_TRACK 拼接 → 体位语义重复。

**修复（只改文本层，数值层不动，见 N1）**：拼贴时**体位只渲染一次**，取**前一个主体指令**（体位归属侧）的体位句：
- 体位文本选**该体位标记对应版本**：前主体体位 `（主动）`→主动版句、`（被动）`→被动版句（即按实际体位角色，非对偶取另一侧，见 N2）。
- 主体注入：`{origin}`=前一个主体名、`{target}`=另一侧名（见 N4）。
- 另一侧主体指令的体位句**不再渲染**（其动作段若为亲吻/爱抚则作为合并句第二段并入）。

### 15.4 涉及文件（预计改造面）

| 文件 | 改动 |
|---|---|
| `managers/DateSessionManager.ets` | 首回合（进局带入）即生成旅客 B + 弹窗（问题①）；合并文本时体位只渲染前主体一次（问题②） |
| `pages/GameMain.ets` | 进局带入分支补弹首回合旅客 B（问题①） |
| `managers/CommandSystem.ets` | （如需）位置文本选主动/被动版、前主体视角注入的辅助（问题②，可能收敛在 DateSessionManager 拼接处即可） |
| `managers/TameDataManager.ets` | 透传体位渲染辅助 |

> 实施遵循「小步、可构建、行为可控」。落地后更新本表状态，并同步 §9/§13/§14 勾除与 `PROJECT_STATUS.md` 登记。

---

## 15.5 第三轮修正 · 落地记录（§15 二问题实施）

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。按 §15.2 / §15.3 实施；`CommandSystem.injectSubjects`/`TameDataManager.renderParagraphFor` 的 `{origin}`/`{target}` 口径与数值层（`resolveLustBody`/`resolveEnergyOrgan`/`executeCommand` initiator）均**不动**（§15.1 N1/N4）。

### 15.5.1 逐条勾除（代码已改）

- [x] **问题① 进局首回合旅客「拒绝/接受 B」弹窗**：
  - `managers/DateSessionManager.ets`：新增 `beginEntryTravelerTurn(x)` —— 以带入令 X 为空间占用基座经 `beginTravelerTurnDual(x)` 生成旅客首个 B（空间兼容 / 体位对偶 / §2.3 降级为重复玩家令）；随即搭好两拍暂存（`currentDual={x,B}` + `dualRoundPlayerText`/`dualRoundTravelerText` + `dualRoundActive=true`），**不重复结算 X**（X 数值已由 `stageSceneActionX` 复账、不入 history），`setTurnOwnerForRound('traveler')` 并返回快照。
  - `pages/GameMain.ets`：`tryApplySceneAction` 玩家分支在 `stageSceneActionX` 后改调 `beginEntryTravelerTurn`（替代原 `refreshTurnState`，原 refresh 见 turn=player 不会弹旅客窗），取 `getTravelerState()` 弹「旅客想 B」配合/拒绝窗。配合 → `acceptAsPlayer` 双指令拍2 → 拼首个 `XA+B`；拒绝 → `refuseAsPlayer` 双指令拍2（不并 B）。

- [x] **问题② 双指令拼贴文本「体位唯一」渲染**：
  - `managers/DateSessionManager.ets`：私有 `buildDualMergedText()` 取代原盲目 `composeDualText` 合并点。凡本回合**玩家令带体位**（`roundHasPosture`）时——体位只由「玩家前主体令」渲染一次：旅客侧经新私有 `withoutPosture(cmd)` **剥离体位、仅取其亲吻/爱抚动作段句**作为合并句第二段并入（`AND_TRACK` 模板「且」）；旅客为**纯体位/对偶位**（无动作段）则不再产旅客句，退化为仅玩家句。**覆盖纯体位与「体位+动作段」两类**（纯体位对偶复制、以及 `传教士位(主动)你亲吻X` 这类两令各自嵌入体位套路的重复）。数值层不动（体位取值对偶 + initiator 器官推导保持现状）。
  - ⚠️ 初版实现只拦「旅客纯体位」（`isPostureOnlyCommand`），真机日志显示 `传教士位（主动）你亲吻额头`（体位+段）时玩家句/旅客句各嵌一次体位套路未退化，故升级为本实现（旅客侧剥离体位渲染动作段）。

### 15.5.2 关键改动文件清单

| 文件 | 改动要点 |
|---|---|
| `managers/DateSessionManager.ets` | `beginEntryTravelerTurn`（问题①）；`buildDualMergedText` + `withoutPosture` + `acceptAsPlayer` 合并点位体唯一（问题②，含体位+段） |
| `pages/GameMain.ets` | `tryApplySceneAction` 玩家分支进局首回合弹旅客 B（问题①） |

### 15.6 真机验收清单（待真人，依据 §15.2/§15.3 断言）

1. DevEco/hvigor 编译通过：重点 `DateSessionManager`/`GameMain`（无新增 import 违反 `ARCHITECTURE.md` §0）。
2. **问题①**：局外玩家发起搭讪（如「亲吻嘴唇」）进局 → 玩家句已展示 → **立即**弹出「旅客想 B」配合/拒绝窗；配合 → 展示首个 `XA+B` 合并句；拒绝 → 展示占位拒绝句（不并 B）。无需再在面板选新动作才触发。
3. **问题②**：合并生效文本中——
   - 纯体位（`传教士位(主动)` + 旅客对偶位）：**体位只渲染一次**（玩家前主体令，主动→主动版），旅客对偶位句不再出现；
   - **体位+动作段**（`传教士位(主动)你亲吻额`X 等）：体位套路只渲染一次（玩家令承载），旅客侧只出现其亲吻/爱抚动作段叙述，不再重复体位套路文本；
   - 动作段（吻/抚）正常以「且」并入第二段。
4. 视角（口径 A）、数值（主动/被动器官分配）、存读档回归仍符合 §13/§14。

---

## 16. §15 落地后第四轮功能测试 · 三问题 + 修复方案与谬误勘清

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。§15（§13/§15 二问题修复）落地后，第四轮功能性测试暴露三个问题：① 玩家侧面板派生断连（带入令未设入 `currentState`）；② 旅客候选池含突兀的长延伸复合令；③ `dual_reach` 空间兼容表**双向约束未落实**（只约束旅客、单向），且键名/数据源问题。本轮用户已拍板**双向约束选 A（对称 cross-actor 双侧约束）**；三问题已按 §16.2 / §16.3 / §16.4 实施，落地记录与勾除见 **§16.6**，真机验收清单见 **§16.7**。
>
> **重要**：以下 §16.1 勘清本轮讨论中出现的谬误，先读避免重复踩坑。

### 16.1 谬误勘清（记忆锚点）

| # | 曾经的（错误）理解 | 勘清后的正确结论 |
|---|---|---|
| P1 | 第四轮问题①的焦点在**旅客首令**（带入「爱抚胸肌」后旅客应跳回胸部延续） | **否**。旅客首令（亲吻嘴唇）表现**正常**。真正的焦点在**玩家侧**：进局带入「爱抚胸肌」、情欲专精 3 级下，玩家在面板选「乳粒」**本应派生为 `爱抚胸肌到乳粒`**（连贯延伸），却因带入令未设入 `CommandSystem.currentState` 而被独立派生为 `爱抚乳粒`。 |
| P2 | `dual_reach` 已实现"双向约束" | **否**。`dualReachableParts`（`DateSessionManager` L505）**只在 `beginTravelerTurnDual` 里被调用一次，只过滤旅客候选**；玩家侧在 `handleCommandExecute`→`deriveActionState` 派生新动作段**完全不查 dual_reach**。故是**名义双向、实际单向**（只约束旅客）。 |
| P3 | `traveler_kiss`/`traveler_stroke` 键名可用作双向表 | **否**。键名把"我/对方"硬编码为玩家/旅客，**无法表达"旅客占位 → 约束玩家"的反向情形**。双向（选项 A：谁占位即 my、另一方即 other）需中性键名（如 `peer_kiss`/`peer_stroke`）。 |
| P4 | `DEFAULT_DUAL_REACH`（代码）与 `reachability.json.dual_reach`（数据）一致 | **否**。两份表**内容不一致**（JSON 里 `亲吻*` 的 `traveler_kiss` 大多为空，代码里很丰富）；且运行时 import 的是 `DEFAULT_DUAL_REACH`，JSON 那份是**死数据/未加载覆盖**。需收敛为单一数据源。 |
| P5 | 旅客候选池挑到带 `X到Y` 延伸的复合令（`爱抚胸肌到鸡巴`）可接受 | **否**。用户要求**旅客只提单段动作**（如 `亲吻嘴唇`），延伸交后续回合状态机自然累进；生成机不应直接产出突兀的 `X到Y` 复合令。 |

### 16.2 问题① 玩家侧派生断连 → 带入令需设入 currentState

**现象**（`16:12:57`）：带入「爱抚胸肌」后，玩家在面板选「乳粒」→ 玩家令被独立派生为 `爱抚乳粒`；**期待**：情欲专精 3 级下应从「胸肌」连贯延伸成 `爱抚胸肌到乳粒`。

**根因**：`stageSceneActionX`（`DateSessionManager.ets` L339-351）把带入令暂存 `dualBase`、复账、回 `turn='player'`，但**未把带入令设为 `CommandSystem.currentState`**。而玩家面板派生基准是 `currentState`（`handleCommandExecute`→`getCurrentCommand`→`deriveActionState` 基于 `currentState`）。`currentState` 空/旧 → 选「乳粒」时派生不出 `爱抚胸肌到乳粒`，而独立得 `爱抚乳粒`（同理旅客候选 `enumCommandCandidates`→`deriveCandidate` 也基于 currentState，首令因此跳脱）。

**修复**：进局 `stageSceneActionX` 把带入令**一并写入 `CommandSystem.currentState`**（经 `tameDataManager` 设置或将带入令作为 `getCurrentCommand` 的落点确立），使玩家面板派生与后续候选派生的状态机基准都延续「爱抚胸肌」。这样选「乳粒」→ `爱抚胸肌到乳粒`；旅客候选也从该基准连贯派生。

### 16.3 问题② 旅客候选池含突兀长延伸 → 只提单段

**现象**（`16:13:10`）：旅客令被生成为 `爱抚胸肌到鸡巴`（带长延伸的复合动作）。

**根因**：`enumCommandCandidates` 枚举的是 `deriveCandidate` 产出的**最终完整态**（含 `X到Y` 延伸），`beginTravelerTurnDual` 从候选池按偏好加权挑，可能挑到带延伸的复合令。

**修复**（用户已选 A：旅客只提单段，延伸交后续状态机）：旅客候选池**过滤掉带动作延伸（`segments[*].end !== ''`）的候选**，只保留单段动作（如 `亲吻嘴唇`/`爱抚乳粒`）；延伸由后续回合状态机自然累进。

### 16.4 问题③ `dual_reach` 双向约束未落实 → 选项 A（对称 cross-actor）

**现状核查**：`dualReachableParts` 只在 `beginTravelerTurnDual` 用一次，只约束旅客（P2）；键名 `traveler_*` 硬编码方向（P3）；`DEFAULT_DUAL_REACH` 与 `reachability.json.dual_reach` 数据漂移（P4）。

**修复（选项 A，用户已拍板）**：把空间兼容表从"单向（玩家占位→约束旅客）"升级为**对称可互换**：
- **键名改中性**：`traveler_kiss`/`traveler_stroke` → `peer_kiss`/`peer_stroke`（`DualReachNode` 与所有 `node()` 构造），表达"某人占位后、另一方（peer）在此空间占用下可亲吻/可爱抚的部位"。
- **两侧都查询**：除旅客生成（`beginTravelerTurnDual`，my=玩家当前占位）外，**玩家侧也接入**——玩家面板派生新动作段时，以"旅客此刻占用的动作+部位"为 my、查 `peer_kiss`/`peer_stroke` 对玩家候选做空间兼容过滤。
- **单一数据源**：收敛 `DEFAULT_DUAL_REACH` 与 `reachability.json.dual_reach` 为同一份（建议以代码 `DEFAULT_DUAL_REACH` 为准，同步 JSON 或从 JSON 加载，避免漂移）。

**实现注意（防死锁）**：同一时刻只有"发起方在选新令"（配合方为待接受存量动作），查表以"对方当前已定占位"为准，不会双方同时新选；两者约束为"错位补位"设计，通常不冲突。落地时确认玩家侧降级路径（无可兼容部位→降级）。

### 16.5 涉及文件（预计改造面）· 均已改

| 文件 | 改动 |
|---|---|
| `managers/DateSessionManager.ets` | ✅ `stageSceneActionX` 把带入令写入 `currentState`（问题①，经 `TameDataManager.setCurrentCommand`）；旅客候选池过滤带延伸候选 `beginTravelerTurnDual`（问题②）；玩家侧经 `dualReachableParts` 空间过滤 `isPlayerCandidateSpatiallyAllowed` / `applyPlayerDualReach`（问题③ 选项A） |
| `managers/CommandSystem.ets` | ✅ 新增 `setCurrentCommand(state)`（带入令确立 currentState，问题①）+ `deriveCandidateState(...)`（派生但不 commit，供玩家侧空间过滤，问题③） |
| `configs/DualReach.ets` | ✅ 键名 `traveler_*` → `peer_*`（`DualReachNode` / `node()` / `dualReachableParts`，问题③）；数据源收敛为代码单一真源（问题③） |
| `reachability.json` | ✅ 删除从未被加载的 `dual_reach` 死数据副本，收敛为 `DEFAULT_DUAL_REACH` 单一数据源（问题③ / P4） |
| `managers/TameDataManager.ets` | ✅ 透传 `setCurrentCommand` / `deriveCandidateState`（问题①③） |
| `pages/GameMain.ets` | ✅ `handleCanDerive` 叠加玩家侧空间兼容置灰；`handleCommandExecute` 经 `applyPlayerDualReach` 降级（问题③） |

> 实施遵循「小步、可构建、行为可控」。落地后更新本表状态、同步 §9 勾除（见 §16.6）。

### 16.6 第四轮修正 · 落地记录（§16 三问题实施）

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。按 §16.2 / §16.3 / §16.4（选项 A）实施。逐条勾除：

- [x] **问题① 玩家侧派生断连**：
  - `managers/CommandSystem.ets`：新增公开 `setCurrentCommand(state)`——直接把给定结构化指令设为 `currentState` 并回调 `afterCommit()`（同步 sustainPosture / 文本告警 / 日志），不经面板参数派生。
  - `managers/TameDataManager.ets`：透传 `setCurrentCommand(state)`。
  - `managers/DateSessionManager.ets`：`stageSceneActionX` 在暂存 `dualBase` 后调用 `setCurrentCommand(state)`，使玩家面板派生（`getCurrentCommand`/`canDerive`）与旅客候选派生（`enumCommandCandidates`/`beginTravelerTurnDual`）的状态机基准都从带入令 X 延续 → 带「爱抚胸肌」进局后选「乳粒」连贯派生「爱抚胸肌到乳粒」。

- [x] **问题② 旅客候选池只提单段**：
  - `managers/DateSessionManager.ets`：`beginTravelerTurnDual` 的候选过滤循环新增「只提单段」闸门——丢弃 `segments` 为空或 `segments[0].end !== ''`（带 `X到Y` 延伸）的候选；延伸交后续回合状态机自然累进，避免旅客直接产出「爱抚胸肌到鸡巴」式突兀复合令。

- [x] **问题③ `dual_reach` 双向约束（选项 A：对称 cross-actor）**：
  - **键名中性化**：`managers` 消费侧 + `configs/DualReach.ets` 的 `DualReachNode` / `node()` / `dualReachableParts` 一律 `traveler_kiss`/`traveler_stroke` → `peer_kiss`/`peer_stroke`，表达「谁占位即 my、另一方查 peer 可达」，两侧对称复用同一查询函数。
  - **两侧都查询**：旅客侧（`beginTravelerTurnDual`，my=玩家占位）原有；新增**玩家侧**——`DateSessionManager.isPlayerCandidateSpatiallyAllowed(...)`（供 `handleCanDerive` 置灰，叠加在原 `canDerive` 之后）+ `applyPlayerDualReach(playerCmd)`（执行路径，空间冲突时按 §2.3 降级为重复当前玩家指令），两处均以「旅客此刻占位动作段」为 my 查 `peer_kiss`/`peer_stroke`。无旅客占位（`travelerState` 空/纯体位）时不施加玩家侧约束（§16.4 防死锁）。
  - **单一数据源**：`reachability.json` 删除从未被加载的 `dual_reach` 死数据副本（`GameDataLoader` 只读 `actions['亲吻']`），收敛为代码 `DEFAULT_DUAL_REACH` 唯一真源，杜绝 P4「两副本内容不一致」。

### 16.7 真机验收清单（待真人，依据 §16.2/§16.3/§16.4 断言）

1. DevEco/hvigor 编译通过：重点 `CommandSystem`/`TameDataManager`/`DateSessionManager`/`GameMain`/`DualReach`（无新增 import 违反 `ARCHITECTURE.md` §0）。
2. **问题①**：局外带「爱抚胸肌」进局（情欲专精 3 级）→ 玩家面板选「乳粒」应连贯派生 `爱抚胸肌到乳粒`（日志 `[玩家操作]…→ 玩家令：爱抚胸肌到乳粒`），而非独立 `爱抚乳粒`；旅客候选也从该基准连贯派生。
3. **问题②**：旅客令不再出现「X到Y」长延伸复合令（如「爱抚胸肌到鸡巴」）；旅客只提单段动作。
4. **问题③**：玩家侧于旅客此刻占位时，与其空间冲突的玩家部位被置灰；执行路径经 `applyPlayerDualReach` 降级（不再事后报非法）。`node()`/`dualReachableParts` 键名 `peer_*` 生效；`reachability.json` 无 `dual_reach` 死数据。
5. 视角（口径 A）、体位唯一、数值（主动/被动器官）、存读档回归仍符合 §13/§14/§15。

---

## 17. 第五轮功能测试 · 打磨阶段（讨论中 → 已落地）

> **状态：`✅ 已落地（待真人编译/真机验证，见 §18.3）`**。§16（第四轮三问题）落地后，旅客自动化系统功能基本落实，进入**文本打磨**环节。工作负责人提出三条文本细节 + 一条新模式保留构想，随后又补两条（问题③④）。
> - **方案 A（问题①）**：✅ **已落地**（前段去尾句号、后段收尾）。
> - **问题②**：✅ **已落地**（只去前段 `{a}` 的 result、单玩家独立预览保留 result、`organizeParagraph` 增 `withoutResult` 后处理路径）。
> - **问题③**：✅ **已落地**（前台拆双 Span / 双槽分传玩家段+旅客段，天然保留两段；历史/导出仍合成一句）；数值/语义澄清：旅客实际体位仍强制对偶、数值按对偶执行不动（§17.4.1）。
> - **问题④**：✅ **已落地**（仅放开后续选择——旅客在玩家体位触发「对偶一次性承载」后，后续新指令按权重从候选池自由选；对偶数值不动）。
> - **单玩家模式构想**：`☰ 待立项（留档，未实现）`。

### 17.1 问题① 双指令拼贴拼接处出现「句号后接逗号/分号」| ✅ 方案A

**现象**：前段主体指令文本与后段主体指令文本末尾都带句号（如 `…柔软。`），按 `AND_TRACK_TEMPLATES` 拼接时——模板形如 `{a}，同时{b}` / `{a}，与此同时{b}` / `{a}；{b}` / `{a}，{b}`——会出现**句号后再跟「，」或「；」**的标点异常（`…柔软。，同时…` / `…柔软。；…`）。

**根因**（对照代码）：
- `CommandSystem.organizeParagraph` 各分支产出以 `。\n` 结尾的整句（如 `${action}，${body}，${result}。\n`）。
- `renderParagraphFor` → `organizeParagraph` + `injectSubjects`，末尾仍保留 `。`。
- `buildDualMergedText`/`composeDualText` 里仅 `.trim()`（去掉首尾 `\n`，保留句号），随后 `AND_TRACK_TEMPLATES` 直接给 `{a}` 后接 `，`/`；`。

**已拍板方案（方向 A）**：拼接前统一把两条单句的**末尾句号（含尾随空白）去掉**，由模板连接词负责标点（`{a}，同时{b}` → `…柔软，同时…`）；「且」连接的是动作语素，不保留各自句号，最终整句以**后段 {b} 的句号收尾**。落点：`composeDualText`（或 `buildDualMergedText`）内对前段 `a` 做一次「尾句号归一」（去 `。` + 尾随空白，并可防御性清 `。，`/`。；`），不动 `organizeParagraph`/`renderParagraphFor`（单条独立预览仍带句号）。

### 17.2 问题② 前段主体指令文本去除 `result` 语素 | ✅ 方案（待落地）

**现象**：语素拼接成文本时，前一段主体指令文本里含 `result`（反应语素，如 `…你耳根泛红`），但其后还有后续内容（`同时{后段}…`），`result` 出现后语感混乱、像提前结了尾。

**根因**：`organizeParagraph` 的「单段命中」「整串精写」等分支把 `动作 / body / result` 三段都拼进一句（`${action}，${body}，${result}。\n`），`result`（反应）放在末尾。双指令拼贴时这段作为**前段 {a}**，其后还有 `同时{后段}`——`result` 的「反应收束」语义提前出现，与后续并列动作相撞。

**已拍板方案**：
- **只去前段 `{a}` 的 result**（`{b}` 后段保留 result 作收尾——后段是最终句收尾位置，带 result 合理）。
- **单玩家独立预览仍保留 result**（不拼贴的完整句保留 result）。
- **实现**：在前段 `organizeParagraph` 输出上做**后处理**（暂定，基于落地后的代码重构）——`ScenarioPart` 有独立 `action/body/result` 三字段，可新增一条「去 result」渲染路径（如 `partParagraph(sp, { withoutResult: true })` → `${sp.action}，${sp.body}。`），供双指令前段使用。

### 17.3 构想 · 保留「单玩家模式（性交娃娃）」独立入口 | 留档待立项

> ⚠️ 仅**构想留档**，暂不实现。工作负责人希望**保留旅客自动化之前的『单玩家模式』**，另设一个独立入口，使玩家能与**不会动的性交娃娃**交互（剧情侧面）。

**要点（待细化）**：
- **定位**：旅客自动化（双主体、旅客会配合/拒绝/自主）之外的**静态对象**交互——无旅客自主、无空间兼容双向约束、无拒绝，玩家单方驱动。
- **入口**：独立入口（如 `GameHub` 新增「娃娃」/休闲侧），与现有 `GameRelax`（旅客场景）并列，不复用双指令回合链路。
- **实现形态**：大概率复用**旅客自动化之前的单玩家 `CommandSystem`/`executeCommand` 单指令路径**（当前仍保留在代码里，未被完全替换），把「约会对象」替换为「娃娃」这一静态角色（无 lustLevel 升级、无旅客生成器、无拒绝统计）。
- **作用**：剧情侧面 / 无压力的自由练习入口；与「旅客约会」形成对照体验。
- **待决**：复用的底层范围、娃娃是否允许「操干/体位」、是否需要独立存档/数值、与 `GameRelax`/`GameHub` 的导航关系。

> **问题①② 落地前**：方案均已拍板，待基于落地后代码重构执行（先落 §17.1 方案 A 的标点归一 + §17.2 前段去 result 的后处理）。

### 17.4 问题③ 拍1 展示文本丢弃上一条实施指令的旅客段（方向已定：双 Span 分槽保留）

**现象**（用户叙述还原）：
> 当前玩家输入指令后，立刻输出了玩家段文本，抛弃了上一条实施指令的旅客段文本。
> 例：旅客弹窗玩家同意后，展示文本 A =「玩家爱抚脸颊 **且** 旅客亲吻嘴唇」；接下来玩家输入「爱抚鼻梁」指令后，展示文本 B **立刻变为**「玩家爱抚脸颊到鼻梁」（只玩家段，旅客段被丢弃）；随后旅客弹窗，玩家同意后，展示文本 C =「玩家爱抚脸颊到鼻梁 **且** 旅客亲吻嘴唇到脖颈」。
> **期望**：展示文本 B 应是「玩家爱抚脸颊到鼻梁 **且** 旅客亲吻嘴唇」（保留上一轮已揭示的旅客动作）。

**根因**（对照代码）：
- `executeDualCommand`（拍1，`DateSessionManager` L898-926）`pendingDualText = this.dualRoundPlayerText`（**只玩家句**），旅客 B 留待拍2 `acceptAsPlayer` 才拼 `XA+B`。
- `GameMain.handleCommandExecute` 拍1 `executeDualCommand` 后 `setTurnOwnerForRound('traveler')` + `applySnapshot`——此时入对话流的是**纯玩家句**（旅客段缺席）；到拍2配合后才出现带旅客段的合并句。

**已定方向（工作负责人拍板）**：**拆分前台展示为两个 Span / 双槽位**，用两个变量分别传递「玩家段文本」与「旅客段文本」，天然具有保留两段的能力（玩家段更新时旅客段不被覆盖），而非拍1 只展示单句。
- 现状：`ScenarioInteractionArea`（`components/gameMainComponents/ScenarioInteractionArea.ets` L55）用单一 `Text(this.textParagraph)`（`textParagraph: string`）展示。
- 改向：**用单 `Text()` 内嵌两个 `Span()`**，两个 `@State`/`@Link` 字符串变量分别承载玩家段 / 旅客段；后端把「双段」改成两条文本通道（玩家段 / 旅客段），避免合并后只留一句导致旅客段在拍1 丢失。
- ⚠️ **耦合取舍（工作负责人确认）**：**仅展示层拆双 Span；历史栈 `textList` 与 `NovelExporter` 小说导出仍合成一句**（避免对话流被拆碎、小说导出保持既有叙事完整性）。故后端双段字段入 `applySnapshot` 时仍合成一条对话流记录，仅 `ScenarioInteractionArea` 展示用双 Span 并列。

### 17.4.1 问题③ 数值/语义澄清（用户确认）

> 拆除双 Span 的同时，**旅客的实际体位是强制对偶的，旅客的数值计算也仍依照对偶体位执行，这个不动**——只是「体位发生」这一事件在**旅客选择配合后已经发生**：即玩家「传教士位（主动）」指令发生时，旅客的 `sustain_command` 已同步更新为「传教士位（被动）」。因此旅客**后续**的新指令可以按权重选择（亲吻 / 爱抚 / 换体位），不再强制作对偶。这条与 §17.5 问题④对接。

### 17.5 问题④ 玩家体位指令后，旅客后续指令不再强制对偶（方向已定：仅后续选择放开，对偶数值不动）

**现状根因**（对照代码）：
- `beginTravelerTurnDual`（`DateSessionManager` L470-479）顶部分支：`if (playerCmd.kind === 'normal' && playerCmd.posture && playerCmd.segments.length === 0)` → 直接 `travelerState = oppositePosture(playerCmd.posture)`（**强制对偶**），不走候选池权重。

**已定方向（工作负责人拍板）**：
- **旅客的实际体位仍强制对偶，数值计算仍按对偶体位执行，不动**：玩家「传教士位（主动）」指令发生时，旅客的 `sustain_command`/体位基准立即更新为「传教士位（被动）」；旅客数值（`initiator='partner'` 器官分配）依该对偶体位算——这部分保留当前逻辑。
- **只是放开后续选择**：旅客在已建立对偶体位基准后，其**后续新指令**可以正常按权重从候选池选——**允许换体位、亲吻、爱抚**（动作+体位均放开），不再因为「玩家选体位」而每次都强制对偶。即：体位对偶**只在玩家主动体位指令触发时承载一次**；之后的旅客自主回合正常按偏好权重生成，可换体位或亲吻/爱抚。
- **实现要点**：`beginTravelerTurnDual` 应在「玩家体位令已进局、旅客对偶体位已由 `acceptAsPlayer`/入口承载」之后，继续走**候选池权重**挑后续动作（而非每次对偶），并将「体位转换 / 亲吻 / 爱抚」候选都纳入权重池。需在会话层记一个态，判断「旅客当前是否已在此对偶体位基准上」，避免玩家每回合选体位都重复对偶。

> **勘误**：§17.5 早期草案曾把问题④误读为「旅客完全自由挑体位、可能打乱既有数值」；经工作负责人澄清，实际语义为——**旅客实际体位仍强制对偶、数值按对偶执行（不动）**，只是「玩家体位指令触发」后旅客**后续回合的自主选择**放开（可换体位/亲吻/爱抚）。价值与 §17.4.1 一致：体位对偶是一次性承载（玩家体位发生即更新旅客对偶体位），非每回合强索。

> **讨论锚点**：§17.4 / §17.5 方向已由工作负责人确认。落地前仍需明确：双 Span 拆分对 `textList`/`NovelExporter`/`applySnapshot` 文本通道的具体改造面（§17.4 耦合注意），以及 §17.4.1 与 §17.5 里「玩家体位 → 旅客对偶数值承载（动一次）→ 后续自由选择」的回合态衔接点。

---

## 18. 第五轮修复方案 · 落地记录（§17 四问题 + 单玩家模式留档）

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。§17 四条问题已按 §18.1 落地实施（问题①句号归一、问题②前段去result、问题③双Span分槽、问题④旅客后续自由选择放开），单玩家模式（§17.3）另立入口、暂不实现。编译/真机验证交真人，验收清单见 §18.3。

### 18.1 逐条修复方案（按问题分组）

- [x] **问题① 句号归一（方案 A，已落地）**：
  - `managers/DateSessionManager.ets`：`composeDualText` 内对**前段 `a`** 做「尾句号归一」（新增 `stripTrailingSentence`——去末 `。` + 尾随空白，防御性清理 `。，`/`。；`）；**后段 `b` 保留句号终收尾**。`organizeParagraph`/`renderParagraphFor` 不动（单条独立预览仍带句号）。

- [x] **问题② 前段去 result**（已落地）：
  - `managers/CommandSystem.ets`：`organizeParagraph(state, opts)` 增可选 `opts.withoutResult`；各分支经新私有 `clause(items, result, withoutResult)` 与 `composeDualTrack(..., withoutResult)` 做「去 result」渲染（`action，body。`，不拼 result 反应语素）；`renderParagraphFor`/`TameDataManager.renderParagraphFor` 透传 opts。
  - `managers/DateSessionManager.ets`：双指令**前段 {a}**（玩家段）渲染传 `{ withoutResult: true }`（`beginEntryTravelerTurn` 的 `dualRoundPlayerText`、`stageSceneActionX` 的 `displayPlayerText`）；`pages/GameMain.ets` 玩家句渲染同样去 result。
  - 后段 {b}、单玩家独立预览均保留 result。

- [x] **问题③ 双 Span 分槽保留两段**（已落地）：
  - `components/gameMainComponents/ScenarioInteractionArea.ets`：单 `Text(this.textParagraph)` 改**单 `Text()` 内嵌两个 `Span()`**——`Span` A 玩家段（`@Link textParagraph`）、`Span` B 旅客段（新增 `@Link travelerText`，存在时以「且」连接）。
  - `managers/DateSessionManager.ets`：新增持久 `displayPlayerText`/`displayTravelerText`，经快照 `playerText`/`travelerText` 携带；拍1 `executeDualCommand` 只更新玩家段、**旅客段不覆盖**（沿用上一令已揭示旅客动作）；拍2 `acceptAsPlayer` 更新旅客段为 `merged.travelerText`。`DateSessionSnapshot` 增 `playerText?`/`travelerText?`。
  - `pages/GameMain.ets`：新增 `@State travelerDisplay`；`applySnapshot` 以 `s.playerText` 作 Span A（无则退回 merged）、`s.travelerText` 作 Span B；历史栈 `textList` 与 `NovelExporter` 小说导出**仍合成一句**（`merged` 句入 list）。

- [x] **问题④ 旅客后续自由选择放开**（已落地）：
  - `managers/DateSessionManager.ets`：`beginTravelerTurnDual` 去掉「每次玩家体位都强制对偶」——新增 `lastOppositeCarriedPosture` 会话态，仅玩家「新发体位且该体位基座未承载过对偶」时对偶一次；已承载后走候选池权重（新增 `freeMode`，放开**换体位 / 亲吻 / 爱抚**候选）。对偶数值（`initiator='partner'` 器官分配）不动。旅客拒绝（`refuseAsPlayer` 双指令分支）时重置 `lastOppositeCarriedPosture` 以便下一回重新触发。

### 18.2 涉及文件（预计改造面）

| 文件 | 改动 |
|---|---|
| `managers/DateSessionManager.ets` | 问题①标点归一、②③双段通道/旅客段保留、④后续自由选择放开 + 对偶承载态 |
| `managers/CommandSystem.ets` | 问题②无 result 渲染路径（`organizeParagraph` 增参或复用） |
| `components/gameMainComponents/ScenarioInteractionArea.ets` | 问题③单 Text 内嵌双 Span |
| `pages/GameMain.ets` | 问题③双段文本传递（玩家段/旅客段）；历史/导出仍合成一句 |
| `docs/current/PROJECT_STATUS.md` | 落地后登记第五轮修复进度（§1.2 / §4.2） |

### 18.3 真机验收清单（待真人，落地后执行）

1. DevEco/hvigor 编译通过：重点 `DateSessionManager`/`CommandSystem`/`ScenarioInteractionArea`/`GameMain`（无新增 import 违反 `ARCHITECTURE.md` §0）。
2. **问题①**：合并句不再出现「句号后接 ，/；」（`…柔软，同时…` / `…柔软；…` 均正常），后段留有句号收尾。
3. **问题②**：前段玩家句无 result 语素（`…，同时…` 前不再提前出现反应句），后段/单玩家预览仍带 result。
4. **问题③**：玩家段更新时旅客段保留（双 Span 并存）；拍1 后展示「玩家新动作 + 上一旅客动作」；历史/小说导出仍为一句完整叙事。
5. **问题④**：玩家体位指令触发对偶一次后，旅客后续自主回合可按权重选换体位/亲吻/爱抚（日志「空间兼容过滤后」走候选池），数值（主动/被动器官分配）与体位句唯一化仍符合 §3.1/§15.3。

> 单玩家模式（§17.3「性交娃娃」独立入口）：**暂不实现**，仅构想留档；待工作负责人决定立项后单独推进。

---

## 19. 第五轮第二批修正 · 落地记录（§17 五问题 + 体位回写 + 体位冷却）

> **状态：`✅ 代码已落地（待真人编译/真机验证）`**。§18 落地的第一批被真机验证/复盘，暴露/重申五点：
> ① 双段口/手句前段只剩 action 缺 body（`composeDualTrack` 只用 action）；
> ② 分槽展示仍残留尾部句号（词句归一只在合并通道生效）；
> ③ 双 Span 衔接硬编码 `Span(' 且 ')` 未用 `AND_TRACK_TEMPLATES`；
> ④ 旅客选的体位**不生效**（只影响旅客自己，未回写成玩家共享体位）；
> ⑤ 旅客候选池被「A到B 体位转换令」占满、且全是体位（应只提单段动作 + 纯体位（冷却门控））。
> 另按工作负责人拍板：**纯体位指令放开进入指令池** + **旅客体位冷却 20 回合**。落地记录见 §19.1–§19.4，验收清单见 §19.5。

### 19.1 问题① 双段口/手前段缺 body（`composeDualTrack`）

**根因**：`composeDualTrack` 填 `{kiss}`/`{stroke}` 只用 `stripYou(part.action)`，丢弃 `body`（如 `亲吻脖颈` 的 `start.body=「嘴唇贴着跳动的脉搏」`），故双段句前段只剩动作。

**修复（`managers/CommandSystem.ets`）**：新增 `dualTrackClause(part)` = `stripYou(action)＋(有 body?『，body』: '')`，`{kiss}`/`{stroke}` 语素改拼「action+body」。body 无则退化纯 action；`withoutResult` 仍只去尾部后段 result。

### 19.2 问题② 词句归一只在合并通道 + 问题③ 硬编码「且」

**根因**：`stripTrailingSentence`（§17.1）只加在 `composeDualText`（合并句/历史/导出）；分槽展示（Span A/B = `s.playerText`/`s.travelerText`）走原始串绕过归一 → 展示残留尾句号。`ScenarioInteractionArea` 用硬编码 `Span(' 且 ')`。

**修复**：
- `managers/DateSessionManager.ets`：新增 `pickAndConnector()`（从 `AND_TRACK_TEMPLATES` 随机取连接符子串）+ 持久 `displayConnector`；展示前段 `displayPlayerText`、`executeDualCommand` 拍1 的 `displayPlayerText` 均经 `stripTrailingSentence` 归一；`acceptAsPlayer` 拍2 揭示旅客段时取一次连接词；快照新增 `dualConnector`。
- `components/gameMainComponents/ScenarioInteractionArea.ets`：新增 `@Link connector`，以 `Span(connector)` 替换硬编码「且」。
- `pages/GameMain.ets`：`applySnapshot` 从 `s.dualConnector` 刷 `connectorDisplay` 并传入组件。

### 19.3 问题④ 旅客体位不生效 → 体位回写（双主体共享体位基准）

**根因**：`acceptAsPlayer` 拍2 只 `executeCommand(bState,'partner')` 结算旅客体位数值，**未把旅客体位写的落点回写到玩家 `currentState/sustainPosture`** → 旅客体位只影响自己，玩家面板下一次派生仍基于旧体位。

**修复（`managers/DateSessionManager.ets`）**：新增 `applySharedPosture(bState)` —— 旅客体位令被配合后，取其「落点体位」（`postureDestination`：末段「到」之后），以 `tameDataManager.setCurrentCommand({kind:'normal', posture:落点, segments:保留玩家段})` 回写玩家 `currentState`（`afterCommit` 同步 `sustainPosture`），并更新 `dualBase`。旅客为动作段（无体位）不回写。

### 19.4 问题⑤ 候选池重组 + 纯体位入池 + 体位冷却

> 工作负责人口径：旅客指令应为**单段**，交状态机派生；不再产生「A到B 体位转换令」；同时**把纯体位指令放开进入指令池**，但加**体位冷却**——旅客一次体位指令生效后 20 回合不主动选体位。

**修复（`managers/DateSessionManager.ets` beginTravelerTurnDual + `configs/GameConfig.ets`）**：
- 候选池：
  - **单段动作**（亲吻/爱抚，无延伸）仍是主项（空间兼容过滤）；
  - **纯体位指令**（`kind normal`、`posture` 非空且**不含『到』转换**）放开放入池，但受体位冷却门控；
  - **禁止**任一「A到B」体位转换态进旅客候选池（移除原 `freeMode` 对 `操干` 转换候选的放行）。
- 体位冷却：新增 `configs` 常量 `TRAVELER_POSTURE_COOLDOWN_ROUNDS = 20`；会话态 `travelerPostureCooldown`。旅客体位指令被配合（`applySharedPosture`）时置 20；每个玩家回合（`executeDualCommand`）减 1；>0 时不选体位候选（只选单段动作）。

### 19.5 真机验收清单（待真人）

1. DevEco/hvigor 编译通过：重点 `CommandSystem`/`DateSessionManager`/`ScenarioInteractionArea`/`GameMain`/`GameConfig`（无新增 import 违反 `ARCHITECTURE.md` §0）。
2. **问题①**：双段口/手前段身体描写完整（`一边吮吻陆厉的脖颈，嘴唇贴着跳动的脉搏，一边…`），不再只剩动作。
3. **问题②/③**：分槽展示前段无尾句号 + 用 `AND_TRACK_TEMPLATES` 连接词（非「且」）；合并句/导出仍正常。
4. **问题④**：旅客体位被配合后，玩家面板下一次派生基准随体位变化（日志 `[旅客体位/回写] … 玩家共享体位基准=…`），`sustain_command` 更新。
5. **问题⑤**：旅客候选池不再出现「火车便当（主动）到火车便当（被动）」类转换令；体位指令生效后有 20 回合冷却（期间只出单段动作），冷却后恢复体位选择。
