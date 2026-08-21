#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
核验 utils/TextLibrary.ets（方案二）的「键规约 → 维度索引」逻辑是否在真实 JSON 上成立。
此脚本用 Python 精确复刻 TextLibrary 的:
  - 构造时三段维度索引（sustains/converts/action_texts）
  - parseKeyToDim（POSTURE_RE / SEG_RE 解析字符串键为动作维度）
  - getStart（纯体位→体位转换→动作段）与 has
并断言:
  A) sustainStart/converts/actionStarts 计数 = 10/90/674（与 schema 一致）
  B) 对 [10 体位] / [90 转换] 逐条：getStart 命中 start 且文案与库一致
  C) 对全部存活动作键（674）用其重建字符串键 getStart，能唯一命中且文案逐字段一致
  D) 对一组应为 null 的键（双段并串 / 废弃部位 / 随机噪声）返回 null
  E) getHoldingRandom / getEndRaw 对 10 体位返回非空
任一项失败即退出码 1，便于 CI/人工复现。
"""
import io
import json
import re
import os
import sys

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(PROJECT_ROOT, 'entry', 'src', 'main', 'resources', 'rawfile')
SCENARIO = os.path.join(RAW, 'scenarios_interaction.json')

MARK = '并'
TO = '到'
YOU = '你'
DIM_SEP = '\u0001'
POSTURE_RE = re.compile(r'^(.+?（(?:主动|被动)）)(.*)$')
SEG_RE = re.compile(r'^(亲吻|爱抚)(.+?)(?:到(.+))?$')


class TextLibraryRef:
    def __init__(self, doc):
        self.sustain_start = {}
        self.sustain_holding = {}
        self.sustain_end = {}
        self.convert_start = {}
        self.action_start = {}
        for post, s in (doc.get('sustains') or {}).items():
            if s and s.get('start'):
                self.sustain_start[post] = s['start']
            if s and isinstance(s.get('holding'), list) and s['holding']:
                self.sustain_holding[post] = s['holding']
            if s and s.get('end'):
                self.sustain_end[post] = s['end']
        for c in doc.get('converts') or []:
            if c and c.get('from') and c.get('to') and c.get('start'):
                self.convert_start[c['from'] + TO + c['to']] = c['start']
        for e in doc.get('action_texts') or []:
            if not e or not e.get('action') or not e.get('from') or not e.get('start'):
                continue
            to = e.get('to') or ''
            self.action_start[self.compose(e.get('posture') or '', e['action'], e['from'], to)] = e['start']

    @staticmethod
    def compose(posture, action, frm, to):
        return posture + DIM_SEP + action + DIM_SEP + frm + DIM_SEP + to

    def parse_key_to_dim(self, key):
        if not key:
            return None
        m = POSTURE_RE.match(key)
        posture = ''
        rest = key
        if m:
            posture = m.group(1)
            rest = m.group(2) or ''
            if rest.startswith(YOU):
                rest = rest[1:]
        sm = SEG_RE.match(rest)
        if not sm:
            return None
        return {'posture': posture, 'action': sm.group(1), 'from': sm.group(2), 'to': sm.group(3) or ''}

    def get_start(self, key):
        if not key:
            return None
        if key in self.sustain_start:
            return self.sustain_start[key]
        if key in self.convert_start:
            return self.convert_start[key]
        d = self.parse_key_to_dim(key)
        if not d:
            return None
        return self.action_start.get(self.compose(d['posture'], d['action'], d['from'], d['to']))

    def get_holding(self, key):
        if not key:
            return None
        h = self.sustain_holding.get(key)
        if not h:
            return None
        return h[0]

    def get_end(self, key):
        if not key:
            return None
        return self.sustain_end.get(key)


def rebuild_action_key(e):
    seg = e['action'] + e['from'] + (TO + e['to'] if e['to'] else '')
    return (e['posture'] + YOU + seg) if e['posture'] else seg


def main():
    doc = json.load(open(SCENARIO, encoding='utf-8'))
    lib = TextLibraryRef(doc)
    fails = []

    # A) 索引计数
    postures = doc.get('postures') or []
    if len(lib.sustain_start) != 10:
        fails.append(f'A: sustain_start 应 10，实际 {len(lib.sustain_start)}')
    if len(lib.convert_start) != 90:
        fails.append(f'A: convert_start 应 90，实际 {len(lib.convert_start)}')
    if len(lib.action_start) != 674:
        fails.append(f'A: action_start 应 674，实际 {len(lib.action_start)}')

    # B) 体位 sustain：getStart 命中且与库一致
    for post in postures:
        sp = lib.get_start(post)
        if sp != doc['sustains'][post]['start']:
            fails.append(f'B: getStart({post}) 未命中/不一致')

    # C) 存活动作键重建 → 精确命中
    for e in doc.get('action_texts') or []:
        key = rebuild_action_key(e)
        sp = lib.get_start(key)
        if sp != e['start']:
            fails.append(f'C: getStart({key}) != 库文案')

    # B2) 转换键 getStart
    for post in postures:
        for c in doc.get('converts') or []:
            if c['from'] == post or True:
                pass
    for c in doc.get('converts') or []:
        key = c['from'] + TO + c['to']
        sp = lib.get_start(key)
        if sp != c['start']:
            fails.append(f'B2: getStart({key}) != 库文案')

    # D) 应为 null 的键
    null_keys = []
    # 双段并串
    for e in doc.get('action_texts') or []:
        null_keys.append(rebuild_action_key(e) + MARK + rebuild_action_key(e))
        if len(null_keys) >= 5:
            break
    null_keys += ['亲吻', '爱抚', '亲吻不存在部位', '传教士位（主动）你亲吻不存在的部位', '随机噪声xyz', '']
    for k in null_keys:
        if lib.get_start(k) is not None:
            fails.append(f'D: getStart({k!r}) 应 null，实际命中')

    # E) holding/end 覆盖全部体位
    for post in postures:
        if lib.get_holding(post) is None:
            fails.append(f'E: getHoldingRandom({post}) 应非空')
        if lib.get_end(post) is None:
            fails.append(f'E: getEndRaw({post}) 应非空')

    # ===== 输出 =====
    print('===== TextLibrary（方案二）引用核验 =====')
    print(f'postures          : {len(postures)}')
    print(f'sustainStart      : {len(lib.sustain_start)}')
    print(f'convertStart      : {len(lib.convert_start)}')
    print(f'actionStart(live) : {len(lib.action_start)}')
    print(f'动作键重建命中      : {len(doc.get("action_texts") or [])}')
    if fails:
        print('失败项:')
        for f in fails:
            print('   -', f)
        print('RESULT: FAIL')
        sys.exit(1)
    print('RESULT: PASS')


if __name__ == '__main__':
    main()
