// managers/CommandDeriver.ets
// [REVIEW S1] 从 CommandSystem 拆出「派生 + 状态机校验」聚簇（第五聚簇）。
// 纯派生/校验：对「给定(姿势+动作段) 或 当前态」派生合法候选并校验硬约束。
// 不 mutate CommandSystem 实例状态（currentState/sustainPosture）；对「当前态」仅只读（currentState() 上下文回调）。
// 状态落盘（getCurrentCommand 写 currentState + afterCommit/syncSustainCommand）仍留 CommandSystem。
// 依赖方向 managers → models/configs/utils，无反向依赖；import CommandVocabulary 重导出类型保持既有消费方零改动。
import { StringListDict, ReachabilityTable } from './CommandVocabulary'
import { CommandState, LustSegment, CommandCandidate } from '../models/CommandTypes'
import { KISS, STROKE, SEX_CAT, WITHDRAW, EJACULATE, TO_MARK } from '../configs/CommandKeys'
import { warnLog } from '../utils/DebugLog'

// 派生引擎所需的外部数据/能力（由 CommandSystem 构造注入）：
//   数据项（categoryList/categoryParts/optionPartsData/validPostures/validTargets/reachability）为只读表；
//   currentState 只读回调（deriveCandidate 的派生基准）。本类不写回任何状态。
export interface DeriverContext {
  categoryList: string[]
  categoryParts: string[][]
  optionPartsData: Record<string, StringListDict[]>
  validPostures: string[]
  validTargets: string[]
  reachability: ReachabilityTable
  currentState: () => CommandState
}

export class CommandDeriver {
  private readonly ctx: DeriverContext

  constructor(ctx: DeriverContext) {
    this.ctx = ctx
  }

  // ===== 词集访问 =====
  // [REVIEW S3/Low] 动作 → 词集层下标（亲吻=layer0、爱抚=layer1）。
  private layerIndexOf(action: string): number {
    return action === KISS ? 0 : 1
  }

  private postureWords(posture: string, action: string): Set<string> {
    const key = posture === '' ? '' : posture;
    const layers = this.ctx.optionPartsData[key];
    const out: Set<string> = new Set();
    if (!layers) return out;
    const layerIndex = this.layerIndexOf(action);
    const layer = layers[layerIndex];
    if (!layer) return out;
    const cats = ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢'];
    for (const c of cats) {
      const words = layer[c];
      if (Array.isArray(words)) {
        for (const w of words) out.add(w);
      }
    }
    return out;
  }

  private canReach(from: string, to: string): boolean {
    const targets = this.ctx.reachability[from];
    return !!targets && targets.indexOf(to) >= 0;
  }

  private isTargetIn(posture: string, action: string, target: string): boolean {
    // 体位转换态（A到B）以「末段体位」为准识别目标词集（B 为落点）
    return this.postureWords(this.postureStay(posture), action).has(target);
  }

  // 取某类别下某可选项对应的「可选部位/动作词集」：
  //   亲吻/爱抚 → 全部位表（optionPartsData['']）对应动作层(layer 0/1)的词集；
  //   操干       → 全部位表 layer 2 对应主动/被动子项的体位基础名。
  // [REVIEW S3] 层下标由「类别名」推导（categoryToLayerIndex），不再直接取 categoryIndex。
  private optionPartsOfCategory(categoryIndex: number, categoryItem: string): string[] {
    const allTable = this.ctx.optionPartsData[''];
    if (!allTable) {
      return [];
    }
    const category = this.ctx.categoryList[categoryIndex];
    const layerIndex = this.categoryToLayerIndex(category);
    if (layerIndex < 0) {
      return [];
    }
    const layer = allTable[layerIndex];
    if (!layer) {
      return [];
    }
    const words = layer[categoryItem];
    return Array.isArray(words) ? words : [];
  }

  // [REVIEW S3] 类别 → 词集层下标（亲吻=0、爱抚=1、操干=2；其余类别无直接词集层，返回 -1）。
  private categoryToLayerIndex(category: string): number {
    if (category === KISS) return 0
    if (category === STROKE) return 1
    if (category === SEX_CAT) return 2
    return -1
  }

  // 统一纯函数：派生 + 校验。返回合法候选状态，非法返回 null。直接消费结构化 currentState，无字符串往返。
  // V2：在各级派生内按 level 降级产出，nextState 恒为玩家当前等级可执行形态；candidateLegal 硬约束不变。
  deriveCandidate(categoryIndex: number, categoryItem: string, optionParts: string, level: number): CommandState | null {
    const category = this.ctx.categoryList[categoryIndex];
    const cur = this.ctx.currentState();

    let nextState: CommandState | null;
    if (category === SEX_CAT) {
      nextState = this.derivePostureState(cur, optionParts, categoryItem, level);
    } else if (category === KISS || category === STROKE) {
      nextState = this.deriveActionState(cur, category, optionParts, level);
    } else {
      warnLog(`[CommandSystem] 未知指令类别: ${category}`);
      return null;
    }
    if (nextState === null) {
      return null;
    }

    if (!this.candidateLegal(nextState)) {
      return null;
    }
    return nextState;
  }

  private derivePostureState(state: CommandState, optionParts: string, categoryItem: string, level: number): CommandState {
    const newPosture = `${optionParts}（${categoryItem}）`;
    // 体位变更（新体位 ≠ 当前停留体位）：从「当前停留体位」单次转换到新体位。
    // 若当前已是转换态（含"到"），只取落点作为起点，保证最多一次「A到B」转换。
    // V2 ② 体位转换降级（§2.2）：体位转换（A到B）需 Lv2；Lv1 时直接确立 B（去"到"，无转换事件）。
    // [REVIEW M1 显式弃段] 面板选体位 = 明确「重设为纯体位」动作（SEGMENTS 清空），与 setCurrentCommand
    //   「体位+段共存」的共享体位回写路径语义不同——此处**有意丢弃已有亲吻/爱抚段**（选位即清动作）。
    if (state.posture && state.posture !== newPosture) {
      const from = this.postureStay(state.posture);
      if (from === newPosture) {
        return { kind: 'normal', posture: newPosture, segments: [] };
      }
      if (level >= 2) {
        return { kind: 'normal', posture: `${from}到${newPosture}`, segments: [] };
      }
      return { kind: 'normal', posture: newPosture, segments: [] };
    }
    return { kind: 'normal', posture: newPosture, segments: [] };
  }

  // 取体位串的「停留体位」：若已是转换态（含"到"），取最后一个"到"之后的落点；否则返回自身。
  // [REVIEW S3] public（单一真源）：供 DateSessionManager 等收敛跨文件重复实现。
  postureStay(posture: string): string {
    const idx = posture.lastIndexOf(TO_MARK);
    return idx >= 0 ? posture.substring(idx + TO_MARK.length) : posture;
  }

  // [REVIEW S3] 校验体位名是否为合法体位（validPostures 列表之一，含（主动）/（被动）标记）。
  isValidPosture(posture: string): boolean {
    if (!posture) return false
    const stay = this.postureStay(posture)
    return this.ctx.validPostures.indexOf(stay) >= 0
  }

  // 统计字符串中某子串出现次数
  private countChar(s: string, sub: string): number {
    return s.split(sub).length - 1
  }

  /**
   * 复合派生：复合指令的"重点动作"= 末段动作（最新执行的动作）。
   * 规则：同上（自 CommandSystem 迁移，逻辑零改动）。
   */
  private deriveActionState(state: CommandState, action: string, optionParts: string, level: number): CommandState | null {
    // 目标合法性
    if (!this.isTargetIn(state.posture, action, optionParts)) {
      warnLog(`[CommandSystem] ${action}目标不在词集内: ${optionParts}`);
      return null;
    }

    // 带动作的指令仅允许一段体位：若当前是转换态（A到B），追加动作段时体位落定为末段停留体位（B）
    const next: CommandState = { kind: 'normal', posture: this.postureStay(state.posture), segments: [] };
    for (const s of state.segments) {
      next.segments.push({ action: s.action, start: s.start, end: s.end });
    }

    const count = next.segments.length;
    if (count === 0) {
      next.segments.push({ action: action, start: optionParts, end: '' });
      return next;
    }

    // V2 ③ 双段防御降级（§2.2）：若当前已存在 2 段而玩家不足 Lv3，一律降为「体位 + 新动作（末段）」单段。
    if (count >= 2 && level < 3) {
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    const last = next.segments[count - 1];
    // 同动作（重点动作）：从"停留点"(末段终点 end 优先，否则起点 start) 继续延伸
    if (last.action === action) {
      const stay = last.end !== '' ? last.end : last.start;
      // DUAL_ACTOR_COMMAND §2.4 放宽「原地连续重复」：允许同一主体对同一部位连续重复动作。
      // ⚠️ 严格保留「双段 used 部位唯一」：本分支只产单段。
      if (optionParts === stay) {
        next.segments = [{ action: action, start: optionParts, end: '' }];
        return next; // 原地重复当前单动作
      }
      if (this.canReach(stay, optionParts)) {
        // V2 ① 延伸降级（§2.2）：亲吻X到Y 需 Lv2。Lv1 时去延伸。
        if (level < 2) {
          next.segments = [{ action: action, start: optionParts, end: '' }];
          return next;
        }
        next.segments[count - 1] = { action: action, start: stay, end: optionParts };
        return next;
      }
      // 不可达 → 重置为单段新动作
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    // 异动作：双段（亲吻并爱抚）需 Lv3；Lv<3 只产单段「新动作（末段）」。
    if (level < 3) {
      next.segments = [{ action: action, start: optionParts, end: '' }];
      return next;
    }

    // 异动作（Lv3）
    if (count < 2) {
      // 追加为新末段；被前置的原段必须收敛为单目标（去延伸，取其落点）
      if (this.segmentTargetOverlaps(next.segments, optionParts)) {
        return null;
      }
      const only = next.segments[0];
      const collapsed = this.collapseToSingle(only);
      next.segments = [collapsed];
      next.segments.push({ action: action, start: optionParts, end: '' });
      return next;
    }

    // 已达 2 段：顶掉非末段段（index 0），新动作置末段
    const kept = next.segments[count - 1];
    if (this.segmentHasPart(kept, optionParts)) {
      return null;
    }
    const collapsedKept = this.collapseToSingle(kept);
    next.segments = [collapsedKept, { action: action, start: optionParts, end: '' }];
    return next;
  }

  // 将动作段收敛为单目标：若有延伸(亲吻X到Y)则取其落点Y作为单目标
  private collapseToSingle(seg: LustSegment): LustSegment {
    if (seg.end !== '') {
      return { action: seg.action, start: seg.end, end: '' };
    }
    return { action: seg.action, start: seg.start, end: '' };
  }

  private segmentHasPart(seg: LustSegment, part: string): boolean {
    return seg.start === part || seg.end === part;
  }

  private segmentTargetOverlaps(segs: LustSegment[], part: string): boolean {
    for (const s of segs) {
      if (this.segmentHasPart(s, part)) {
        return true;
      }
    }
    return false;
  }

  // 纯校验：候选指令状态在硬约束下是否合法（体位/词集/延伸/部位唯一）。直接消费结构化 state，纯查询无副作用。
  private candidateLegal(state: CommandState): boolean {
    if (state.kind !== 'normal') return true
    // 体位转换最多一处「A到B」
    if (this.countChar(state.posture, TO_MARK) > 1) {
      return false;
    }
    const postureStay = this.postureStay(state.posture);
    if (state.posture.indexOf(TO_MARK) < 0 && state.posture !== '' && this.ctx.validPostures.indexOf(state.posture) < 0) {
      return false;
    }
    if (state.posture.indexOf(TO_MARK) >= 0 && this.ctx.validPostures.indexOf(postureStay) < 0) {
      return false;
    }
    // 各段目标合法 + 延伸可达
    for (const seg of state.segments) {
      if (!this.isTargetIn(state.posture, seg.action, seg.start)) {
        return false;
      }
      if (seg.end !== '' && (this.isTargetIn(state.posture, seg.action, seg.end) === false
        || !this.canReach(seg.start, seg.end))) {
        return false;
      }
    }
    // 一个部位只被动作一次
    const used = new Set<string>();
    for (const seg of state.segments) {
      const parts = [seg.start, seg.end].filter(p => p !== '');
      for (const p of parts) {
        if (used.has(p)) {
          return false;
        }
        used.add(p);
      }
    }
    return true;
  }

  // 供 UI 预判（置灰不可派生/非法选项）：选中该部位可否派生出合法指令。
  // V2 语义：仅反映「基础可达/合法」，不再含等级闸门。
  canDerive(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): boolean {
    if (optionParts === WITHDRAW || optionParts === EJACULATE) {
      return true;
    }
    return this.deriveCandidate(categoryIndex, categoryItem, optionParts, level) !== null;
  }

  // [DUAL_ACTOR_COMMAND §16.4 问题③ 选项A] 派生但不 commit（纯查询无副作用）。
  deriveCandidateState(categoryIndex: number, categoryItem: string, optionParts: string, level: number = 1): CommandState | null {
    const category = this.ctx.categoryList[categoryIndex];
    if (category === KISS || category === STROKE || category === SEX_CAT) {
      return this.deriveCandidate(categoryIndex, categoryItem, optionParts, level);
    }
    return null;
  }

  // 枚举当前全部合法完整候选（TRAVELER_AUTOMATION_IMPL.md §2.1）。deriveCandidate 是纯函数，遍历枚举不改变状态。
  // [REVIEW A6] 本入口返回「全部合法候选」——包含动作段与纯体位/「A到B」转换态，
  //   「旅客候选池只放单段动作 + 受体位冷却门控」的细化在调用方 beginTravelerTurnDual 实现。
  enumCommandCandidates(level: number = 1): CommandCandidate[] {
    const out: CommandCandidate[] = [];
    for (let ci = 0; ci < this.ctx.categoryList.length; ci++) {
      const category = this.ctx.categoryList[ci];
      const items = this.ctx.categoryParts[ci] ?? [];
      for (const item of items) {
        // 操干类别排除「停止」（其产出 拔出/射精，旅客候选池只放动作）
        if (category === SEX_CAT && item === '停止') {
          continue;
        }
        const parts = this.optionPartsOfCategory(ci, item);
        for (const part of parts) {
          const nextState = this.deriveCandidate(ci, item, part, level);
          if (nextState === null) {
            continue;
          }
          if (nextState.kind === 'withdraw' || nextState.kind === 'ejaculate') {
            continue;
          }
          out.push({ categoryIndex: ci, categoryItem: item, optionParts: part, nextState });
        }
      }
    }
    return out;
  }
}
