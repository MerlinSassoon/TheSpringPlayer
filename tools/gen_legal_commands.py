#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
输出全合法指令名称。

指令的合法性由以下数据文件共同约束（位于 entry/src/main/resources/rawfile/）：
  - option_parts.json        : 每个体位（含无体位空键''）下，亲吻层(第0层) / 爱抚层(第1层)
                               的可用目标词集；层级分类。体位全集(操干层主动/被动)。
  - reachability.json        : 亲吻/爱抚共用一张表。顶点=目标词，边= (X,Y) 表示
                               亲吻X到Y / 爱抚X到Y 允许延伸。
  - category_config.json     : categoryList 与各层分类（面庞/身躯/手足/阳物 及 主动/被动/停止）。

指令形态（核心规则）：
  * 一条指令最多含：体位(0或1) + 亲吻段(0或1) + 爱抚段(0或1)，且至少包含亲吻或爱抚之一。
  * 无体位状态使用 option_parts['']（空键）下的词集；有体位 p 使用 option_parts[p] 的词集。
  * 亲吻目标词取亲吻层(第0层)，爱抚目标词取爱抚层(第1层)。两者词集独立。
  * 单段: 亲吻X / 爱抚X（X 在对应动作层词集内）；
         或延伸 亲吻X到Y / 爱抚X到Y（X、Y 均在对应动作层词集内，且 (X,Y) 在可达表内）。
  * 双段(亲吻并爱抚 或 爱抚并亲吻)：两段各目标受当前状态对应动作层词集约束，段间不做可达校验；
         仅末段允许延伸（如前段为单目标、后段可单目标或延伸）。
  * 体位指令以 '体位名' 为前缀 + '你' + 动作序列；词集使用该体位亲吻/爱抚层。
  * 操干体位类: '体位名'（确立）与 '体位A到体位B'（转换）。
  * 停止类: '拔出' 与 '射精'。

用法示例：
  python gen_legal_commands.py                  # 默认输出全量到 tools/legal_commands.txt
  python gen_legal_commands.py --no-posture     # 不展开体位前缀（只输出无体位动作）
  python gen_legal_commands.py --out file.txt   # 指定输出文件
  python gen_legal_commands.py --print-all      # 控制台打印全部指令（默认只打印分组统计）
输出：控制台分组统计 + 保存 txt（按形态分组，每行一条）。
"""
import argparse
import io
import json
import os
import sys

def _force_utf8():
    if sys.stdout.encoding and sys.stdout.encoding.lower() != 'utf-8':
        sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

_force_utf8()

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAWFILE_DIR = os.path.join(PROJECT_ROOT, 'entry', 'src', 'main', 'resources', 'rawfile')
OPTION_PARTS = os.path.join(RAWFILE_DIR, 'option_parts.json')
REACHABILITY = os.path.join(RAWFILE_DIR, 'reachability.json')
CATEGORY_CFG = os.path.join(RAWFILE_DIR, 'category_config.json')

KISS = '亲吻'
STROKE = '爱抚'
MARK = '并'
SEP_TO = '到'
NONE_POSTURE = ''  # 无体位 = option_parts 空键


class Vocabulary:
    """从数据文件构建指令派生所需的所有词表与规则。"""

    def __init__(self):
        with open(OPTION_PARTS, 'r', encoding='utf-8') as f:
            self.option_parts = json.load(f)
        with open(REACHABILITY, 'r', encoding='utf-8') as f:
            reach_doc = json.load(f)
        self.reachability = reach_doc['actions'][KISS]  # 亲吻/爱抚共用
        with open(CATEGORY_CFG, 'r', encoding='utf-8') as f:
            self.category_config = json.load(f)

        # 体位全集：option_parts 顶层键（去掉无体位空键）
        self.postures = [k for k in self.option_parts if k.strip()]

        # 各键(体位 + 无体位空键)下 亲吻层 / 爱抚层 目标词集
        self.kiss_words = {}
        self.stroke_words = {}
        for p in self.option_parts:
            self.kiss_words[p] = set(self._collect(self.option_parts[p][0]))
            self.stroke_words[p] = set(self._collect(self.option_parts[p][1]))

    @staticmethod
    def _collect(layer):
        out = []
        for cat in ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢']:
            if isinstance(layer.get(cat), list):
                out.extend(layer[cat])
        return out

    def words_for(self, posture, action):
        return self.kiss_words[posture] if action == KISS else self.stroke_words[posture]

    def can_reach(self, src, dst):
        arr = self.reachability.get(src)
        return bool(arr) and dst in arr

    def can_extend(self, posture, action, src, dst):
        ws = self.words_for(posture, action)
        return src in ws and dst in ws and self.can_reach(src, dst)


def seg_options(vocab, posture, action):
    """返回某状态/动作下所有合法段，各含 (text, words)。
    words 是该段涉及的所有目标词：
      - 单目标 '亲吻X'         -> {X}
      - 延伸   '亲吻X到Y'      -> {X, Y}
    用于跨段判定『一个部位在一个指令中只能被动作一次』。
    """
    ws = vocab.words_for(posture, action)
    opts = []
    for w in sorted(ws):
        opts.append((f'{action}{w}', (w,)))                    # 单目标
    for x in sorted(ws):
        for y in sorted(ws):
            if vocab.can_extend(posture, action, x, y):
                opts.append((f'{action}{x}{SEP_TO}{y}', (x, y)))  # 延伸
    return opts


def generate(vocab, include_posture=True):
    """生成全部合法指令，按形态分组。返回 dict[group] -> list[str]。"""
    groups = {}

    def add(g, items):
        groups.setdefault(g, []).extend(items)

    # ---- 操干体位 / 停止（与词集无关） ----
    add('操干-体位确立', list(vocab.postures))
    add('操干-体位转换', [f'{a}{SEP_TO}{b}' for a in vocab.postures for b in vocab.postures])
    add('操干-停止', ['拔出', '射精'])

    # ---- 动作（无体位 或 各体位） ----
    states = [NONE_POSTURE] + (vocab.postures if include_posture else [])

    for p in states:
        label = '无体位' if p == NONE_POSTURE else p
        prefix = '' if p == NONE_POSTURE else f'{p}你'

        k_opts = seg_options(vocab, p, KISS)
        s_opts = seg_options(vocab, p, STROKE)

        # 单段
        single_plain = [prefix + t for t, _ in k_opts] + [prefix + t for t, _ in s_opts]
        add(f'{label}-1段', single_plain)

        # 双段：亲吻&爱抚 / 爱抚&亲吻，仅末段延伸；且两段不得出现同一目标词。
        two = []
        seen = set()
        # 亲吻(前,仅单目标) + 爱抚(后,单或延伸)
        for kt, kw in k_opts:
            if len(kw) > 1:
                continue  # 前段不得延伸
            for st_, sw_ in s_opts:
                if set(kw) & set(sw_):
                    continue  # 同一部位被动作两次 → 剔除
                cmd = f'{prefix}{kt}{MARK}{st_}'
                if cmd not in seen:
                    seen.add(cmd)
                    two.append(cmd)
        # 爱抚(前,仅单目标) + 亲吻(后,单或延伸)
        for st_, sw_ in s_opts:
            if len(sw_) > 1:
                continue  # 前段不得延伸
            for kt, kw in k_opts:
                if set(sw_) & set(kw):
                    continue
                cmd = f'{prefix}{st_}{MARK}{kt}'
                if cmd not in seen:
                    seen.add(cmd)
                    two.append(cmd)
        add(f'{label}-2段复合', sorted(set(two)))

    return groups


def render_txt(groups):
    lines = ['# 全合法指令名（每行一条，按形态分组）', '']
    total = 0
    for gname in sorted(groups):
        items = sorted(set(groups[gname]))
        if not items:
            continue
        lines.append(f'## {gname}  ({len(items)})')
        lines.extend(items)
        lines.append('')
        total += len(items)
    lines.append(f'# 总计: {total} 条')
    return '\n'.join(lines), total


def print_summary(groups):
    print('===== 合法指令形态统计 =====')
    total = 0
    for gname in sorted(groups):
        items = sorted(set(groups[gname]))
        if not items:
            continue
        print(f'  {gname:40s} : {len(items)}')
        total += len(items)
    print(f'  {"总计":40s} : {total}')
    return total


def main():
    parser = argparse.ArgumentParser(description='输出全合法指令名称')
    parser.add_argument('--no-posture', action='store_true', help='不展开体位前缀，只输出无体位动作')
    parser.add_argument('--out', default=os.path.join(PROJECT_ROOT, 'tools', 'legal_commands.txt'))
    parser.add_argument('--print-all', action='store_true', help='控制台打印全部指令')
    args = parser.parse_args()

    vocab = Vocabulary()
    groups = generate(vocab, include_posture=not args.no_posture)

    total = print_summary(groups)

    if args.print_all:
        text, _ = render_txt(groups)
        print('\n===== 全部指令 =====')
        for ln in text.splitlines():
            if ln.startswith('#') or ln.startswith('##') or not ln.strip():
                continue
            print(ln)

    out_dir = os.path.dirname(args.out)
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    text, total2 = render_txt(groups)
    with open(args.out, 'w', encoding='utf-8') as f:
        f.write(text)
    print(f'\n已保存到: {args.out}  (共 {total2} 条)')


if __name__ == '__main__':
    main()
