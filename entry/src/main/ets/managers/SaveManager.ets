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

// 存档容量约束（全局不变式，统一收敛于此，供各页面做预检/拦截）
const MAX_SLOTS_PER_PLAYER = 4 // 每个玩家最多 4 个存档栏
const MAX_PLAYERS = 3 // 最多创建 3 个玩家（按玩家身份 id 去重）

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
  // 覆盖/更新现有槽位：不增加槽位数，仅校验归属一致性（覆盖需保持同一玩家身份）。
  // 新建槽位：校验「该玩家 ≤ 4 栏」与「全玩家总数 ≤ 3」。
  // @returns true=已保存；false=被容量/唯一性约束拦截（未写入）
  async saveSlot(slot: SaveSlot): Promise<boolean> {
    if (!this.store) {
      return false
    }
    // 玩家身份统一以 player.instanceId 为准（快照深拷贝会保留 instanceId，稳定可识别）
    const playerId = this.playerIdOf(slot)

    const slots = await this.getSlots()
    const existingIdx = slots.findIndex(s => s.slotId === slot.slotId)

    if (existingIdx >= 0) {
      // 覆盖：不得改变槽位归属玩家 → 先做一致性校验
      const targetPlayerId = this.playerIdOf(slots[existingIdx])
      if (targetPlayerId !== playerId) {
        console.warn(`[存档] 覆盖失败：不能覆盖其他玩家的存档 (${targetPlayerId} != ${playerId})`)
        return false
      }
      // 覆盖不增加槽位数，直接写入
      const snapshot: SaveSlot = this.toSnapshot(slot)
      snapshot.updatedAt = Date.now()
      slots[existingIdx] = snapshot
      await this.store.putJson(KEY_SLOTS, slots)
      return true
    }

    // 新建槽位：归属玩家槽位数上限
    const playerSlots = slots.filter(s => this.playerIdOf(s) === playerId).length
    if (playerSlots >= MAX_SLOTS_PER_PLAYER) {
      console.warn(`[存档] 新建失败：玩家已满 ${MAX_SLOTS_PER_PLAYER} 个存档栏`)
      return false
    }
    // 新建槽位：若是个新玩家（此前无其存档），执行全玩家总数上限
    const isNewPlayer = !slots.some(s => this.playerIdOf(s) === playerId)
    if (isNewPlayer) {
      const distinctPlayers = this.distinctPlayerCount(slots)
      if (distinctPlayers >= MAX_PLAYERS) {
        console.warn(`[存档] 新建失败：已达 ${MAX_PLAYERS} 名玩家上限`)
        return false
      }
    }

    const snapshot: SaveSlot = this.toSnapshot(slot)
    snapshot.updatedAt = Date.now()
    slots.push(snapshot)
    await this.store.putJson(KEY_SLOTS, slots)
    return true
  }

  // 玩家身份标识：一律以 player.instanceId 为准（不依赖姓名）
  private playerIdOf(slot: SaveSlot): string {
    return slot.player && slot.player.instanceId ? slot.player.instanceId : slot.slotId
  }

  // 统计全存档中的不同玩家数（按身份 id 去重）
  distinctPlayerCount(slots?: SaveSlot[]): number {
    const list = slots ? slots : []
    const seen = new Set<string>()
    for (const s of list) {
      seen.add(this.playerIdOf(s))
    }
    return seen.size
  }

  // 检查是否还能为该玩家新建槽位（≤ MAX_SLOTS_PER_PLAYER）
  canCreateSlotFor(slots: SaveSlot[], playerId: string): boolean {
    const count = slots.filter(s => this.playerIdOf(s) === playerId).length
    return count < MAX_SLOTS_PER_PLAYER
  }

  // 检查是否还能新建一个玩家（不同玩家总数 < MAX_PLAYERS 且该玩家尚不存在）
  canCreatePlayerFor(slots: SaveSlot[], playerId: string): boolean {
    const exists = slots.some(s => this.playerIdOf(s) === playerId)
    if (!exists && this.distinctPlayerCount(slots) >= MAX_PLAYERS) {
      return false
    }
    return true
  }

  // 该玩家在当前槽位中是否已满存档栏
  slotFullFor(slots: SaveSlot[], playerId: string): boolean {
    return !this.canCreateSlotFor(slots, playerId)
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
