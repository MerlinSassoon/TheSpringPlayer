// models/SaveSlot.ets
// 存档数据模型（进度存档）。
// 结构：
//   - slotId：存档唯一 id
//   - player：玩家完整快照（姓名/性格/职业/词条/情欲专精等级+进度）
//   - dateList：该进度下的约会对象列表快照
//   - 预留接口：时间系统(timeData)、运势系统(buffData)，供后续推进时扩展字段
import { CharacterInstance } from './Character'

export interface SaveSlot {
  slotId: string
  playerName: string // 归属玩家名（存档选择界面的分组/展示用）
  createdAt: number
  updatedAt: number
  note?: string // 备注（可选），存档选择时显示
  player: CharacterInstance // 玩家快照
  dateList: CharacterInstance[] // 约会对象列表快照
  // ===== 预留接口（未来系统） =====
  // 时间系统：Day / 时段等，当前仅占位，后续实现时填充
  timeData?: TimeSaveData
  // 运势系统：当前运势/ buff，当前仅占位
  buffData?: BuffSaveData
}

// 时间系统存档数据结构（预留；当前只有字段命名，无实现）
export interface TimeSaveData {
  day?: number
  timeSlot?: string // 早 / 中 / 晚
}

// 运势/Buff 系统存档数据结构（预留）
export interface BuffSaveData {
  luckSigned?: string // 占位：本日运势签名
  activeBuffs?: string[] // 占位：生效中的 buff 标识
}
