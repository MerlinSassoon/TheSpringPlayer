// managers/SaveManager.ets
// 存档管理服务（单例）：基于 JsonStore（Preferences 封装）的多进度存档。
// 职责：
//   - 进度存档列表的读/写/删（一玩家可多进度，均为独立完整快照）
//   - 存档内容 = 玩家快照 + 约会对象列表快照 + 预留时间/运势接口
//   - 槽位固定模型：3 个固定角色槽(PLAYER_SLOT_KEYS) × 每槽固定 4 个存档格(cellIndex 0-3)，
//     位置绝对固定、删除留空洞、不等重排，满足「12空4」「空空3空」这类稀疏占用。
//   - 认领规则：空角色槽对任意角色开放可认领，认领后整槽归该角色（含空格）；有主槽仅归属角色可写；
//     一角色可认领多个空槽（最多 3）；容量 = 每角色槽≤4 格 & 不同角色总数≤3。
// 存储底座已收敛到 utils/DataStore.ets，本模块只关心「进度存档」领域逻辑。
import { JsonStore } from '../utils/DataStore'
import { SaveSlot } from '../models/SaveSlot'
import { CharacterInstance } from '../models/Character'
import { CharacterManager } from './CharacterManager'

const STORE_NAME = 'stringplayer_saves'
const KEY_SLOTS = 'save_slots'

// 存档容量约束（全局不变式，统一收敛于此，供各页面做预检/拦截）
export const MAX_SLOTS_PER_PLAYER = 4 // 每个玩家最多 4 个存档栏
export const MAX_PLAYERS = 3 // 最多创建 3 个玩家（按玩家身份 id 去重）
// 固定玩家槽锚点（内置特殊标识）：决定存档固定在哪个玩家区，位置不随数量/顺序变动
export const PLAYER_SLOT_KEYS: string[] = ['player_1', 'player_2', 'player_3']

// 单个固定角色槽的展示视图（固定 4 个存档格，空位为 null；位置由 slotKey + cellIndex 固定）
// 由 buildPlayerViews 从原始 slots 投影而来，供页面直接渲染（页面不再自行做领域推导）。
export interface PlayerSaveView {
  slotKey: string // 内置特殊标识：固定角色槽锚点（player_1/2/3），位置不随数据变动
  playerId: string // 该槽当前归属角色身份 id（空槽为空串）
  playerName: string
  isEmpty: boolean // 该角色槽当前无任何存档（空角色槽）
  cells: (SaveSlot | null)[] // 长度固定 4
}

export class SaveManager {
  private static instance: SaveManager | null = null
  private store?: JsonStore
  // 内存权威缓存：一经 loadSlots 填充后，读写都走它，避免 Preferences 读改写竞态导致
  // 「覆盖/删除后需退出重进才显示」的陈旧问题。磁盘仅作为备份/冷启动来源。
  private slotsCache: SaveSlot[] | null = null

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

  // ===== 读取（内存缓存优先；首次从磁盘载入） =====
  async getSlots(): Promise<SaveSlot[]> {
    if (this.slotsCache === null) {
      this.slotsCache = this.store ? await this.store.getJson<SaveSlot[]>(KEY_SLOTS, []) : []
    }
    // 返回浅拷贝数组（元素引用共享），防止调用方增删影响缓存长度；字段读改写由 saveSlot 统一落盘
    return this.slotsCache.slice()
  }

  // 仅供本类的内部读取：直接触达缓存，不做浅拷贝
  private async cache(): Promise<SaveSlot[]> {
    if (this.slotsCache === null) {
      await this.getSlots()
    }
    return this.slotsCache!
  }

  async getSlot(slotId: string): Promise<SaveSlot | undefined> {
    const slots = await this.getSlots()
    return slots.find(s => s.slotId === slotId)
  }

  // ===== 写入（新建 slotId 或覆盖同 slotId） =====
  // 覆盖/更新现有槽位：不增加槽位数，仅校验归属一致性（覆盖需保持同一玩家身份）。
  // 新建槽位：校验「该玩家 ≤ 4 栏」与「全玩家总数 ≤ 3」。
  // 槽位固定：新槽分配 playerSlot（空区认领/复用已有）与 cellIndex（区内首个空格）。
  // @returns true=已保存；false=被容量/唯一性约束拦截（未写入）
  async saveSlot(slot: SaveSlot): Promise<boolean> {
    if (!this.store) {
      return false
    }
    // 玩家身份统一以 player.instanceId 为准（快照深拷贝会保留 instanceId，稳定可识别）
    const playerId = this.playerIdOf(slot)

    const slots = await this.cache()
    const existingIdx = slots.findIndex(s => s.slotId === slot.slotId)

    if (existingIdx >= 0) {
      // 覆盖：不得改变槽位归属玩家 → 先做一致性校验
      const targetPlayerId = this.playerIdOf(slots[existingIdx])
      if (targetPlayerId !== playerId) {
        return false
      }
      // 覆盖不增加槽位数，直接写入（沿用原有 playerSlot / cellIndex，保持槽位固定）
      const snapshot: SaveSlot = this.toSnapshot(slot)
      snapshot.updatedAt = Date.now()
      slots[existingIdx] = snapshot
      await this.store.putJson(KEY_SLOTS, slots)
      return true
    }

    // 新建槽位
    // 分配目标角色槽锚点：页面已传(认领空槽/有主槽)；未传时(如角色创建初始建档)自动取空闲槽/复用本人槽
    if (!slot.playerSlot) {
      slot.playerSlot = this.assignAnchorForNewPlayer(slots, playerId)
    }
    if (!slot.playerSlot) {
      return false // 无可用角色槽（3 个角色槽已用尽）
    }
    // 容量校验1：目标角色槽内已占存档数 <4（每个角色槽最多 4 个存档格）
    const zoneSlots = slots.filter(s => s.playerSlot === slot.playerSlot)
    if (zoneSlots.length >= MAX_SLOTS_PER_PLAYER) {
      return false
    }
    // 容量校验2：若这是个全新的角色（此前无其任何存档），执行不同角色总数上限 ≤3
    const isNewPlayer = !slots.some(s => this.playerIdOf(s) === playerId)
    if (isNewPlayer) {
      const distinctPlayers = this.distinctPlayerCount(slots)
      if (distinctPlayers >= MAX_PLAYERS) {
        return false
      }
    }
    // 分配角色槽内的固定数据格位（取该槽内首个空格；页面已传 cellIndex 则沿用）
    if (slot.cellIndex === undefined) {
      slot.cellIndex = this.assignCellIndex(zoneSlots)
    }

    const snapshot: SaveSlot = this.toSnapshot(slot)
    snapshot.updatedAt = Date.now()
    slots.push(snapshot)
    await this.store.putJson(KEY_SLOTS, slots)
    return true
  }

  // 为新玩家分配首个空闲玩家区锚点；若该玩家已有存档则沿用其既有锚点
  private assignAnchorForNewPlayer(slots: SaveSlot[], playerId: string): string {
    const existing = slots.find(s => this.playerIdOf(s) === playerId && s.playerSlot)
    if (existing && existing.playerSlot) {
      return existing.playerSlot
    }
    const used = new Set<string>()
    for (const s of slots) {
      if (s.playerSlot) {
        used.add(s.playerSlot)
      }
    }
    for (const key of PLAYER_SLOT_KEYS) {
      if (!used.has(key)) {
        return key
      }
    }
    return '' // 无空闲锚点（正常情况下不会发生，已被 MAX_PLAYERS 拦截）
  }

  // 为「指定区内已有存档」分配首个空闲数据格位（0..MAX_SLOTS_PER_PLAYER-1）
  private assignCellIndex(existingInSameZone: SaveSlot[]): number {
    const used = new Set<number>()
    for (const s of existingInSameZone) {
      if (s.cellIndex !== undefined) {
        used.add(s.cellIndex)
      }
    }
    for (let i = 0; i < MAX_SLOTS_PER_PLAYER; i++) {
      if (!used.has(i)) {
        return i
      }
    }
    return -1 // 区内已满（应被 PlayerSlots 上限拦截，正常不会发生）
  }

  // 玩家身份标识：一律以 player.instanceId 为准（不依赖姓名）
  private playerIdOf(slot: SaveSlot): string {
    return slot.player && slot.player.instanceId ? slot.player.instanceId : slot.slotId
  }

  // 统计全存档中的不同玩家数（按身份 id 去重）
  distinctPlayerCount(slots?: SaveSlot[]): number {
    const list = slots ? slots : this.slotsCache ?? []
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

  // ===== 领域视图投影（供存档选择页直接渲染，页面不再自行推导） =====

  // 按固定角色槽 + 固定数据格位构建视图（位置绝对固定：始终按 PLAYER_SLOT_KEYS 顺序渲染 3 个槽；
  // 每个存档按其 cellIndex 落位，删除留空洞，不等重排 → 支持「12空4」「空空3空」）。
  // 含对缺 playerSlot / cellIndex 的旧存档的兼容补全。
  buildPlayerViews(slots: SaveSlot[]): PlayerSaveView[] {
    // 兼容缺 playerSlot 的旧存档：按「同玩家既有锚点」或「首个空闲锚点」补全
    const pidAnchor: Record<string, string> = {}
    for (const s of slots) {
      if (s.playerSlot) {
        pidAnchor[this.playerIdOf(s)] = s.playerSlot
      }
    }
    const freeIter = PLAYER_SLOT_KEYS.slice()
    for (const s of slots) {
      if (!s.playerSlot) {
        let anchor = pidAnchor[this.playerIdOf(s)]
        if (!anchor) {
          anchor = freeIter.find(k => !this.anchorUsed(pidAnchor, k)) || ''
          if (anchor) {
            pidAnchor[this.playerIdOf(s)] = anchor
          }
        }
        s.playerSlot = anchor
      }
    }

    // 固定 3 个角色槽
    const views: PlayerSaveView[] = []
    for (let i = 0; i < PLAYER_SLOT_KEYS.length; i++) {
      const key = PLAYER_SLOT_KEYS[i]
      const zoneSlots = slots.filter(s => s.playerSlot === key)
      const cells: (SaveSlot | null)[] = new Array<SaveSlot | null>(MAX_SLOTS_PER_PLAYER).fill(null)
      // 先按已固化的 cellIndex 落位（覆盖后仍留在原格）
      for (const s of zoneSlots) {
        if (s.cellIndex !== undefined && s.cellIndex >= 0 && s.cellIndex < MAX_SLOTS_PER_PLAYER) {
          cells[s.cellIndex] = s
        }
      }
      // 兼容缺 cellIndex 的旧存档：顺序填入首个空格
      let free = 0
      for (const s of zoneSlots) {
        if (s.cellIndex === undefined) {
          while (free < MAX_SLOTS_PER_PLAYER && cells[free] !== null) {
            free++
          }
          if (free < MAX_SLOTS_PER_PLAYER) {
            cells[free] = s
            free++
          }
        }
      }
      const first = zoneSlots.length > 0 ? zoneSlots[0] : null
      const pid = first ? this.playerIdOf(first) : ''
      const name = first && first.player ? first.player.name : (first ? first.playerName : '空玩家位')
      views.push({
        slotKey: key,
        playerId: pid,
        playerName: name,
        isEmpty: zoneSlots.length === 0,
        cells
      })
    }
    return views
  }

  // 判断某锚点是否已被某玩家占用
  private anchorUsed(pidAnchor: Record<string, string>, anchor: string): boolean {
    for (const k of Object.keys(pidAnchor)) {
      if (pidAnchor[k] === anchor) {
        return true
      }
    }
    return false
  }

  // 该角色槽是否归某玩家所有：直接按槽的归属角色 ID(view.playerId) 判定，不遍历存档。
  // 支持一个角色认领多个角色槽：只需比对传入 playerId 与该槽归属即可。
  isCurrentPlayerOwner(view: PlayerSaveView, playerId: string): boolean {
    return !!playerId && !!view.playerId && view.playerId === playerId
  }

  // 该角色槽是否可被某玩家写入：
  //   - 空角色槽（整槽下无任何存档）：对任意玩家开放，可认领（无论其是否已有专属槽）。
  //   - 有主的角色槽：仅其归属玩家可写（含其空格）；其他玩家不可写。
  //   跨角色覆盖由 saveSlot 兜底 + UI 置灰。
  canSaveInto(view: PlayerSaveView, playerId: string): boolean {
    if (!playerId) {
      return false
    }
    // 空角色槽：任意玩家均可认领存档
    if (view.isEmpty) {
      return true
    }
    // 有主角色槽：仅归属玩家可写（支持本人认领多个槽 → 全部可用）
    return this.isCurrentPlayerOwner(view, playerId)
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
      playerSlot: slot.playerSlot,
      cellIndex: slot.cellIndex,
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
    this.slotsCache = (await this.cache()).filter(s => s.slotId !== slotId)
    await this.store.putJson(KEY_SLOTS, this.slotsCache)
  }

  // ===== 辅助 =====
  generateSlotId(): string {
    return 'slot_' + Date.now() + '_' + Math.random().toString(36).substr(2, 9)
  }
}
