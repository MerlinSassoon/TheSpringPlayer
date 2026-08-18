// utils/Runtime.ets
// 运行时环境工具：统一「从 UI 组件上下文取宿主 Context」的获取方式。
// 目的：收敛各页面/组件散落的 `this.getUIContext().getHostContext() as Context`
// 样板，把「UI 上下文 → 宿主 Context」这层平台细节集中在此。
// 若未来平台 API 变化，只需改本文件，不改各调用点。
import { UIContext } from '@kit.ArkUI'

export class Runtime {
  /**
   * 从 UI 上下文获取宿主 Context（用于偏好存取 / 资源 / 文件等。
   * 运行时为 UIAbilityContext 或其子类 Context）。
   */
  static contextOf(ui: UIContext): Context {
    return ui.getHostContext() as Context
  }
}
