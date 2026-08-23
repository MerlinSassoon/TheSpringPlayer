// managers/TraitDefinitionManager.ets
// 词条定义管理服务（单例）：词条「默认静态定义 + 用户运行时编辑/新建」的可写覆盖层。
// 职责：
//   - 默认定义：来自 TraitConfig.getDefaultTraits()（全局不变静态基线）
//   - 覆盖定义：用户经「编辑词条 / 新建词条」产生的修改，持久化到 Preferences
//   - 合并：工作注册表 = 默认定义 + 覆盖（按 id 覆盖或追加新 id），
//     写入 TraitConfig.setWorkingTraits()，使所有查询/聚合即时生效
// 存储底座已收敛到 utils/DataStore.ets，本模块只关心「词条定义」领域逻辑。
import { JsonStore } from '../utils/DataStore'
import { TraitDef } from '../configs/TraitConfig'
import { getDefaultTraits, setWorkingTraits } from '../configs/TraitConfig'

const STORE_NAME = 'stringplayer_trait_defs'
const KEY_OVERRIDES = 'trait_overrides'
const KEY_DELETED = 'trait_deleted'

export class TraitDefinitionManager {
  private static instance: TraitDefinitionManager | null = null
  private store?: JsonStore
  // 用户覆盖表（id → 定义）；`edited` 标记该字段是否经过用户编辑（区别于纯用户新增）
  private overrides: TraitDef[] = []
  // 已删除词条 id：删除后（无论内置还是自定义）从工作注册表彻底隐藏
  private deletedIds: string[] = []
  private loaded: boolean = false

  private constructor() {
  }

  static async getInstance(context: Context): Promise<TraitDefinitionManager> {
    if (!TraitDefinitionManager.instance) {
      TraitDefinitionManager.instance = new TraitDefinitionManager()
      await TraitDefinitionManager.instance.init(context)
    }
    return TraitDefinitionManager.instance
  }

  private async init(context: Context): Promise<void> {
    try {
      this.store = await JsonStore.open(context, STORE_NAME)
      await this.reload()
    } catch (e) {
      console.error('[TraitDefinitionManager] 初始化失败:', e)
    }
  }

  // 从 Preferences 载入覆盖并合并进工作注册表
  private async reload(): Promise<void> {
    if (!this.store) {
      this.loaded = true
      return
    }
    this.overrides = await this.store.getJson<TraitDef[]>(KEY_OVERRIDES, [])
    this.deletedIds = await this.store.getJson<string[]>(KEY_DELETED, [])
    this.applyMerge()
    this.loaded = true
  }

  // 合并默认 + 覆盖 → 工作注册表（剔除已删除词条）
  private applyMerge(): void {
    const merged: TraitDef[] = []
    const deleted = new Set<string>(this.deletedIds)
    // 先放默认（已删除的内置词条不再出现）
    const defaults = getDefaultTraits()
    for (const d of defaults) {
      if (deleted.has(d.id)) {
        continue
      }
      const over = this.findOverrideById(d.id)
      merged.push(over ? over : d)
    }
    // 再追加纯新增（id 不在默认中的覆盖，或覆盖已删除则跳过）
    for (const o of this.overrides) {
      if (deleted.has(o.id)) {
        continue
      }
      if (!defaults.some(d => d.id === o.id)) {
        merged.push(o)
      }
    }
    setWorkingTraits(merged)
  }

  private findOverrideById(id: string): TraitDef | undefined {
    for (const o of this.overrides) {
      if (o.id === id) return o
    }
    return undefined
  }

  // ===== 编辑/新建 =====
  // 写入（覆盖同 id 或追加新 id）并落盘。
  // 若该词条曾被删除，保存 = 重新创建（从删除清单移除）。
  async saveTrait(def: TraitDef): Promise<void> {
    const idx = this.overrides.findIndex(o => o.id === def.id)
    if (idx >= 0) {
      this.overrides[idx] = def
    } else {
      this.overrides.push(def)
    }
    this.deletedIds = this.deletedIds.filter(id => id !== def.id)
    await this.persist()
  }

  // 删除一条词条：移除覆盖，并标记为已删除（内置/自定义一律从工作注册表彻底隐藏）
  async removeTrait(id: string): Promise<void> {
    this.overrides = this.overrides.filter(o => o.id !== id)
    if (!this.deletedIds.includes(id)) {
      this.deletedIds.push(id)
    }
    await this.persist()
  }

  // 该 id 是否已被删除（从工作注册表隐藏）
  isDeleted(id: string): boolean {
    return this.deletedIds.includes(id)
  }

  // 重置：清除所有覆盖与删除标记，恢复默认定义
  async resetToDefaults(): Promise<void> {
    this.overrides = []
    this.deletedIds = []
    await this.persist()
  }

  private async persist(): Promise<void> {
    if (!this.store) {
      return
    }
    try {
      await this.store.putJson(KEY_OVERRIDES, this.overrides)
      await this.store.putJson(KEY_DELETED, this.deletedIds)
      this.applyMerge()
    } catch (e) {
      console.error('[TraitDefinitionManager] 持久化失败:', e)
    }
  }

  // 该 id 是否是「纯新增」词条（不在默认基线中）
  isCustom(id: string): boolean {
    return !getDefaultTraits().some(d => d.id === id)
  }
}
