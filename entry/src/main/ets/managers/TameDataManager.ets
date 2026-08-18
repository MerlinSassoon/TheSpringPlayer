// managers/TameDataManager.ets
// 指令/数值系统门面：持有 CommandSystem，向上层(CommandPanel/GameMain)暴露统一接口。
// 职责：组装并持有 CommandSystem；转发指令派生/数值查询/文本生成。
// 数据加载已分离到 GameDataLoader（只负责 rawfile → CommandSystemContext）。
// 对上层保持既有接口不变。
import {
  CommandSystem, CommandSystemContext, CommandParseResult, CalcTarget,
  ScenarioMap, StringListDict, PersonaProvider, LustProfileProvider
} from './CommandSystem';
import { loadCommandSystemContext } from './GameDataLoader'
import { LustProfile } from '../models/Character'

let instance: TameDataManager | null = null;
let initPromise: Promise<TameDataManager> | null = null;

export class TameDataManager {
  // 合并的指令+数值系统
  private cs: CommandSystem

  private constructor(cs: CommandSystem) {
    this.cs = cs;
  }

  static getInstance(context: Context): Promise<TameDataManager> {
    if (instance) return Promise.resolve(instance);
    if (initPromise) return initPromise;

    initPromise = (async () => {
      const ctx: CommandSystemContext = await loadCommandSystemContext(context);
      const cs = new CommandSystem(ctx);
      instance = new TameDataManager(cs);
      return instance;
    })();

    return initPromise;
  }

  // ===== 人物/词条接入点 =====
  setPersona(persona: PersonaProvider): void {
    this.cs.setPersona(persona);
  }

  // ===== 指令状态 =====
  get instantCommand(): string {
    return this.cs.instantCommand;
  }
  get sustainCommand(): string {
    return this.cs.sustainCommand;
  }

  // ===== UI 数据 =====
  getCategoryList(): string[] {
    return this.cs.getCategoryList();
  }
  getCategoryParts(): string[][] {
    return this.cs.getCategoryParts();
  }
  getOptionPartsData(): Record<string, StringListDict[]> {
    return this.cs.getOptionPartsData();
  }
  getScenarioInteraction(): Record<string, ScenarioMap> {
    return this.cs.getScenarioInteraction();
  }

  // ===== 指令系统 =====
  getCurrentCommand(categoryIndex: number, categoryItem: string, optionParts: string): void {
    this.cs.getCurrentCommand(categoryIndex, categoryItem, optionParts);
  }
  // 供 UI 预判当前部位按键可否派生出合法指令
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string): boolean {
    return this.cs.canDerive(categoryIndex, categoryItem, optionParts);
  }
  organizeLanguage(currentCategoryIndex: number, replaceText: string): string {
    return this.cs.organizeLanguage(currentCategoryIndex, replaceText);
  }
  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    return this.cs.parseInstantCommand(instantCommand);
  }
  // 重置指令状态（每局开始调用，避免跨页面残留）
  resetCommandState(): void {
    this.cs.resetCommandState();
  }

  // ===== 体位体力（体位通用，不区分 target；传入各自身份的 LustProfile） =====
  isPostureCommand(cmd: string): boolean {
    return this.cs.isPostureCommand(cmd);
  }
  intakePostureRate(cmd: string): number {
    return this.cs.postureRateOf(cmd);
  }
  calculateStaminaCostByPosture(cmd: string, lustProfile: LustProfile): number {
    const provider = new LustProfileProvider(lustProfile);
    return this.cs.staminaCostByPosture(cmd, provider);
  }

  // ===== 双主体（partner/player）计算，各自传入对应 LustProfile =====
  calculateLustValueFor(target: CalcTarget, cmd: string, lustProfile: LustProfile): number {
    return this.cs.calculateLustValueFor(target, cmd, new LustProfileProvider(lustProfile));
  }
  calculateEnergyValueFor(target: CalcTarget, cmd: string, lustProfile: LustProfile): number {
    return this.cs.calculateEnergyValueFor(target, cmd, new LustProfileProvider(lustProfile));
  }
  calculateEjacStaminaCostFor(target: CalcTarget, cmd: string, lustProfile: LustProfile): number {
    return this.cs.ejacStaminaCostFor(target, cmd, new LustProfileProvider(lustProfile));
  }
}
