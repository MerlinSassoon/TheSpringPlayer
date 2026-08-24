# 模拟器 UI 驱动验收（UI-Drive Acceptance via HarmonyOS Emulator）

> **用途**：在 **DevEco Studio + HarmonyOS 模拟器（Pura 90 · API 24）** 上用「编译 → 装包 → 启动 → UI 驱动 → 文本/UI 树断言」的闭环，对本项目功能（尤其**旅客自动化 + 双指令机制**）做**运行期验收**。
> **定位**：本文是「真机验收」在**无签名 / 无真机**前提下的可执行替代路径（模拟器放行未签名 hap）。服务于 [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md) §10 的待办，作为该验收的实际操作手册。
> **关联**：工具链体检见 `hms_setup`；日志还原链路见 [`LOG_GUIDE.md`](LOG_GUIDE.md)；系统状态见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md) §1.2/§4.2。

---

## 0. 一句话

**不用真机、不用签名，也能把游戏从主菜单一路驱动到「局内双指令回合」，并对前端渲染的文本做「与预期一致」的断言。** 关键前提：**模拟器接受未签名 hap**（真机装包会因签名 profile 未绑定报 9568332，见 [技能: hdc-bridge] 实测经验）。

---

## 1. 前提与环境（已验证）

| 项 | 值 | 来源 |
|---|---|---|
| 模拟器 | DevEco Studio 内置模拟器，型号 **Pura 90 · 6.1.1(24)**，`OpenHarmony-6.1.1.125`，API 24，屏幕 `1320×2856` | `hdc param get const.product.name` ⇒ `emulator` |
| 设备 | `127.0.0.1:5555`（TCP Connected；**正是该模拟器**，非实体机） | `hdc list targets` |
| hdc | `D:\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe`（Ver 3.2.0d） | `hms_setup doctor` |
| SDK | API 24；项目/设备/SDK `targetApi=24` 无 mismatch | `hms_setup` |
| 构建 | hvigorw 后端（`D:\DevEco Studio\tools\hvigor\bin\hvigorw.bat`）；devecocli **未安装**，插件自动回退 hvigorw | `hms_build` |
| 签名 | `build-profile.json5` 的 `signingConfigs:[]`（**无签名**）→ 产物 `entry-default-unsigned.hap`；**模拟器可装** | 编译日志 + `hdc install` |

> ⚠️ **签名为本项目硬堵点但被模拟器绕过**：真机需 `devecocli signature generate`（要求 `auth login` 浏览器 OAuth，Agent 无法代办）。模拟器验收**不需要签名**。

---

## 2. 驱动能力与断言方式（hdc-bridge + harmonyos-dev-mcp-for-dsh）

> 两套工具链可互补，目标一致：**「定位 → 点击 → 读文本」闭环**。

### 2.1 两种驱动通道

| 通道 | 工具 | 形态 | 用在哪 |
|---|---|---|---|
| **文本/坐标 UI 树** | `hdc_ui_dump`(扁平文本) + `hdc_ui_find`/`hdc_ui tap` | 设备侧 `uitest dumpLayout` 文本节点 | 快速看有什么控件、点哪个 |
| **结构化 UI 树**（推荐） | `mcp__harmonyos__get_ui_tree` / `find_elements` / `wait_for_element` / `click` | 返回**带 text、ID、compid、left/top/width/height、clickable 的节点树 + 可复用 element_handle** | 精确定位 + 按句柄点击，无需手算坐标 |

### 2.2 断言方式（与"预期文本一致"的核心）

- **文本节点级断言**：`get_ui_tree` / `hdc_ui_dump` 返回的是**字符串节点**（非 OCR），可直接比对 `scenarios_interaction.json` 文本库的预期词条、双指令合并句的**体位唯一渲染 / 连接词 / 句号归一**等。
- **截图补充**（可选）：`hdc_screenshot` → 存 workspace 由人查看（布局/双 Span 分槽/颜色）；当前模型若未开放图像输入，`read_image` 会拒绝，文本级断言不受影响。

### 2.3 注意
- **App 会在无操作后退到桌面**：`get_ui_tree` 报 `WINDOW_NOT_FOUND` 或 `list_windows` 只见 `com.ohos.sceneboard` 时，先用 `hdc_app start` 拉回前台再驱动。
- **冷启动首次 dump 可能 `nodeCount 0`**（UI 未完成布局）：等 3–5s 后再 dump，**不代表 app 启动失败**（app 进程已 `pidof` 存活）。
- **模拟器 shell 是 `sh`**：不要用 PowerShell 命令（`Select-Object` 等不可用）。

---

## 3. 已跑通路径（基线，本会话验证）

> 一路从主菜单驱动进入**「捏塑你的形象」角色创建页**，表单/校验/弹窗交互均跑通。**未走到局内**（当前停在被"玩家 3/3 上线"拦在创建环节）。

| 步骤 | 操作 | 观测（断言） |
|---|---|---|
| 0 | 确认设备/窗口 | `list_devices` → emulator @ `127.0.0.1:5555`；`list_windows` 确认 app 在前台或 `hdc_app start` |
| 1 | 主菜单 | `get_ui_tree` 抓到：标题 **弦之弹奏者 / The String Player / v1.0.0**，菜单 **开始新游戏/继续游戏/创建新玩家/游戏设置/制作人员** |
| 2 | 点「开始新游戏」 | `click(text=开始新游戏)` → 进入 **捏塑你的形象**（CharacterCreate）。**8-18 历史崩溃 `needCollapse length of undefined` 在本次未复现** ✅ |
| 3 | 看表单 | `hdc_ui_dump`：姓名(hint 竹青/月影)/性格 6 项/职业 6 项/词条 6 项/「捏塑完成」 |
| 4a | 直接「捏塑完成」 | 弹窗「**请至少选择性格和职业**」→ 校验逻辑真实生效 ✅ |
| 4b | 选性格+职业 | `click(清冷禁欲)`+`click(骑士)` → 标题下回显「**清冷禁欲 \| 骑士**」✅ |
| 4c | 再「捏塑完成」 | 弹窗「**无法创建：最多只能创建 3 名玩家，已达到上限。**」→ **玩家槽满，创建被数据拦截**（非 UI 能力问题） |

> **堵点**：模拟器上已有 3 名存量玩家存档，`mode=player` 创建达上限。若要**从零创建**进局，需先清理存档（如 `bm clean -d com.example.stringplayer`）；或直接走 §4 **指定路径（读已有存档）** 绕过。

---

## 4. 指定进入局内路径（拟验收操作手册）

> 用户指定的验收进入路径：**读已有玩家存档「林安」**，绕开创建，直达局内。按此逐步执行并断言。带 * 的断言项是验收重点。

| 步 | 操作（工具） | 期望 UI / 断言 |
|---|---|---|
| ① | `hdc_app start com.example.stringplayer`（确保前台） | 主菜单：弦之弹奏者 |
| ② | `click(text=继续游戏)` | 进入存档选择页（玩家槽列表） |
| ③ | 定位玩家槽 **林安**（含 id 形如 `#1d2am24n`） | 该槽出现在「林安」名下 |
| ④ | 进入该槽的**第一个存档槽**（时间戳 **2026-8-24 15:29**） | 该槽可见且非空 |
| ⑤ | `click(text=载入 / 该槽加载入口)` | 载入该存档，回到**大厅 GameHub**（横滑轮盘 + 四入口） |
| ⑥ | `click(text=约会)` | 进入约会选择页（选约会对象 = 旅客） |
| ⑦ | `click(text=搭讪)` | 弹出预设动作选择（`GameRelax` 场景动作库） |
| ⑧ | `click(text=亲吻嘴唇)`（预设动作） | 发起搭讪；旅客配合判定后**进入局内 GameMain** |
| ⑨ | **进局首回合** | *玩家带入令 X 入对话流；旅客首个 B 弹窗「旅客想B」（`beginEntryTravelerTurn`）* |
| ⑩ | `get_ui_tree` / `hdc_ui_dump` 抓对话流文本 | *双 Span 分槽保留玩家段+旅客段、连接词、句号归一、体位唯一渲染* —— 与文本库预期比对 |

> 断言细项对照 [`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md) §10 验收清单（配合 B 弹窗、两拍时序、体位回写/唯一渲染、空间兼容双向、视角口径 A、拒绝统计/坚持/存读档）。

---

## 5. 待办 / 说明

- [ ] 按 §4 跑完指定路径后，回填每步**实际观测**（列 `期望/实际`）。
- [ ] 局内文本断言：比对 `scenarios_interaction.json` 预期 vs UI 树节点字符串。
- [ ] 若需**从零创建**角色：先 `bm clean -d`（模拟器测试环境破坏性操作，不碰真实数据）。
- [ ] 如需截图证据：`hdc_screenshot` 存 workspace 由人查看（当前模型无图像输入时 `read_image` 拒绝，文本断言不受影响）。

---

## 6. 相关文档
- 实现现状/验收清单：[`TRAVELER_AUTOMATION_IMPL.md`](TRAVELER_AUTOMATION_IMPL.md) §10
- 日志（还原一场完整交互）：[`LOG_GUIDE.md`](LOG_GUIDE.md)
- 进度与占位：[`PROJECT_STATUS.md`](PROJECT_STATUS.md) §1.2/§4.2
- 项目导航：[`../README.md`](../README.md)
