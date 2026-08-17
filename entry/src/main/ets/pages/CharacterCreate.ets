// pages/CharacterCreate.ets
import { CharacterManager } from '../managers/CharacterManager'
import { GameStateManager } from '../models/GameState'

@Entry
@Component
struct CharacterCreate {
  @State personName: string = ''
  @State selectedPersonality: string = ''
  @State selectedProfession: string = ''
  @State selectedTraits: string[] = []
  @State customTraits: string = ''
  @State characterPreview: string = ''
  // 创建模式：'player'（创建玩家）| 'date'（创建约会对象）
  private createMode: string = 'player'

  private characterManager: CharacterManager = CharacterManager.getInstance()
  private gameStateManager: GameStateManager = GameStateManager.getInstance()

  aboutToAppear(): void {
    const router = this.getUIContext().getRouter()
    const params = router.getParams() as Record<string, string>
    if (params && params['mode']) {
      this.createMode = params['mode']
    }
    // 模式标题提示
    console.log(`[CharacterCreate] 创建模式: ${this.createMode}`)
  }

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
      Text(this.createMode == 'player' ? '捏塑你的形象' : '捕获异度旅客')
        .fontSize(24)
        .fontColor($r('app.color.Card_text_color_main'))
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

          // 词条选择
          this.buildTraitSelector()

          // 创建按钮
          Button(this.createMode === 'player' ? "捏塑完成" : "确认捕获")
            .width('80%')
            .height(50)
            .fontSize(18)
            .fontColor($r('app.color.Card_text_color_main'))
            .backgroundColor($r('app.color.Card_text_color_orange'))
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
    .backgroundColor($r('app.color.Background_color'))
  }

  @Builder
  buildCharacterPreview() {
    Column() {
      Text(this.personName ? this.personName : '竹青')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_main'))
      Text(this.getCharacterPreview())
        .fontSize(14)
        .fontColor($r('app.color.Card_text_color_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .backgroundColor($r('app.color.Card_base_color'))
    .borderColor($r('app.color.Card_border_color'))
    .borderWidth({ bottom: 2 })
    .padding(10)
    .margin({ bottom: 5 })
  }

  @Builder
  buildPersonNameInput() {
    Column() {
      Text('姓名')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_orange'))
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 10 })

      TextInput({ placeholder: '例如：竹青，月影...', text: this.personName })
        .width('100%')
        .height(40)
        .backgroundColor($r('app.color.Card_secondary_color'))
        .fontColor($r('app.color.Card_text_color_main'))
        .placeholderColor($r('app.color.Card_shadow_color'))
        .borderColor($r('app.color.Card_border_color'))
        .borderWidth(1)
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
      Text('性格')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_orange'))
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 10 })

      Grid() {
        ForEach(this.personalityOptions, (personality: string) => {
          GridItem() {
            Button(personality)
              .width('100%')
              .height(30)
              .fontSize(12)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(this.selectedPersonality === personality ? 2 : 0.8)
              .fontColor($r('app.color.Card_text_color_main'))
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
      Text('职业')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_orange'))
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 10 })

      Grid() {
        ForEach(this.professionOptions, (profession: string) => {
          GridItem() {
            Button(profession)
              .width('100%')
              .height(30)
              .fontSize(12)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(this.selectedProfession === profession ? 2 : 0.8)
              .fontColor($r('app.color.Card_text_color_main'))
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
  buildTraitSelector() {
    Column() {
      Text('词条')
        .fontSize(16)
        .fontColor($r('app.color.Card_text_color_orange'))
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 10 })

      Grid() {
        ForEach(this.traitOptions, (trait: string) => {
          GridItem() {
            Button(trait)
              .width('100%')
              .height(35)
              .fontSize(11)
              .backgroundColor($r('app.color.Card_base_color'))
              .borderColor($r('app.color.Card_border_color'))
              .borderWidth(this.selectedTraits.includes(trait) ? 2 : 0.8)
              .fontColor($r('app.color.Card_text_color_main'))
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
      Row({ space : 15}) {
        TextInput({ placeholder: '添加自定义词条...' })
          .layoutWeight(1)
          .height(35)
          .backgroundColor($r('app.color.Card_secondary_color'))
          .fontColor($r('app.color.Card_text_color_main'))
          .placeholderColor($r('app.color.Card_shadow_color'))
          .borderColor($r('app.color.Card_border_color'))
          .borderWidth(1)
          .onChange((value: string) => {
            this.customTraits = value
          })

        Button('添加')
          .width(60)
          .height(35)
          .fontSize(12)
          .fontColor($r('app.color.Card_text_color_main'))
          .backgroundColor($r('app.color.Card_text_color_orange'))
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
    const personality = this.selectedPersonality || '性格'
    const profession = this.selectedProfession || '职业'
    return `${personality} | ${profession}`
  }

  updatePreview(): void {
    this.characterPreview = this.getCharacterPreview()
  }

  createCharacter(): void {
    if (!this.selectedPersonality || !this.selectedProfession) {
      this.getUIContext().showAlertDialog({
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
        this.selectedProfession,
        this.selectedTraits
      )

      if (this.createMode === 'date') {
        // 创建约会对象：存为当前约会对象，返回大厅（立绘点亮）
        this.gameStateManager.setCurrentCharacter(character)
        this.getUIContext().getRouter().back()
      } else {
        // 创建玩家：存为玩家，进入大厅/Hub
        this.gameStateManager.setPlayer(character)
        this.getUIContext().getRouter().pushUrl({ url: 'pages/GameHub' })
      }
    } catch (error) {
      console.error('Character creation failed:', error)
      this.getUIContext().showAlertDialog({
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