// managers/SaveManager.ets
// 存档管理服务（单例）：基于 Preferences + JSON 序列化。
// 职责：
//   - 进度存档列表的读/写/删（一玩家可多进度，均为独立完整快照）
//   - 存档内容 = 玩家快照 + 约会对象列表快照 + 预留时间/运势接口
// 注：Preferences 接口为异步；首次 getInstance 需传入 context 完成惰性初始化。
import { preferences } from '@kit.ArkData'
import { SaveSlot } from '../models/SaveSlot'

const STORE_NAME = 'stringplayer_saves'
const KEY_SLOTS = 'save_slots'

export class SaveManager {
  private static instance: SaveManager | null = null
  private pref?: preferences.Preferences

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
    this.pref = await preferences.getPreferences(context, STORE_NAME)
  }

  // ===== 读取 =====
  async getSlots(): Promise<SaveSlot[]> {
    if (!this.pref) {
      return []
    }
    const raw = await this.pref.get(KEY_SLOTS, '[]')
    try {
      return JSON.parse(raw as string) as SaveSlot[]
    } catch (e) {
      console.error('[SaveManager] 解析存档列表失败:', e)
      return []
    }
  }

  async getSlot(slotId: string): Promise<SaveSlot | undefined> {
    const slots = await this.getSlots()
    return slots.find(s => s.slotId === slotId)
  }

  // ===== 写入（新建 slotId 或覆盖同 slotId） =====
  async saveSlot(slot: SaveSlot): Promise<void> {
    if (!this.pref) {
      return
    }
    const slots = await this.getSlots()
    const idx = slots.findIndex(s => s.slotId === slot.slotId)
    slot.updatedAt = Date.now()
    if (idx >= 0) {
      slots[idx] = slot
    } else {
      slots.push(slot)
    }
    await this.pref.put(KEY_SLOTS, JSON.stringify(slots))
    await this.pref.flush()
  }

  // ===== 删除 =====
  async deleteSlot(slotId: string): Promise<void> {
    if (!this.pref) {
      return
    }
    const slots = await this.getSlots()
    const rest = slots.filter(s => s.slotId !== slotId)
    await this.pref.put(KEY_SLOTS, JSON.stringify(rest))
    await this.pref.flush()
  }

  // ===== 辅助 =====
  generateSlotId(): string {
    return 'slot_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9)
  }
}
