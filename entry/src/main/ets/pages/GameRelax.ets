// pages/GameRelax.ets
// 休闲系统 · 场景入口（TRAVELER_AUTOMATION_IMPL.md §D4/D5/D8/D10）。
// 改造为场景列表（初版仅「酒吧」一个场景），展示在场可搭讪旅客：
//   - 玩家搭讪：选旅客 → 弹窗选预设约会动作 → 旅客配合则进 GameMain 回合，拒绝则停留场景。
//   - 旅客反搭讪：场景内规则触发 → 弹窗「旅客想{动作}」→ 玩家配合/拒绝（拒绝有惩罚）。
// 玩家侧响应弹窗占位（D7），不动现有约会 UI。
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'
import { SCENE_PRESET_ACTIONS, SCENE_BAR_NAME } from '../configs/ScenePresets'
import {
  ScenePresetAction
} from '../models/TravelerAutomation'
import { CommandState } from '../models/CommandTypes'
import {
  REFUSAL_PLEASURE_PENALTY, REFUSAL_ENERGY_PENALTY,
  TRAVELER_ANTI_PICKUP_DELAY_MS
} from '../configs/GameConfig'
import { AppExit } from '../utils/AppExit'
import { BattleEngine } from '../managers/BattleEngine'
import { TravelerAutomationManager } from '../managers/TravelerAutomationManager'
import { TameDataManager } from '../managers/TameDataManager'
import { encodeSceneAction, ROUTE_KEY_CHARACTER, ROUTE_KEY_INITIATOR } from '../managers/CommandRouter'
import { Runtime } from '../utils/Runtime'
import { travelerTrace } from '../utils/DebugLog'

@Entry
@Component
struct GameRelax {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private characterManager: CharacterManager = CharacterManager.getInstance()

  @State travelers: CharacterInstance[] = []
  @State selected: CharacterInstance | undefined = undefined
  // 场景信息（[REVIEW Low] 场景名取自 configs/ScenePresets.SCENE_BAR_NAME，不再页内硬编码）
  @State sceneName: string = SCENE_BAR_NAME

  // 预设动作弹窗（玩家搭讪选动作）
  @State showPresetDialog: boolean = false
  // 旅客反搭讪弹窗
  @State showPickupDialog: boolean = false
  @State pickupText: string = ''
  // 反搭讪动作状态
  private pickupState: CommandState | null = null
  // 信息提示
  @State infoText: string = ''

  // [DUAL_ACTOR_COMMAND §13.2 问题①] 反搭讪延时定时器：进局/卸载时须清除，防止进局后被压栈页面仍触发局外反搭讪。
  private pickupTimer: number = -1

  // [REVIEW S3] 指令门面（用于状态标签单一真源 stateLabel，收敛本页 presetLabel）。
  //   TameDataManager 为异步单例，页面 aboutToAppear 时接线缓存；presetLabel 仅在获取后委托之。
  private tameDataManager: TameDataManager | null = null

  aboutToAppear(): void {
    // 从 Hub 进入时定位到当前约会对象；否则取第一个在场旅客
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['characterId']) {
      const target = this.gameStateManager.resolveDateCharacter(params['characterId'], (id: string) => this.characterManager.getCharacter(id))
      if (target) {
        this.gameStateManager.setCurrentCharacter(target)
      }
    }
    // [REVIEW S3] 异步接线 TameDataManager（presetLabel 委托 stateLabel 单一真源前先取实例）。
    TameDataManager.getInstance(Runtime.contextOf(this.getUIContext())).then((tdm) => {
      this.tameDataManager = tdm
    }).catch((e: Error) => {
      console.error('[GameRelax] 获取指令门面失败:', e.message)
    })
    this.refreshTravelers()
    this.armPickupTimer()
  }

  aboutToDisappear(): void {
    // 组件卸载时取消延时，杜绝「进局后被压栈页面仍触发反搭讪」的局内泄漏（§13.2 问题①）
    this.clearPickupTimer()
  }

  // 清除反搭讪延时定时器（进局跳转 / 组件卸载共用）
  private clearPickupTimer(): void {
    if (this.pickupTimer >= 0) {
      clearTimeout(this.pickupTimer)
      this.pickupTimer = -1
    }
  }

  // 武装反搭讪延时定时器（[REVIEW M9] 抽出供 aboutToAppear 与 onPageShow 复用——返回酒吧页时也重新触发，
  //   满足 DUAL_ACTOR_COMMAND §14.4 准则 2「从酒吧进局→返回酒吧仍能正常触发一次反搭讪延时」）。
  private armPickupTimer(): void {
    this.clearPickupTimer()
    this.pickupTimer = setTimeout(() => {
      this.maybeTravelerPickup()
    }, TRAVELER_ANTI_PICKUP_DELAY_MS)
  }

  onPageShow(): void {
    this.refreshTravelers()
    // [REVIEW M9] 页面再次可见（如从局内/其它页返回酒吧）时重新武装延时，否则永不再次触发反搭讪。
    this.armPickupTimer()
  }

  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  private refreshTravelers(): void {
    this.travelers = this.gameStateManager.getDateList()
    const cur = this.gameStateManager.getState().currentCharacter
    if (cur) {
      // 找出在场旅客（含存档自定义角色）——dateList 已是约会对象列表
      const found = this.travelers.find(c => c.instanceId === cur.instanceId)
      this.selected = found ?? this.travelers[0] ?? undefined
    } else {
      this.selected = this.travelers[0] ?? undefined
    }
  }

  private selectTraveler(i: number): void {
    // [REVIEW Low] 选中仅页内局部（this.selected），不再副作用写全局 currentCharacter——
    //   与 refreshTravelers 的「只设 selected」口径一致；currentCharacter 实际写入收敛在进局前
    //   （confirmPlayerInvite 配合 / acceptPickup 两处均先 setCurrentCharacter 再 push）。
    const t = this.travelers[i]
    if (!t) return
    this.selected = t
  }

  // 玩家搭讪：弹窗选预设动作
  private openPresetDialog(): void {
    if (!this.selected) {
      this.infoText = '请先选择一名旅客搭讪'
      return
    }
    this.showPresetDialog = true
  }

  private pickPreset(preset: ScenePresetAction): void {
    this.showPresetDialog = false
    this.confirmPlayerInvite(preset)
  }

  // 玩家发起搭讪：按规则判旅客配合/拒绝
  // [REVIEW A2] 配合/拒绝判定统一走 TravelerAutomationManager.resolveTravelerResponse 单一路径
  //   （不再页内手写「体力≤0→拒绝」的重复规则与文案；与局内 refine/refuse 判定口径一致）。
  private confirmPlayerInvite(preset: ScenePresetAction): void {
    const t = this.selected
    if (!t || !preset.state) return
    const stamina = t.vitals ? t.vitals.stamina : 0
    travelerTrace(`[场景/玩家搭讪] ${t.name} 收到邀约动作「${preset.label}」：待判配合`)
    const decision = new TravelerAutomationManager().resolveTravelerResponse(stamina)
    if (!decision.accepted) {
      this.infoText = decision.reason === 'state_exhausted'
        ? `${t.name}体力不支，婉拒了你。`
        : `${t.name}婉拒了你。`
      travelerTrace(`[场景判定] ${t.name} 拒绝了玩家的邀约（${decision.reason ?? 'unknown'}）：『${this.infoText}』`)
      return
    }
    // 配合 → 进局并执行该预设动作（复账在 GameMain 内）
    this.infoText = `${t.name}接受了你的邀约。`
    travelerTrace(`[场景判定] ${t.name} 配合了玩家的邀约：『${this.infoText}』（预设=${preset.key}）`)
    this.gameStateManager.setCurrentCharacter(t)
    this.pushGameMain(preset.state)
  }

  // 旅客反搭讪：规则触发（占位随机触发）
  private maybeTravelerPickup(): void {
    if (!this.selected) return
    const t = this.selected
    // 随机挑一个合法动作（复用 SCENE_PRESET_ACTIONS 中的一个作为该旅客想做的动作占位）
    const preset = SCENE_PRESET_ACTIONS[Math.floor(Math.random() * SCENE_PRESET_ACTIONS.length)]
    if (!preset.state) return
    const label = this.presetLabel(preset.state)
    this.pickupState = preset.state
    this.pickupText = `${t.name}想${label}。`
    travelerTrace(`[场景/旅客反搭讪] ${t.name} 主动发起：想「${label}」：『${this.pickupText}』`)
    this.showPickupDialog = true
  }

  private presetLabel(s: CommandState): string {
    // [REVIEW S3] 委托指令门面 stateLabel 单一真源（收敛 CommandSystem/DateSessionManager/GameMain 与
    //   本页重复的 label 实现；双类型已统一为 CommandState）。实例未就绪时的兜底保持等价输出。
    if (this.tameDataManager) {
      return this.tameDataManager.stateLabel(s)
    }
    if (s.kind === 'withdraw') return '拔出'
    if (s.kind === 'ejaculate') return '射精'
    if (s.segments.length > 0) {
      const seg = s.segments[0]
      return `${seg.action}${seg.start}${seg.end ? '到' + seg.end : ''}`
    }
    return s.posture || '接近你'
  }

  // 玩家配合旅客反搭讪 → 进局（对称进局，IMPL §E4 初版建议）
  private acceptPickup(): void {
    this.showPickupDialog = false
    const t = this.selected
    const st = this.pickupState
    if (!this.selected || !st) {
      return
    }
    travelerTrace(`[场景判定] ${this.playerName()} 配合了${t?.name}的反搭讪「${this.presetLabel(st)}」，进局`)
    this.gameStateManager.setCurrentCharacter(t as CharacterInstance)
    this.pushGameMain(st, true)
  }

  // 玩家拒绝旅客反搭讪 → 拒绝惩罚 + 停留场景
  // [REVIEW A3] 拒绝惩罚统一走 BattleEngine.settleRefusalPenalty 单一路径（不再页内手写 Math.max 重算），
  //   与 DateSessionManager.refuseAsPlayer/playerExecuteCommand 的惩罚口径一致。
  private refusePickup(): void {
    this.showPickupDialog = false
    const t = this.selected
    this.pickupState = null
    if (!t || !t.vitals) return
    const v = t.vitals
    const r = BattleEngine.settleRefusalPenalty(
      v.pleasureBar, v.energy, v.stamina,
      REFUSAL_PLEASURE_PENALTY, REFUSAL_ENERGY_PENALTY, 0
    )
    v.pleasureBar = r.pleasureBar
    v.energy = r.energy
    v.stamina = r.stamina
    if (t.lustProfile) {
      t.lustProfile.pleasureBar = r.pleasureBar
    }
    this.infoText = `你拒绝了${t.name}。`
    travelerTrace(`[场景判定] ${this.playerName()} 拒绝了${t.name}的反搭讪：『${this.infoText}』`)
  }

  private playerName(): string {
    const p = this.gameStateManager.getPlayer()
    return p ? p.name : '玩家'
  }

  // 进局：跳转 GameMain，携带初始指令（sceneState）与引导参数
  // [REVIEW M7] 手拆 6 个 router 参数收敛至 CommandRouter.encodeSceneAction（单一键真源）。
  private pushGameMain(state: CommandState, isTravelerInitiated: boolean = false): void {
    if (!this.selected) return
    // §13.2 问题①：进局跳转前取消反搭讪延时，防止进局后被压栈触发局外反搭讪
    this.clearPickupTimer()
    // 结构化形状（CommandState 单类型真源，按 codec 显式装配）。
    const params: Record<string, string> = encodeSceneAction(
      { kind: state.kind, posture: state.posture, segments: state.segments }, isTravelerInitiated
    )
    params[ROUTE_KEY_CHARACTER] = this.selected.instanceId
    params[ROUTE_KEY_INITIATOR] = isTravelerInitiated ? 'traveler' : 'player'
    this.getUIContext().getRouter().pushUrl({ url: 'pages/GameMain', params }).catch((err: Error) => {
      console.error('[GameRelax] 跳转约会失败:', err.message)
    })
  }

  private backToHub(): void {
    this.getUIContext().getRouter().back()
  }

  build() {
    Stack() {
      Column({ space: 16 }) {
        Text(`休闲 · ${this.sceneName}`)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.Card_text_color_main'))

        Text('场景内可搭讪的旅客')
          .fontSize(14)
          .fontColor($r('app.color.Card_text_color_secondary'))

        // 在场旅客列表
        List() {
          ForEach(this.travelers, (t: CharacterInstance, idx: number) => {
            ListItem() {
              Column({ space: 4 }) {
                Row({ space: 12 }) {
                  Text(t.name)
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.selected?.instanceId === t.instanceId ? '#e94560' : $r('app.color.Card_text_color_main'))
                  Text(`${t.profession || '—'}`)
                    .fontSize(12)
                    .fontColor($r('app.color.Card_text_color_secondary'))
                }
                .width('100%')
                .justifyContent(FlexAlign.Start)

                Text(`${t.personality || '—'} · 词条：${(t.traits || []).slice(0, 3).join('、')}`)
                  .fontSize(12)
                  .fontColor($r('app.color.Card_text_color_secondary'))
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(16)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderRadius(10)
              .border({ width: 1, color: this.selected?.instanceId === t.instanceId ? '#e94560' : $r('app.color.Card_border_color') })
              .onClick(() => { this.selectTraveler(idx) })
            }
          }, (t: CharacterInstance) => t.instanceId)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)

        Text(this.infoText)
          .fontSize(13)
          .fontColor('#e94560')
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ left: 16, right: 16 })

        // 操作区
        Column({ space: 12 }) {
          Button('搭讪（选预设动作）')
            .width('80%')
            .height(48)
            .fontSize(16)
            .backgroundColor('#533483')
            .onClick(() => { this.openPresetDialog() })
          Button('返回大厅')
            .width('80%')
            .height(44)
            .fontSize(16)
            .backgroundColor($r('app.color.Card_base_color'))
            .fontColor($r('app.color.Card_text_color_main'))
            .border({ width: 1, color: $r('app.color.Card_border_color') })
            .onClick(() => { this.backToHub() })
        }
        .width('100%')
        .padding({ bottom: 24 })
      }
      .width('100%')
      .height('100%')
      .padding({ top: 40 })
      .backgroundColor($r('app.color.Background_color'))

      // ===== 预设动作弹窗（玩家搭讪选动作）=====
      if (this.showPresetDialog) {
        this.buildPresetDialog()
      }
      // ===== 旅客反搭讪弹窗 =====
      if (this.showPickupDialog) {
        this.buildPickupDialog()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildPresetDialog() {
    Column() {
      Text('选择邀约动作')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.Card_text_color_main'))
        .padding({ top: 16, bottom: 8 })
      Text(`与 ${this.selected?.name ?? ''} 的邀约`)
        .fontSize(13)
        .fontColor($r('app.color.Card_text_color_secondary'))
        .padding({ bottom: 12 })
      Scroll() {
        Column({ space: 8 }) {
          ForEach(SCENE_PRESET_ACTIONS, (preset: ScenePresetAction) => {
            Column({ space: 2 }) {
              Text(preset.label)
                .fontSize(16)
                .fontColor($r('app.color.Card_text_color_main'))
              Text(preset.description)
                .fontSize(11)
                .fontColor($r('app.color.Card_text_color_secondary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding(10)
            .backgroundColor($r('app.color.Card_embedded_color'))
            .borderRadius(6)
            .onClick(() => { this.pickPreset(preset) })
          }, (p: ScenePresetAction) => p.key)
        }
        .padding(10)
      }
      .layoutWeight(1)
      .width('100%')
      Button('取消')
        .width('100%')
        .height(40)
        .fontSize(15)
        .backgroundColor('transparent')
        .fontColor($r('app.color.Card_text_color_secondary'))
        .onClick(() => { this.showPresetDialog = false })
    }
    .width('86%')
    .padding(16)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(14)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .shadow({ radius: 30, color: $r('app.color.Component_Shadow'), offsetX: 0, offsetY: 10 })
    .position({ x: '50%', y: '50%' })
    .translate({ x: '-43%', y: '-50%' })
  }

  @Builder
  buildPickupDialog() {
    Column({ space: 16 }) {
      Text('旅客搭讪')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.Card_text_color_main'))
      Text(this.pickupText)
        .fontSize(15)
        .fontColor($r('app.color.Card_text_color_main'))
        .textAlign(TextAlign.Center)
      Row({ space: 12 }) {
        Button('拒绝')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor('#666666')
          .onClick(() => { this.refusePickup() })
        Button('配合')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor('#e94560')
          .onClick(() => { this.acceptPickup() })
      }
      .width('100%')
    }
    .width('80%')
    .padding(20)
    .backgroundColor($r('app.color.Card_base_color'))
    .borderRadius(14)
    .border({ width: 1, color: $r('app.color.Card_border_color') })
    .shadow({ radius: 30, color: $r('app.color.Component_Shadow'), offsetX: 0, offsetY: 10 })
    .position({ x: '50%', y: '50%' })
    .translate({ x: '-40%', y: '-50%' })
  }
}
