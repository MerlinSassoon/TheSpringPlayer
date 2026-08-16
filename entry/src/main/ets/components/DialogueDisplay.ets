// components/DialogueDisplay.ets
import { CharacterInstance } from '../models/Character'

// 对话历史条目接口
interface DialogueEntry {
  speaker: string
  text: string
  timestamp: number
  isScenario: boolean
}

@Component
export struct DialogueDisplay {
  @Prop character: CharacterInstance | null = null
  @Prop currentDialogue: string = ''
  @Prop currentScenario: string = ''
  @Prop commandResults: string[] = []
  @State showHistory: boolean = false
  @State showFullScenario: boolean = false
  @State dialogueHistory: DialogueEntry[] = []

  build() {
    Column() {
      // 场景描述
      this.buildScenarioSection()

      Divider()
        .strokeWidth(1)
        .color('#e94560')
        .margin({ top: 10, bottom: 10 })

      // 对话内容
      this.buildDialogueSection()

      // 结果显示
      if (this.commandResults.length > 0) {
        this.buildResultsSection()
      }

      // 历史记录按钮
      Row() {
        Button(this.showHistory ? '隐藏历史' : '查看历史')
          .fontSize(12)
          .height(30)
          .backgroundColor('#533483')
          .onClick(() => {
            this.showHistory = !this.showHistory
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .margin({ top: 5 })

      // 历史记录
      if (this.showHistory && this.dialogueHistory.length > 0) {
        this.buildHistorySection()
      }
    }
    .width('100%')
    .padding(10)
  }

  @Builder
  buildScenarioSection() {
    Column() {
      Row() {
        Text('【场景】')
          .fontSize(12)
          .fontColor('#e94560')
          .fontWeight(FontWeight.Bold)

        Text(this.showFullScenario ? '收起' : '展开')
          .fontSize(11)
          .fontColor('#4ecca3')
          .margin({ left: 10 })
          .onClick(() => {
            this.showFullScenario = !this.showFullScenario
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .margin({ bottom: 5 })

      Text(this.currentScenario)
        .fontSize(this.showFullScenario ? 14 : 12)
        .fontColor('#e0e0e0')
        .fontStyle(FontStyle.Italic)
        .maxLines(this.showFullScenario ? 99 : 3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .backgroundColor('#0f3460')
        .padding(10)
        .borderRadius(8)
    }
  }

  @Builder
  buildDialogueSection() {
    Column() {
      // 说话者标识
      Row() {
        Text('【' + (this.character?.selfTitle ?? '目标') + '】')
          .fontSize(13)
          .fontColor('#ffd93d')
          .fontWeight(FontWeight.Bold)

        // 角色状态指示
        if (this.character) {
          Text(this.getEmotionIcon(this.character.dialogueState.currentEmotion))
            .fontSize(16)
            .margin({ left: 8 })
        }
      }
      .margin({ bottom: 8 })

      // 对话气泡
      Column() {
        Text(this.currentDialogue)
          .fontSize(14)
          .fontColor(Color.White)
          .lineHeight(20)
          .padding(12)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .backgroundColor('#16213e')
      .borderRadius({
        topLeft: 0,
        topRight: 12,
        bottomLeft: 12,
        bottomRight: 12
      })
      .border({
        width: 1,
        color: '#e94560',
        style: BorderStyle.Solid
      })

      // 性格变化提示
      if (this.character && this.character.dialogueState.personalityShift > 0.3) {
        Text('※ 目标性格出现明显变化')
          .fontSize(11)
          .fontColor('#ff6b6b')
          .margin({ top: 5 })
          .fontStyle(FontStyle.Italic)
      }
    }
  }

  @Builder
  buildResultsSection() {
    Column() {
      Divider()
        .strokeWidth(1)
        .color('#666666')
        .margin({ top: 5, bottom: 5 })

      Text('执行结果：')
        .fontSize(12)
        .fontColor('#4ecca3')
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 5 })

      Column() {
        ForEach(this.commandResults, (result: string, index: number) => {
          Row() {
            Text('•')
              .fontSize(12)
              .fontColor('#4ecca3')
              .margin({ right: 5 })

            Text(result)
              .fontSize(12)
              .fontColor(Color.White)
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ top: 3, bottom: 3 })
        }, (result: string, index: number) => index.toString())
      }
      .padding({ left: 10, right: 10 })
      .width('100%')
    }
  }

  @Builder
  buildHistorySection() {
    Column() {
      Divider()
        .strokeWidth(1)
        .color('#666666')
        .margin({ top: 10, bottom: 10 })

      Text('对话历史')
        .fontSize(14)
        .fontColor('#e94560')
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 10 })

      Scroll() {
        Column() {
          ForEach(this.dialogueHistory, (entry: DialogueEntry, index: number) => {
            Column() {
              if (entry.isScenario) {
                Text(entry.text)
                  .fontSize(11)
                  .fontColor('#888888')
                  .fontStyle(FontStyle.Italic)
                  .padding(5)
              } else {
                Row() {
                  Text(entry.speaker)
                    .fontSize(11)
                    .fontColor('#ffd93d')
                    .fontWeight(FontWeight.Bold)
                    .margin({ right: 8 })

                  Text(entry.text)
                    .fontSize(11)
                    .fontColor('#cccccc')
                    .layoutWeight(1)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .padding(5)
              }
            }
            .width('100%')
            .backgroundColor(index % 2 === 0 ? '#16213e' : '#1a1a2e')
            .borderRadius(4)
            .margin({ bottom: 5 })
          }, (entry: DialogueEntry, index: number) => index.toString())
        }
        .width('100%')
      }
      .height(200)
      .scrollable(ScrollDirection.Vertical)
    }
  }

  // 添加对话到历史记录
  addDialogueToHistory(speaker: string, text: string, isScenario: boolean = false): void {
    const entry: DialogueEntry = {
      speaker: speaker,
      text: text,
      timestamp: Date.now(),
      isScenario: isScenario
    }
    this.dialogueHistory.push(entry)

    // 限制历史记录数量
    if (this.dialogueHistory.length > 100) {
    this.dialogueHistory = this.dialogueHistory.slice(-100)
  }
  }

  // 清除对话历史
  clearHistory(): void {
    this.dialogueHistory = []
  }

  // 获取情绪图标
  getEmotionIcon(emotion: string): string {
    const icons: Record<string, string> = {
      'neutral': '😐',
      'angry': '😠',
      'sad': '😢',
      'fearful': '😨',
      'cooperative': '🤝',
      'defiant': '😤',
      'broken': '😵',
      'hopeful': '🥺'
    }
    return icons[emotion] ?? '😐'
  }

  // 更新当前对话
  updateDialogue(dialogue: string, scenario: string): void {
    this.currentDialogue = dialogue
    this.currentScenario = scenario

    if (dialogue) {
      this.addDialogueToHistory(
        this.character?.selfTitle ?? '目标',
        dialogue
      )
    }
    if (scenario) {
      this.addDialogueToHistory('系统', scenario, true)
    }
  }
}