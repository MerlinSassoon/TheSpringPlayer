// managers/GameStateManager.ets
// 会话状态管理器（单例）：维护 gamePhase 与当前角色等运行期会话状态。
// 与 models/GameState 分离：models 只保留纯类型(GameState/枚举)，本模块承载
// 「有状态的会话服务」。页面经本管理器读写会话状态，不再直接操作内存结构。
import { GameState, GamePhase } from '../models/GameState'
import { CharacterInstance } from '../models/Character'

export class GameStateManager {
  private static instance: GameStateManager
  private currentState: GameState

  private constructor() {
    this.currentState = this.createDefaultState()
  }

  static getInstance(): GameStateManager {
    if (!GameStateManager.instance) {
      GameStateManager.instance = new GameStateManager()
    }
    return GameStateManager.instance
  }

  private createDefaultState(): GameState {
    return {
      gameId: this.generateGameId(),
      player: null,
      currentCharacter: null,
      dateList: [],
      gamePhase: GamePhase.MENU
    }
  }

  getState(): GameState {
    return this.currentState
  }

  setGamePhase(phase: GamePhase): void {
    this.currentState.gamePhase = phase
  }

  // 新增/设为当前约会对象：加入 dateList（若已有同样 instanceId 则不重复）并设为当前选中
  setCurrentCharacter(character: CharacterInstance): void {
    const idx = this.currentState.dateList.findIndex(c => c.instanceId === character.instanceId)
    if (idx < 0) {
      this.currentState.dateList.push(character)
    }
    this.currentState.currentCharacter = character
  }

  getDateList(): CharacterInstance[] {
    return this.currentState.dateList
  }

  // 整体替换约会对象列表（存档加载用）
  setDateList(list: CharacterInstance[]): void {
    this.currentState.dateList = list
    // 若列表非空，默认选中第一个作为当前约会对象
    this.currentState.currentCharacter = list.length > 0 ? list[0] : null
  }

  setPlayer(player: CharacterInstance): void {
    this.currentState.player = player
  }

  getPlayer(): CharacterInstance | null {
    return this.currentState.player
  }

  /**
   * 解析约会目标角色（会话级查找回退链，供进入对局时使用）。
   * 优先级：内存表(lookupCharacter) → 当前约会对象 → dateList。
   * lookupCharacter 由调用方注入（查询内存角色注册表），避免本管理器硬依赖 CharacterManager。
   * 未命中返回 undefined（由调用方决定兜底创建）。
   */
  resolveDateCharacter(characterId: string, lookupCharacter: (id: string) => CharacterInstance | undefined): CharacterInstance | undefined {
    // 优先内存表（新创建/本次会话注册的角色）
    const fromRegistry = lookupCharacter(characterId)
    if (fromRegistry) {
      return fromRegistry
    }
    // 其次当前约会对象（含从存档加载、未注册进内存表的角色）
    const cur = this.currentState.currentCharacter
    if (cur && cur.instanceId === characterId) {
      return cur
    }
    // 再回退 dateList
    for (const c of this.currentState.dateList) {
      if (c.instanceId === characterId) {
        return c
      }
    }
    return undefined
  }

  private generateGameId(): string {
    const timestamp = Date.now().toString(36)
    const random = Math.random().toString(36).substring(2, 9)
    return `game_${timestamp}_${random}`
  }
}
