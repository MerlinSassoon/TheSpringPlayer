# 双主体双指令 · 拼贴方案（DUAL_ACTOR_COMMAND · 设计留档）

> **状态：`⸙ 设计稿 / 待落地`**（本文件为方案讨论的收敛留档，供后续实施引用；非唯一真源，落地时再并入各系统文档）。
> **一句话**：把「旅客阶段 + 玩家阶段」从「严格交替、单主体单指令」演进为**局内一次双主体双指令拼贴**——两条各自独立的指令（分别约束/过滤/降级/算数值/产文本），以「且」关系拼贴为一条当前生效指令。
> 关联：指令派生状态机 [`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2；文本系统 [`TEXT_SYSTEM.md`](TEXT_SYSTEM.md)；旅客自动化 [`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md) / [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md)；部署路线 [`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4.2。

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
| `configs/TextTemplates.ets` | 新增 `AND_TRACK_TEMPLATES`（§5.3） |
| `configs/GameConfig.ets` / 新 `configs/DualReach.ets` | 空间兼容表数据集（§2.1）；相关阈值/参数 |
| `managers/CommandSystem.ets` | 空间兼容前置过滤 + 降级（§2.2/§2.3）；重复指令约束放宽（§2.4） |
| `managers/DateSessionManager.ets` | 双指令持有结构 `currentDual`（§4）；各自结算（§5.1）；拒绝/射精占位（§6）；消息产出（§7） |
| `managers/TravelerAutomationManager.ets` | 旅客单指令生成器与空间兼容交互（§3） |
| `configs/TextTemplates.ets` 主体注入 | 句首主语注入占位过渡（§5.2） |
| `pages/GameMain.ets` | `applySnapshot` 刷新 `lastActionText`；旅客/玩家指令文本入对话流（§7） |
| `entry/src/main/resources/rawfile/reachability.json` | 增补 `dual_reach`（§2.1） |
| `entry/src/main/resources/rawfile/scenarios_interaction.json` | 主体占位改造 **✅ 已由工作负责人自行完成**（`{origin}`/`{target}`，见 §5.2） |

---

## 9. 待办与押后项

**押后（工作负责人明确 record、非本次落地）：**
- [x] §2.3 / §2.4 重复指令**文本的特意匹配**（旅客侧无动作时降级为「重复当前指令」，该「重复」的文本需特意匹配——押后）。
- [x] §6 射精 / 拔出 / 拒绝的精细文本。

**已解决 / 澄清（工作负责人已确认）：**
- **文本库主体占位改造**：✅ 已解决。仅 7 个「我」，已手动替换为「你」；一组文本中「你/`{origin}`」只代表指令**发起者**，「他/`{target}`」只代表指令**接收者**，两者互斥、无混乱。已自行替换：发起者 → `{origin}`，接收者 → `{target}`；**仅文本中第一次出现的 `{target}` 替换为旅客名**。替换规则见 §5.2。
- **重复指令约束放宽**：✅ 澄清。放宽**与覆盖率工具无关**——这是**指令派生的约束规则**，并通过**提前置灰**的方式约束（`deriveActionState` 原地/重叠返回 `null` 的拦截属派生与置灰层，非文本生成/覆盖率层）。需作为派生约束 + 置灰机制理解，而非计入文本覆盖率回归。

---

## 10. 相关文档
- 指令派生状态机：[`NUMERIC_SYSTEM.md`](NUMERIC_SYSTEM.md) §2
- 文本系统 / 文本库结构化：[`TEXT_SYSTEM.md`](TEXT_SYSTEM.md) §2/§4/§5
- 旅客自动化设计与硬化：[`TRAVELER_AUTOMATION.md`](TRAVELER_AUTOMATION.md)（回合/配合拒绝冻结点）· [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md)
- 分层依赖铁律：[`ARCHITECTURE.md`](ARCHITECTURE.md) §0
- 进度与占位 → 落地后登记移除：[`PROJECT_STATUS.md`](PROJECT_STATUS.md) §4.2

---

*维护提示：落地时把本方案并入对应系统文档（数值/文本/旅客），并从 §9 押后项逐条勾除；保持「小步、可构建、行为可控」铁律。*
