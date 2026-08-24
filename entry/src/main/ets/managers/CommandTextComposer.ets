// managers/CommandTextComposer.ets
// [REVIEW S1] 从 CommandSystem 拆出「文本组合」聚簇（第四聚簇）。
// 纯文本生成/定位：结构化 CommandState → 段落文本（整串精写/单段/双段/纯体位/通用降级）→ 主体代词注入。
// 不持有 CommandSystem 实例状态；对「当前态读取 / 复用 renderState / 复用 textLibrary / organizeLanguage 的状态重置」，
// 通过注入的 TextComposerContext 回调接通，依赖方向 managers → utils/configs/models，无反向依赖。
import { TextLibrary } from '../utils/TextLibrary'
import { DUAL_TRACK_TEMPLATES, DUAL_TRACK_POSTURE_PREFIX } from '../configs/TextTemplates'
import { EJACULATE, KISS, TO_MARK } from '../configs/CommandKeys'
import { travelerTrace } from '../utils/DebugLog'
import {
  CommandState, LustSegment, CommandParseResult, ScenarioPart, ScenarioLookup, RenderOptions
} from '../models/CommandTypes'

// 文本组合器所需的外部能力（由 CommandSystem 构造注入，避免本类 import CommandSystem 造成循环）。
//   currentState/sustainPosture 只读回调 + resetCommandState 变更回调：供 organizeLanguage 按当前态生成/重置。
//   parseState/renderState/postureStay：复用 CommandSystem 的结构化解析/渲染/体位落点，保持单一真源。
export interface TextComposerContext {
  textLibrary: TextLibrary
  parseState: (cmd: string) => CommandState
  renderState: (state: CommandState) => string
  postureStay: (posture: string) => string
  currentState: () => CommandState
  sustainPosture: () => string
  resetCommandState: () => void
}

export class CommandTextComposer {
  private readonly ctx: TextComposerContext

  constructor(ctx: TextComposerContext) {
    this.ctx = ctx
  }

  // ===== 文本生成 =====
  // organizeLanguage：玩家当前指令预览/确认文本（§11 口径 A — origin 传「你」即以你为主动者）。
  organizeLanguage(_currentCategoryIndex: number, replaceText: string, originName?: string): string {
    let paragraph = ''
    const cur = this.ctx.currentState()
    if (cur.kind === 'withdraw') {
      paragraph = this.getEndParagraph(this.ctx.sustainPosture());
      this.ctx.resetCommandState();
    } else if (cur.kind === 'ejaculate') {
      this.ctx.resetCommandState();
      paragraph = '两人一起射精';
    } else {
      paragraph = this.organizeParagraph(cur)
    }
    return this.injectSubjects(paragraph, originName, replaceText);
  }

  // 对任意 CommandState 产出一段（不 mutate currentState；供双指令拼贴渲染旅客令等非当前状态）。
  // 与 organizeLanguage 的当前态核心逻辑一致；withdraw 的收束句按该态自身体位取 end。
  // [DUAL_ACTOR_COMMAND §17.2 问题②] 增可选 opts.withoutResult：为 true 时各处用「去 result」渲染
  //   （`{action}，{body}。\n`，不拼 result 反应语素），供双指令拼贴的**前段 {a}** 使用——
  //   「且」连接后前段末尾不应提前出现「反应收束」语义；后段 {b} 与单玩家独立预览仍保留 result。
  organizeParagraph(state: CommandState, opts?: RenderOptions): string {
    const withoutResult = !!(opts && opts.withoutResult)
    let paragraph = ''
    let branch = ''
    if (state.kind === 'withdraw') {
      branch = '拔出收束'
      paragraph = this.getEndParagraph(this.ctx.postureStay(state.posture))
    } else if (state.kind === 'ejaculate') {
      branch = EJACULATE
      paragraph = '两人一起射精'
    } else if (state.kind === 'none') {
      branch = '开场占位'
      paragraph = `准备开始调教{target}...`
    } else {
      const lookup = this.lookupScenario(state)
      if (lookup.precise) {
        // 整串精写命中：文学优先（保留原行为）[体位持续句前言?] + 精写
        const holding = lookup.posturePart
        branch = '整串精写'
        paragraph = holding
          ? `${this.clause([holding.action, lookup.precise.action, lookup.precise.body], lookup.precise.result, withoutResult)}\n`
          : `${this.clause([lookup.precise.action, lookup.precise.body], lookup.precise.result, withoutResult)}\n`
      } else if (state.segments.length === 1 && lookup.segParts[0]) {
        const seg = lookup.segParts[0]
        branch = '单段命中'
        paragraph = lookup.posturePart
          ? `${this.clause([lookup.posturePart.action, seg.action, seg.body], seg.result, withoutResult)}\n`
          : `${this.clause([seg.action, seg.body], seg.result, withoutResult)}\n`
      } else if (state.segments.length === 2 && lookup.segParts[0] && lookup.segParts[1]) {
        branch = '双段口/手双轨'
        paragraph = this.composeDualTrack(lookup, state, withoutResult)
      } else if (state.segments.length === 0) {
        const sp = this.getStartParagraph(this.ctx.renderState(state))
        branch = sp ? '纯体位/转换直取' : '通用降级'
        paragraph = sp
          ? `${this.clause([sp.action, sp.body], sp.result, withoutResult)}\n`
          : this.fallbackParagraph(state)
      } else {
        branch = '通用降级'
        paragraph = this.fallbackParagraph(state)
      }
    }
    // 文本检索数据流日志：记录该指令实际产出的文本与命中的检索分支（供真机核对「调取的文本」）。
    travelerTrace(`[文本检索] ${branch}${withoutResult ? '(去result)' : ''}：${this.ctx.renderState(state)} → ${paragraph.replace(/\n/g, '')}`)
    return paragraph
  }

  // [DUAL_ACTOR_COMMAND §17.2 问题②] 句段构造：默认 `items…，result。`；withoutResult 时 `items…。`
  //   （去 result 反应语素，供双指令拼贴**前段 {a}** 使用——「且」连接后前段不应提前出现反应收束语义）。
  //   items 为动作语素（体位前缀/动作/身体/…按分支各自拼好的段），result 为反应语素（末置）。
  private clause(items: string[], result: string, withoutResult: boolean): string {
    const head = items.join('，')
    if (!head) {
      // [REVIEW R5] withoutResult 契约：即使 head 为空也返回 ''（不泄漏 result 反应语素）。
      return withoutResult ? '' : (result ? `${result}。` : '')
    }
    return withoutResult ? `${head}。` : `${head}，${result}。`
  }

  // 对任意 CommandState 产出文本并注入主体（§5.2 / §11 口径 A），供双指令拼贴渲染各令（玩家/旅客）完成句。
  // 视角参数（DUAL_ACTOR_COMMAND §11.2 口径 A，全局替换）：「你」恒指玩家（应用使用者）：
  //   - 玩家令：originValue = '你'（发声主动者=玩家第二人称）、targetValue = 约会对象名。
  //   - 旅客令：originValue = 约会对象名（发声主动者）、targetValue = '你'（玩家为接收者）。
  renderParagraphFor(state: CommandState, originValue: string, targetValue?: string, opts?: RenderOptions): string {
    const paragraph = this.organizeParagraph(state, opts)
    return this.injectSubjects(paragraph, originValue, targetValue)
  }

  // B5-4 双段组合：口/手工具双轨，零动词提炼。
  // 亲吻段=口系（复用整句 action）；爱抚段=手系（去开头"你"，重框架）。
  // 形态：[体位前缀?] + 双动作并置 + 后段(result)收束。
  // 连接模板来自常量池 configs/TextTemplates（B5-6），运行时随机取一。
  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 每段 {kiss}/{stroke} 语素拼入「action + body」。
  private composeDualTrack(lookup: ScenarioLookup, state: CommandState, withoutResult: boolean = false): string {
    const segs = lookup.segParts
    const a = segs[0] ?? { action: '', body: '', result: '' }
    const b = segs[1] ?? { action: '', body: '', result: '' }
    // 段序的 action 类型：亲吻→口系；爱抚→手系
    const kinds = state.segments.map((s) => s.action)
    const kissPart = kinds[0] === KISS ? a : b
    const strokePart = kinds[0] === KISS ? b : a
    const kissAct = this.dualTrackClause(kissPart)
    const strokeAct = this.dualTrackClause(strokePart)
    // 从常量池随机取一条连接模板并填占位符（不强拆词）
    const tpl = DUAL_TRACK_TEMPLATES[Math.floor(Math.random() * DUAL_TRACK_TEMPLATES.length)]
    const joined = tpl.replace(/{kiss}/g, kissAct).replace(/{stroke}/g, strokeAct)
    const postureText = lookup.posturePart ? DUAL_TRACK_POSTURE_PREFIX.replace(/{posture}/g, lookup.posturePart.action) : ''
    // 收束用后段（末段/最新动作）的 result 反应句
    const closing = b.result
    return withoutResult ? `${postureText}${joined}。\n` : `${postureText}${joined}，${closing}。\n`
  }

  // [DUAL_ACTOR_COMMAND §19 第五轮第二批] 双段口/手单段语素：`stripYou(action)，body`（去句首「你」；
  //   有 body 时以「，body」续上，无 body 退化为纯 action）。保证双段句每段都带身体描写。
  private dualTrackClause(part: ScenarioPart): string {
    const act = this.stripYou(part.action)
    if (part.body && part.body.length > 0) {
      return `${act}，${part.body}`
    }
    return act
  }

  // 窄幅处理：去句首"你"，避免「你一边你…」式重复主语；不强拆词、不破坏自然度
  // [REVIEW M5 说明] 因文本库主语已统一为 {origin} 占位（§5.2/§11.1，944 处「你」→{origin}），
  //   本方法对当前库文本已是「空操作」（无字面「你」可去）；保留作为对「极少数未 {origin} 化的遗留文本」的防御性兜底。
  private stripYou(sentence: string): string {
    if (!sentence) return sentence
    return sentence.startsWith('你') ? sentence.substring(1) : sentence
  }

  // B5-2 通用降级句：按指定指令的动作类型生成一句兜底文本，杜绝空串
  private fallbackParagraph(state: CommandState): string {
    const seg = state.segments[state.segments.length - 1]
    const verb = seg ? (seg.action === '爱抚' ? '爱抚' : '亲吻') : '爱抚'
    return `你继续对{target}的${verb}。\n`
  }

  // B5-7：指令是否可通过任一渲染路径产文本：
  // 有动作段 → 看 precise / 任一单段语素 / 体位持续句；
  // 无动作段（纯体位 / 体位转换）→ 看整串（renderState）是否命中文本库。
  hasAnyLocatedText(state: CommandState, lookup: ScenarioLookup): boolean {
    if (state.segments.length === 0) {
      return this.getStartParagraph(this.ctx.renderState(state)) !== null
    }
    if (lookup.precise || lookup.posturePart) return true
    for (const sp of lookup.segParts) {
      if (sp) return true
    }
    return false
  }

  // 兼容旧结构：返回第一段动作信息（若有）
  parseInstantCommand(instantCommand: string): CommandParseResult | null {
    const commandState = this.ctx.parseState(instantCommand);
    if (commandState.posture && commandState.segments.length === 0) {
      return null;
    }
    // 兼容旧结构：返回第一段动作信息（若有）
    const seg = commandState.segments[0];
    if (!seg) {
      return null;
    }
    return {
      subjectMain_1: commandState.posture ? commandState.posture.split('（')[0] : undefined,
      subjectBracket_1: commandState.posture ? commandState.posture.split('（')[1]?.replace('）', '') : undefined,
      action: seg.action,
      targetA: seg.start,
      targetB: seg.end !== '' ? seg.end : undefined
    };
  }

  getEndParagraph(sustainCommand: string): string {
    return this.ctx.textLibrary.endParagraph(sustainCommand);
  }

  getStartParagraph(instantCommand: string): ScenarioPart | null {
    return this.ctx.textLibrary.getStart(instantCommand);
  }

  getHoldingParagraph(sustainCommand: string): ScenarioPart | null {
    return this.ctx.textLibrary.getHoldingRandom(sustainCommand);
  }

  // ===== 文本定位器（B5-1：结构化定位骨架）=====
  // 按结构化 CommandState 分段定位语素，取代「整串打表」。
  // 查找顺序：整体钥命中的精写 prioritized → 未命中则逐段定位 → 组合器兜底。
  lookupScenario(state: CommandState): ScenarioLookup {
    const result: ScenarioLookup = { posturePart: null, segParts: [] }
    // 整串精写命中（文学优先）：normal 态且有动作段才尝试整串
    if (state.kind === 'normal' && state.segments.length > 0) {
      const full = this.ctx.renderState(state)
      const precise = this.getStartParagraph(full)
      result.precise = precise !== null ? precise : undefined
    }
    // 体位持续句：normal 态体位本体（sustainPosture 或当前 posture）
    result.posturePart = this.posturePartOf(state)
    // 逐段动作语素（体位内 → 无体位降级）
    result.segParts = state.segments.map((seg) => this.lookupSegment(state, seg))
    return result
  }

  // 体位持续句：取体位键的 holding[]（随机）或 start 作前缀句；无则 null
  private posturePartOf(state: CommandState): ScenarioPart | null {
    if (state.kind !== 'normal') return null
    const posture = state.posture
    if (!posture || posture.indexOf(TO_MARK) >= 0) return null
    return this.ctx.textLibrary.getHoldingRandom(posture) ?? this.ctx.textLibrary.getStart(posture)
  }

  // 单段动作语素定位：优先「体位+段」精确，否则降级到「无体位段」文本。
  // 候选键（via TextLibrary.actionCandidates）：体位你亲吻X到Y → 亲吻X到Y；单目标 → 亲吻X
  // kind==='normal' 守卫：体位+段 候选仅对常规态开放（与旧行为一致；actionCandidates 内部已校验体位非转换态）。
  private lookupSegment(state: CommandState, seg: LustSegment): ScenarioPart | null {
    const segKey = this.ctx.textLibrary.segmentKey(seg.action, seg.start, seg.end)
    const posture = state.kind === 'normal' ? state.posture : ''
    const keys = this.ctx.textLibrary.actionCandidates(posture, segKey)
    for (const k of keys) {
      const sp = this.ctx.textLibrary.getStart(k)
      if (sp !== null) return sp
    }
    return null
  }

  // 主体代词注入（DUAL_ACTOR_COMMAND §5.2 + §11 口径 A）。
  // 替换规则（在组合文本完成后统一执行，粒度=整条指令串内成立；口径 A 全局替换）：
  //   {origin}→首个 originValue、其余按身份「你/他」；{target}→首个 targetValue、其余按身份「你/他」。
  injectSubjects(text: string, originValue?: string, targetValue?: string): string {
    // 如果文本为空，直接返回空字符串，无需处理
    if (!text) return text

    // 处理 {origin} 占位符（发声主动者视角）
    const origin = (originValue && originValue.length > 0) ? originValue : '你'
    const originSubsequent = (origin === '你') ? '你' : '他'
    if (text.indexOf('{origin}') >= 0) {
      let originUsed = false
      text = text.replace(/{origin}/g, () => {
        const v = originUsed ? originSubsequent : origin
        originUsed = true
        return v
      })
    }

    // 处理 {target} 占位符（接收者视角）
    const target = (targetValue && targetValue.length > 0) ? targetValue : '他'
    const targetSubsequent = (target === '你') ? '你' : '他'
    if (text.indexOf('{target}') >= 0) {
      let targetUsed = false
      text = text.replace(/{target}/g, () => {
        const v = targetUsed ? targetSubsequent : target
        targetUsed = true
        return v
      })
    }

    return text
  }
}
