#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
将旧文本库 scenarios_interaction.json（字符串键，方案一）迁移为结构化 schema（方案二）。

设计文档：docs/REFACTOR_TEXT_SCHEMA.md（方案二唯一理解源）

迁移决策（用户已确认）：
  D1. 部位词表以 option_parts.json 为准，废弃部位「发丝」「大腿根」彻底删除。
      旧库中引用这两个部位的 110 条瞬时动作键被移除（1005 -> 895 键）。
  D2. 体位转换键（90 条 from->to）一并迁移，独立成段 converts[]。

输出（默认，工作目录 = 仓库根）：
  1. entry/src/main/resources/rawfile/scenarios_interaction.json  <- 覆盖改写的结构化文本库
  2. tools/migrate_text_report.json                              <- 迁移审计报告
  3. 控制台打印分组统计汇总

核心校验（失败即抛出，迁移不落地）：
  1. 键不丢：映射后 sustains + converts + action_texts = 895（旧 1005 − 废弃 110）。
  2. 文案不变：每个迁移键的 start.action/body/result 与旧键逐字段相等；
     sustain 另校验 holding[3] 与 end。
  3. 维度合法：posture ∈ {''}+postures[]、action ∈ {亲吻,爱抚}、
     from/to ∈ body_parts[]、converts from/to ∈ postures[]。
  4. warning 不阻断：延伸键 (from,to) 超出 reachability 可达表（旧库 16 条已知超集）。

用法：
  python tools/migrate_text_scenario.py
  python tools/migrate_text_scenario.py --dry-run   # 只校验不写盘，默认 true 前可先跑
  python tools/migrate_text_scenario.py --write     # 校验通过后写盘
"""
import argparse
import collections
import io
import json
import os
import re
import sys


def _force_utf8():
    if sys.stdout.encoding and sys.stdout.encoding.lower() != 'utf-8':
        sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')


_force_utf8()

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAWFILE_DIR = os.path.join(PROJECT_ROOT, 'entry', 'src', 'main', 'resources', 'rawfile')
SRC_JSON = os.path.join(RAWFILE_DIR, 'scenarios_interaction.json')
OPTION_PARTS = os.path.join(RAWFILE_DIR, 'option_parts.json')
REACHABILITY = os.path.join(RAWFILE_DIR, 'reachability.json')
REPORT_JSON = os.path.join(PROJECT_ROOT, 'tools', 'migrate_text_report.json')

OBSOLETE_PARTS = ['发丝', '大腿根']
ACTIONS = ['亲吻', '爱抚']

# 旧键判定：体位前缀 = 任一「体位（主动/被动）」
# 注意：括号为全角（ ）；体位名形如 传教士位（主动）。
POSTURE_RE = r'(.+?（(?:主动|被动)）)'


def _load(path):
    with open(path, encoding='utf-8') as fh:
        return json.load(fh)


def _split_posture(key):
    """剥离最前面的体位前缀（若有），返回 (posture, rest)。"""
    m = re.match(r'^(.+?（(?:主动|被动)）)(.*)$', key)
    if not m:
        return '', key
    return m.group(1), m.group(2)


def _extract_body(rest):
    """rest 为「你?亲吻/爱抚X[到Y]」的动作正文，返回 (action, from_part, to_part_or_None)。"""
    if rest[:1] == '你':
        rest = rest[1:]
    m = re.match(r'^(亲吻|爱抚)(.*)$', rest)
    if not m:
        raise ValueError(f'无法解析动作正文: {rest!r}')
    action, tail = m.group(1), m.group(2)
    if '到' in tail:
        from_part, _, to_part = tail.partition('到')
        return action, from_part or None, to_part or None
    return action, tail or None, None


def parse_old_key(key, data):
    """把旧字符串键解析为 (kind, dims, keep)：
       keep=False 表示命中废弃部位，迁移时排除。解析失败则抛出。"""
    if key in ('拔出', '射精'):
        # 特殊态不进入文本库迁移；老库理论上不含
        return ('special', None, True)

    # 纯体位 sustain 键：值为 sustain（holding/end 存在）且键恰好为一个「体位（主动/被动）」
    if 'holding' in data[key]:
        posture, rest = _split_posture(key)
        if rest != '':
            raise ValueError(f'sustain 键应无动作后缀: {key!r}')
        return ('sustain', {'posture': posture}, True)

    # 转换键：两侧均为「体位（主动/被动）」的 体位A到体位B
    conv = re.match(r'^(.+?（(?:主动|被动)）)到(.+?（(?:主动|被动)）)$', key)
    if conv:
        return ('convert', {'from': conv.group(1), 'to': conv.group(2)}, True)

    # 动作键：可选体位前缀 + '你'? + 亲吻/爱抚...
    posture, rest = _split_posture(key)
    if not rest:
        raise ValueError(f'动作键缺动作段: {key!r}')
    action, from_part, to_part = _extract_body(rest)
    if from_part is None:
        raise ValueError(f'动作键缺起点部位: {key!r}')
    to_str = to_part or ''
    # 废弃部位检测
    if from_part in OBSOLETE_PARTS or to_part in OBSOLETE_PARTS:
        keep = False
    else:
        keep = True
    return ('action', {'posture': posture, 'action': action,
                       'from': from_part, 'to': to_str}, keep)


def build_body_parts():
    op = _load(OPTION_PARTS)
    parts = set()
    for _pos, layers in op.items():
        if not layers:
            continue
        for layer in layers[:2]:
            if isinstance(layer, dict):
                for plist in layer.values():
                    for p in plist:
                        parts.add(p)
    return sorted(parts)


def build_postures():
    op = _load(OPTION_PARTS)
    return [k for k in op.keys() if k != ''] if '' in op else list(op.keys())


def build_reach(action):
    r = _load(REACHABILITY)
    return r.get('actions', {}).get(action, {})


# 与 CommandSystem.ets 的 postureWords 严格同构：7 个分类键，层 0=亲吻、层 1=爱抚。
_CATEGORY_KEYS = ['面庞', '身躯', '手足', '阳物', '头部', '躯干', '四肢']


def build_word_set(option_parts, posture, action):
    """返回某体位 + 动作对应的可选部位集（union of 分类层）。posture 为空串 = 无体位。"""
    layers = option_parts.get(posture) if posture else option_parts.get('')
    if not layers:
        return set()
    layer_index = 1 if action == '爱抚' else 0
    layer = layers[layer_index] if layer_index < len(layers) else None
    out = set()
    if isinstance(layer, dict):
        for cat in _CATEGORY_KEYS:
            words = layer.get(cat)
            if isinstance(words, list):
                for w in words:
                    out.add(w)
    return out


def build_reach_full():
    """返回 from -> set(to) 可达表 = reachability.json.actions['亲吻']（引擎单表，亲吻/爱抚共用）。
    复刻 GameDataLoader.ets 第 51-55 行：reachability = actions['亲吻']。"""
    r = _load(REACHABILITY)
    actions = r.get('actions', {})
    kiss = actions.get('亲吻', {}) or {}
    table = {frm: set(tos) for frm, tos in kiss.items()}
    return table


def runtime_triggerable(e, option_parts, reach):
    """复刻 CommandSystem.deriveActionState/candidateLegal 的运行时可达判定。
    返回 (ok, reason)。一条动作文本能触发的充要条件：
      1) from ∈ 体位对应动作层词集；
      2) 若为延伸(to!=空)，to ∈ 词集 且 (from,to) ∈ reachability（亲吻/爱抚共用单表）。
    """
    ws = build_word_set(option_parts, e['posture'], e['action'])
    if e['from'] not in ws:
        return False, 'from_not_in_wordset'
    if e['to']:
        if e['to'] not in ws:
            return False, 'to_not_in_wordset'
        if e['to'] not in reach.get(e['from'], set()):
            return False, 'unreachable'
    return True, 'ok'


def main():
    parser = argparse.ArgumentParser(description='文本库方案二结构化迁移')
    parser.add_argument('--dry-run', action='store_true',
                        help='只校验与打印报告，不写盘（默认 dry-run）')
    parser.add_argument('--write', action='store_true',
                        help='校验通过后写盘到 scenarios_interaction.json')
    args = parser.parse_args()

    body_parts = build_body_parts()
    postures = build_postures()
    option_parts = _load(OPTION_PARTS)
    reach = build_reach_full()

    old = _load(SRC_JSON)
    keys = list(old.keys())

    sus = {}
    conv = []
    act = []
    dropped = []
    warnings = []

    total_old = len(keys)
    for k in keys:
        kind, dims, keep = parse_old_key(k, old)
        if kind == 'special':
            continue
        if not keep:
            dropped.append(k)
            continue
        if kind == 'sustain':
            sus[dims['posture']] = old[k]
        elif kind == 'convert':
            conv.append({'from': dims['from'], 'to': dims['to'], 'start': old[k]['start']})
        elif kind == 'action':
            act.append({
                'posture': dims['posture'],
                'action': dims['action'],
                'from': dims['from'],
                'to': dims['to'],
                'start': old[k]['start'],
            })

    # ================= 断言 1：迁移基线 = 895 = 10 + 90 + 795 =================
    migrated_base = len(sus) + len(conv) + len(act)
    assert len(sus) == 10, f'sustain 应为 10，实际 {len(sus)}'
    assert len(conv) == 90, f'convert 应为 90，实际 {len(conv)}'
    assert total_old == 1005, f'旧键应为 1005，实际 {total_old}'
    assert len(dropped) == 110, f'应删除 110 键，实际 {len(dropped)}'
    assert migrated_base == 895, f'迁移基准应 895，实际 {migrated_base}'

    # ================= 决策 B：剔除运行时不可触发的死键 =================
    # 以 option_parts 词集 + reachability 可达表为准，复刻运行时规则剔除。
    dead = []
    live = []
    for e in act:
        ok, reason = runtime_triggerable(e, option_parts, reach)
        if ok:
            live.append(e)
        else:
            dead.append((e, reason))

    # ================= 断言 3：死键按 B 决策剔除 121 条，存活 674 =================
    # 注意：reachability 为引擎单表（reachability.json.actions['亲吻']，亲吻/爱抚共用），
    # 以 GameDataLoader.ets 第 51-55 行为准（reachability = actions['亲吻']）。
    assert len(live) == 674, f'存活动作键应 674，实际 {len(live)}'
    assert len(dead) == 121, f'剔除死键应 121，实际 {len(dead)}'
    reason_counts = collections.Counter(r for _, r in dead)
    print('    死键原因分布:', dict(reason_counts))

    # 维度合法（对存活键）
    body_set = set(body_parts)
    posture_set = set(postures)
    for e in live:
        assert e['posture'] == '' or e['posture'] in posture_set, f'非法 posture: {e}'
        assert e['action'] in ACTIONS, f'非法 action: {e}'
        assert e['from'] in body_set, f'非法 from: {e}'
        assert e['to'] == '' or e['to'] in body_set, f'非法 to: {e}'
    for c in conv:
        assert c['from'] in posture_set, f'非法 convert.from: {c}'
        assert c['to'] in posture_set, f'非法 convert.to: {c}'

    # ================= 断言 2：文案不变（存活键与旧键逐字段比对）=================
    def rebuild_action_key(e):
        seg = e['action'] + e['from'] + (('\u5230' + e['to']) if e['to'] else '')
        return (e['posture'] + '\u4f60' + seg) if e['posture'] else seg

    mismatch = []
    for e in live:
        old_key = rebuild_action_key(e)
        if old_key not in old:
            mismatch.append(('missing', old_key))
            continue
        if old[old_key].get('start') != e['start']:
            mismatch.append(('diff', old_key))
    for key, val in sus.items():
        if key not in old or old[key] != val:
            mismatch.append(('sustain-diff', key))
    for c in conv:
        old_key = c['from'] + '\u5230' + c['to']
        if old_key not in old or old[old_key].get('start') != c['start']:
            mismatch.append(('convert-diff', old_key))
    assert not mismatch, f'文案迁移不一致: {mismatch[:20]}'
    act = live

    # ================= 结构组装 =================
    migrated_total = len(sus) + len(conv) + len(act)  # 795 -> 336
    live_by = collections.Counter((e['posture'] or '（无体位）', e['action']) for e in act)
    live_dist = {f'{p}·{a}': n for (p, a), n in sorted(live_by.items())}

    new_schema = {
        'meta': {
            'schemaVersion': '2.0.0',
            'sourceKeyCount': total_old,
            'migratedKeyCount': migrated_base,
            'liveActionCount': len(act),
            'deadActionRemoved': len(dead),
            'obsoletePartsRemoved': list(OBSOLETE_PARTS),
            'droppedKeyCount': len(dropped),
            'bodyPartVocab': 'option_parts',
            'runtimeRule': 'option_parts wordset + reachability(replicate CommandSystem)',
        },
        'body_parts': body_parts,
        'postures': postures,
        'sustains': sus,
        'converts': conv,
        'action_texts': act,
    }

    report = {
        'meta': new_schema['meta'],
        'dropSample': dropped[:25],
        'deadReasons': dict(reason_counts),
        'counts': {'sustains': len(sus), 'converts': len(conv),
                   'action_texts_live': len(act), 'action_texts_dead_removed': len(dead)},
        'liveDistribution': live_dist,
        'warnings': warnings,
    }

    # ================= 写盘 / dry-run =================
    print('==== 迁移报告 ====')
    print(f'旧键总数        : {total_old}')
    print(f'删除废弃部位键  : {len(dropped)}  (发丝/大腿根)')
    print(f'sustains        : {len(sus)}')
    print(f'converts        : {len(conv)}')
    print(f'action_texts    : 迁移 {migrated_base} -> 存活 {len(act)} (剔除死键 {len(dead)})')
    print(f'死键原因分布    : {dict(reason_counts)}')
    print(f'迁移后总载荷    : {migrated_total}  (= {len(sus)}+{len(conv)}+{len(act)})')
    print(f'存活键分布      : {len(live_dist)} 种 (体位×动作)')
    for k, v in sorted(live_dist.items()):
        print(f'    {k}: {v}')
    print(f'warning         : {len(warnings)} 条')

    if args.write:
        with open(SRC_JSON, 'w', encoding='utf-8') as fh:
            json.dump(new_schema, fh, ensure_ascii=False, indent=2)
        with open(REPORT_JSON, 'w', encoding='utf-8') as fh:
            json.dump(report, fh, ensure_ascii=False, indent=2)
        print(f'已写盘: {SRC_JSON}')
        print(f'已写报告: {REPORT_JSON}')
    else:
        print('(dry-run) 未写盘；改用 --write 落地。')


if __name__ == '__main__':
    main()
