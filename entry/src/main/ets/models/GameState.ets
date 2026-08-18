// models/GameState.ets
import { CharacterInstance } from './Character'

export interface GameState {
  gameId: string
  player: CharacterInstance | null // 玩家（弹奏者）
  currentCharacter: CharacterInstance | null // 当前选中的约会对象（异界旅客）
  dateList: CharacterInstance[] // 约会对象列表（横滑）
  gamePhase: GamePhase
}

export enum GamePhase {
  MENU = 'menu',
  CHARACTER_CREATION = 'character_creation',
  INTERROGATION = 'interrogation',
  RESULT = 'result',
  GAME_OVER = 'game_over'
}

// 以下枚举为后续设置/难度系统预留（当前仅保留定义，未持久化到 GameState）
export enum DifficultyLevel {
  EASY = 'easy',
  NORMAL = 'normal',
  HARD = 'hard',
  EXPERT = 'expert'
}

export enum TextSpeed {
  SLOW = 'slow',
  NORMAL = 'normal',
  FAST = 'fast',
  INSTANT = 'instant'
}

// 游戏状态管理器（精简版：仅维护 gamePhase 与当前角色，其余留待未来系统）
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

  private generateGameId(): string {
    const timestamp = Date.now().toString(36)
    const random = Math.random().toString(36).substring(2, 9)
    return `game_${timestamp}_${random}`
  }
}
