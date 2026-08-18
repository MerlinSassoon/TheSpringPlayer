// managers/SaveManager.ets
// 存档管理服务（单例）：基于 JsonStore（Preferences 封装）的多进度存档。
// 职责：
//   - 进度存档列表的读/写/删（一玩家可多进度，均为独立完整快照）
//   - 存档内容 = 玩家快照 + 约会对象列表快照 + 预留时间/运势接口
// 存储底座已收敛到 utils/DataStore.ets，本模块只关心「进度存档」领域逻辑。
import { JsonStore } from '../utils/DataStore'
import { SaveSlot } from '../models/SaveSlot'
import { CharacterInstance } from '../models/Character'
import { CharacterManager } from './CharacterManager'

const STORE_NAME = 'stringplayer_saves'
const KEY_SLOTS = 'save_slots'

export class SaveManager {
  private static instance: SaveManager | null = null
  private store?: JsonStore

  private constructor() {
  }

  static async getInstance(context: Context): Promise<SaveManager> {
    if (!SaveManager.instance) {
      SaveManager.instance = new SaveManager()
      await SaveManager.instance.init(context)
    }
    return SaveManager.instance
  }

  private async init(context: Context): Promise<void> {
    this.store = await JsonStore.open(context, STORE_NAME)
  }

  // ===== 读取 =====
  async getSlots(): Promise<SaveSlot[]> {
    if (!this.store) {
      return []
    }
    return this.store.getJson<SaveSlot[]>(KEY_SLOTS, [])
  }

  async getSlot(slotId: string): Promise<SaveSlot | undefined> {
    const slots = await this.getSlots()
    return slots.find(s => s.slotId === slotId)
  }

  // ===== 写入（新建 slotId 或覆盖同 slotId） =====
  async saveSlot(slot: SaveSlot): Promise<void> {
    if (!this.store) {
      return
    }
    // 持久化前对 player/dateList 做深拷贝快照：存档不再持有运行期对象的共享引用
    const snapshot: SaveSlot = this.toSnapshot(slot)
    const slots = await this.getSlots()
    const idx = slots.findIndex(s => s.slotId === slot.slotId)
    snapshot.updatedAt = Date.now()
    if (idx >= 0) {
      slots[idx] = snapshot
    } else {
      slots.push(snapshot)
    }
    await this.store.putJson(KEY_SLOTS, slots)
  }

  // 把槽位内容替换为深拷贝快照（player/dateList），切断与运行期对象引用
  private toSnapshot(slot: SaveSlot): SaveSlot {
    const cm = CharacterManager.getInstance()
    const dateSnap: CharacterInstance[] = []
    for (const c of slot.dateList) {
      dateSnap.push(cm.deepCopyCharacter(c))
    }
    return {
      slotId: slot.slotId,
      playerName: slot.playerName,
      createdAt: slot.createdAt,
      updatedAt: slot.updatedAt,
      note: slot.note,
      player: cm.deepCopyCharacter(slot.player),
      dateList: dateSnap,
      timeData: slot.timeData,
      buffData: slot.buffData
    }
  }

  // ===== 删除 =====
  async deleteSlot(slotId: string): Promise<void> {
    if (!this.store) {
      return
    }
    const rest = (await this.getSlots()).filter(s => s.slotId !== slotId)
    await this.store.putJson(KEY_SLOTS, rest)
  }

  // ===== 辅助 =====
  generateSlotId(): string {
    return 'slot_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9)
  }
}
