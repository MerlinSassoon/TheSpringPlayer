// managers/CommandRouter.ets
// [REVIEW M7] 场景进局指令的路由编解码：收敛 GameRelax 写 / GameMain 读 的手拆 6 个 router 参数再重组。
// 纯函数：把一次「预设要进局的初始指令 CommandState + 发起方」编码为 router params（Record<string,string>），
// 以及反向解码还原。依赖方向：managers → managers（CommandState 类型），零业务。
import { CommandState } from './CommandSystem'

// 路由键常量（单一真源，供写/读两侧复用，避免散落 key 字面量）
export const ROUTE_KEY_CHARACTER = 'characterId'
export const ROUTE_KEY_KIND = 'sceneStateKind'
export const ROUTE_KEY_POSTURE = 'sceneStatePosture'
export const ROUTE_KEY_SEG_ACTION = 'sceneStateSegAction'
export const ROUTE_KEY_SEG_START = 'sceneStateSegStart'
export const ROUTE_KEY_SEG_END = 'sceneStateSegEnd'
export const ROUTE_KEY_INITIATOR = 'sceneInitiator'

// 把一次「进局初始指令 + 发起方」编码为 router params（供 GameRelax pushGameMain 使用）。
// 约定：只编码首段（预设动作均为单段）；无段则各 seg 字段置 ''。
// 保留 characterId（由调用方据所选旅客填充）。
export function encodeSceneAction(
  state: CommandState,
  isTravelerInitiated: boolean
): Record<string, string> {
  const params: Record<string, string> = {}
  params[ROUTE_KEY_KIND] = state.kind
  params[ROUTE_KEY_POSTURE] = state.posture
  if (state.segments.length > 0) {
    const s = state.segments[0]
    params[ROUTE_KEY_SEG_ACTION] = s.action
    params[ROUTE_KEY_SEG_START] = s.start
    params[ROUTE_KEY_SEG_END] = s.end
  } else {
    params[ROUTE_KEY_SEG_ACTION] = ''
    params[ROUTE_KEY_SEG_START] = ''
    params[ROUTE_KEY_SEG_END] = ''
  }
  params[ROUTE_KEY_INITIATOR] = isTravelerInitiated ? 'traveler' : 'player'
  return params
}

// 把 router params 解码还原为进局初始指令；非 normal 态（不进局的预设不适用）返回 null。
// 与既有 gate：`sceneStateKind !== 'normal'` → 不处理。
export function decodeSceneAction(params: Record<string, string>): CommandState | null {
  if (!params) return null
  if (params[ROUTE_KEY_KIND] !== 'normal') return null
  const action = params[ROUTE_KEY_SEG_ACTION] ?? ''
  return {
    kind: 'normal',
    posture: params[ROUTE_KEY_POSTURE] ?? '',
    segments: action.length > 0
      ? [{
          action: action,
          start: params[ROUTE_KEY_SEG_START] ?? '',
          end: params[ROUTE_KEY_SEG_END] ?? ''
        }]
      : []
  }
}

// 读取发起方标志（traveler→true 反搭讪；否则玩家发起）
export function sceneInitiatedByTraveler(params: Record<string, string>): boolean {
  return params !== null && params[ROUTE_KEY_INITIATOR] === 'traveler'
}
