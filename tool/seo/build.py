"""صفحات ثابتة يقرؤها جوجل وسفاري: صفحة لكل مقطوعة ولكل شاعر ولكل باب، مع خريطة الموقع.
تُبنى من بيانات التطبيق نفسها بعد بناء الموقع، وكل صفحة تفتح مكانها داخل التطبيق.
    python3 tool/seo/build.py build/web
"""
import hashlib, html, json, re, sys
from datetime import date
from pathlib import Path

OUT = Path(sys.argv[1] if len(sys.argv) > 1 else 'build/web')
SITE = 'https://muntaqayat.com'
APP = 'منتقيات الشعر'
d = json.load(open('assets/data/poems.json', encoding='utf8'))
poems, chapters = d['poems'], d['chapters']
poets = {p['name']: p for p in d['poets']}
try:
    qasaid = [q for q in json.load(open('assets/data/qasaid.json', encoding='utf8')) if q.get('checked')]
except Exception:
    qasaid = []

E = html.escape
plain = lambda s: re.sub('[ً-ْٰـ]', '', s)
pid = lambda name: hashlib.md5(name.encode('utf8')).hexdigest()[:8]

CSS = '''body{margin:0;background:#F7F4EE;color:#2B2622;font-family:"Amiri","Scheherazade New","Traditional Arabic","Geeza Pro",serif;line-height:1.9}
header,main,footer{max-width:760px;margin:auto;padding:14px 18px}
header a.brand{color:#8C4A2F;font-size:22px;font-weight:700;text-decoration:none}
h1{font-size:26px;margin:.4em 0;color:#2B2622}h2{font-size:20px;color:#8C4A2F;margin-top:1.4em}
a{color:#8C4A2F}.meta{color:#7a6f66;font-size:16px}
.v{display:flex;flex-wrap:wrap;justify-content:space-between;gap:4px 28px;font-size:23px;margin:10px 0;padding-bottom:10px;border-bottom:1px dashed #e2d9cc}
.v span:last-child{margin-inline-start:auto}
.open{display:inline-block;background:#8C4A2F;color:#fff;padding:10px 22px;border-radius:24px;text-decoration:none;margin:14px 0;font-family:sans-serif;font-size:16px}
ul.l{list-style:none;padding:0}ul.l li{padding:9px 0;border-bottom:1px solid #ebe3d6;font-size:19px}
ul.l small{color:#7a6f66;font-size:14px;font-family:sans-serif}
footer{color:#7a6f66;font-size:14px;font-family:sans-serif;border-top:1px solid #e2d9cc;margin-top:30px}'''

urls = []

def page(path, title, desc, body, app_link='/'):
    urls.append(path)
    f = OUT / path
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(f'''<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{E(title)} | {APP}</title>
<meta name="description" content="{E(desc[:300])}">
<link rel="canonical" href="{SITE}/{path}">
<meta property="og:title" content="{E(title)}"><meta property="og:description" content="{E(desc[:300])}">
<meta property="og:image" content="{SITE}/icons/Icon-512.png"><meta property="og:type" content="article">
<link rel="icon" href="/favicon.png"><link rel="stylesheet" href="/s/s.css"><meta name="apple-itunes-app" content="app-id=6840247268"><script src="/install.js" defer></script></head>
<body><header><a class="brand" href="/">{APP}</a> · <a href="/s/poets.html">الشعراء</a> · <a href="/s/chapters.html">الأبواب</a></header>
<main>{body}
<p><a class="open" href="{app_link}">افتح في التطبيق: اقتباس، حفظ، استماع، ومنتدى</a></p></main>
<footer>{APP}: مختارات من عيون الشعر العربي مرتّبة على الأبواب والعصور والشعراء والقوافي. <a href="/">ادخل الموقع</a> · <a href="/privacy.html">الخصوصية</a></footer>
</body></html>''', encoding='utf8')

def verses(lines):
    return ''.join('<div class="v">' + ''.join(f'<span>{E(h)}</span>' for h in l if h.strip()) + '</div>' for l in lines)

def first(p):
    return ' '.join(h for h in p['lines'][0] if h.strip())

(OUT / 's').mkdir(parents=True, exist_ok=True)
(OUT / 's' / 's.css').write_text(CSS, encoding='utf8')

by_poet, by_ch = {}, {}
for p in poems:
    if not p['lines']:
        continue
    by_poet.setdefault(p['poet'], []).append(p)
    by_ch.setdefault(p['ch'], []).append(p)
    ch = chapters[p['ch']]['name']
    poet = p['poet']
    known = poet != 'بلا نسبة'
    title = f"{plain(p['lines'][0][0])} — {poet if known else 'شعر في ' + ch}"
    desc = f"{plain(first(p))} · {poet} · باب {ch}"
    meta = ' · '.join(x for x in [p.get('era', ''), ('ت ' + p['death']) if p.get('death') else '', 'باب ' + ch] if x)
    body = (f"<h1>{E(p['lines'][0][0])}</h1>"
            f"<p class=\"meta\">{'<a href=\"/s/poet/' + pid(poet) + '.html\">' + E(poet) + '</a>' if known else E(poet)} · {E(meta)}</p>"
            + verses(p['lines'])
            + (f"<p class=\"meta\">{E(p['pnote'])}</p>" if p.get('pnote') else '')
            + f"<p class=\"meta\">من باب <a href=\"/s/ch/{p['ch']}.html\">{E(ch)}</a></p>")
    page(f"s/p/{p['id']}.html", title, desc, body, f"/#/p/{p['id']}")

def plist(ps):
    return '<ul class="l">' + ''.join(
        f"<li><a href=\"/s/p/{p['id']}.html\">{E(first(p))}</a><br><small>{E(p['poet'])} · {len(p['lines'])} من الأبيات</small></li>" for p in ps) + '</ul>'

rows = []
for name, ps in sorted(by_poet.items(), key=lambda kv: -len(kv[1])):
    if name == 'بلا نسبة':
        continue
    x = poets.get(name, {})
    meta = ' · '.join(t for t in [x.get('era', ''), ('ت ' + x['death']) if x.get('death') else ''] if t)
    body = (f"<h1>{E(name)}</h1><p class=\"meta\">{E(meta)}</p>"
            + (f"<p>{E(x['bio'])}</p>" if x.get('bio') else '')
            + f"<h2>من شعره في «{APP}»</h2>" + plist(ps))
    page(f"s/poet/{pid(name)}.html", f"{name}: شعره وترجمته", f"{name}. {x.get('bio', '')} مختارات من شعره: {plain(first(ps[0]))}", body)
    rows.append(f"<li><a href=\"/s/poet/{pid(name)}.html\">{E(name)}</a> <small>{E(meta)} · {len(ps)}</small></li>")
page('s/poets.html', 'الشعراء', 'شعراء «منتقيات الشعر» من الجاهلية إلى العصر الحديث، مع تراجمهم ومختارات من شعرهم.', '<h1>الشعراء</h1><ul class="l">' + ''.join(rows) + '</ul>')

rows = []
for i, ps in sorted(by_ch.items()):
    name = chapters[i]['name']
    page(f"s/ch/{i}.html", f"شعر في {name}", f"أبيات مختارة من الشعر العربي في {name}: {plain(first(ps[0]))}", f"<h1>{E(name)}</h1>" + plist(ps))
    rows.append(f"<li><a href=\"/s/ch/{i}.html\">{E(name)}</a> <small>{len(ps)}</small></li>")
page('s/chapters.html', 'أبواب الشعر', 'أبواب «منتقيات الشعر»: الحكمة والزهد والصبر والصداقة والعلم وغيرها.', '<h1>الأبواب</h1><ul class="l">' + ''.join(rows) + '</ul>')

for q in qasaid:
    body = (f"<h1>{E(q['title'])}</h1><p class=\"meta\">{E(q.get('poet', ''))} · {E(q.get('era', ''))} · {len(q['lines'])} بيتاً</p>"
            + verses(q['lines']) + (f"<p class=\"meta\">{E(q.get('source', ''))}</p>" if q.get('source') else ''))
    page(f"s/q/{q['id']}.html", f"{q['title']} — {q.get('poet', '')} (القصيدة كاملة)", f"{q['title']} لـ{q.get('poet', '')} كاملة مشكولة: {plain(' '.join(q['lines'][0]))}", body)

today = date.today().isoformat()
(OUT / 'sitemap.xml').write_text(
    '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    + f'<url><loc>{SITE}/</loc><lastmod>{today}</lastmod></url>\n'
    + ''.join(f'<url><loc>{SITE}/{u}</loc><lastmod>{today}</lastmod></url>\n' for u in urls) + '</urlset>\n', encoding='utf8')
(OUT / 'robots.txt').write_text(f'User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n', encoding='utf8')
print('static pages:', len(urls))
