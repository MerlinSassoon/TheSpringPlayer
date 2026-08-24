// managers/PersonaProvider.ets
// [REVIEW S1] 从 CommandSystem 拆出「人物参数提供者」层（零风险先做）：
//   纯类型/实现，无 CommandSystem 内部状态依赖，供指令数值引擎作可插拔人物参数桥接。
// 依赖方向：manager → models（类型）+ configs（数值基线）+ TraitResolver（sumTraits），无反向依赖。
import { LustProfile, BodySensitivity, TraitGains, TraitSource } from '../models/Character'
import { sumTraits } from './TraitResolver'

/**
 * 人物参数提供者（可插拔接口）。
 * 词条增益按「指令类型 / 体位 / 部位」分维度查询，取值来自对 LustProfile.traits 的即时聚合。
 */
export interface PersonaProvider {
  getLustBaseValue(): number;
  getBodySensitivity(body: string): BodySensitivity;
  getKissBonus(): number; // 亲吻增伤（指令乘区）
  getStrokeBonus(): number; // 爱抚增伤（指令乘区）
  getPostureBonus(posture: string): number; // 体位增伤（按完整体位名）
  getBodyBonus(body: string): number; // 身体增伤（按 20 部位名）
  getEnergyBonus(): number; // 精力增伤（独立乘区）
  getStaminaBonus(): number; // 体位行动扣体力
  getSexBonus(): number; // 射精扣体力
  getLustMultiplier(): number;
  getPleasureBarCap(): number;
  getTraitSource(): TraitSource; // 各维度来源词条名（供数值日志回显）
}

export class LustProfileProvider implements PersonaProvider {
  private profile: LustProfile;
  private gainsCache: TraitGains | null = null;
  constructor(profile: LustProfile) {
    this.profile = profile;
  }
  getLustBaseValue(): number {
    return this.profile ? this.profile.lustBaseValue : 0;
  }
  getBodySensitivity(body: string): BodySensitivity {
    const s = this.profile && this.profile.bodySensitivity ? this.profile.bodySensitivity[body] : undefined;
    return s ? s : { base: 0, sync: 0 };
  }
  getKissBonus(): number {
    return this.gains().kissBonus;
  }
  getStrokeBonus(): number {
    return this.gains().strokeBonus;
  }
  getPostureBonus(posture: string): number {
    const g = this.gains();
    return g.postureBonuses[posture] ?? 0;
  }
  getBodyBonus(body: string): number {
    const g = this.gains();
    return g.bodyBonuses[body] ?? 0;
  }
  getEnergyBonus(): number {
    return this.gains().energyBonus;
  }
  getStaminaBonus(): number {
    return this.gains().staminaBonus;
  }
  getSexBonus(): number {
    return this.gains().sexBonus;
  }
  getLustMultiplier(): number {
    return this.profile ? this.profile.lustMultiplier : 0;
  }
  getPleasureBarCap(): number {
    return this.profile ? this.profile.pleasureBarCap : 100;
  }
  // 词条增益优先取 buildProfile 已算好的一次性缓存（profile.traitGains），
  // 缺失时懒算一次；同一 provider 实例内后续 get*Bonus 复用，避免多次重复聚合。
  private gains() {
    if (this.profile && this.profile.traitGains) {
      return this.profile.traitGains;
    }
    if (!this.gainsCache) {
      this.gainsCache = sumTraits(this.profile && this.profile.traits ? this.profile.traits : []);
    }
    return this.gainsCache;
  }

  // 各维度来源词条名（供数值日志回显）；无则回空 map
  getTraitSource(): TraitSource {
    if (this.profile && this.profile.traitSource) {
      return this.profile.traitSource;
    }
    return emptyTraitSource();
  }
}

// 空来源兜底
let _emptySource: TraitSource | null = null;
export function emptyTraitSource(): TraitSource {
  if (!_emptySource) {
    _emptySource = {
      kiss: [], stroke: [], energy: [], stamina: [], sex: [],
      postures: {}, bodies: {}
    };
  }
  return _emptySource;
}
