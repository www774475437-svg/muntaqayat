"""Builds assets/data/recitals.json from the channel lists fetched by the «Recitals list» workflow.
Each entry: id (YouTube video), t (poem's opening or name), p (poet, may be empty), by (n = أسامة النهاري,
w = أسامة الواعظ), d (seconds). Quran recitations are left out: the page is for poetry."""
import json, re, os

D = 'tool/recitals'

def entries(name):
    try:
        return json.load(open(f'{D}/{name}.json')).get('entries') or []
    except Exception:
        return []

quran = {e['id'] for n in ('nahari_quran', 'waaedh_quran') for e in entries(n)}
RECITER = re.compile(r'(إلقاء|بصوت|تلاوة|أسامة|النهاري|الواعظ|#)')

def clean(s):
    s = re.sub(r'#\S+', ' ', s)
    s = re.sub(r'[\U0001F300-\U0001FAFF]', ' ', s)
    return re.sub(r'\s+', ' ', s).strip(' -|،/:I!')

def parse(title):
    parts = [clean(x) for x in re.split(r'\s*[|/]\s*|\s+-\s+|\s*،\s+|\s+I\s+', title)]
    parts = [x for x in parts if x]
    kept = [x for x in parts if not RECITER.search(x)]
    if not kept:
        kept = [clean(re.sub(r'(إلقاء|بصوت)\s*:?.*$', '', parts[0]))] if parts else ['']
    t = kept[0]
    p = kept[1] if len(kept) > 1 else ''
    p = re.sub(r'^قصيدة\s+', '', p)
    if p.startswith('لل'):
        p = 'ال' + p[2:]
    elif p.startswith('ل') and not p.startswith(('لبيد', 'ليلى', 'لسان', 'لقيط')):
        p = p[1:]
    p = re.sub(r'^أبي\b', 'أبو', p)
    return t, clean(p)

out, seen = [], set()
for by, names in (('n', ['nahari_videos', 'nahari_shorts']), ('w', ['waaedh_all', 'waaedh_videos', 'waaedh_shorts'])):
    for n in names:
        for e in entries(n):
            vid, title = e.get('id'), e.get('title') or ''
            if not vid or vid in seen or vid in quran or re.search(r'سورة|تلاو|Private|Deleted', title):
                continue
            if not re.search(r'[؀-ۿ]', title):
                continue
            seen.add(vid)
            t, p = parse(title)
            if not t:
                continue
            out.append({'id': vid, 't': t, 'p': p, 'by': by, 'd': int(e.get('duration') or 0)})

os.makedirs('assets/data', exist_ok=True)
json.dump(out, open('assets/data/recitals.json', 'w'), ensure_ascii=False, separators=(',', ':'))
print(len(out), sum(1 for x in out if x['by'] == 'n'), sum(1 for x in out if x['by'] == 'w'))
