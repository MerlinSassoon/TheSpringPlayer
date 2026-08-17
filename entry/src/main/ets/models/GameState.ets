// models/GameState.ets
import { CharacterInstance } from './Character'

export interface GameState {
  gameId: string
  player: CharacterInstance | null // 玩家（弹奏者）
  currentCharacter: CharacterInstance | null // 当前约会对象（异界旅客）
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
      gamePhase: GamePhase.MENU
    }
  }

  getState(): GameState {
    return this.currentState
  }

  setGamePhase(phase: GamePhase): void {
    this.currentState.gamePhase = phase
  }

  setCurrentCharacter(character: CharacterInstance): void {
    this.currentState.currentCharacter = character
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
