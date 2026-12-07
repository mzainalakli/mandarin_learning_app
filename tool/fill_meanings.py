#!/usr/bin/env python3
"""Fills empty `meaning` cells of assets/data/mandarin_vocabulary.csv from CC-CEDICT.

Only empty cells are written; existing meanings are never touched. An entry is
used only when hanzi (simplified or traditional) AND pinyin both match, so
heteronyms get the right reading.

Usage:
  python3 tool/fill_meanings.py CEDICT_TXT CSV [--write] [--report REPORT_JSON]

CC-CEDICT is licensed CC BY-SA 4.0 (https://cc-cedict.org); see NOTICE.md.
"""
import csv
import json
import re
import sys
import unicodedata

TONE = {
    'a': 'āáǎà', 'e': 'ēéěè', 'i': 'īíǐì', 'o': 'ōóǒò', 'u': 'ūúǔù', 'ü': 'ǖǘǚǜ',
}
MAX_DEFS = 4


def numbered_to_marks(syllable):
    m = re.fullmatch(r'([a-zA-Z:ü]+?)([1-5])?', syllable)
    if not m:
        return syllable.lower()
    base, tone = m.group(1).lower().replace('u:', 'ü').replace('v', 'ü'), m.group(2)
    if not tone or tone == '5':
        return base
    t = int(tone) - 1
    for v in ('a', 'e'):
        if v in base:
            return base.replace(v, TONE[v][t], 1)
    if 'ou' in base:
        return base.replace('o', TONE['o'][t], 1)
    for i in range(len(base) - 1, -1, -1):
        if base[i] in TONE:
            return base[:i] + TONE[base[i]][t] + base[i + 1:]
    return base


def norm_pinyin(text):
    text = unicodedata.normalize('NFC', text.lower())
    return re.sub(r"[\s'’\-·]", '', text)


def strip_tones(text):
    text = unicodedata.normalize('NFD', text)
    return unicodedata.normalize('NFC', ''.join(c for c in text if not unicodedata.combining(c) or c == '̈'))


SKIP = re.compile(r'^(CL:|see also |see |also written |also pr\. |Taiwan pr\.|Taiwan variant|abbr\. for |\(Tw\)$)')
VARIANT = re.compile(r'^(variant of|old variant of|erhua variant of|archaic variant of|'
                     r'Japanese variant of|also written|used in|surname )')
REF = re.compile(r'(?:[^\s/|\[\]]+\|)?([^\s/|\[\]]+)\[[^\]]*\]')


def clean_def(d):
    d = d.strip()
    if not d or SKIP.match(d):
        return None
    d = REF.sub(r'\1', d)
    d = re.sub(r'\s*\((?:Tw|HK|Mainland China)\)\s*$', '', d).strip()
    return d or None


def parse_cedict(path):
    entries = []
    pat = re.compile(r'^(\S+) (\S+) \[(.*?)\] /(.*)/\s*$')
    for line in open(path, encoding='utf-8'):
        if line.startswith('#'):
            continue
        m = pat.match(line)
        if not m:
            continue
        trad, simp, pin, body = m.groups()
        py = norm_pinyin(''.join(numbered_to_marks(s) for s in pin.split()))
        entries.append((trad, simp, py, body.split('/')))
    return entries


def build_index(entries):
    exact, loose = {}, {}
    for trad, simp, py, defs in entries:
        for key in {trad, simp}:
            exact.setdefault((key, py), []).append(defs)
            loose.setdefault((key, strip_tones(py)), []).append((py, defs))
    return exact, loose


def make_meaning(def_lists):
    good, fallback = [], []
    for defs in def_lists:
        for d in defs:
            c = clean_def(d)
            if not c:
                continue
            (fallback if VARIANT.match(c) else good).append(c)
    pool = good or fallback
    seen, out = set(), []
    for c in pool:
        if c.lower() not in seen:
            seen.add(c.lower())
            out.append(c)
    return ' / '.join(out[:MAX_DEFS])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    cedict_path, csv_path = args[0], args[1]
    write = '--write' in sys.argv
    report_path = sys.argv[sys.argv.index('--report') + 1] if '--report' in sys.argv else None

    exact, loose = build_index(parse_cedict(cedict_path))
    with open(csv_path, encoding='utf-8', newline='') as f:
        rows = list(csv.reader(f))
    header = [h.strip().lower() for h in rows[0]]
    hi, ti, pi, mi = (header.index(k) for k in ('hanzi', 'traditionalhanzi', 'pinyin', 'meaning'))

    stats = {'already': 0, 'exact': 0, 'tone_insensitive': 0, 'unmatched': 0}
    unmatched, samples = [], []
    for row in rows[1:]:
        if row[mi].strip():
            stats['already'] += 1
            continue
        py = norm_pinyin(row[pi])
        found = None
        for key in (row[hi], row[ti]):
            if (key, py) in exact:
                found = exact[(key, py)]
                break
        tier = 'exact'
        if not found:
            # Same syllables, tone differs (e.g. neutral-tone spelling): accept only
            # when CEDICT has a single reading, so a heteronym is never guessed.
            for key in (row[hi], row[ti]):
                cands = loose.get((key, strip_tones(py)), [])
                if cands and len({c[0] for c in cands}) == 1:
                    found = [c[1] for c in cands]
                    tier = 'tone_insensitive'
                    break
        meaning = make_meaning(found) if found else ''
        if meaning:
            stats[tier] += 1
            row[mi] = meaning
            if len(samples) < 40 and stats['exact'] % 330 == 1:
                samples.append([row[hi], row[pi], meaning])
        else:
            stats['unmatched'] += 1
            unmatched.append([row[hi], row[ti], row[pi]])

    print(json.dumps(stats, ensure_ascii=False))
    if report_path:
        with open(report_path, 'w', encoding='utf-8') as f:
            json.dump({'stats': stats, 'unmatched': unmatched}, f, ensure_ascii=False, indent=1)
    if write:
        with open(csv_path, 'w', encoding='utf-8', newline='') as f:
            csv.writer(f, lineterminator='\r\n').writerows(rows)
        print('written', csv_path)


if __name__ == '__main__':
    main()
