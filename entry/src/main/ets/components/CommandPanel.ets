// components/CommandPanel.ets
import { CommandTemplate, CommandModifier } from '../models/Command'

@Component
export struct CommandPanel {
  @State selectedCategory: string = 'physical'
  @State showCommandDetails: boolean = false
  @State selectedCommand: CommandTemplate | null = null
  @Prop commandTemplates: CommandTemplate[] = []
  @Prop disabled: boolean = false

  private commandCallback: ((command: CommandTemplate) => void) | null = null

  // 指令分类
  private categories: Record<string, string> = {
    'physical': '物理审讯',
    'psychological': '心理施压',
    'environmental': '环境控制',
    'social': '社交攻势',
    'special': '特殊手段'
  }

  // 分类图标
  private categoryIcons: Record<string, string> = {
    'physical': '💪',
    'psychological': '🧠',
    'environmental': '🌡️',
    'social': '💬',
    'special': '⚡'
  }

  // 分类颜色
  private categoryColors: Record<string, string> = {
    'physical': '#e94560',
    'psychological': '#533483',
    'environmental': '#0f3460',
    'social': '#4ecca3',
    'special': '#ffd93d'
  }

  build() {
    Column() {
      // 指令分类选择
      this.buildCategorySelector()

      // 指令列表
      this.buildCommandList()

      // 指令详情（可选）
      if (this.showCommandDetails && this.selectedCommand) {
        this.buildCommandDetails()
      }
    }
    .width('100%')
    .backgroundColor('#1a1a2e')
  }

  @Builder
  buildCategorySelector() {
    Scroll() {
      Row() {
        ForEach(Object.entries(this.categories), (item: [string, string]) => {
          Column() {
            Text(this.categoryIcons[item[0]] ?? '')
              .fontSize(20)
              .margin({ bottom: 2 })

            Text(item[1])
              .fontSize(10)
              .fontColor(this.selectedCategory === item[0] ? '#ffffff' : '#cccccc')
          }
          .width(60)
          .height(60)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.selectedCategory === item[0] ? this.categoryColors[item[0]] ?? '#333333' : '#333333')
          .borderRadius(8)
          .margin({ left: 5, right: 5 })
          .onClick(() => {
            this.selectedCategory = item[0]
            this.showCommandDetails = false
          })
        }, (item: [string, string]) => item[0])
      }
      .padding({ left: 10, right: 10 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .height(70)
  }

  @Builder
  buildCommandList() {
    Column() {
      Text(`${this.categories[this.selectedCategory] ?? ''}指令`)
        .fontSize(14)
        .fontColor('#4ecca3')
        .fontWeight(FontWeight.Bold)
        .padding({ top: 10, bottom: 10 })
        .width('100%')
        .textAlign(TextAlign.Center)

      Grid() {
        ForEach(this.getCommandsByCategory(this.selectedCategory), (command: CommandTemplate) => {
          GridItem() {
            this.buildCommandButton(command)
          }
        }, (command: CommandTemplate) => command.id)
      }
      .columnsTemplate('1fr 1fr')
      .columnsGap(8)
      .rowsGap(8)
      .width('100%')
      .padding({ left: 10, right: 10, bottom: 10 })
    }
  }

  @Builder
  buildCommandButton(command: CommandTemplate) {
    Column() {
      // 指令名称
      Text(command.name)
        .fontSize(13)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 5 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      // 指令基本信息
      Row() {
        Text(`⏱${command.durationRounds}`)
          .fontSize(10)
          .fontColor('#cccccc')

        Text(`⚡${command.baseEnergyIncrease}`)
          .fontSize(10)
          .fontColor('#4ecca3')

        Text(`💔${command.baseMentalDamage}`)
          .fontSize(10)
          .fontColor('#ff6b6b')
      }
      .justifyContent(FlexAlign.SpaceEvenly)
      .width('100%')
      .margin({ bottom: 3 })

      // 子指令标识
      if (command.childCommands.length > 0) {
        Text(`衍生: ${command.childCommands.length}个`)
          .fontSize(9)
          .fontColor('#ffd93d')
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#16213e')
    .borderRadius(8)
    .border({
      width: 1,
      color: this.selectedCommand?.id === command.id ? '#e94560' : 'transparent'
    })
    .opacity(this.disabled ? 0.5 : 1.0)
    .onClick(() => {
      if (!this.disabled) {
        this.selectedCommand = command
        this.showCommandDetails = true
        if (this.commandCallback) {
          this.commandCallback(command)
        }
      }
    })
  }

  @Builder
  buildCommandDetails() {
    if (this.selectedCommand) {
      Column() {
        Divider()
          .strokeWidth(1)
          .color('#666666')
          .margin({ top: 5, bottom: 5 })

        // 指令名称
        Text(this.selectedCommand.name)
          .fontSize(16)
          .fontColor('#e94560')
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 10 })

        // 详细数值
        Column({ space: 8 }) {
          Row() {
            Text('基础精力提升：')
              .fontSize(12)
              .fontColor('#cccccc')
              .layoutWeight(1)
            Text(`+${this.selectedCommand.baseEnergyIncrease}`)
              .fontSize(12)
              .fontColor('#4ecca3')
          }
          .width('100%')

          Row() {
            Text('基础心智伤害：')
              .fontSize(12)
              .fontColor('#cccccc')
              .layoutWeight(1)
            Text(`${this.selectedCommand.baseMentalDamage}`)
              .fontSize(12)
              .fontColor('#ff6b6b')
          }
          .width('100%')

          Row() {
            Text('持续回合数：')
              .fontSize(12)
              .fontColor('#cccccc')
              .layoutWeight(1)
            Text(`${this.selectedCommand.durationRounds}`)
              .fontSize(12)
              .fontColor('#ffd93d')
          }
          .width('100%')

          // 执行条件
          if (Object.keys(this.selectedCommand.requiredStats).length > 0) {
            Text('执行条件：')
              .fontSize(12)
              .fontColor('#4ecca3')
              .margin({ top: 5 })

            if (this.selectedCommand.requiredStats.minEnergy !== undefined) {
              Text(`• 最低精力：${this.selectedCommand.requiredStats.minEnergy}`)
                .fontSize(11)
                .fontColor('#cccccc')
            }

            if (this.selectedCommand.requiredStats.minMentalState !== undefined) {
              Text(`• 最低心智：${this.selectedCommand.requiredStats.minMentalState}%`)
                .fontSize(11)
                .fontColor('#cccccc')
            }

            if (this.selectedCommand.requiredStats.maxFatigue !== undefined) {
              Text(`• 最高疲劳：${this.selectedCommand.requiredStats.maxFatigue}`)
                .fontSize(11)
                .fontColor('#cccccc')
            }
          }

          // 修饰符
          if (this.selectedCommand.modifiers.length > 0) {
            Text('效果修饰：')
              .fontSize(12)
              .fontColor('#4ecca3')
              .margin({ top: 5 })

            ForEach(this.selectedCommand.modifiers, (modifier: CommandModifier) => {
              Text(`• ${this.getModifierName(modifier.type)}: ${(modifier.value * 100).toFixed(0)}%`)
                .fontSize(11)
                .fontColor('#cccccc')
            })
          }

          // 衍生指令
          if (this.selectedCommand.childCommands.length > 0) {
            Text('可衍生指令：')
              .fontSize(12)
              .fontColor('#4ecca3')
              .margin({ top: 5 })

            ForEach(this.selectedCommand.childCommands, (childId: string) => {
              Text(`• ${childId}`)
                .fontSize(11)
                .fontColor('#cccccc')
            })
          }
        }
        .padding({ left: 5, right: 5 })

        // 执行按钮
        Button('执行此指令')
          .width('100%')
          .height(40)
          .fontSize(14)
          .backgroundColor('#e94560')
          .margin({ top: 10, bottom: 5 })
          .onClick(() => {
            if (this.commandCallback && this.selectedCommand) {
              this.commandCallback(this.selectedCommand)
            }
          })

        // 关闭详情
        Button('关闭详情')
          .width('100%')
          .height(35)
          .fontSize(12)
          .backgroundColor('#333333')
          .onClick(() => {
            this.showCommandDetails = false
          })
      }
      .width('100%')
      .padding(15)
      .backgroundColor('#0f3460')
      .borderRadius(8)
    }
  }

  // 设置指令回调
  setOnCommandCallback(callback: (command: CommandTemplate) => void): void {
    this.commandCallback = callback
  }

  // 获取指定类别的指令
  getCommandsByCategory(category: string): CommandTemplate[] {
    const filtered: CommandTemplate[] = []
    for (const command of this.commandTemplates) {
      if (command.category === category) {
        filtered.push(command)
      }
    }
    return filtered
  }

  // 获取修饰符名称
  getModifierName(type: string): string {
    const names: Record<string, string> = {
      'experience': '经验加成',
      'technique': '技巧加成',
      'inertia': '惰性惩罚',
      'profession': '职业加成',
      'trait': '词条加成'
    }
    return names[type] ?? type
  }
}
