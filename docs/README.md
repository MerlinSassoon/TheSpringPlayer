# StringPlayer（弦之弹奏者 · The String Player）

一款基于 **HarmonyOS（OpenHarmony / ArkTS · ArkUI）** 开发的成人向互动约会游戏。核心是「指令 + 数值」引擎：玩家扮演「弦之弹奏者」，以可派生指令与**异界旅客（约会对象）**展开性爱互动，并同步管理玩家与约会对象**双主体的独立数值链路**。

> 灵感来源：`高维俯视者途径（爱潜水的乌贼）` 与 `eraQueenA+ 楼兰汉化版`。

---

## 一、项目定位

| 维度 | 内容 |
|---|---|
| **形式** | HarmonyOS 手机应用（`deviceTypes: ["phone"]`），ArkTS + ArkUI 声明式 UI |
| **玩法核心** | 指令串驱动的性爱互动：每条指令 = 体位 + 动作段（亲吻/爱抚），经**派生 / 校验 / 数值结算 / 文本渲染**闭环 |
| **数值追求** | 玩家与约会对象**双主体独立数值**：欢愉 / 精力 / 体力 三状态条各自结算，性器官敏感度差异决定实际感受 |
| **世界观** | 玩家为「弦之弹奏者」，约会对象为被捕获的「异界旅客」，通过大厅横滑轮盘管理与进行约会 |
| **开发原则** | 小步、可构建、行为可控；每一项推进都是「让占位系统变成真实逻辑」，而非仅调整占位数值 |

---

## 二、文档导航（先读这里）

> 当前进度与所有占位辨析的**唯一真源**是 [`current/PROJECT_STATUS.md`](current/PROJECT_STATUS.md)；架构分层与模块梳理的**唯一真源**是 [`current/ARCHITECTURE.md`](current/ARCHITECTURE.md)。**每个落地系统一个独立文档**，本文档只做导航，不再罗列系统清单。

| 文档 | 位置 | 职责（唯一理解源） |
|---|---|---|
| **当前进度快照 / 占位辨析 / 待办路线** | [`current/PROJECT_STATUS.md`](current/PROJECT_STATUS.md) | 已实现 vs 占位系统、魔法数值辨析、推进方向 |
| **架构分层与依赖** | [`current/ARCHITECTURE.md`](current/ARCHITECTURE.md) | 页面/组件/管理/模型/配置/工具分层、模块职责、数据流 |
| **数值系统（指令/结算）** | [`current/NUMERIC_SYSTEM.md`](current/NUMERIC_SYSTEM.md) | 指令派生规则、乘区公式、双主体结算 |
| **词条系统** | [`current/TRAIT_SYSTEM.md`](current/TRAIT_SYSTEM.md) | 词条数据聚合/数值注入、功能（编辑/删除/挂载/展示）、UI 交互、待办 —— 词条系统唯一源 |
| **词条库（数据清单）** | [`current/TRAIT_LIBRARY.md`](current/TRAIT_LIBRARY.md) | eraQueenA+ 采风素质/称号内化的词条清单与数值真源（已接入 `DEFAULT_TRAITS`；新增/调整数值维护入口） |
| **人物系统** | [`current/CHARACTER_SYSTEM.md`](current/CHARACTER_SYSTEM.md) | 角色数据模型/管理层/面板 UI 定制（词条、部位敏感度）、职业性格定位、人物占位 |
| **情欲专精等级系统** | [`current/LUST_LEVEL_SYSTEM.md`](current/LUST_LEVEL_SYSTEM.md) | 按 `lustLevel` 降级派生指令、进局计数/升级（100/500）、v1 置灰方案废弃留档 |
| **文本系统（含文本库结构化）** | [`current/TEXT_SYSTEM.md`](current/TEXT_SYSTEM.md) | 指令空间硬约束、文本生成组合、文本库结构化 schema（§4）、文本待办 |
| **旅客自动化系统（设计规范）** | [`current/TRAVELER_AUTOMATION.md`](current/TRAVELER_AUTOMATION.md) | 旅客自主行为闭环：定位/架构铁律、局外开场、双主体双指令回合、配合/拒绝、旅客生成器、AI/坚持、模块划分、规则冻结点、路线 —— 设计与规则唯一源 |
| **旅客自动化（实现现状）** | [`current/TRAVELER_AUTOMATION_IMPL.md`](current/TRAVELER_AUTOMATION_IMPL.md) | 代码现状：落地模块与文件、数据契约、双主体双指令拼贴、生成器、配合/拒绝/统计/会话态、日志、待办（真机验收） —— 实现唯一源 |
| **模拟器 UI 驱动验收（操作手册）** | [`current/UI_DRIVE_ACCEPTANCE.md`](current/UI_DRIVE_ACCEPTANCE.md) | 在模拟器（Pura 90 · API 24）用「编译→装包→启动→UI 驱动→文本断言」验收功能（无签名替代路径）；含已跑通路径 + 指定「继续游戏→林安→搭讪→亲吻嘴唇」进局路径 |
| **日志说明（数值/旅客自动化日志分类与开关）** | [`current/LOG_GUIDE.md`](current/LOG_GUIDE.md) | 统一日志门面 `DebugLog`、开关 `LOG_NUMERIC_DETAIL`/`LOG_TRAVELER_TRACE`、各日志标签含义 |
| **词条 删除功能 / 展示编辑挂载 v2（历史实现流水账）** | [`archive/TRAIT_DELETE_FEATURE.md`](archive/TRAIT_DELETE_FEATURE.md) · [`archive/TRAIT_VIEW_REFACTOR.md`](archive/TRAIT_VIEW_REFACTOR.md) | 已完成的子功能实现/重构流水账；当前结论已收敛至 [`TRAIT_SYSTEM.md`](current/TRAIT_SYSTEM.md) |
| **文本库结构化（方案二，原始稿）** | [`archive/REFACTOR_TEXT_SCHEMA.md`](archive/REFACTOR_TEXT_SCHEMA.md) | 结构化 schema 迁移的完整设计/论证；当前结论已并入 [`TEXT_SYSTEM.md`](current/TEXT_SYSTEM.md) §4 |
| **文本库方案一（历史归档）** | [`archive/REFACTOR_TEXT_ADAPTER.md`](archive/REFACTOR_TEXT_ADAPTER.md) | 已被方案二取代，仅作演进依据 |
| **存档页解耦（历史方案）** | [`archive/REFACTOR_SAVE_SLOT_SELECT.md`](archive/REFACTOR_SAVE_SLOT_SELECT.md) | 已完成的重构方案记录 |
| **旅客自动化 · 初版 A–E 落地快照（历史归档）** | [`archive/TRAVELER_AUTOMATION_LANDING.md`](archive/TRAVELER_AUTOMATION_LANDING.md) | 初版落地核心机制与文件映射（交付快照）；当前实现现状已并入 [`TRAVELER_AUTOMATION_IMPL.md`](current/TRAVELER_AUTOMATION_IMPL.md) |
| **双主体双指令拼贴（设计 + 5 轮修正流水账，历史归档）** | [`archive/DUAL_ACTOR_COMMAND.md`](archive/DUAL_ACTOR_COMMAND.md) | 双指令从设计到 5 轮修正的完整演进（含谬误订正、落地记录）；当前机制已并入 [`TRAVELER_AUTOMATION_IMPL.md`](current/TRAVELER_AUTOMATION_IMPL.md) §4 |
| **旅客自动化 · 代码复盘重构意见（历史归档）** | [`archive/REVIEW_TRAVELER_AUTOMATION.md`](archive/REVIEW_TRAVELER_AUTOMATION.md) | 全部核心源码复盘（正确性/结构债/架构合规/Medium）；已落地并收敛至 [`TRAVELER_AUTOMATION_IMPL.md`](current/TRAVELER_AUTOMATION_IMPL.md) |
| **采风参考：eraQueenA+ 词条系统** | [`references/eraQueenA+_词条_采风记录.md`](references/eraQueenA%2B_词条_采风记录.md) | 对 `references/` 下 eraQueenA+ 游戏「素質（词条）」系统的理解与迁移映射记录，供后续采风迁移入本项目词条系统的预备 |

---

## 三、构建与运行

- 目标平台：HarmonyOS（DevEco Studio / OpenHarmony SDK）。
- 工程为标准 Stage 模型 entry module：入口 `EntryAbility` → `pages/Index`。
- 单元测试框架：`@ohos/hypium` + `@ohos/hamock`（见 `oh-package.json5`，测试位于 `entry/src/test`）。
- 构建产物：`oh_modules`、`entry/.preview`（预览缓存）等为自动生成目录，勿手动编辑。

> 版本记录采用 `YYYYMMDD.1.NNN` 格式（日期 + 递增序号），由 git 提交注释维护，详见 `git log`。

---

*维护提示：本文档只维护「项目定位 + 文档导航 + 构建运行」，系统清单与进度一律指向唯一真源，避免多副本漂移。*
