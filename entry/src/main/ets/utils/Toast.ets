// utils/Toast.ets
// 统一的 Toast 提示辅助。
// ArkTS 严格模式下，getPromptAction().showToast() 被声明为可能抛异常（@throws），
// 编译器要求在调用处做特殊处理（try/catch），否则报 WARN。
// 这里把 try/catch 收敛到一处，业务侧只需调用 Toast.show(uic, { message, duration })，不再逐个处理异常。
import { promptAction, UIContext } from '@kit.ArkUI'

export class Toast {
  /**
   * 显示 Toast。内部捕获异常，避免因 showToast 抛错导致页面流程中断。
   * @param uic 当前页面的 UIContext
   * @param option 提示内容（message / duration 等）
   */
  static show(uic: UIContext, option: promptAction.ShowToastOptions): void {
    try {
      uic.getPromptAction().showToast(option)
    } catch (e) {
      console.error('[Toast] showToast 失败:', JSON.stringify(e))
    }
  }
}
