// pages/GameMain.ets
// 约会主界面：专注「编排」——拿 session 快照 → 刷 @State → 展示 UI。
// 双主体结算 / 冷却 / 射精等业务逻辑已抽离到 managers/DateSessionManager.ets。
// CommandPanel 不再直接依赖 TameDataManager，所有数据经本页注入、操作经回调上抛。
import { StatusBar } from '../components/gameMainComponents/StatusBar'
import { ScenarioInteractionArea } from '../components/gameMainComponents/ScenarioInteractionArea'
import { CommandPanel } from '../components/gameMainComponents/CommandPanel'
import { DateSessionManager, DateSessionSnapshot } from '../managers/DateSessionManager'
import { decodeSceneAction, sceneInitiatedByTraveler } from '../managers/CommandRouter'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'
import { AppExit } from '../utils/AppExit'
import { Runtime } from '../utils/Runtime'
import { NovelExporter } from '../utils/NovelExporter'
import { CommandState } from '../managers/CommandSystem'
import { travelerTrace } from '../utils/DebugLog'

@Entry
@Component
struct GameMain {
  // ===== 会话管理层（方案A：业务编排收敛到 Manager） =====
  private session: DateSessionManager | null = null
  private characterManager: CharacterManager = CharacterManager.getInstance()
  private hostContext?: Context
  // 确认指令的处理器（由 CommandPanel 在 aboutToAppear 中登记，供确认按钮调用）
  private confirmCommand: () => void = () => {};

  @State textList: string[] = [];
  @State textParagraph: string = ''
  @State commandText: string = ''
  @State LoadedData: boolean = false;
  // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span] 前台分槽展示：旅客段（最新已揭示旅客动作；拍1 不覆盖）。
  //   对应 DateSessionSnapshot.travelerText；供 ScenarioInteractionArea 双 Span 第二段展示。
  @State travelerDisplay: string = ''
  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 双 Span 衔接连接词（来自 AND_TRACK_TEMPLATES 随机连接符），
  //   替换展示层硬编码「且」；对应 DateSessionSnapshot.dualConnector。
  @State connectorDisplay: string = ','

  // ===== 旅客自动化：回合状态 =====
  @State turnLabel: string = '你的回合'
  @State refusalInfo: string = ''
  // 旅客阶段弹窗
  @State showTravelerPrompt: boolean = false
  @State travelerPromptText: string = ''
  // 当前是否处于「可发指令」的玩家回合（用于提示）
  @State isPlayerTurn: boolean = true

  // ===== UI 状态（仅展示用途，由 session 快照刷新） =====
  // 约会对象
  @State character: CharacterInstance | undefined = undefined
  @State pleasureBar: number = 0
  @State pleasureBarCap: number = 100
  @State lustMultiplier: number = 0
  @State energy: number = 0
  @State energyCap: number = 10
  @State stamina: number = 100
  @State staminaCap: number = 100
  @State ejacCools: number = 0
  // 玩家
  @State playerRef: CharacterInstance | undefined = undefined
  @State playerPleasureBar: number = 0
  @State playerPleasureBarCap: number = 100
  @State playerLustMultiplier: number = 0
  @State playerEnergy: number = 0
  @State playerEnergyCap: number = 10
  @State playerStamina: number = 100
  @State playerStaminaCap: number = 100

  // ===== CommandPanel 数据注入（从 session/数据门面获取一次后注入组件） =====
  @State categoryList: string[] = []
  @State categoryParts: string[][] = []
  @State optionPartsData: Record<string, Record<string, string[]>[]> = {}

  async aboutToAppear() {
    this.hostContext = Runtime.contextOf(this.getUIContext())
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    console.log('[GameMain] 路由参数原始值:', JSON.stringify(params))

    if (this.hostContext) {
      const characterId = params && params['characterId'] ? params['characterId'] : ''
      // 方案A：由 DateSessionManager 统一完成初始化与双主体业务编排
      this.session = await DateSessionManager.create(
        this.hostContext as Context,
        characterId,
        (id: string) => this.characterManager.getCharacter(id)
      )

      // 从 session 取角色引用（用于 UI 展示）
      this.character = this.session.getPartner()
      this.playerRef = this.session.getPlayer()

      // 注入 CommandPanel 所需数据（方案C：数据由父级注入，组件不直接 getInstance）
      const tdm = this.session.getTameDataManager()
      this.categoryList = tdm.getCategoryList()
      this.categoryParts = tdm.getCategoryParts()
      this.optionPartsData = tdm.getOptionPartsData()

      // 旅客自动化：进入局内回合（设置 in_round，初始玩家回合）
      this.session.setPhaseInRound()
      // 先以基准快照刷新 UI（turn=player 基线），再应用场景带入的初始指令状态
      this.applySnapshot(this.session.getSnapshot())
      // 若从场景（GameRelax）带入初始指令，则先执行该玩家指令复账后再开始回合
      this.tryApplySceneAction(params)
    }

    this.LoadedData = true;
  }

  // 从场景带入的玩家初始指令（预设动作）：在 GameMain 内复账并作为第一条玩家指令
  // [DUAL_ACTOR_COMMAND §13.2 问题②] 进局带入手动（如「亲吻嘴唇」）不再用 playerExecuteCommand 单独复账落文本，
  // 而是经 stageSceneActionX 暂存为双指令「玩家单令基准 X」，并把 X 首句带入对话流；后续由旅客后台配合/玩家面板动作并入首回合。
  private tryApplySceneAction(params: Record<string, string>): void {
    if (!this.session) return
    // [REVIEW M7] 经 CommandRouter.decodeSceneAction 还原进局初始指令（内含「sceneStateKind !== 'normal'」gate 逻辑）。
    const state = decodeSceneAction(params)
    if (!state) return
    if (sceneInitiatedByTraveler(params)) {
      // 旅客反搭讪动作暂存，交由玩家弹窗响应（配合→acceptAsPlayer 复账进回合）
      this.session.setTravelerPending(state)
      this.travelerPromptText = this.buildTravelerPrompt(state)
      this.showTravelerPrompt = true
      this.turnLabel = '旅客的回合'
      this.isPlayerTurn = false
    } else {
      // 玩家预设动作：以 X 基准持有 + 数值复账 + X 首句入对话流（§13.3 问题②）
      const snap = this.session.stageSceneActionX(state)
      this.applySnapshot(snap)
      if (snap.staminaExhausted) {
        this.checkStaminaExit()
        return
      }
      // [DUAL_ACTOR_COMMAND §15.2 问题①] 进局首回合立即生成旅客 B 并弹「旅客想 B」配合/拒绝窗：
      // 以带入令 X 为基座 beginEntryTravelerTurn 翻 turn→traveler；配合后经 acceptAsPlayer 拼首个 XA+B。
      const entrySnap = this.session.beginEntryTravelerTurn(state)
      this.applySnapshot(entrySnap)
      const ts = this.session.getTravelerState()
      if (ts) {
        this.travelerPromptText = this.buildTravelerPrompt(ts)
        this.showTravelerPrompt = true
        this.isPlayerTurn = false
        this.turnLabel = '旅客的回合'
      }
    }
  }

  // [REVIEW S3] 委托 session 的 TameDataManager.stateLabel 单一真源（收敛 CommandSystem/GameMain 重复 label）。
  private sceneLabel(state: CommandState): string {
    if (this.session) {
      return this.session.getTameDataManager().stateLabel(state)
    }
    // 兜底（session 未就绪时；正常流程均有 session）
    if (state.segments.length > 0) {
      const s = state.segments[0]
      return `${s.action}${s.start}${s.end ? '到' + s.end : ''}`
    }
    return state.posture || ''
  }

  // [REVIEW S3] 旅客「想X」提示句单一构造（收敛 3+ 处 `${name}想${sceneLabel}` 重复）。
  private buildTravelerPrompt(state: CommandState): string {
    return `${this.character?.name ?? '旅客'}想${this.sceneLabel(state)}`
  }

  // [REVIEW M8] 纯渲染回合状态：以快照为准。
  //   移除旧单指令生成器调用 `beginTravelerTurn()`（双指令两拍已用 `beginTravelerTurnDual`，此调用为死代码，
  //   且其 else 分支「无候选时置玩家 UI 却不翻 session turnOwner」会造成 UI/session 失步），
  //   改由 `applySnapshot`（数值/回合刷新单一入口，已置 isPlayerTurn/turnLabel/refusalInfo）统一驱动。
  //   调用方 acceptTraveler/refuseTraveler 时 session turnOwner 已为 'player'，此路径不再生成旅客指令。
  private refreshTurnState(): void {
    if (!this.session) return
    const s = this.session.getSnapshot()
    this.applySnapshot(s)
    // 提前结束检查（拒绝连续达阈值 + 概率命中）
    if (this.session.shouldEarlyEnd()) {
      this.checkEarlyEnd()
    }
  }

  // 玩家配合旅客指令
  private acceptTraveler(): void {
    this.showTravelerPrompt = false
    if (!this.session) return
    const snap = this.session.acceptAsPlayer()
    this.applySnapshot(snap)
    if (snap.staminaExhausted) {
      this.checkStaminaExit()
      return
    }
    this.refreshTurnState()
  }

  // 玩家拒绝旅客指令
  private refuseTraveler(): void {
    this.showTravelerPrompt = false
    if (!this.session) return
    const snap = this.session.refuseAsPlayer()
    this.applySnapshot(snap)
    this.refreshTurnState()
  }

  // 提前结束（拒绝连续达阈值 + 概率命中）→ 回大厅
  private checkEarlyEnd(): void {
    this.getUIContext().showAlertDialog({
      title: '约会提前结束',
      message: '连续的拒绝让你失去了兴致，约会提前结束。',
      autoCancel: false,
      alignment: DialogAlignment.Center,
      confirm: {
        value: '返回大厅',
        action: () => {
          this.getUIContext().getRouter().back()
        }
      }
    })
  }

  // 拦截系统返回键：弹出退出确认框（返回 true 阻止 pop 页面栈）
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  // ===== 方案A：统一通过 DateSessionManager 执行指令与结算 =====

  /**
   * 面板确认指令后的统一入口（DUAL_ACTOR_COMMAND §4 双指令回合驱动；§13.3 两拍时序修正）：
   *   拍1（本方法）：玩家在面板确认 A → 旅客后台生成 B（beginTravelerTurnDual 空间兼容/对偶）一次 → executeDualCommand
   *      只结算玩家侧动作并展示「X+A」首拍 → 翻 turn→traveler。
   *   拍2（浏览器弹窗「旅客想B」配合/拒绝）：配合 → acceptAsPlayer 结算旅客 B 并展示「XA+B」；拒绝 → 不并 B。
   *   每回合旅客动作 B 只生成一次（beginTravelerTurnDual），不再经 beginTravelerTurn 重新生成，消灭同拍双生成噪音。
   * 现有严格交替单指令路径（playerExecuteCommand）保留，供拒绝/降级场景回退。
   */
  private handleCommandExecute(categoryIndex: number, categoryItem: string, optionParts: string): void {
    if (!this.session) {
      return
    }
    const tdm = this.session.getTameDataManager()
    const level = this.playerLevel()
    tdm.getCurrentCommand(categoryIndex, categoryItem, optionParts, level)
    let playerCmd = tdm.currentCommand

    // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 玩家侧空间兼容前置过滤：旅客此刻占位时，
    // 玩家新动作段若空间冲突则降级（§2.3 语义，沿用 playerCmd 形态）。
    if (playerCmd) {
      playerCmd = this.session.applyPlayerDualReach(playerCmd)
    }

    // 数据流日志：玩家从面板选中的（派生后）结构化指令
    travelerTrace(`[玩家操作] 面板选中 category=${categoryIndex}/${categoryItem}/${optionParts} → 玩家令：${tdm.renderState(playerCmd)}（等级${level}派生）`)

    // 拍1：旅客后台生成动作 B（空间兼容 / 体位对偶 / 降级）一次；无可派生时回退为重复玩家令（§2.3）。
    const travelerCmd = this.session.beginTravelerTurnDual(playerCmd)
    const travelerState: CommandState = travelerCmd ? travelerCmd : playerCmd

    // 渲染两令完成句（§11.2 口径 A：玩家视角恒为「你」→ 玩家令 origin=你/target=对象名，旅客令 origin=对象名/target=你）
    // [DUAL_ACTOR_COMMAND §17.2 问题②] 玩家句作为双指令拼贴的**前段 {a}**，渲染时去 result（不含反应收束语素），
    //   避免「，同时{旅客段}」前提前出现「反应收束」语义；旅客句为后段 {b} 保留 result 作整句收尾。
    const partnerName = this.character?.name ?? '旅客'
    const playerText = tdm.renderParagraphFor(playerCmd, '你', partnerName, { withoutResult: true })
    const travelerText = tdm.renderParagraphFor(travelerState, partnerName, '你')

    // 数据流日志：两令单句文本已产
    travelerTrace(`[文本产出] 玩家句「${playerText.replace(/\n/g, '')}」 · 旅客句「${travelerText.replace(/\n/g, '')}」`)

    // 拍1：双指令拼贴（只结算玩家侧动作，展示 X+A 首拍）→ 翻 turn→traveler → 弹旅客「想B」（拍2 的配合/拒绝由 acceptAsPlayer/refuseAsPlayer 处理）
    const snap = this.session.executeDualCommand(playerCmd, travelerState, playerText, travelerText)

    // 体力耗尽检查（由页面做 UI 提示）
    if (snap.staminaExhausted) {
      this.checkStaminaExit()
      return
    }

    // 拍2 触发：翻 turn→traveler，复用已生成的 B（不重新生成），弹「旅客想 B」配合/拒绝窗
    this.session.setTurnOwnerForRound('traveler')
    this.applySnapshot(this.session.getSnapshot())
    const ts = this.session.getTravelerState()
    if (ts) {
      this.travelerPromptText = this.buildTravelerPrompt(ts)
      this.showTravelerPrompt = true
    }
  }

  /**
   * 供 CommandPanel 查询某选项是否可派生（方案C：回调上抛，组件不直接依赖 Manager）
   * V2 语义：仅基础可达/合法才 false（置灰）；等级受限经降级派生仍返回 true。
   * [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 叠加玩家侧空间兼容约束：旅客此刻占位时，
   *   空间不可达的玩家部位也置灰（isPlayerCandidateSpatiallyAllowed）。
   */
  private handleCanDerive(categoryIndex: number, categoryItem: string, optionParts: string): boolean {
    if (!this.session) {
      return true
    }
    if (!this.session.getTameDataManager().canDerive(categoryIndex, categoryItem, optionParts, this.playerLevel())) {
      return false
    }
    return this.session.isPlayerCandidateSpatiallyAllowed(categoryIndex, categoryItem, optionParts)
  }

  // V2 情欲专精：读取「指令发出者（玩家）」lustLevel 作为降级档；session/player 缺失时按 1（最低档）兜底。
  private playerLevel(): number {
    const player = this.session ? this.session.getPlayer() : undefined
    return (player && player.lustLevel) ? player.lustLevel : 1
  }

  /**
   * 供 CommandPanel 生成指令文本预览（方案C：回调上抛）
   */
  private handleOrganizeLanguage(categoryIndex: number, characterName: string): string {
    if (!this.session) {
      return ''
    }
    // §11.2 口径 A：玩家独立确认/预览的文本在玩家视角下恒为「你」做发起者（origin=你、target=约会对象名）
    return this.session.getTameDataManager().organizeLanguage(categoryIndex, characterName, '你')
  }

  /**
   * 应用 DateSessionManager 快照到 @State（UI 刷新单一入口）
   */
  private applySnapshot(s: DateSessionSnapshot): void {
    // 约会对象
    this.pleasureBar = s.partnerPleasureBar
    this.pleasureBarCap = s.partnerPleasureBarCap
    this.lustMultiplier = s.partnerLustMultiplier
    this.energy = s.partnerEnergy
    this.energyCap = s.partnerEnergyCap
    this.stamina = s.partnerStamina
    this.staminaCap = s.partnerStaminaCap
    this.ejacCools = s.partnerEjacCools
    // 玩家
    this.playerPleasureBar = s.playerPleasureBar
    this.playerPleasureBarCap = s.playerPleasureBarCap
    this.playerLustMultiplier = s.playerLustMultiplier
    this.playerEnergy = s.playerEnergy
    this.playerEnergyCap = s.playerEnergyCap
    this.playerStamina = s.playerStamina
    this.playerStaminaCap = s.playerStaminaCap
    // 回合状态（旅客自动化）
    this.isPlayerTurn = s.turn === 'player'
    this.turnLabel = s.turn === 'player' ? '你的回合' : '旅客的回合'
    this.refusalInfo = `拒绝：连续 ${s.refusalConsecutive} / 累计 ${s.refusalTotal}`
    // [DUAL_ACTOR_COMMAND §7] 双指令拼贴/最近动作演绎文本：快照携带时统一入对话流
    const dual = (s.dualText ?? '').trim()
    const actionTxt = (s.lastActionText ?? '').trim()
    const merged = dual.length > 0 ? dual : actionTxt
    if (merged) {
      // 历史栈/小说导出保持「合并为一整句」（§17.4 耦合确认）：merged 句入 list（NovelExporter 用）。
      if (this.textList.length === 0 || this.textList[this.textList.length - 1] !== merged) {
        this.textList.push(merged)
      }
    }
    // [DUAL_ACTOR_COMMAND §17.4 问题③ 双Span] 前台展示：Span A = 玩家段（s.playerText，去 result + 尾句号归一，避免与旅客段重复）；
    //   无玩家段（非双指令常规句）时退回 merged 作为 Span A；Span B = 旅客段（s.travelerText，独立保留，拍1 不覆盖）。
    const playerSeg = (s.playerText ?? '').trim()
    const spanA = playerSeg.length > 0 ? playerSeg : merged
    if (this.textParagraph !== spanA) {
      this.textParagraph = spanA
    }
    const tvText = (s.travelerText ?? '').trim()
    if (this.travelerDisplay !== tvText) {
      this.travelerDisplay = tvText
    }
    // [DUAL_ACTOR_COMMAND §19] 分槽展示连接词随快照 dualConnector 刷新（无旅客段时保持默认逗号而不显示第二段）。
    const conn = (s.dualConnector ?? '').trim()
    if (conn.length > 0 && this.connectorDisplay !== conn) {
      this.connectorDisplay = conn
    }
    // 问题①：射精小说导出改由「事务快照」事件驱动（原挂在 onConfirm 双通道上，已移除）
    if (s.ejacTriggered) {
      this.onEjacTriggered()
    }
  }

  // [REVIEW Low] 射精事件 → 导出小说（独立回调，不在 applySnapshot 内 fire-and-forget；writeTxt 本身内部 try/catch）。
  private onEjacTriggered(): void {
    const ctx = this.hostContext
    if (!ctx) return
    const filePath = ctx.filesDir + '/novel.txt'
    NovelExporter.writeTxt(ctx, filePath, this.textList).catch((err: Error) => {
      console.error('[GameMain] 小说导出异常:', JSON.stringify(err))
    })
  }

  // 体力耗尽：提示并返回 Hub
  private checkStaminaExit(): void {
    // getUIContext().showAlertDialog 替代已废弃的 AlertDialog.show（API 18 起废弃）
    this.getUIContext().showAlertDialog({
      title: '体力耗尽',
      message: '约会对象的体力已耗尽，本次性交结束。',
      autoCancel: false,
      alignment: DialogAlignment.Center,
      confirm: {
        value: '返回大厅',
        action: () => {
          this.getUIContext().getRouter().back()
        }
      }
    })
  }

  // 中断性交场景、返回 Hub 页面（由 ScenarioInteractionArea 的「离开」按钮触发）
  private returnToHub(): void {
    // 离开前二次确认，避免误触中断性交场景
    this.getUIContext().showAlertDialog({
      title: '离开',
      message: '是否离开本次场景并返回大厅？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确定离开',
        action: () => {
          this.getUIContext().getRouter().back()
        }
      }
    })
  }

  build() {
    Stack() {
      Column() {
        // 当前人物状态栏（三状态条）
        StatusBar({
          character: this.character,
          role: 'character',
          pleasureBar: this.pleasureBar,
          pleasureBarCap: this.pleasureBarCap,
          energy: this.energy,
          energyCap: this.energyCap,
          stamina: this.stamina,
          staminaCap: this.staminaCap
        })

        // 数据依赖区：仅在数据加载完成后再渲染，避免 CommandPanel 以空数据初始化
        // 导致默认选择失效、指令预览出现 undefined、对话区为空。
        if (this.LoadedData) {
          // 当前指令区域
          this.CurrentCommandArea()
          // 对话显示区域（含右上角确认 / 中止按钮）
          ScenarioInteractionArea({
            textParagraph: this.textParagraph,
            travelerText: this.travelerDisplay,
            connector: this.connectorDisplay,
            onConfirm: () => { this.confirmCommand() },
            onInterrupt: () => { this.returnToHub() }
          })

          // 玩家状态栏（玩家三状态条：独立于约会对象）
          StatusBar({
            character: this.playerRef,
            role: 'player',
            pleasureBar: this.playerPleasureBar,
            pleasureBarCap: this.playerPleasureBarCap,
            energy: this.playerEnergy,
            energyCap: this.playerEnergyCap,
            stamina: this.playerStamina,
            staminaCap: this.playerStaminaCap
          })

          // 指令面板
          CommandPanel({
            character: this.character,
            ejacCools: this.ejacCools,
              categoryList: this.categoryList,
              categoryParts: this.categoryParts,
              optionPartsData: this.optionPartsData,
            onRegisterConfirm: (handler) => {
              this.confirmCommand = handler
            },
            onConfirm: (textParagraph) => {
              // 问题①：onConfirm 现仅承载「初次展示/预览」文本（CommandPanel.initialize 初始预览）；
              // 指令确认文本统一经 applySnapshot（dualText/lastActionText）入对话流（且带末元素去重），
              // 避免双通道覆写。射精小说导出已移至 applySnapshot（按 ejacTriggered 事件触发）。
              // [REVIEW A4] 只 seed 展示 @State（textParagraph），**不再 push 到 textList 历史**——
              // 预览句可能是「尚未执行」的草稿，入历史会造成 scene-entry 时序把未执行预览句混入小说导出/历史。
              // 已执行文本由 applySnapshot（merged 句）统一入 list（含去重）。
              this.textParagraph = textParagraph
            },
            onChange: (commandText) => { this.commandText = commandText },
            onExecuteCommand: (categoryIndex, categoryItem, optionParts) => {
                this.handleCommandExecute(categoryIndex, categoryItem, optionParts)
              },
              onCanDerive: (categoryIndex, categoryItem, optionParts) => {
                return this.handleCanDerive(categoryIndex, categoryItem, optionParts)
              },
              onOrganizeLanguage: (categoryIndex, characterName) => {
                return this.handleOrganizeLanguage(categoryIndex, characterName)
              }
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.Background_color'))

      // ===== 旅客自动化：回合提示 / 拒绝统计 =====
      Column() {
        Text(this.turnLabel)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isPlayerTurn ? '#533483' : '#e94560')
          .padding(6)
          .backgroundColor($r('app.color.Card_base_color'))
          .borderRadius(8)
        if (this.refusalInfo) {
          Text(this.refusalInfo)
            .fontSize(12)
            .fontColor($r('app.color.Card_text_color_secondary'))
            .padding({ left: 6, right: 6, top: 2 })
        }
      }
      .position({ x: '0%', y: '0%' })
      .margin({ top: 10, left: 10 })
      .alignItems(HorizontalAlign.Start)

      // ===== 旅客阶段弹窗（玩家配合/拒绝）=====
      if (this.showTravelerPrompt) {
        this.buildTravelerDialog()
      }

      if (!this.LoadedData) {
        this.LoadingData()
      }
    }
  }

  @Builder
  CurrentCommandArea(){
    Column() {
      Row() {
        Text(this.commandText)
          .fontSize(18)
          .fontColor($r('app.color.Card_text_color_orange'))
          .fontWeight('bold')
          .padding(5)
          .backgroundColor(Color.Transparent)
        // [REVIEW Low] 用 isPlayerTurn 布尔判旅客回合，不再用展示串 turnLabel 做逻辑（避免耦合中文文案）。
        if (!this.isPlayerTurn) {
          Text('旅客动作')
            .fontSize(12)
            .fontColor('#e94560')
            .padding({ left: 8 })
        }
      }
    }
  }

  @Builder
  buildTravelerDialog() {
    Column({ space: 16 }) {
      Text('旅客的回合')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.Card_text_color_main'))
      Text(this.travelerPromptText)
        .fontSize(15)
        .fontColor($r('app.color.Card_text_color_main'))
        .textAlign(TextAlign.Center)
      Text('是否配合旅客的动作？')
        .fontSize(13)
        .fontColor($r('app.color.Card_text_color_secondary'))
      Row({ space: 12 }) {
        Button('拒绝')
          .layoutWeight(1)
          .height(46)
          .fontSize(16)
          .backgroundColor('#666666')
          .onClick(() => { this.refuseTraveler() })
        Button('配合')
          .layoutWeight(1)
          .height(46)
          .fontSize(16)
          .backgroundColor('#e94560')
          .onClick(() => { this.acceptTraveler() })
      }
      .width('100%')
    }
    .width('78%')
    .padding(20)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(14)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .shadow({ radius: 30, color: $r('app.color.Component_Shadow'), offsetX: 0, offsetY: 10 })
    .position({ x: '50%', y: '50%' })
    .translate({ x: '-50%', y: '-50%' })
  }

  @Builder
  LoadingData() {
    Column() {
      Text('加载中...') {}
      .fontSize(48)
      .fontColor($r('app.color.Card_text_color_main'))
      .backgroundColor($r('app.color.Background_color'))
    }
  }
}
