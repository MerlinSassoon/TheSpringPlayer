// managers/TraitDefinitionManager.ets
// 词条定义管理服务（单例）：词条「默认静态定义 + 用户运行时编辑/新建」的可写覆盖层。
// 职责：
//   - 默认定义：来自 TraitConfig.getDefaultTraits()（全局不变静态基线）
//   - 覆盖定义：用户经「编辑词条 / 新建词条」产生的修改，持久化到 Preferences
//   - 合并：工作注册表 = 默认定义 + 覆盖（按 id 覆盖或追加新 id），
//     写入 TraitConfig.setWorkingTraits()，使所有查询/聚合即时生效
// 注：Preferences 接口为异步；首次 getInstance 需传入 context 完成惰性初始化。
import { preferences } from '@kit.ArkData'
import { TraitDef } from '../configs/TraitConfig'
import { getDefaultTraits, setWorkingTraits } from '../configs/TraitConfig'

const STORE_NAME = 'stringplayer_trait_defs'
const KEY_OVERRIDES = 'trait_overrides'

export class TraitDefinitionManager {
  private static instance: TraitDefinitionManager | null = null
  private pref?: preferences.Preferences
  // 用户覆盖表（id → 定义）；`edited` 标记该字段是否经过用户编辑（区别于纯用户新增）
  private overrides: TraitDef[] = []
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
      this.pref = await preferences.getPreferences(context, STORE_NAME)
      await this.reload()
    } catch (e) {
      console.error('[TraitDefinitionManager] 初始化失败:', e)
    }
  }

  // 从 Preferences 载入覆盖并合并进工作注册表
  private async reload(): Promise<void> {
    if (!this.pref) {
      this.loaded = true
      return
    }
    try {
      const raw = await this.pref.get(KEY_OVERRIDES, '[]')
      this.overrides = JSON.parse(raw as string) as TraitDef[]
    } catch (e) {
      console.error('[TraitDefinitionManager] 解析覆盖失败:', e)
      this.overrides = []
    }
    this.applyMerge()
    this.loaded = true
  }

  // 合并默认 + 覆盖 → 工作注册表
  private applyMerge(): void {
    const merged: TraitDef[] = []
    // 先放默认
    const defaults = getDefaultTraits()
    for (const d of defaults) {
      const over = this.findOverrideById(d.id)
      merged.push(over ? over : d)
    }
    // 再追加纯新增（id 不在默认中的覆盖）
    for (const o of this.overrides) {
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
  // 写入（覆盖同 id 或追加新 id）并落盘
  async saveTrait(def: TraitDef): Promise<void> {
    const idx = this.overrides.findIndex(o => o.id === def.id)
    if (idx >= 0) {
      this.overrides[idx] = def
    } else {
      this.overrides.push(def)
    }
    await this.persist()
  }

  // 删除一个词条覆盖（恢复为默认；若为纯新增则删除该词条）
  async removeTrait(id: string): Promise<void> {
    this.overrides = this.overrides.filter(o => o.id !== id)
    await this.persist()
  }

  // 重置：清除所有覆盖，恢复默认定义
  async resetToDefaults(): Promise<void> {
    this.overrides = []
    await this.persist()
  }

  private async persist(): Promise<void> {
    if (!this.pref) {
      return
    }
    try {
      await this.pref.put(KEY_OVERRIDES, JSON.stringify(this.overrides))
      await this.pref.flush()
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
