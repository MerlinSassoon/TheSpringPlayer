// components/CharacterStatus.ets
import { CharacterInstance } from '../models/Character'

@Component
export struct CharacterStatus {
  @Prop character: CharacterInstance | null = null
  @State showDetailedStats: boolean = false

  build() {
    Column() {
      if (this.character) {
        // 基本信息栏
        this.buildBasicInfo()

        // 主要数值条
        this.buildMainStats()

        // 详细统计（可展开）
        if (this.showDetailedStats) {
          this.buildDetailedStats()
        }

        // 展开/收起按钮
        Button(this.showDetailedStats ? '收起详情' : '展开详情')
          .fontSize(12)
          .height(30)
          .backgroundColor('#533483')
          .margin({ top: 5 })
          .onClick(() => {
            this.showDetailedStats = !this.showDetailedStats
          })
      } else {
        Text('未选择角色')
          .fontSize(14)
          .fontColor('#666666')
          .padding(10)
      }
    }
    .width('100%')
    .backgroundColor('#16213e')
    .borderRadius(8)
    .padding(10)
  }

  @Builder
  buildBasicInfo() {
    Row() {
      // 角色头像占位
      Column() {
        Text('👤')
          .fontSize(30)
          .margin({ bottom: 5 })

        Text(this.character?.profession ?? '')
          .fontSize(12)
          .fontColor('#e94560')
      }
      .width(60)
      .alignItems(HorizontalAlign.Center)

      // 角色信息
      Column() {
        Text(`${this.character?.basePersonality ?? ''} | ${this.character?.profession ?? ''}`)
          .fontSize(14)
          .fontColor(Color.White)
          .fontWeight(FontWeight.Bold)

        Text(`自称：${this.character?.selfTitle ?? ''}`)
          .fontSize(12)
          .fontColor('#cccccc')

        Text(`口癖：${this.character?.speechPattern ?? ''}`)
          .fontSize(12)
          .fontColor('#cccccc')

        if (this.character?.traits && this.character.traits.length > 0) {
          Text(`词条：${this.character.traits.join('、')}`)
            .fontSize(11)
            .fontColor('#4ecca3')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 10 })
    }
    .width('100%')
    .margin({ bottom: 10 })
  }

  @Builder
  buildMainStats() {
    Column({ space: 8 }) {
      // 精力值
      this.buildStatBar('精力值', this.character?.currentStats.energy ?? 0, 100, '#4ecca3')

      // 心智体
      this.buildStatBar('心智体', this.character?.currentStats.mentalState ?? 100, 100, '#ff6b6b')

      // 服从度
      this.buildStatBar('服从度', this.character?.currentStats.obedience ?? 0, 100, '#ffd93d')

      // 信任度
      this.buildStatBar('信任度', this.character?.currentStats.trust ?? 50, 100, '#8e44ad')

      // 恐惧度
      this.buildStatBar('恐惧度', this.character?.currentStats.fear ?? 0, 100, '#e74c3c')
    }
    .width('100%')
  }

  @Builder
  buildStatBar(label: string, value: number, maxValue: number, color: string) {
    Row() {
      Text(label)
        .fontSize(11)
        .fontColor('#cccccc')
        .width(50)

      // 进度条
      Stack({ alignContent: Alignment.Start }) {
        // 背景
        Row()
          .width('100%')
          .height(8)
          .backgroundColor('#333333')
          .borderRadius(4)

        // 前景
        Row()
          .width(`${(value / maxValue) * 100}%`)
          .height(8)
          .backgroundColor(color)
          .borderRadius(4)
          .animation({ duration: 300, curve: Curve.EaseOut })
      }
      .layoutWeight(1)
      .margin({ left: 5, right: 5 })

      Text(`${value.toFixed(0)}/${maxValue}`)
        .fontSize(10)
        .fontColor(Color.White)
        .width(50)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .height(20)
  }

  @Builder
  buildDetailedStats() {
    Column({ space: 5 }) {
      Divider()
        .strokeWidth(1)
        .color('#666666')
        .margin({ top: 5, bottom: 5 })

      Text('详细统计')
        .fontSize(13)
        .fontColor('#4ecca3')
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 5 })

      // 抗性信息
      Row() {
        Text('物理抗性：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(`${((this.character?.resistances.physicalResistance ?? 0) * 100).toFixed(0)}%`)
          .fontSize(11)
          .fontColor('#ff6b6b')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row() {
        Text('精神抗性：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(`${((this.character?.resistances.mentalResistance ?? 0) * 100).toFixed(0)}%`)
          .fontSize(11)
          .fontColor('#8e44ad')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row() {
        Text('情感抗性：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(`${((this.character?.resistances.emotionalResistance ?? 0) * 100).toFixed(0)}%`)
          .fontSize(11)
          .fontColor('#4ecca3')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      // 审讯阶段
      Row() {
        Text('当前阶段：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(this.getPhaseText(this.character?.currentPhase ?? 0))
          .fontSize(11)
          .fontColor('#ffd93d')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      // 审讯历史数量
      Row() {
        Text('审讯次数：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(`${this.character?.interrogationHistory.length ?? 0}`)
          .fontSize(11)
          .fontColor(Color.White)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      // 对话状态
      Row() {
        Text('配合度：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(`${((this.character?.dialogueState.cooperationLevel ?? 0) * 100).toFixed(0)}%`)
          .fontSize(11)
          .fontColor('#4ecca3')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row() {
        Text('性格变化：')
          .fontSize(11)
          .fontColor('#cccccc')
        Text(`${((this.character?.dialogueState.personalityShift ?? 0) * 100).toFixed(0)}%`)
          .fontSize(11)
          .fontColor('#ff6b6b')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .padding({ top: 5 })
  }

  getPhaseText(phase: number): string {
    switch (phase) {
      case 0:
        return '初始阶段'
      case 1:
        return '轻度服从'
      case 2:
        return '中度服从'
      case 3:
        return '高度服从'
      default:
        return '未知'
    }
  }
}