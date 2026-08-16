// pages/CharacterCreate.ets
import router from '@ohos.router'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'

@Entry
@Component
struct CharacterCreate {
  @State personName: string = ''
  @State selectedPersonality: string = ''
  @State selectedProfession: string = ''
  @State selfTitle: string = ''
  @State speechPattern: string = ''
  @State selectedTraits: string[] = []
  @State customTraits: string = ''
  @State characterPreview: string = ''

  private characterManager: CharacterManager = CharacterManager.getInstance()

  // 性格大类选项
  private personalityOptions: string[] = [
    '清冷禁欲',
    '热情开朗',
    '懦弱胆小',
    '坚韧不屈',
    '狡猾多变',
    '理性冷静',
    '感性冲动',
    '傲慢自负'
  ]

  // 职业选项
  private professionOptions: string[] = [
    '教令院学者',
    '月海亭秘书',
    '骑士',
    '商人',
    '艺术家',
    '医生',
    '军人',
    '教师'
  ]

  // 词条选项
  private traitOptions: string[] = [
    '肌肉爱好者',
    '擦枪走火',
    '知识渊博',
    '完美主义',
    '坚韧不拔',
    '精神强韧',
    '情感丰富',
    '理性分析',
    '高效率',
    '完美主义',
    '浪漫主义',
    '实用主义'
  ]

  build() {
    Column() {
      // 标题
      Text('创建异度旅客')
        .fontSize(24)
        .fontColor('#e94560')
        .fontWeight(FontWeight.Bold)
        .padding({ top: 20, bottom: 10 })

      // 角色预览
      this.buildCharacterPreview()

      Scroll() {
        Column() {
          // 姓名
          this.buildPersonNameInput()

          // 性格选择
          this.buildPersonalitySelector()

          // 职业选择
          this.buildProfessionSelector()

          // 自称输入
          this.buildSelfTitleInput()

          // 口癖输入
          this.buildSpeechPatternInput()

          // 词条选择
          this.buildTraitSelector()

          // 创建按钮
          Button('创建角色')
            .width('80%')
            .height(50)
            .fontSize(18)
            .backgroundColor('#e94560')
            .margin({ top: 30, bottom: 20 })
            .onClick(() => {
              this.createCharacter()
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#1a1a2e')
  }

  @Builder
  buildCharacterPreview() {
    Column() {
      Text('角色预览')
        .fontSize(16)
        .fontColor('#ffd93d')
        .margin({ bottom: 10 })

      Text(this.getCharacterPreview())
        .fontSize(14)
        .fontColor($r('sys.color.white'))
        .padding(10)
        .textAlign(TextAlign.Center)
    }
    .width('90%')
    .backgroundColor('#16213e')
    .borderRadius(10)
    .padding(15)
    .margin({ bottom: 15 })
  }

  @Builder
  buildPersonNameInput() {
    Column() {
      Text('姓名')
        .fontSize(16)
        .fontColor('#4ecca3')
        .margin({ bottom: 10 })

      TextInput({ placeholder: '例如：竹青，月影...', text: this.personName })
        .width('100%')
        .height(40)
        .backgroundColor('#0f3460')
        .fontColor($r('sys.color.white'))
        .placeholderColor('#666666')
        .onChange((value: string) => {
          this.personName = value
          this.updatePreview()
        })
    }
    .width('100%')
    .margin({ bottom: 15 })
  }

  @Builder
  buildPersonalitySelector() {
    Column() {
      Text('选择性格大类')
        .fontSize(16)
        .fontColor('#4ecca3')
        .margin({ bottom: 10 })

      Grid() {
        ForEach(this.personalityOptions, (personality: string) => {
          GridItem() {
            Button(personality)
              .width('100%')
              .height(40)
              .fontSize(12)
              .backgroundColor(this.selectedPersonality === personality ? '#e94560' : '#0f3460')
              .fontColor($r('sys.color.white'))
              .onClick(() => {
                this.selectedPersonality = personality
                this.updatePreview()
              })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')
      .margin({ bottom: 15 })
    }
  }

  @Builder
  buildProfessionSelector() {
    Column() {
      Text('选择职业')
        .fontSize(16)
        .fontColor('#4ecca3')
        .margin({ bottom: 10 })

      Grid() {
        ForEach(this.professionOptions, (profession: string) => {
          GridItem() {
            Button(profession)
              .width('100%')
              .height(40)
              .fontSize(12)
              .backgroundColor(this.selectedProfession === profession ? '#e94560' : '#0f3460')
              .fontColor($r('sys.color.white'))
              .onClick(() => {
                this.selectedProfession = profession
                this.updatePreview()
              })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')
      .margin({ bottom: 15 })
    }
  }

  @Builder
  buildSelfTitleInput() {
    Column() {
      Text('自称')
        .fontSize(16)
        .fontColor('#4ecca3')
        .margin({ bottom: 10 })

      TextInput({ placeholder: '例如：在下、我、本座...', text: this.selfTitle })
        .width('100%')
        .height(40)
        .backgroundColor('#0f3460')
        .fontColor($r('sys.color.white'))
        .placeholderColor('#666666')
        .onChange((value: string) => {
          this.selfTitle = value
          this.updatePreview()
        })
    }
    .width('100%')
    .margin({ bottom: 15 })
  }

  @Builder
  buildSpeechPatternInput() {
    Column() {
      Text('口癖/说话风格')
        .fontSize(16)
        .fontColor('#4ecca3')
        .margin({ bottom: 10 })

      TextInput({ placeholder: '例如：严谨学术、简洁干练、温和有礼...', text: this.speechPattern })
        .width('100%')
        .height(40)
        .backgroundColor('#0f3460')
        .fontColor($r('sys.color.white'))
        .placeholderColor('#666666')
        .onChange((value: string) => {
          this.speechPattern = value
          this.updatePreview()
        })
    }
    .width('100%')
    .margin({ bottom: 15 })
  }

  @Builder
  buildTraitSelector() {
    Column() {
      Text('选择词条')
        .fontSize(16)
        .fontColor('#4ecca3')
        .margin({ bottom: 10 })

      Grid() {
        ForEach(this.traitOptions, (trait: string) => {
          GridItem() {
            Button(trait)
              .width('100%')
              .height(35)
              .fontSize(11)
              .backgroundColor(this.selectedTraits.includes(trait) ? '#e94560' : '#0f3460')
              .fontColor($r('sys.color.white'))
              .onClick(() => {
                this.toggleTrait(trait)
                this.updatePreview()
              })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .columnsGap(5)
      .rowsGap(5)
      .width('100%')

      // 自定义词条输入
      Row() {
        TextInput({ placeholder: '添加自定义词条...' })
          .layoutWeight(1)
          .height(35)
          .backgroundColor('#0f3460')
          .fontColor($r('sys.color.white'))
          .placeholderColor('#666666')
          .onChange((value: string) => {
            this.customTraits = value
          })

        Button('添加')
          .width(60)
          .height(35)
          .fontSize(12)
          .backgroundColor('#4ecca3')
          .onClick(() => {
            if (this.customTraits && this.customTraits.trim()) {
              this.selectedTraits.push(this.customTraits.trim())
              this.customTraits = ''
              this.updatePreview()
            }
          })
      }
      .width('100%')
      .margin({ top: 10, bottom: 15 })
    }
  }

  toggleTrait(trait: string): void {
    const index = this.selectedTraits.indexOf(trait)
    if (index > -1) {
      this.selectedTraits.splice(index, 1)
    } else {
      this.selectedTraits.push(trait)
    }
  }

  getCharacterPreview(): string {
    const parts: string[] = []
    if (this.personName) {
      parts.push(`姓名：${this.personName}`)
    }
    if (this.selectedPersonality) {
      parts.push(`性格：${this.selectedPersonality}`)
    }
    if (this.selectedProfession) {
      parts.push(`职业：${this.selectedProfession}`)
    }
    if (this.selfTitle) {
      parts.push(`自称：${this.selfTitle}`)
    }
    if (this.speechPattern) {
      parts.push(`口癖：${this.speechPattern}`)
    }
    if (this.selectedTraits.length > 0) {
      parts.push(`词条：${this.selectedTraits.join('、')}`)
    }

    if (parts.length === 0) {
      return '请选择性格和职业来创建角色'
    }

    return parts.join('\n')
  }

  updatePreview(): void {
    this.characterPreview = this.getCharacterPreview()
  }

  createCharacter(): void {
    if (!this.selectedPersonality || !this.selectedProfession) {
      AlertDialog.show({
        title: '提示',
        message: '请至少选择性格和职业',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        confirm: {
          value: '确定',
          action: () => {}
        }
      })
      return
    }

    try {
      const character = this.characterManager.createCustomCharacter(
        this.personName || "竹青",
        this.selectedPersonality,
        this.selfTitle || '我',
        this.speechPattern || '普通',
        this.selectedProfession,
        this.selectedTraits
      )

      // 跳转到游戏主页面
      router.pushUrl({
        url: 'pages/GameMain',
        params: {
          characterId: character.instanceId
        }
      })
    } catch (error) {
      console.error('Character creation failed:', error)
      AlertDialog.show({
        title: '错误',
        message: '角色创建失败，请重试',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        confirm: {
          value: '确定',
          action: () => {}
        }
      })
    }
  }
}