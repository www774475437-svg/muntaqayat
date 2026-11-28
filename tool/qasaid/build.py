"""Builds assets/data/qasaid.json: whole poems (not the short selections of the book), each with
its source, the recordings that recite it, and the old commentary on its verses when a book has one.

A poem's text file holds one verse a line, the two hemistichs split by « | ». Every verse is
compared with the printed sources fetched from «تراث» (tool/fetched), and the build stops if a
verse is found in none of them."""
import json, re, difflib, sys

def bare(s):
    s = re.sub(r'[ً-ٰٟـ]', '', s)
    s = re.sub('[أإآٱ]', 'ا', s).replace('ى', 'ي').replace('ة', 'ه').replace('ؤ', 'و').replace('ئ', 'ي')
    return re.sub(r'\s+', ' ', re.sub(r'[^ء-ي ]', ' ', s)).strip()

def sim(a, b):
    return difflib.SequenceMatcher(None, a, b).ratio()

out = []

# ---- لامية العرب
lines = [[h.strip() for h in l.split('|')] for l in open('tool/qasaid/lamiyyat_alarab.txt', encoding='utf-8') if l.strip()]
assert all(len(l) == 2 for l in lines)
shaj = json.load(open('tool/qasaid/lamiyyat_alarab_shajari.json', encoding='utf-8'))
ukb = []
for p in json.load(open('tool/fetched/f6998.json', encoding='utf-8'))['pages']:
    for m in re.finditer(r'[٠-٩]+ - \((.*?)\)', p['text'], re.S):
        if '...' in m.group(1):
            ukb.append(bare(m.group(1).replace('...', ' ')))
notes = {}
for i, l in enumerate(lines):
    b = bare(' '.join(l))
    best = max(((sim(b, bare(v.replace('...', ' '))), pg, c) for pg, v, c in shaj), default=(0, 0, ''))
    best_u = max((sim(b, x) for x in ukb), default=0)
    if max(best[0], best_u) < 0.85:
        sys.exit(f'verse {i + 1} is in neither source: {" ".join(l)}')
    if best[0] >= 0.85 and best[2].strip():
        notes[str(i)] = best[2].strip()
recs = [r['id'] for r in json.load(open('assets/data/recitals.json', encoding='utf-8')) if 'لاميه العرب' in bare(r['t'])]
out.append({
    'id': 'lamiyyat-alarab',
    'title': 'لامية العرب',
    'poet': 'الشنفرى الأزدي',
    'era': 'جاهلي',
    'source': 'قوبلت أبياتها على «إعراب لامية الشنفرى» للعكبري و«مختارات شعراء العرب» لابن الشجري (ص ١٨–٢٥)',
    'notesFrom': 'ابن الشجري في «مختارات شعراء العرب»',
    'checked': False,
    'rec': recs,
    'lines': lines,
    'notes': notes,
})

json.dump(out, open('assets/data/qasaid.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
for q in out:
    print(q['title'], len(q['lines']), 'verses,', len(q['notes']), 'notes, recordings:', q['rec'])
