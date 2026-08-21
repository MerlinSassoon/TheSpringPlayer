// managers/EditModeManager.ets
// 编辑模式共享单例。
// 承载「编辑状态」开关的当前值，供玩家/旅客两个面板共享读写：
// 玩家页设置区的开关开启/关闭后，旅客页约见时读取同一状态，
// 从而实现「一次开关、两个页面生效」。
//
// 为何独立单例：编辑态是「UI 交互开关」而非领域数据，不宜塞入 GameStateManager(会话领域)。
// 用模块级单例承载，避免在两个面板组件间复制状态导致漂移。
export class EditModeManager {
  private static instance: EditModeManager
  private enabled: boolean = false

  private constructor() {
  }

  static getInstance(): EditModeManager {
    if (!EditModeManager.instance) {
      EditModeManager.instance = new EditModeManager()
    }
    return EditModeManager.instance
  }

  isEnabled(): boolean {
    return this.enabled
  }

  setEnabled(v: boolean): void {
    this.enabled = v
  }
}
