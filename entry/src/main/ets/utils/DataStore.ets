// utils/DataStore.ets
// 通用轻量持久化辅助（封装 HarmonyOS Preferences）。
// 目的：把 SaveManager / TraitDefinitionManager 等各自重复的
//   「getPreferences + init + JSON 序列化」样板收敛到一处，让各 Manager
//   只关心「自己的领域数据」，不重复实现存储底座。
//
// 约定：
//   - 每个 store 用独立 storeName；不同 key 区分记录。
//   - 读写均为异步；值统一以 JSON 字符串持久化。
//   - 惰性初始化：首次 getInstance(storeName) 需 context，缓存实例避免重复打开。

import { preferences } from '@kit.ArkData'

// 简单的 key-value JSON 存储句柄
export class JsonStore {
  private readonly storeName: string
  private pref?: preferences.Preferences

  private constructor(storeName: string) {
    this.storeName = storeName
  }

  // 打开（或取缓存）指定 store
  static async open(context: Context, storeName: string): Promise<JsonStore> {
    const store = new JsonStore(storeName)
    await store.init(context)
    return store
  }

  private async init(context: Context): Promise<void> {
    try {
      this.pref = await preferences.getPreferences(context, this.storeName)
    } catch (e) {
      console.error(`[DataStore] 打开 ${this.storeName} 失败:`, JSON.stringify(e))
    }
  }

  /**
   * 读取 JSON 值。key 不存在或解析失败 → 返回 fallback。
   * 泛型默认返回 T；读取失败时给默认值。
   */
  async getJson<T>(key: string, fallback: T): Promise<T> {
    if (!this.pref) {
      return fallback
    }
    let raw: string = ''
    try {
      const v = await this.pref.get(key, '')
      if (typeof v === 'string') {
        raw = v
      }
    } catch (e) {
      console.error(`[DataStore] 读取 ${this.storeName}/${key} 失败:`, JSON.stringify(e))
      return fallback
    }
    if (raw === '') {
      return fallback
    }
    try {
      return JSON.parse(raw) as T
    } catch (e) {
      console.error(`[DataStore] 解析 ${this.storeName}/${key} 失败:`, e)
      return fallback
    }
  }

  /** 写入并落盘 JSON 值 */
  async putJson<T>(key: string, value: T): Promise<void> {
    if (!this.pref) {
      return
    }
    try {
      await this.pref.put(key, JSON.stringify(value))
      await this.pref.flush()
    } catch (e) {
      console.error(`[DataStore] 写入 ${this.storeName}/${key} 失败:`, JSON.stringify(e))
    }
  }
}
