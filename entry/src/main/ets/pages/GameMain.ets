// pages/GameMain.ets
import { StatusBar } from '../components/gameMainComponents/StatusBar'
import { CurrentCommandArea } from '../components/gameMainComponents/CurrentCommandArea'
import { ScenarioInteractionArea } from '../components/gameMainComponents/ScenarioInteractionArea'
import { CommandPanel } from '../components/gameMainComponents/CommandPanel'

import router from '@ohos.router'
import { CharacterManager } from '../managers/CharacterManager'
import { CharacterInstance } from '../models/Character'

import fs from '@ohos.file.fs';
import util from '@ohos.util';

@Entry
@Component
struct GameMain {
  @State character: CharacterInstance | undefined = undefined
  private characterManager: CharacterManager = CharacterManager.getInstance()

  @State textList: string[] = [];
  @State textParagraph: string = ''
  @State commandText: string = ''
  @State LoadedData: boolean = false;

  // 人物欢愉条当前值 / 欢愉倍率（映射到 character.lustProfile）
  @State pleasureBar: number = 0
  @State lustMultiplier: number = 0
  // 玩家欢愉条（玩家系统未实现，暂用占位固定 0）
  @State playerPleasureBar: number = 0

  async aboutToAppear() {
    //const context = this.getUIContext().getHostContext()

    // 从路由参数或存储中获取角色
    const params = router.getParams() as Record<string, string>
    console.log('[GameMain] 路由参数原始值:', JSON.stringify(params))
    if (params && params['characterId']) {
      const characterId = params['characterId']
      console.log('[GameMain] 获取到characterId:', characterId, '类型:', typeof characterId)
      this.character = this.characterManager.getCharacter(characterId)
      console.log('[GameMain] 角色实例获取结果:', this.character ? `成功，角色名: ${this.character.id}` : '失败，未找到角色')
    }else {
      console.warn('[GameMain] 未获取到有效的characterId参数')
      console.log('[GameMain] params详情:', {
        hasParams: !!params,
        paramsKeys: params ? Object.keys(params) : [],
        characterId: params?.['characterId']
      })
    }

    if (!this.character) {
      // 创建默认角色
      this.character = this.characterManager.createCharacter('scholar_001')
    }

    // 初始化欢愉条状态
    if (this.character) {
      this.pleasureBar = this.character.lustProfile.pleasureBar
      this.lustMultiplier = this.character.lustProfile.lustMultiplier
    }

    this.LoadedData = true;
  }

  // 指令产生欢愉值：累加欢愉条，打满则提升欢愉倍率并归零，同步回角色
  handleLustGain(gain: number): void {
    if (!this.character || gain <= 0) {
      return
    }
    const cap = this.character.lustProfile.pleasureBarCap
    this.pleasureBar += gain
    // 每次打满提升欢愉倍率（固定占位 perFull=0.1）
    if (cap > 0) {
      while (this.pleasureBar >= cap) {
        this.pleasureBar -= cap
        this.lustMultiplier += 0.1
        console.log(`[欢愉] 欢愉条打满！欢愉倍率提升到: ${this.lustMultiplier}`)
      }
    }
    // 同步回角色（为后续存档/其他读取保持一致）
    this.character.lustProfile.pleasureBar = this.pleasureBar
    this.character.lustProfile.lustMultiplier = this.lustMultiplier
  }

  build() {
    Stack(){
      Column() {
        // 玩家状态栏（玩家属性展示，玩家系统未实现前暂用角色占位）
        StatusBar({
          character: this.character,
          role: 'player',
          pleasureBar: this.playerPleasureBar,
          pleasureBarCap: 100
        })

        // 对话显示区域
        ScenarioInteractionArea({ textParagraph: this.textParagraph})

        CurrentCommandArea({displayText : this.commandText})//`${this.getTextAtOffset(0)} ${['主动', '被动'].includes(this.selectedCategoryItem) ? this.selectedCategoryItem : ''} ${this.selectedOptionParts}`})
        // 当前人物状态栏（人物属性展示）
        StatusBar({ character: this.character, role: 'character', pleasureBar: this.pleasureBar, pleasureBarCap: this.character?.lustProfile.pleasureBarCap ?? 100 })
        // 指令面板
        CommandPanel({
          character: this.character,
          onConfirm: (textParagraph) =>
          { this.textParagraph = textParagraph; this.textList.push(textParagraph)
            if ( textParagraph === '两人一起射精' ){
              (async () => {
                await writeToTxt(getContext(this), getContext(this).filesDir + '/novel.txt', this.textList)
              })();
            }
          },
          onChange: ( commandText) => { this.commandText = commandText },
          onLustGain: (gain: number) => { this.handleLustGain(gain) }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.Background_color'))

      if (!this.LoadedData){
        this.LoadingData()
      }
    }
  }

  checkGameStatus() {
    if (!this.character) return

    const status = this.characterManager.checkCharacterStatus(this.character)

    switch (status) {
      case 'death':
        this.showGameOver('角色因心智崩溃而死亡')
        break
      case 'complete_obedience':
        this.showGameOver('角色已经完全服从')
        break
      case 'critical_mental':
        AlertDialog.show({
          title: '警告',
          message: '角色心智状态危险，继续审讯可能导致死亡',
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '继续审讯',
            action: () => {}
          },
          secondaryButton: {
            value: '暂停审讯',
            action: () => {
              // 暂停或返回
            }
          }
        })
        break
    }
  }

  showGameOver(message: string) {
    AlertDialog.show({
      title: '审讯结束',
      message: message,
      autoCancel: false,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '返回主菜单',
        action: () => {
          router.pushUrl({ url: 'pages/Index' })
        }
      },
      secondaryButton: {
        value: '重新开始',
        action: () => {
          this.aboutToAppear()
        }
      }
    })
  }

  @Builder
  LoadingData(){
    Column(){
      Text('加载中...'){}
      .fontSize(48)
      .fontColor($r('app.color.Card_text_color_main'))
      .backgroundColor($r('app.color.Background_color'))
    }
  }

}

async function writeToTxt(context: Context, filePath: string, stringList: string[]): Promise<void> {
  try {
    // 关键：先确保目录存在
    if (!fs.accessSync(context.filesDir)) {
      fs.mkdirSync(context.filesDir, true);  // true = 递归创建
      console.info('创建目录:', context.filesDir);
    }

    const content = stringList.join('\n') + '\n';
    const file = fs.openSync(filePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      const written = fs.writeSync(file.fd, content);
      console.info('写入成功');
      console.info('路径:', filePath);
      console.info('写入字节数:', written);
    } finally {
      fs.closeSync(file);
    }
  } catch (error) {
    console.error('写入失败:', JSON.stringify(error));
  }
}
