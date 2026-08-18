// models/GameState.ets
// 会话状态「纯类型」：领域数据接口与枚举。
// 仅承载类型定义，不承载可执行状态逻辑。
// 有状态的会话服务见 managers/GameStateManager.ets。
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
