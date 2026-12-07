#!/usr/bin/env python3
"""Fills empty `meaning` cells of assets/data/mandarin_vocabulary.csv.

Order of sources (first hit wins), only for cells that are empty:
  1. CC-CEDICT, hanzi (simplified or traditional) AND pinyin match exactly
  2. CC-CEDICT, same syllables with different tone marks (single reading only)
  3. CC-CEDICT, a variant spelling of the word (份/分, 采/彩 ...), same syllables
  4. CC-CEDICT, the word has exactly one reading (Taiwan vs mainland readings)
  5. tool/manual_meanings.tsv (hand-written; hanzi<TAB>pinyin<TAB>meaning)
tool/manual_overrides.tsv (same format) replaces a meaning even when one exists;
list a word there only on purpose.

Usage:
  python3 tool/fill_meanings.py CEDICT_TXT CSV [--write] [--report REPORT_JSON]

CC-CEDICT is licensed CC BY-SA 4.0 (https://cc-cedict.org); see NOTICE.md.
"""
import csv
import json
import os
import re
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
TONE = {
    'a': 'āáǎà', 'e': 'ēéěè', 'i': 'īíǐì', 'o': 'ōóǒò', 'u': 'ūúǔù', 'ü': 'ǖǘǚǜ',
}
MAX_DEFS = 4
# Taiwan/variant spellings that CC-CEDICT lists under another character.
VARIANTS = [('份', '分'), ('采', '彩'), ('沈', '沉'), ('拚', '拼'), ('帐', '账'), ('帳', '賬'),
            ('画', '划'), ('畫', '劃'), ('做', '作'), ('咪', '眯'),
            ('迳', '径'), ('逕', '徑'), ('柢', '蒂'), ('汇', '词'), ('彙', '詞'),
            ('徬', '彷'), ('於', '于'), ('绝', '决'), ('誌', '志'), ('溼', '濕'),
            ('钜', '巨'), ('鉅', '巨'), ('脚', '腳'), ('着', '著')]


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
    return unicodedata.normalize(
        'NFC', ''.join(c for c in text if not unicodedata.combining(c) or c == '̈'))


SKIP = re.compile(r'^(CL:|see also |see |also written |also pr\. |Taiwan pr\.|Taiwan variant|'
                  r'abbr\. for |colloquial pr\.|Beijing pr\.|\(Tw\)$)')
VARIANT = re.compile(r'^(?:(?:old|archaic|erhua|Japanese|Taiwan|dialectal|erroneous|also)\s+)?'
                     r'(?:variant of|same as|used for)\s+(\S+)')
WEAK = re.compile(r'^(surname |Japanese surname )')
REF = re.compile(r'(?:[^\s/|\[\]]+\|)?([^\s/|\[\]]+)\[[^\]]*\]')
PR_NOTE = re.compile(r'\s*\((?:[A-Za-z ]*\s)?pr\. \[[^\]]*\]\)')
CL_NOTE = re.compile(r'\s*\(CL:[^)]*\)')


def clean_def(d):
    d = d.strip()
    if not d or SKIP.match(d):
        return None
    d = PR_NOTE.sub('', d)
    d = CL_NOTE.sub('', d)
    d = REF.sub(r'\1', d)
    d = re.sub(r'\s*\((?:Tw|HK|Mainland China)\)\s*$', '', d).strip()
    return d or None


class Dict:
    def __init__(self, path):
        self.exact, self.loose, self.anyread, self.simp = {}, {}, {}, {}
        pat = re.compile(r'^(\S+) (\S+) \[(.*?)\] /(.*)/\s*$')
        for line in open(path, encoding='utf-8'):
            if line.startswith('#'):
                continue
            m = pat.match(line)
            if not m:
                continue
            trad, simp, pin, body = m.groups()
            proper = pin[:1].isupper()
            py = norm_pinyin(''.join(numbered_to_marks(s) for s in pin.split()))
            entry = (proper, body.split('/'))
            self.simp.setdefault(simp, []).append(entry)
            for key in {trad, simp}:
                self.exact.setdefault((key, py), []).append(entry)
                self.loose.setdefault((key, strip_tones(py)), []).append((py, entry))
                self.anyread.setdefault(key, []).append((py, entry))

    def resolve_variant(self, target_text, depth=0):
        """Meaning of the word a 'variant of X' entry points to."""
        t = target_text.split('[')[0]
        t = t.split('|')[-1]
        entries = self.simp.get(t, [])
        if depth > 2 or not entries:
            return None
        return self.make_meaning(entries, depth + 1) or None

    def make_meaning(self, entries, depth=0):
        common = [e for e in entries if not e[0]]
        pool_entries = common or entries  # proper nouns only when nothing else
        good, weak, variants = [], [], []
        for _, defs in pool_entries:
            for d in defs:
                c = clean_def(d)
                if not c:
                    continue
                m = VARIANT.match(c)
                if m:
                    variants.append((m.group(1), c))
                elif WEAK.match(c):
                    weak.append(c)
                else:
                    good.append(c)
        if not good:
            for target, _ in variants:
                resolved = self.resolve_variant(target, depth)
                if resolved:
                    return resolved
            good = [c for _, c in variants]
        pool = good or weak
        seen, out = set(), []
        for c in pool:
            if c.lower() not in seen:
                seen.add(c.lower())
                out.append(c)
        return ' / '.join(out[:MAX_DEFS])


def read_tsv(name):
    path = os.path.join(HERE, name)
    out = {}
    if os.path.exists(path):
        for line in open(path, encoding='utf-8'):
            line = line.rstrip('\n')
            if not line or line.startswith('#'):
                continue
            h, p, m = line.split('\t')
            out[(h, norm_pinyin(p))] = m.strip()
    return out


def lookup(d, row, hi, ti, py):
    """Returns (entries, tier) or (None, None)."""
    for key in (row[hi], row[ti]):
        if (key, py) in d.exact:
            return d.exact[(key, py)], 'exact'
    sp = strip_tones(py)
    for key in (row[hi], row[ti]):
        c = d.loose.get((key, sp), [])
        if c and len({x[0] for x in c}) == 1:
            return [x[1] for x in c], 'tone_insensitive'
    for key in (row[hi], row[ti]):
        keys = set()
        for a, b in VARIANTS:
            if a in key:
                keys.add(key.replace(a, b))
            if b in key:
                keys.add(key.replace(b, a))
        if key[-1:] in ('儿', '兒'):
            keys.add(key[:-1])
        for k in sorted(keys):
            c = d.loose.get((k, sp), [])
            if not c and k == key[:-1] and sp.endswith('r'):
                c = d.loose.get((k, sp[:-1]), [])
            if c and len({x[0] for x in c}) == 1:
                return [x[1] for x in c], 'variant_char'
    for key in (row[hi], row[ti]):
        c = d.anyread.get(key, [])
        if c and len({x[0] for x in c}) == 1:
            return [x[1] for x in c], 'single_reading'
    return None, None


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    cedict_path, csv_path = args[0], args[1]
    write = '--write' in sys.argv
    report_path = sys.argv[sys.argv.index('--report') + 1] if '--report' in sys.argv else None

    d = Dict(cedict_path)
    manual = read_tsv('manual_meanings.tsv')
    overrides = read_tsv('manual_overrides.tsv')
    with open(csv_path, encoding='utf-8', newline='') as f:
        rows = list(csv.reader(f))
    header = [h.strip().lower() for h in rows[0]]
    hi, ti, pi, mi = (header.index(k) for k in ('hanzi', 'traditionalhanzi', 'pinyin', 'meaning'))

    stats = {'already': 0, 'exact': 0, 'tone_insensitive': 0, 'variant_char': 0,
             'single_reading': 0, 'manual': 0, 'override': 0, 'unmatched': 0}
    unmatched = []
    for row in rows[1:]:
        py = norm_pinyin(row[pi])
        key = (row[hi], py)
        if key in overrides:
            row[mi] = overrides[key]
            stats['override'] += 1
            continue
        if row[mi].strip():
            stats['already'] += 1
            continue
        entries, tier = lookup(d, row, hi, ti, py)
        meaning = d.make_meaning(entries) if entries else ''
        if meaning:
            stats[tier] += 1
            row[mi] = meaning
        elif key in manual:
            stats['manual'] += 1
            row[mi] = manual[key]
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
