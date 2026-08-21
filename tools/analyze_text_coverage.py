#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
分析当前结构化文本库（方案二，774 载荷）在「当前适配规则」下覆盖 9857 条合法指令中的多少条。

什么是「被覆盖」：
  严格按 CommandSystem.organizeLanguage + 结构化定位器（lookupScenario）的级联规则，
  判定一条指令能否产出一条「非通用降级句」的文本（即：存在精写/定位语素/组合来源，
  而不是落入 fallbackParagraph 的『你继续对{target}的…』通用句）。

级联判定（对每一条合法指令，复刻运行时真实路径）：
  kind = normal（除非 拔出/射精/体位确立）
  - 双段（含并）   : 走 composeDualTrack → 需求每段都能定位出单段语素（体位+段→无体位降级），
                     即有任一候选键命中即算段可定位；需两段都可定位 → 覆盖。
                     否则落入 fallback。
  - 单段           : 走单段组合 → 段定位命中（体位+段→无体位段降级）即覆盖；否则 fallback。
  - 纯体位确立       : 命中 sustains[posture] → 覆盖。
  - 体位转换(A到B)  : 命中 converts (from==A, to==B) → 覆盖；否则 fallback。
  - 拔出/射精        : 引擎有专属句（不算库文本，但非空）；此处按「库覆盖」不算，单独统计。

读入：
  - 结构化文本库 scenarios_interaction.json（最终 774 载荷）
  - option_parts.json / reachability.json / category_config.json（指令空间 + 词集）
  - 复用 gen_legal_commands.Vocabulary 生成全部合法指令。

输出：
  - 控制台：分形态覆盖统计 + 总计
  - tools/text_coverage_report.json：分组明细（可按 --detail 输出）
"""
import argparse
import collections
import io
import json
import os
import re
import sys

import gen_legal_commands as glc

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAWFILE = os.path.join(PROJECT_ROOT, 'entry', 'src', 'main', 'resources', 'rawfile')
SCENARIO = os.path.join(RAWFILE, 'scenarios_interaction.json')
REPORT = os.path.join(PROJECT_ROOT, 'tools', 'text_coverage_report.json')

KISS = '亲吻'
STROKE = '爱抚'
MARK = '并'
TO = '到'


def _utf8():
    if sys.stdout.encoding and sys.stdout.encoding.lower() != 'utf-8':
        sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')


_utf8()


class Library:
    """对结构化文本库建立维度索引，供覆盖判定。"""

    def __init__(self, doc):
        self.doc = doc
        self.sustains = doc.get('sustains', {})
        # converts: from+TO+to -> True
        self.converts = {(c['from'], c['to']) for c in doc.get('converts', [])}
        # action index: (posture, action, from, to) -> exists
        self.actions = set()
        for e in doc.get('action_texts', []):
            self.actions.add((e['posture'], e['action'], e['from'], e['to'] or ''))

    def has_action(self, posture, action, frm, to):
        return (posture, action, frm, to) in self.actions

    def action_candidates_hit(self, posture, action, frm, to):
        """复刻 TextLibrary.actionCandidates + lookupSegment 的降级候选：
        优先『体位你亲吻X[到Y]』，否则『亲吻X[到Y]』裸段。返回是否有任一命中。"""
        if self.has_action(posture, action, frm, to):
            return True
        if posture and self.has_action('', action, frm, to):
            return True
        return False

    def posture_sustain_hit(self, posture):
        """posturePartOf：体位持续句 = sustains[posture].holding/start 存在。"""
        return posture in self.sustains


class Vocabulary512:
    """精简词集访问（复用 glc.Vocabulary 的词集与 reach）。"""

    def __init__(self):
        self.v = glc.Vocabulary()

    def ws(self, posture, action):
        return self.v.words_for(posture, action)

    def can_extend(self, posture, action, src, dst):
        return self.v.can_extend(posture, action, src, dst)

    def seg_options(self, posture, action):
        return glc.seg_options(self.v, posture, action)


def classify_lib_cover(lib, vocab512, cmd):
    """返回 (covered, kind)。covered=True 表示能产出『非通用降级句』的具体文本。

    复刻 CommandSystem.organizeLanguage 的 actual 分支判定（不是宽松的 hasAnyLocatedText 告警，
    而是真正产出文本的分支条件）：
      单段 : 走『1 段 && segParts[0]』→ 需该段定位命中（体位+段→无体位降级）
            或 prior precise 命中（整串精写，单段存在 (posture,action,from,to) 精确键）
      双段 : 走 composeDualTrack → 需 segParts[0] 与 segParts[1] 都定位命中
             （仅 posturePart 存在不构成文本，会落 fallback）
      纯体位/转换 : 整串直取 sustains[posture] / converts[(from,to)]
    其余（段定位缺、双段两段不全）→ 落『你继续对{target}的…』通用句 = 未覆盖。
    """
    # 停止键：不算库文本覆盖
    if cmd in ('拔出', '射精'):
        return None, 'stop'
    # 纯体位确立
    if cmd in lib.doc.get('postures', []):
        return cmd in lib.sustains, 'posture-establish'
    # 体位转换 A到B
    m = re.match(r'^(.+?（(?:主动|被动)）)到(.+?（(?:主动|被动)）)$', cmd)
    if m:
        return (m.group(1), m.group(2)) in lib.converts, 'posture-convert'

    posm = re.match(r'^(.+?（(?:主动|被动)）)你(.+)$', cmd)
    posture = posm.group(1) if posm else ''
    body = posm.group(2) if posm else cmd
    segs = body.split(MARK)

    # 精确精写（仅单段可能有；双段库里无并键必为 False）
    precise = False
    if len(segs) == 1:
        a, frm, to = _split_seg(segs[0], vocab512)
        precise = lib.has_action(posture, a, frm, to or '')

    # 各段定位语素（体位+段 → 无体位段降级）
    seg_hits = []
    for seg in segs:
        a, frm, to = _split_seg(seg, vocab512)
        seg_hits.append(lib.action_candidates_hit(posture, a, frm, to or ''))

    if len(segs) == 1:
        return (precise or seg_hits[0]), 'single-seg'
    if len(segs) == 2:
        # composeDualTrack 需两段都定位到语素
        return (seg_hits[0] and seg_hits[1]), 'dual-seg'
    return False, 'other'


def _split_seg(seg, vocab512):
    m = re.match(r'^(亲吻|爱抚)(.+)$', seg)
    if not m:
        return (None, None, None)
    action, tail = m.group(1), m.group(2)
    if TO in tail:
        frm, _, to = tail.partition(TO)
        return action, frm, to
    return action, tail, ''


def main():
    parser = argparse.ArgumentParser(description='分析文本库覆盖率')
    parser.add_argument('--detail', action='store_true', help='输出未被覆盖指令的前若干条')
    parser.add_argument('--limit', type=int, default=40, help='--detail 最多输出条数')
    args = parser.parse_args()

    doc = json.load(open(SCENARIO, encoding='utf-8'))
    lib = Library(doc)
    vocab = Vocabulary512()

    groups = glc.generate(vocab.v, include_posture=True)

    # 逐指令判定：是否被库覆盖（非通用降级句）
    t = 0
    cov = 0
    ckinds = collections.Counter()
    skinds = collections.Counter()
    uncov = []
    per = collections.Counter()
    for gname, items in sorted(groups.items()):
        for cmd in sorted(set(items)):
            t += 1
            res, kind = classify_lib_cover(lib, vocab, cmd)
            if res is None:
                continue  # 停止键不算库覆盖
            if res:
                cov += 1
                ckinds[kind] += 1
                per[(gname, 'corr')] += 1
            else:
                skinds[kind] += 1
                per[(gname, 'miss')] += 1
                uncov.append(cmd)

    print('===== 文本库覆盖率分析（结构化 774 载荷 / 适配规则）=====')
    print(f'合法指令总数       : {t}')
    print(f'库覆盖（非通用降级）: {cov}  ({cov / max(t, 1) * 100:.1f}%)')
    print(f'未覆盖（落通用句） : {t - cov}')
    print('覆盖形态分布:')
    for k, n in sorted(ckinds.items()):
        print(f'  覆盖 - {k:22s}: {n}')
    print('未覆盖形态分布:')
    for k, n in sorted(skinds.items()):
        print(f'  未覆盖 - {k:20s}: {n}')
    print('分形态小结:')
    for (gname, tag), n in sorted(per.items()):
        print(f'  {gname:34s} {tag:4s}: {n}')

    report = {
        'totalCommands': t,
        'covered': cov,
        'coveredPct': round(cov / max(t, 1) * 100, 2),
        'uncovered': t - cov,
        'coveredByKind': dict(ckinds),
        'uncoveredByKind': dict(skinds),
        'perGroup': {f'{g}::{tag}': n for (g, tag), n in per.items()},
    }
    with open(REPORT, 'w', encoding='utf-8') as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    print(f'\n已写报告: {REPORT}')

    if args.detail:
        print(f'\n未覆盖指令样例（前 {args.limit} 条）:')
        for c in sorted(uncov)[: args.limit]:
            print('  ', c)


if __name__ == '__main__':
    main()
