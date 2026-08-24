// configs/DualReach.ets
// 双主体双指令 · 空间兼容表（DUAL_ACTOR_COMMAND.md §2）。
// 用途：双主体双指令拼贴时，以「我这一方」（发起侧）的动作/部位占用空间为前提，
//       约束「对方」（配合侧）在该空间占用下可亲吻 / 可爱抚的身体部位（双向约束）。
//
// 建模：
//   dual_reach[my_action][my_part] = {
//     traveler_kiss:  对方在此空间占用下可「亲吻」的身体部位集
//     traveler_stroke:对方在此空间占用下可「爱抚」的身体部位集
//   }
//
// 语义（与单主体 reachability.json 的延伸可达性不同）：
//   - 本表回答的是「某一方的动作/部位占用了空间后，另一方还能触到哪些部位」，
//     是**跨主体**的空间兼容约束，而非同主体同指令内的「亲吻X到Y」延伸可达。
//   - 判定时：若「对方」欲选部位不在 traveler_kiss/traveler_stroke 内，则该候选不合法，
//     由指令状态派生机**提前拦截/降级**（见 §2.2 / §2.3，落地处 CommandSystem），不做事后报非法。
//
// 数据来源：
//   - reachability.json 的「actions」独立保留（单主体延伸表），本表为新增第二层（dual_reach）。
//   - 20 部位全集：额头/鼻梁/脸颊/嘴唇/耳廓/脖颈/胸肌/乳粒/腹肌/背脊/手臂/手指/
//     小腿/脚踝/脚掌/脚趾/鸡巴/卵蛋/后穴/臀部——与 option_parts.json 一致。
//
// 状态：`⸙ 占位数据集`。
//   当前为**初始推导占位**，覆盖 §2.1 示例与「面庞/身躯/手足/阳物」四大空间层的常见占用，
//   供机制链路先跑通；数值与分组合理性待文案/玩法设计后数据化（见 DUAL_ACTOR_COMMAND.md §9）。

// 对方在某空间占用下可亲吻 / 可爱抚的部位集
export interface DualReachNode {
  traveler_kiss: string[]   // 对方在此空间占用下可亲吻的部位
  traveler_stroke: string[] // 对方在此空间占用下可爱抚的部位
}

// 双主体空间兼容表：my_action（亲吻/爱抚）→ my_part（我占用部位）→ 对方可达部位
export type DualReachTable = Record<string, Record<string, DualReachNode>>

// ===== 常用便捷构造（归并重复列表，便于维护，零逻辑副作用）=====
// 面庞空间：对方口/手可及的面部部位
const FACE_KISS = ['额头', '鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈']
const FACE_STROKE = ['额头', '鼻梁', '脸颊', '耳廓', '脖颈']
// 身躯空间：胸腹背可及部位（对方手可及）
const TORSO_STROKE = ['胸肌', '乳粒', '腹肌', '背脊']
// 手足空间：四肢可及部位（对方手可及）
const LIMB_STROKE = ['手臂', '手指', '小腿', '脚踝', '脚掌', '脚趾']

// ===== 初始占位空间兼容表 =====
// 说明：当玩家以 my_action 接触 my_part 时，对方可近身接应的部位。
// 空间直觉：贴身（面庞/身躯）占用会「封死」对方在同一狭小区域的多余接触，
//           因此对方改从邻近/相对区域接应（呈「错位补位」而非同部位重复）。
export const DEFAULT_DUAL_REACH: DualReachTable = {
  '亲吻': {
    // 我方亲吻面庞 → 对方口接应额头/鼻梁/脖颈（防同嘴唇），手可及身躯/手臂
    '额头': node(['脸颊', '鼻梁', '嘴唇', '耳廓', '脖颈'], FACE_STROKE),
    '鼻梁': node(['额头', '脸颊', '嘴唇', '耳廓', '脖颈'], FACE_STROKE),
    '脸颊': node(['额头', '鼻梁', '脖颈'], ['手臂', '胸肌']),
    '嘴唇': node(FACE_KISS, FACE_STROKE.concat(['手臂', '胸肌'])),
    '耳廓': node(['额头', '鼻梁', '脸颊', '嘴唇', '脖颈'], FACE_STROKE),
    '脖颈': node(['额头', '鼻梁', '脸颊', '嘴唇', '耳廓'], TORSO_STROKE),
    // 我方亲吻身躯 → 对方口/手从面庞与四肢两侧补位
    '胸肌': node(FACE_KISS, FACE_STROKE.concat(['手臂', '手指'])),
    '乳粒': node(['胸肌', '腹肌', '背脊'], LIMB_STROKE.concat(['胸肌', '腹肌'])),
    '腹肌': node(['胸肌', '乳粒', '背脊'], LIMB_STROKE.concat(['胸肌', '乳粒'])),
    '背脊': node(['脖颈'], LIMB_STROKE),
    // 我方亲吻手足 → 对方口/手在两肢远端与身躯接应
    '手臂': node(FACE_KISS, TORSO_STROKE.concat(['手指', '小腿'])),
    '手指': node(['手臂', '脖颈'], ['胸肌', '腹肌', '手臂']),
    // 我方亲吻阳物 → 对方口/手在私密区与下腹接应
    '鸡巴': node(['卵蛋', '后穴', '臀部'], TORSO_STROKE.concat(['卵蛋', '后穴', '臀部'])),
    '卵蛋': node(['鸡巴', '后穴', '臀部'], ['腹肌', '鸡巴', '臀部']),
    '后穴': node(['卵蛋', '鸡巴', '臀部'], ['背脊', '臀部', '鸡巴']),
    '臀部': node(['卵蛋', '后穴', '鸡巴'], ['背脊', '腹肌', '鸡巴'])
  },
  '爱抚': {
    // 我方爱抚面庞 → 对方手接应面部（错位），口可近唇吻
    '额头': node(['鼻梁', '脸颊', '嘴唇', '耳廓', '脖颈'], FACE_STROKE),
    '鼻梁': node(['额头', '脸颊', '嘴唇', '耳廓', '脖颈'], FACE_STROKE),
    '脸颊': node(['额头', '鼻梁', '脖颈'], FACE_STROKE),
    '嘴唇': node(FACE_KISS, FACE_STROKE),
    '耳廓': node(FACE_KISS, FACE_STROKE),
    '脖颈': node(FACE_KISS, ['胸肌', '腹肌', '背脊']),
    // 我方爱抚身躯 → 对方手/口在面庞与四肢补位
    '胸肌': node(FACE_KISS, LIMB_STROKE.concat(['乳粒', '腹肌'])),
    '乳粒': node(['胸肌', '腹肌', '背脊'], LIMB_STROKE.concat(['胸肌', '腹肌'])),
    '腹肌': node(['胸肌', '乳粒', '背脊'], LIMB_STROKE.concat(['胸肌', '乳粒'])),
    '背脊': node(['脖颈'], LIMB_STROKE),
    // 我方爱抚手足 → 对方手/口在两肢与身躯接应
    '手臂': node(FACE_KISS, TORSO_STROKE.concat(['手指', '小腿'])),
    '手指': node(['手臂', '脖颈'], ['手臂', '胸肌', '腹肌']),
    '小腿': node(['脖颈', '臀部'], ['脚踝', '脚掌', '脚趾', '臀部']),
    '脚踝': node(['小腿', '臀部'], ['脚掌', '脚趾', '臀部']),
    '脚掌': node(['小腿', '脚踝'], ['脚趾', '脚踝', '小腿']),
    '脚趾': node(['小腿', '脚踝'], ['脚掌', '脚踝', '小腿']),
    // 我方爱抚阳物 → 对方手/口在私密区与下腹接应
    '鸡巴': node(['卵蛋', '后穴', '臀部'], TORSO_STROKE.concat(['卵蛋', '后穴', '臀部'])),
    '卵蛋': node(['鸡巴', '后穴', '臀部'], ['腹肌', '鸡巴', '臀部']),
    '后穴': node(['卵蛋', '鸡巴', '臀部'], ['背脊', '臀部', '鸡巴']),
    '臀部': node(['卵蛋', '后穴', '鸡巴'], ['背脊', '腹肌', '鸡巴'])
  }
}

// 便捷构造：生成一条 dual_reach 节点（合并去重，保持可读性）
function node(kiss: string[], stroke: string[]): DualReachNode {
  return { traveler_kiss: dedup(kiss), traveler_stroke: dedup(stroke) }
}

// 数组去重（保持原序）
function dedup(list: string[]): string[] {
  const out: string[] = []
  for (const v of list) {
    if (out.indexOf(v) < 0) out.push(v)
  }
  return out
}

// ===== 空间兼容查询（DUAL_ACTOR_COMMAND.md §2.2 / §3 消费的纯函数） =====
// 对方可在某空间占用下做某动作的部位集：
//   table       空间兼容表（一般传 DEFAULT_DUAL_REACH）
//   myAction    我这一方在该指令中的动作（亲吻/爱抚）
//   myPart      我这一方接触的部位
//   otherAction 对方要做的动作（亲吻 → traveler_kiss；爱抚 → traveler_stroke）
// 返回对方可达部位数组；该空间组合表内缺失时返回空数组（无动作可行）。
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
  return otherAction === '亲吻' ? node.traveler_kiss : node.traveler_stroke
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
const ACTIVE_MARK = '（主动）'
const PASSIVE_MARK = '（被动）'
export function oppositePosture(posture: string): string {
  if (!posture) return posture
  if (posture.indexOf(ACTIVE_MARK) >= 0) {
    return posture.replace(ACTIVE_MARK, PASSIVE_MARK)
  }
  if (posture.indexOf(PASSIVE_MARK) >= 0) {
    return posture.replace(PASSIVE_MARK, ACTIVE_MARK)
  }
  return posture
}
