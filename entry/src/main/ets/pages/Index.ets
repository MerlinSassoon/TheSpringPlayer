// pages/Index.ets
import { GameStateManager, GamePhase } from '../models/GameState'
import { AppExit } from '../utils/AppExit'

@Entry
@Component
struct Index {
  @State gameTitle: string = '弦之弹奏者'
  @State subtitle: string = 'The String Player'
  @State version: string = 'v1.0.0'
  @State showSettings: boolean = false
  @State showCredits: boolean = false
  @State selectedDifficulty: number = 1 // 0: Easy, 1: Normal, 2: Hard, 3: Expert
  @State selectedSpeed: number = 1 // 文本速度

  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  // 拦截系统返回键：弹出退出确认框（返回 true 阻止 pop 页面栈）
  onBackPress(): boolean {
    return AppExit.onBackPress(this.getUIContext())
  }

  build() {
    Column() {
      if (this.showSettings) {
        this.buildSettingsPanel()
      } else if (this.showCredits) {
        this.buildCreditsPanel()
      } else {
        this.buildMainMenu()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#1a1a2e')
  }

  @Builder
  buildMainMenu() {
    Column() {
      // 标题区域
      Column() {
        Text(this.gameTitle)
          .fontSize(48)
          .fontColor('#e94560')
          .fontWeight(FontWeight.Bold)
          .fontFamily('serif')
          .margin({ top: 60, bottom: 10 })

        Text(this.subtitle)
          .fontSize(18)
          .fontColor('#4ecca3')
          .fontStyle(FontStyle.Italic)
          .margin({ bottom: 5 })

        Text(this.version)
          .fontSize(12)
          .fontColor('#666666')
          .margin({ bottom: 40 })
      }
      .alignItems(HorizontalAlign.Center)

      // 装饰线
      Divider()
        .strokeWidth(2)
        .color('#e94560')
        .width('80%')
        .margin({ bottom: 40 })

      // 主菜单按钮
      Column({ space: 15 }) {
        Button('开始新游戏')
          .width('70%')
          .height(50)
          .fontSize(18)
          .backgroundColor('#e94560')
          .fontColor(Color.White)
          .borderRadius(25)
          .onClick(() => {
            this.startNewGame()
          })

        Button('继续游戏')
          .width('70%')
          .height(50)
          .fontSize(18)
          .backgroundColor('#0f3460')
          .fontColor(Color.White)
          .borderRadius(25)
          .onClick(() => {
            this.continueGame()
          })

        Button('创建新玩家')
          .width('70%')
          .height(50)
          .fontSize(18)
          .backgroundColor('#533483')
          .fontColor(Color.White)
          .borderRadius(25)
          .onClick(() => {
            this.goToCharacterCreation()
          })

        Button('游戏设置')
          .width('70%')
          .height(50)
          .fontSize(18)
          .backgroundColor('#16213e')
          .fontColor(Color.White)
          .borderRadius(25)
          .onClick(() => {
            this.showSettings = true
          })

        Button('制作人员')
          .width('70%')
          .height(50)
          .fontSize(18)
          .backgroundColor('#1a1a2e')
          .fontColor(Color.White)
          .borderRadius(25)
          .onClick(() => {
            this.showCredits = true
          })
      }
      .alignItems(HorizontalAlign.Center)

      // 底部提示
      Text('基于高维俯视者途径与eraQueenA+楼兰汉化版灵感')
        .fontSize(10)
        .fontColor('#666666')
        .margin({ top: 40 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  buildSettingsPanel() {
    Column() {
      Text('游戏设置')
        .fontSize(24)
        .fontColor('#e94560')
        .fontWeight(FontWeight.Bold)
        .margin({ top: 30, bottom: 20 })

      Scroll() {
        Column({ space: 20 }) {
          // 难度设置
          Column() {
            Text('游戏难度')
              .fontSize(16)
              .fontColor('#4ecca3')
              .margin({ bottom: 10 })

            Row() {
              ForEach(['简单', '普通', '困难', '专家'], (item: string, index: number) => {
                Button(item)
                  .fontSize(14)
                  .height(40)
                  .layoutWeight(1)
                  .backgroundColor(this.selectedDifficulty === index ? '#e94560' : '#0f3460')
                  .fontColor(Color.White)
                  .borderRadius(8)
                  .margin({ left: 2, right: 2 })
                  .onClick(() => {
                    this.selectedDifficulty = index
                  })
              })
            }
            .width('100%')
          }

          // 文本速度设置
          Column() {
            Text('文本速度')
              .fontSize(16)
              .fontColor('#4ecca3')
              .margin({ bottom: 10 })

            Row() {
              ForEach(['慢速', '普通', '快速', '即时'], (item: string, index: number) => {
                Button(item)
                  .fontSize(14)
                  .height(40)
                  .layoutWeight(1)
                  .backgroundColor(this.selectedSpeed === index ? '#e94560' : '#0f3460')
                  .fontColor(Color.White)
                  .borderRadius(8)
                  .margin({ left: 2, right: 2 })
                  .onClick(() => {
                    this.selectedSpeed = index
                  })
              })
            }
            .width('100%')
          }

          // 其他设置
          Column() {
            Row() {
              Text('自动保存')
                .fontSize(16)
                .fontColor(Color.White)
                .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: true })
                .onChange((isOn: boolean) => {
                  // 切换自动保存
                })
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })

            Row() {
              Text('教程提示')
                .fontSize(16)
                .fontColor(Color.White)
                .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: true })
                .onChange((isOn: boolean) => {
                  // 切换教程提示
                })
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })

            Row() {
              Text('音效')
                .fontSize(16)
                .fontColor(Color.White)
                .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: true })
                .onChange((isOn: boolean) => {
                  // 切换音效
                })
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })

            Row() {
              Text('音乐')
                .fontSize(16)
                .fontColor(Color.White)
                .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: true })
                .onChange((isOn: boolean) => {
                  // 切换音乐
                })
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
          }
        }
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      // 返回按钮
      Button('返回主菜单')
        .width('80%')
        .height(50)
        .fontSize(16)
        .backgroundColor('#e94560')
        .margin({ bottom: 20 })
        .onClick(() => {
          this.showSettings = false
        })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildCreditsPanel() {
    Column() {
      Text('制作人员')
        .fontSize(24)
        .fontColor('#e94560')
        .fontWeight(FontWeight.Bold)
        .margin({ top: 30, bottom: 20 })

      Scroll() {
        Column({ space: 15 }) {
          Text('灵感来源')
            .fontSize(18)
            .fontColor('#4ecca3')

          Text('高维俯视者途径 - 爱潜水的乌贼')
            .fontSize(14)
            .fontColor(Color.White)

          Text('eraQueenA+ 楼兰汉化版')
            .fontSize(14)
            .fontColor(Color.White)

          Divider()
            .strokeWidth(1)
            .color('#666666')
            .width('60%')

          Text('开发团队')
            .fontSize(18)
            .fontColor('#4ecca3')

          Text('游戏设计：您的名字')
            .fontSize(14)
            .fontColor(Color.White)

          Text('程序开发：您的名字')
            .fontSize(14)
            .fontColor(Color.White)

          Text('文案编写：您的名字')
            .fontSize(14)
            .fontColor(Color.White)

          Divider()
            .strokeWidth(1)
            .color('#666666')
            .width('60%')

          Text('特别鸣谢')
            .fontSize(18)
            .fontColor('#4ecca3')

          Text('所有提供反馈和支持的玩家')
            .fontSize(14)
            .fontColor(Color.White)

          Text('鸿蒙开发者社区')
            .fontSize(14)
            .fontColor(Color.White)

          Text('ArkTS编程语言团队')
            .fontSize(14)
            .fontColor(Color.White)
        }
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      Button('返回主菜单')
        .width('80%')
        .height(50)
        .fontSize(16)
        .backgroundColor('#e94560')
        .margin({ bottom: 20 })
        .onClick(() => {
          this.showCredits = false
        })
    }
    .width('100%')
    .height('100%')
  }

  startNewGame(): void {
    this.gameStateManager.setGamePhase(GamePhase.CHARACTER_CREATION)
    const router = this.getUIContext().getRouter()
    router.pushUrl({ url: 'pages/CharacterCreate' }).catch((err: Error) => {
      // 详细错误日志
      console.error('========== 页面跳转失败 ==========');
      console.error('错误信息:', err.message);
      console.error('错误名称:', err.name);
      console.error('错误堆栈:', err.stack);

      // 用户提示
      this.getUIContext().getPromptAction().showToast({
        message: '页面加载失败，请稍后重试',
        duration: 3000
      });
    })
  }

  continueGame(): void {
    // 继续游戏：玩家已存在则进入大厅/Hub
    const state = this.gameStateManager.getState()
    if (state.player) {
      const router = this.getUIContext().getRouter()
      router.pushUrl({ url: 'pages/GameHub' }).catch((err: Error) => {
        console.error('========== 页面跳转失败 ==========');
        console.error('错误信息:', err.message);
        console.error('错误名称:', err.name);
        console.error('错误堆栈:', err.stack);
        this.getUIContext().getPromptAction().showToast({ message: '页面加载失败，请稍后重试', duration: 3000 });
      })
    } else {
      this.getUIContext().showAlertDialog({
        title: '提示',
        message: '没有找到玩家，请开始新游戏',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        confirm: {
          value: '确定',
          action: () => {}
        }
      })
    }
  }

  goToCharacterCreation(): void {
    const router = this.getUIContext().getRouter()
    router.pushUrl({ url: 'pages/CharacterCreate' }).catch((err: Error) => {
      // 详细错误日志
      console.error('========== 页面跳转失败 ==========');
      console.error('错误信息:', err.message);
      console.error('错误名称:', err.name);
      console.error('错误堆栈:', err.stack);

      // 用户提示
      this.getUIContext().getPromptAction().showToast({
        message: '页面加载失败，请稍后重试',
        duration: 3000
      });
    })
  }
}