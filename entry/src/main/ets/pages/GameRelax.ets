// pages/GameRelax.ets
// 休闲系统 · 场景入口（TRAVELER_AUTOMATION_IMPL.md §D4/D5/D8/D10）。
// 改造为场景列表（初版仅「酒吧」一个场景），展示在场可搭讪旅客：
//   - 玩家搭讪：选旅客 → 弹窗选预设约会动作 → 旅客配合则进 GameMain 回合，拒绝则停留场景。
//   - 旅客反搭讪：场景内规则触发 → 弹窗「旅客想{动作}」→ 玩家配合/拒绝（拒绝有惩罚）。
// 玩家侧响应弹窗占位（D7），不动现有约会 UI。
import { GameStateManager } from '../managers/GameStateManager'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'
import { SCENE_PRESET_ACTIONS } from '../configs/ScenePresets'
import {
  ScenePresetAction, TravelerCommandState
} from '../models/TravelerAutomation'
import {
  REFUSAL_PLEASURE_PENALTY, REFUSAL_ENERGY_PENALTY,
  TRAVELER_ANTI_PICKUP_DELAY_MS
} from '../configs/GameConfig'
import { AppExit } from '../utils/AppExit'
import { travelerTrace } from '../utils/DebugLog'

@Entry
@Component
struct GameRelax {
  private gameStateManager: GameStateManager = GameStateManager.getInstance()
  private characterManager: CharacterManager = CharacterManager.getInstance()

  @State travelers: CharacterInstance[] = []
  @State selected: CharacterInstance | undefined = undefined
  // 场景信息（占位）
  @State sceneName: string = '酒吧'

  // 预设动作弹窗（玩家搭讪选动作）
  @State showPresetDialog: boolean = false
  // 旅客反搭讪弹窗
  @State showPickupDialog: boolean = false
  @State pickupText: string = ''
  // 反搭讪动作状态
  private pickupState: TravelerCommandState | null = null
  // 信息提示
  @State infoText: string = ''

  // [DUAL_ACTOR_COMMAND §13.2 问题①] 反搭讪延时定时器：进局/卸载时须清除，防止进局后被压栈页面仍触发局外反搭讪。
  private pickupTimer: number = -1

  aboutToAppear(): void {
    // 从 Hub 进入时定位到当前约会对象；否则取第一个在场旅客
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>
    if (params && params['characterId']) {
      const target = this.gameStateManager.resolveDateCharacter(params['characterId'], (id: string) => this.characterManager.getCharacter(id))
      if (target) {
        this.gameStateManager.setCurrentCharacter(target)
      }
    }
    this.refreshTravelers()
    // 场景内规则触发反搭讪（旅客主动）：延迟触发一次；保存 id 以便进局/卸载时清除（§13.2 问题①）
    this.clearPickupTimer()
    this.pickupTimer = setTimeout(() => {
      this.maybeTravelerPickup()
    }, TRAVELER_ANTI_PICKUP_DELAY_MS)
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

  onPageShow(): void {
    this.refreshTravelers()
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
    const t = this.travelers[i]
    if (!t) return
    this.selected = t
    this.gameStateManager.setCurrentCharacter(t)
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
  private confirmPlayerInvite(preset: ScenePresetAction): void {
    const t = this.selected
    if (!t || !preset.state) return
    // 旅客配合判定（初版占位：体力耗尽才拒绝，默认配合）
    const stamina = t.vitals ? t.vitals.stamina : 0
    travelerTrace(`[场景/玩家搭讪] ${t.name} 收到邀约动作「${preset.label}」：待判配合`)
    if (stamina <= 0) {
      this.infoText = `${t.name}体力不支，婉拒了你。`
      travelerTrace(`[场景判定] ${t.name} 拒绝了玩家的邀约（体力不支）：『${this.infoText}』`)
      return
    }
    // 配合 → 进局并执行该预设动作（复账在 GameMain 内）
    this.infoText = `${t.name}接受了你的邀约。`
    travelerTrace(`[场景判定] ${t.name} 配合了玩家的邀约：『${this.infoText}』（预设=${preset.key}）`)
    this.gameStateManager.setCurrentCharacter(t)
    this.pushGameMain(preset.state, preset.key)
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

  private presetLabel(s: TravelerCommandState): string {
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
    this.pushGameMain(st, 'traveler_pickup_accept', true)
  }

  // 玩家拒绝旅客反搭讪 → 拒绝惩罚 + 停留场景
  private refusePickup(): void {
    this.showPickupDialog = false
    const t = this.selected
    this.pickupState = null
    if (!t) return
    const v = t.vitals
    if (v) {
      v.pleasureBar = Math.max(0, v.pleasureBar - REFUSAL_PLEASURE_PENALTY)
      v.energy = Math.max(0, v.energy - REFUSAL_ENERGY_PENALTY)
      if (t.lustProfile) {
        t.lustProfile.pleasureBar = v.pleasureBar
      }
    }
    this.infoText = `你拒绝了${t.name}。`
    travelerTrace(`[场景判定] ${this.playerName()} 拒绝了${t.name}的反搭讪：『${this.infoText}』`)
  }

  private playerName(): string {
    const p = this.gameStateManager.getPlayer()
    return p ? p.name : '玩家'
  }

  // 进局：跳转 GameMain，携带初始指令（sceneState）与引导参数
  private pushGameMain(state: TravelerCommandState, presetKey: string, isTravelerInitiated: boolean = false): void {
    if (!this.selected) return
    // §13.2 问题①：进局跳转前取消反搭讪延时，防止进局后被压栈触发局外反搭讪
    this.clearPickupTimer()
    const params: Record<string, string> = {}
    params['characterId'] = this.selected.instanceId
    params['sceneStateKind'] = state.kind
    params['sceneStatePosture'] = state.posture
    if (state.segments.length > 0) {
      const s = state.segments[0]
      params['sceneStateSegAction'] = s.action
      params['sceneStateSegStart'] = s.start
      params['sceneStateSegEnd'] = s.end
    } else {
      params['sceneStateSegAction'] = ''
      params['sceneStateSegStart'] = ''
      params['sceneStateSegEnd'] = ''
    }
    params['presetKey'] = presetKey
    params['sceneInitiator'] = isTravelerInitiated ? 'traveler' : 'player'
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
