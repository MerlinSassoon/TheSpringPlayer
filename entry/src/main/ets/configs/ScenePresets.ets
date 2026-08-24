// configs/ScenePresets.ets
// 场景预设动作库（TRAVELER_AUTOMATION_IMPL.md §4/§5，D5/D9）。
// 纯配置叶节点：每条 ScenePresetAction 映射一个可直接入数值结算的指令状态
// `CommandState`（单类型真源，models/CommandTypes）。
// 预设动作经 GameRelax 弹窗选择后，以 CommandRouter 编码带入 GameMain（stageSceneActionX 复账），玩家 executeCommand 结算。
// 预设合法性（candidateLegal）由 managers 层静态预校验并拦截非法预设。
import { ScenePresetAction } from '../models/TravelerAutomation'
import { CommandState } from '../models/CommandTypes'

// [REVIEW Low] 场景展示名收敛到 config（GameRelax 不再内联硬编码 '酒吧'）。
export const SCENE_BAR_NAME: string = '酒吧'

// 亲吻 / 爱抚类预设：无体位，单动作段
function actionState(action: string, start: string, end: string): CommandState {
  return { kind: 'normal', posture: '', segments: [{ action, start, end }] }
}

// 体位类预设：纯体位，无动作段
function postureState(posture: string): CommandState {
  return { kind: 'normal', posture, segments: [] }
}

export const SCENE_PRESET_ACTIONS: ScenePresetAction[] = [
  { key: 'kiss_lips', label: '亲吻嘴唇', description: '轻吻旅客的嘴唇，试探态度。', state: actionState('亲吻', '嘴唇', '') },
  { key: 'kiss_cheek', label: '亲吻脸颊', description: '在脸颊落下一个温柔的吻。', state: actionState('亲吻', '脸颊', '') },
  { key: 'kiss_neck', label: '亲吻脖颈', description: '贴近颈侧，落下一吻。', state: actionState('亲吻', '脖颈', '') },
  { key: 'stroke_cheek', label: '轻抚脸颊', description: '伸手轻抚旅客的脸颊。', state: actionState('爱抚', '脸颊', '') },
  { key: 'stroke_breast', label: '爱抚胸肌', description: '手掌覆上旅客的胸口。', state: actionState('爱抚', '胸肌', '') },
  { key: 'stroke_hip', label: '抚过臀部', description: '手沿着旅臀线滑过。', state: actionState('爱抚', '臀部', '') },
  { key: 'posture_missionary', label: '传教士位', description: '示意进入传教士体位。', state: postureState('传教士位（主动）') },
  { key: 'posture_rider', label: '骑乘位', description: '邀请旅客坐入骑乘位。', state: postureState('骑乘位（主动）') }
]
