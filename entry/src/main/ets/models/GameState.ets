// models/GameState.ets
import { CharacterInstance } from './Character'

export interface GameState {
  gameId: string
  currentCharacter: CharacterInstance | null
  gamePhase: GamePhase
  turnNumber: number
  totalInterrogations: number
  successfulInterrogations: number
  failedInterrogations: number
  playerSkills: PlayerSkills
  gameSettings: GameSettings
  statistics: GameStatistics
  achievements: Achievement[]
  saveTimestamp: number
}

export enum GamePhase {
  MENU = 'menu',
  CHARACTER_CREATION = 'character_creation',
  INTERROGATION = 'interrogation',
  RESULT = 'result',
  GAME_OVER = 'game_over'
}

export interface PlayerSkills {
  interrogationTechnique: number
  psychologicalInsight: number
  physicalEndurance: number
  socialManipulation: number
  environmentalControl: number
  specialTechniques: number
}

export interface GameSettings {
  difficulty: DifficultyLevel
  textSpeed: TextSpeed
  autoSave: boolean
  showTutorials: boolean
  soundEnabled: boolean
  musicEnabled: boolean
  language: string
}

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

export interface GameStatistics {
  totalPlayTime: number
  charactersCreated: number
  charactersBroken: number
  charactersDied: number
  totalCommandsExecuted: number
  favoriteCommandCategory: string
  averageInterrogationDuration: number
  longestInterrogation: number
}

export interface Achievement {
  id: string
  name: string
  description: string
  unlocked: boolean
  unlockTimestamp: number
  category: AchievementCategory
  progress: number
  maxProgress: number
}

export enum AchievementCategory {
  INTERROGATION = 'interrogation',
  CHARACTER = 'character',
  MASTERY = 'mastery',
  SPECIAL = 'special',
  HIDDEN = 'hidden'
}

// 游戏状态管理器类
export class GameStateManager {
  private static instance: GameStateManager
  private currentState: GameState
  private readonly STORAGE_KEY: string = 'game_state'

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
      currentCharacter: null,
      gamePhase: GamePhase.MENU,
      turnNumber: 0,
      totalInterrogations: 0,
      successfulInterrogations: 0,
      failedInterrogations: 0,
      playerSkills: {
        interrogationTechnique: 1,
        psychologicalInsight: 1,
        physicalEndurance: 1,
        socialManipulation: 1,
        environmentalControl: 1,
        specialTechniques: 1
      },
      gameSettings: {
        difficulty: DifficultyLevel.NORMAL,
        textSpeed: TextSpeed.NORMAL,
        autoSave: true,
        showTutorials: true,
        soundEnabled: true,
        musicEnabled: true,
        language: 'zh-CN'
      },
      statistics: {
        totalPlayTime: 0,
        charactersCreated: 0,
        charactersBroken: 0,
        charactersDied: 0,
        totalCommandsExecuted: 0,
        favoriteCommandCategory: '',
        averageInterrogationDuration: 0,
        longestInterrogation: 0
      },
      achievements: this.initializeAchievements(),
      saveTimestamp: Date.now()
    }
  }

  private initializeAchievements(): Achievement[] {
    const achievements: Achievement[] = [
      {
        id: 'first_interrogation',
        name: '初次审讯',
        description: '完成第一次审讯',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.INTERROGATION,
        progress: 0,
        maxProgress: 1
      },
      {
        id: 'master_interrogator',
        name: '审讯大师',
        description: '完成100次审讯',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.INTERROGATION,
        progress: 0,
        maxProgress: 100
      },
      {
        id: 'character_creator',
        name: '角色创造者',
        description: '创建10个不同的角色',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.CHARACTER,
        progress: 0,
        maxProgress: 10
      },
      {
        id: 'complete_obedience',
        name: '完全服从',
        description: '让一个角色达到完全服从',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.MASTERY,
        progress: 0,
        maxProgress: 1
      },
      {
        id: 'mental_destruction',
        name: '心智崩溃',
        description: '造成一个角色心智崩溃',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.SPECIAL,
        progress: 0,
        maxProgress: 1
      },
      {
        id: 'gentle_approach',
        name: '温和方式',
        description: '仅使用社交方式完成审讯',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.SPECIAL,
        progress: 0,
        maxProgress: 1
      },
      {
        id: 'speed_run',
        name: '快速审讯',
        description: '在10回合内完成审讯',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.MASTERY,
        progress: 0,
        maxProgress: 1
      },
      {
        id: 'hidden_ending',
        name: '隐藏结局',
        description: '触发隐藏结局',
        unlocked: false,
        unlockTimestamp: 0,
        category: AchievementCategory.HIDDEN,
        progress: 0,
        maxProgress: 1
      }
    ]
    return achievements
  }

  getState(): GameState {
    return this.currentState
  }

  updateState(updates: Partial<GameState>): void {
    // 处理 statistics 的完整合并
    let mergedStatistics = this.currentState.statistics;
    if (updates.statistics) {
      mergedStatistics = {
        totalPlayTime: updates.statistics.totalPlayTime ?? this.currentState.statistics.totalPlayTime,
        charactersCreated: updates.statistics.charactersCreated ?? this.currentState.statistics.charactersCreated,
        charactersBroken: updates.statistics.charactersBroken ?? this.currentState.statistics.charactersBroken,
        charactersDied: updates.statistics.charactersDied ?? this.currentState.statistics.charactersDied,
        totalCommandsExecuted: updates.statistics.totalCommandsExecuted ?? this.currentState.statistics.totalCommandsExecuted,
        favoriteCommandCategory: updates.statistics.favoriteCommandCategory ?? this.currentState.statistics.favoriteCommandCategory,
        averageInterrogationDuration: updates.statistics.averageInterrogationDuration ?? this.currentState.statistics.averageInterrogationDuration,
        longestInterrogation: updates.statistics.longestInterrogation ?? this.currentState.statistics.longestInterrogation
      };
    }

    // 完整更新 currentState
    this.currentState = {
      gameId: updates.gameId ?? this.currentState.gameId,
      currentCharacter: updates.currentCharacter ?? this.currentState.currentCharacter,
      gamePhase: updates.gamePhase ?? this.currentState.gamePhase,
      turnNumber: updates.turnNumber ?? this.currentState.turnNumber,
      totalInterrogations: updates.totalInterrogations ?? this.currentState.totalInterrogations,
      successfulInterrogations: updates.successfulInterrogations ?? this.currentState.successfulInterrogations,
      failedInterrogations: updates.failedInterrogations ?? this.currentState.failedInterrogations,
      playerSkills: updates.playerSkills ?? this.currentState.playerSkills,
      gameSettings: updates.gameSettings ?? this.currentState.gameSettings,
      statistics: mergedStatistics,
      achievements: updates.achievements ?? this.currentState.achievements,
      saveTimestamp: Date.now()
    };
  }

  setGamePhase(phase: GamePhase): void {
    this.currentState.gamePhase = phase
    this.currentState.saveTimestamp = Date.now()
  }

  setCurrentCharacter(character: CharacterInstance): void {
    this.currentState.currentCharacter = character
    this.currentState.saveTimestamp = Date.now()
  }

  incrementTurn(): void {
    this.currentState.turnNumber++
    this.currentState.saveTimestamp = Date.now()
  }

  recordInterrogation(success: boolean): void {
    this.currentState.totalInterrogations++
    if (success) {
      this.currentState.successfulInterrogations++
    } else {
      this.currentState.failedInterrogations++
    }
    this.currentState.saveTimestamp = Date.now()
  }

  updatePlayerSkill(skill: keyof PlayerSkills, amount: number): void {
    switch (skill) {
      case 'interrogationTechnique':
        this.currentState.playerSkills.interrogationTechnique += amount;
        break;
      case 'psychologicalInsight':
        this.currentState.playerSkills.psychologicalInsight += amount;
        break;
      case 'physicalEndurance':
        this.currentState.playerSkills.physicalEndurance += amount;
        break;
      case 'socialManipulation':
        this.currentState.playerSkills.socialManipulation += amount;
        break;
      case 'environmentalControl':
        this.currentState.playerSkills.environmentalControl += amount;
        break;
      case 'specialTechniques':
        this.currentState.playerSkills.specialTechniques += amount;
        break;
    }
    this.currentState.saveTimestamp = Date.now();
  }

  updateStatistics(updates: Partial<GameStatistics>): void {
    this.currentState.statistics = {
      totalPlayTime: updates.totalPlayTime ?? this.currentState.statistics.totalPlayTime,
      charactersCreated: updates.charactersCreated ?? this.currentState.statistics.charactersCreated,
      charactersBroken: updates.charactersBroken ?? this.currentState.statistics.charactersBroken,
      charactersDied: updates.charactersDied ?? this.currentState.statistics.charactersDied,
      totalCommandsExecuted: updates.totalCommandsExecuted ?? this.currentState.statistics.totalCommandsExecuted,
      favoriteCommandCategory: updates.favoriteCommandCategory ?? this.currentState.statistics.favoriteCommandCategory,
      averageInterrogationDuration: updates.averageInterrogationDuration ?? this.currentState.statistics.averageInterrogationDuration,
      longestInterrogation: updates.longestInterrogation ?? this.currentState.statistics.longestInterrogation
    };
    this.currentState.saveTimestamp = Date.now();
  }

  unlockAchievement(achievementId: string): void {
    const achievement = this.currentState.achievements.find(a => a.id === achievementId)
    if (achievement && !achievement.unlocked) {
      achievement.unlocked = true
      achievement.unlockTimestamp = Date.now()
      achievement.progress = achievement.maxProgress
    }
  }

  updateAchievementProgress(achievementId: string, progress: number): void {
    const achievement = this.currentState.achievements.find(a => a.id === achievementId)
    if (achievement && !achievement.unlocked) {
      achievement.progress = Math.min(progress, achievement.maxProgress)
      if (achievement.progress >= achievement.maxProgress) {
        this.unlockAchievement(achievementId)
      }
    }
  }

  getAchievements(): Achievement[] {
    return this.currentState.achievements
  }

  getUnlockedAchievements(): Achievement[] {
    return this.currentState.achievements.filter(a => a.unlocked)
  }

  resetGame(): void {
    const newState = this.createDefaultState()
    newState.gameSettings = this.currentState.gameSettings
    newState.statistics = this.currentState.statistics
    newState.achievements = this.currentState.achievements
    this.currentState = newState
  }

  private generateGameId(): string {
    const timestamp = Date.now().toString(36)
    const random = Math.random().toString(36).substring(2, 9)
    return `game_${timestamp}_${random}`
  }
}