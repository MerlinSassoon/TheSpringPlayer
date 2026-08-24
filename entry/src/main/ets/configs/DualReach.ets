// configs/DualReach.ets
// 双主体双指令 · 空间兼容表（DUAL_ACTOR_COMMAND.md §2）。
// 用途：双主体双指令拼贴时，以「我这一方」（发起侧）的动作/部位占用空间为前提，
//       约束「对方（peer）」（配合侧）在该空间占用下可亲吻 / 可爱抚的身体部位（双向约束）。
//
// 建模：
//   dual_reach[my_action][my_part] = {
//     peer_kiss:  对方在此空间占用下可「亲吻」的身体部位集
//     peer_stroke:对方在此空间占用下可「爱抚」的身体部位集
//   }
//
// 键名中性化（DUAL_ACTOR_COMMAND §16.4 选项 A：对称 cross-actor）：
//   早期版用 traveler_kiss / traveler_stroke，把「我/对方」硬编码为玩家/旅客，无法表达
//   「旅客占位 → 约束玩家」的反向情形。故收敛为中性键名 peer_kiss / peer_stroke：
//   「谁当前占位即 my、另一方（peer）在这些键里查可达部位」，两侧（玩家/旅客）对称复用本表。
//
// 语义（与单主体 reachability.actions 的延伸可达性不同）：
//   - 本表回答的是「某一方的动作/部位占用了空间后，另一方还能触到哪些部位」，
//     是**跨主体**的空间兼容约束，而非同主体同指令内的「亲吻X到Y」延伸可达。
//   - 判定时：若「对方」欲选部位不在 peer_kiss/peer_stroke 内，则该候选不合法，
//     由指令状态派生机**提前拦截/降级**（见 §2.2 / §2.3），不做事后报非法。
//
// 数据来源（唯一真源，DUAL_ACTOR_COMMAND §16.4 选项 A / §16.6 P4）：
//   ⚠️ 本表（DEFAULT_DUAL_REACH）是「双主体空间兼容」的**唯一数据真源**。
//   - 数据由工作负责人自 git 回滚的 `reachability.json.dual_reach` 迁入，逐条一致（值不变，仅键名 traveler_* → peer_*）。
//   - `reachability.json` 现仅保留单主体 `actions`（亲吻X到Y 延伸到显示），其 `dual_reach` 段已删除（方案 B）。
//   - 20 部位全集：额头/鼻梁/脸颊/嘴唇/耳廓/脖颈/胸肌/乳粒/腹肌/背脊/手臂/手指/
//     小腿/脚踝/脚掌/脚趾/鸡巴/卵蛋/后穴/臀部——与 option_parts.json 一致。

// 对方（peer）在某空间占用下可亲吻 / 可爱抚的部位集（键名中性化，§16.4 选项 A）
export interface DualReachNode {
  peer_kiss: string[]   // 对方在此空间占用下可亲吻的部位
  peer_stroke: string[] // 对方在此空间占用下可爱抚的部位
}

// 双主体空间兼容表：my_action（亲吻/爱抚）→ my_part（我占用部位）→ 对方可达部位
export type DualReachTable = Record<string, Record<string, DualReachNode>>

// 便捷构造：生成一条 dual_reach 节点（合并去重，保持可读性）
function node(kiss: string[], stroke: string[]): DualReachNode {
  return { peer_kiss: dedup(kiss), peer_stroke: dedup(stroke) }
}

// 数组去重（保持原序）
function dedup(list: string[]): string[] {
  const out: string[] = []
  for (const v of list) {
    if (out.indexOf(v) < 0) out.push(v)
  }
  return out
}

// 复用常量：面庞口可及 / 身躯手可及 / 四肢手可及 / 私密区与下腹（来自回滚数据 common 片段）
// 面庞亲吻集（亲吻侧多为空，此处仅 stroke 用到完整）
const FACE_STROKE_FULL = ['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈']
const AVATAR_STROKE = ['胸肌', '乳粒', '腹肌', '背脊', '手臂', '手指', '鸡巴', '卵蛋', '后穴', '臀部']
const TORSO_NEAR = ['脖颈', '手臂', '手指']
const PRIVATE_KISS = ['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈', '手臂', '手指']
const PRIVATE_STROKE = ['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈', '手臂', '手指', '胸肌', '乳粒', '腹肌', '背脊']
const LIMB_STROKE_FACE = ['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈']

// ===== 双主体空间兼容表（唯一真源，自 reachability.json dual_reach 迁入，键名 peer_*） =====
export const DEFAULT_DUAL_REACH: DualReachTable = {
  '亲吻': {
    '额头': node([], AVATAR_STROKE),
    '鼻梁': node([], AVATAR_STROKE),
    '脸颊': node([], AVATAR_STROKE),
    '嘴唇': node(['嘴唇'], AVATAR_STROKE),
    '耳廓': node([], AVATAR_STROKE),
    '脖颈': node([], AVATAR_STROKE),
    '胸肌': node([], TORSO_NEAR),
    '乳粒': node([], TORSO_NEAR),
    '腹肌': node([], TORSO_NEAR),
    '背脊': node([], ['手臂', '手指']),
    '手臂': node([], AVATAR_STROKE),
    '手指': node([], AVATAR_STROKE),
    '小腿': node([], []),
    '脚踝': node([], []),
    '脚掌': node([], []),
    '脚趾': node([], []),
    '鸡巴': node([], ['脖颈']),
    '卵蛋': node([], ['脖颈']),
    '后穴': node([], []),
    '臀部': node([], [])
  },
  '爱抚': {
    '额头': node([], AVATAR_STROKE),
    '鼻梁': node([], AVATAR_STROKE),
    '脸颊': node([], AVATAR_STROKE),
    '嘴唇': node([], AVATAR_STROKE),
    '耳廓': node([], AVATAR_STROKE),
    '脖颈': node([], AVATAR_STROKE),
    '胸肌': node(PRIVATE_KISS, PRIVATE_STROKE),
    '乳粒': node(PRIVATE_KISS, PRIVATE_STROKE),
    '腹肌': node(PRIVATE_KISS, PRIVATE_STROKE),
    '背脊': node(PRIVATE_KISS, PRIVATE_STROKE),
    '手臂': node(['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈', '手臂', '手指', '胸肌', '乳粒', '腹肌', '背脊'], PRIVATE_STROKE),
    '手指': node(['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈', '手臂', '手指', '胸肌', '乳粒', '腹肌', '背脊'], PRIVATE_STROKE),
    '小腿': node([], LIMB_STROKE_FACE),
    '脚踝': node([], LIMB_STROKE_FACE),
    '脚掌': node([], LIMB_STROKE_FACE),
    '脚趾': node([], LIMB_STROKE_FACE),
    '鸡巴': node(PRIVATE_KISS, PRIVATE_STROKE),
    '卵蛋': node(PRIVATE_KISS, PRIVATE_STROKE),
    '后穴': node(PRIVATE_KISS, PRIVATE_STROKE),
    '臀部': node(PRIVATE_KISS, PRIVATE_STROKE)
  }
}

// ===== 空间兼容查询（DUAL_ACTOR_COMMAND.md §2.2 / §3 消费的纯函数；键名中性化 §16.4 选项 A） =====
// 另一方（peer）可在某空间占用下做某动作的部位集：
//   table       空间兼容表（一般传 DEFAULT_DUAL_REACH）
//   myAction    我这一方（当前占位者）在该指令中的动作（亲吻/爱抚）
//   myPart      我这一方接触的部位
//   otherAction 对方（peer）要做的动作（亲吻 → peer_kiss；爱抚 → peer_stroke）
// 返回对方可达部位数组；该空间组合表内缺失时返回空数组（无动作可行）。
// 对称复用：旅客侧调用（my=玩家占位，other=旅客可做），玩家侧调用（my=旅客占位，other=玩家可做）是同一函数。
export function dualReachableParts(
  table: DualReachTable,
  myAction: string,
  myPart: string,
  otherAction: string
): string[] {
  const byAction = table[myAction]
  if (!byAction) return []
  const node = byAction[myPart]
  if (!node) return []
  // [REVIEW M4] 白名单校验：otherAction 非「亲吻/爱抚」时返回 []（此前非「亲吻」都静默当「爱抚」→ 误判可达）。
  if (otherAction !== '亲吻' && otherAction !== '爱抚') return []
  return otherAction === '亲吻' ? node.peer_kiss : node.peer_stroke
}

// 对方在指定空间占用下做某动作/某部位是否空间可达（双向约束判定前置）。
export function canDualReach(
  table: DualReachTable,
  myAction: string,
  myPart: string,
  otherAction: string,
  otherPart: string
): boolean {
  const parts = dualReachableParts(table, myAction, myPart, otherAction)
  return parts.indexOf(otherPart) >= 0
}

// ===== 体位主动/被动对偶（DUAL_ACTOR_COMMAND.md §3.1） =====
// 体位名形如「传教士位（主动）」「传教士位（被动）」；主动 ⇄ 被动成对（每体位双变体均在 option_parts.json）。
// 双指令拼贴时：配合侧的执行体位 = 发起侧体位的「对偶体位」（配合=站到被动位/主动位接应），而非自由挑选。
// 返回相反标记的完整体位名；非体位标记（无「（主动）」「（被动）」）或未知变体原样返回。
//
// [REVIEW M3] 修复「A到B」转换态与指针顺序依赖：
//   - 转换态（如「火车便当（主动）到火车便当（被动）」）：只翻转**落点/目标体位**（最后一个「到」之后）的标记，
//     不翻转出发体位——此前 `String.replace` 只翻首处标记，会翻成「A（被动）到B（被动）」语义错。
//   - 普通体位（无「到」）：翻转唯一标记即可。
const ACTIVE_MARK = '（主动）'
const PASSIVE_MARK = '（被动）'
const TO_SEP = '到'
export function oppositePosture(posture: string): string {
  if (!posture) return posture
  // 定位目标体位段：转换态取「最后一个『到』」之后为落点；普通体位整串即目标。
  const stay = posture.lastIndexOf(TO_SEP)
  const hasConversion = stay >= 0
  const head = hasConversion ? posture.substring(0, stay + TO_SEP.length) : ''
  const target = hasConversion ? posture.substring(stay + TO_SEP.length) : posture
  const flipped = flipPostureMark(target)
  return hasConversion ? head + flipped : flipped
}

// 翻转单个体位名的主动/被动标记（取末一处标记，避免多段/拼接误翻；无标记原样返回）。
function flipPostureMark(name: string): string {
  const ai = name.lastIndexOf(ACTIVE_MARK)
  const pi = name.lastIndexOf(PASSIVE_MARK)
  if (ai >= 0 && ai > pi) {
    return name.substring(0, ai) + PASSIVE_MARK + name.substring(ai + ACTIVE_MARK.length)
  }
  if (pi >= 0 && pi > ai) {
    return name.substring(0, pi) + ACTIVE_MARK + name.substring(pi + PASSIVE_MARK.length)
  }
  return name
}
