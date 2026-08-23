// utils/AppExit.ets
// 系统返回键拦截 + 退出确认（类似王者荣耀：按返回 → 弹确认框 → 确定退出/取消留在游戏）。
// 统一复用：各游戏页面在 onBackPress() 中调用 AppExit.onBackPress(this.getUIContext())，
//   返回 true 即拦截系统返回（不 pop 页面栈）。
import { common } from '@kit.AbilityKit'
import { UIContext } from '@kit.ArkUI'

export class AppExit {
  /**
   * 拦截系统返回键并弹退出确认框。
   * @returns true 表示已拦截系统返回（不会 pop 当前页面）。
   * 确定 → 终止当前 Ability，退出到手机桌面；取消 → 关闭弹窗留在游戏。
   */
  static onBackPress(uic: UIContext): boolean {
    uic.showAlertDialog({
      title: '退出游戏',
      message: '确定要退出游戏吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确定',
        action: () => {
          AppExit.exitToDesktop(uic)
        }
      }
    })
    return true
  }

  // 终止当前 UIAbility（退出应用到手机桌面）
  private static exitToDesktop(uic: UIContext): void {
    const ctx = uic.getHostContext()
    if (ctx === undefined || ctx === null) {
      return
    }
    // getHostContext() 返回 Context，运行时为 UIAbilityContext 实例，重裁以调用 terminateSelf
    const ability = ctx as common.UIAbilityContext
    try {
      ability.terminateSelf()
    } catch (e) {
      console.error('[AppExit] terminateSelf 退出应用失败:', JSON.stringify(e))
    }
  }
}
