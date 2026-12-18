"""صفحات ثابتة يقرؤها جوجل وسفاري: صفحة لكل مقطوعة ولكل شاعر ولكل باب، مع خريطة الموقع.
تُبنى من بيانات التطبيق نفسها بعد بناء الموقع، وكل صفحة تفتح مكانها داخل التطبيق.
    python3 tool/seo/build.py build/web
"""
import hashlib, html, json, re, sys, urllib.request
from datetime import date
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont, features
    CARDS = features.check('raqm')
except Exception:
    CARDS = False
if not CARDS:
    print('share cards skipped: Pillow with Raqm is not here')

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
img.card{display:block;width:100%;height:auto;border-radius:18px;margin:6px 0 16px;box-shadow:0 6px 22px rgba(0,0,0,.14)}
footer{color:#7a6f66;font-size:14px;font-family:sans-serif;border-top:1px solid #e2d9cc;margin-top:30px}'''

urls = []

# بطاقة المشاركة: صورة البيت التي تظهر في واتساب وإكس عند إرسال الرابط، وتظهر أعلى صفحة البيت نفسها.
W, H = 1200, 630
NAVY, GOLD, CREAM = (20, 31, 56), (201, 164, 92), (247, 244, 238)
_fonts = {}

def _font(name, size):
    k = (name, size)
    if k not in _fonts:
        _fonts[k] = ImageFont.truetype(f'assets/fonts/{name}.ttf', size, layout_engine=ImageFont.Layout.RAQM)
    return _fonts[k]

def _base():
    im = Image.new('RGB', (W, H), NAVY)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([26, 26, W - 26, H - 26], radius=30, outline=GOLD, width=3)
    d.rounded_rectangle([40, 40, W - 40, H - 40], radius=22, outline=(120, 100, 62), width=1)
    d.text((W / 2, H - 84), 'منتقيات الشعر', font=_font('Amiri-Bold', 34), fill=GOLD, anchor='mm', direction='rtl', language='ar')
    d.text((W / 2, H - 76 + 30), 'muntaqayat.com', font=_font('Tajawal-Medium', 19), fill=(150, 160, 185), anchor='mm')
    return im

_bg = None

def card(path, line, poet, sub=''):
    """line: شطرا البيت (أو سطر واحد). تُكتب الصورة في OUT/path وتُرجع True إن كُتبت."""
    global _bg
    if not CARDS:
        return False
    if _bg is None:
        _bg = _base()
    im = _bg.copy()
    d = ImageDraw.Draw(im)
    parts = [h.strip() for h in line if h.strip()][:2]
    size = 66
    while size > 30:
        f = _font('Amiri-Bold', size)
        if all(d.textlength(t, font=f, direction='rtl', language='ar') <= W - 200 for t in parts):
            break
        size -= 3
    f = _font('Amiri-Bold', size)
    gap = int(size * 1.75)
    top = 232 - (gap * (len(parts) - 1)) // 2
    for i, t in enumerate(parts):
        d.text((W / 2, top + i * gap), t, font=f, fill=CREAM, anchor='mm', direction='rtl', language='ar')
    y = top + (len(parts) - 1) * gap + int(size * 1.25) + 14
    d.line([(W / 2 - 70, y), (W / 2 + 70, y)], fill=GOLD, width=2)
    d.text((W / 2, y + 40), poet, font=_font('Tajawal-Bold', 30), fill=GOLD, anchor='mm', direction='rtl', language='ar')
    if sub:
        d.text((W / 2, y + 82), sub, font=_font('Tajawal-Medium', 22), fill=(170, 178, 198), anchor='mm', direction='rtl', language='ar')
    out = OUT / path
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out, 'JPEG', quality=74, optimize=True)
    return True

def page(path, title, desc, body, app_link='/', img='', index=True, open_text='افتح في التطبيق: اقتباس، حفظ، استماع، ومنتدى'):
    if index:
        urls.append(path)
    og = (f'<meta property="og:image" content="{SITE}/{img}"><meta property="og:image:width" content="{W}"><meta property="og:image:height" content="{H}">'
          f'<meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="{SITE}/{img}">'
          if img else f'<meta property="og:image" content="{SITE}/icons/Icon-512.png">')
    robots = '' if index else '<meta name="robots" content="noindex">'
    if img:
        body = f'<img class="card" src="/{img}" width="{W}" height="{H}" alt="{E(title)}">' + body
    f = OUT / path
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(f'''<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{E(title)} | {APP}</title>
<meta name="description" content="{E(desc[:300])}">
<link rel="canonical" href="{SITE}/{path}">
<meta property="og:title" content="{E(title)}"><meta property="og:description" content="{E(desc[:300])}">
<meta property="og:url" content="{SITE}/{path}"><meta property="og:site_name" content="{APP}">
{og}<meta property="og:type" content="article">{robots}
<link rel="icon" href="/favicon.png"><link rel="stylesheet" href="/s/s.css"><meta name="apple-itunes-app" content="app-id=6840247268"><script src="/install.js" defer></script></head>
<body><header><a class="brand" href="/">{APP}</a> · <a href="/s/poets.html">الشعراء</a> · <a href="/s/chapters.html">الأبواب</a></header>
<main>{body}
<p><a class="open" href="{app_link}">{open_text}</a></p></main>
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
    img = f"s/c/{p['id']}.jpg"
    ok = card(img, p['lines'][0], poet if known else 'بلا نسبة', ' · '.join(x for x in [p.get('era', ''), 'باب ' + ch] if x))
    page(f"s/p/{p['id']}.html", title, desc, body, f"/#/p/{p['id']}", img=img if ok else '')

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
    img = f"s/c/q{q['id']}.jpg"
    ok = card(img, q['lines'][0], q.get('poet', ''), q['title'])
    page(f"s/q/{q['id']}.html", f"{q['title']} — {q.get('poet', '')} (القصيدة كاملة)", f"{q['title']} لـ{q.get('poet', '')} كاملة مشكولة: {plain(' '.join(q['lines'][0]))}", body, img=img if ok else '')

# قصائد الدواوين المحفوظة في المخزن: صفحة صغيرة لكل قصيدة (البطاقة والمطلع فقط، والقصيدة كاملة داخل التطبيق).
# لا تدخل خريطة الموقع ولا يفهرسها جوجل، وهي لروابط المشاركة فقط.
STORE = 'https://muntaqayat-store.www774475437.workers.dev'

def number(sid):
    h = 7
    for c in (ord(x) for x in sid):
        h = (h * 31 + c) % 1000000007
    return 1000000000 + h

def get(u):
    req = urllib.request.Request(u, headers={'User-Agent': 'muntaqayat-site'})
    return json.load(urllib.request.urlopen(req, timeout=60))

extra = 0
try:
    for dw in get(f'{STORE}/diwan/index.json').get('diwans', []):
        j = get(f"{STORE}/diwan/{dw['id']}.json")
        poet = j.get('poet', '')
        for x in j['poems']:
            lines = [l for l in x['lines'] if not (len(l) == 1 and l[0] == '***')]
            if not lines:
                continue
            n = number(x['id'])
            name = x.get('title') or plain(lines[0][0])
            img = f's/c/{n}.jpg'
            ok = card(img, lines[0], poet, name if x.get('title') else '')
            body = (f"<h1>{E(name)}</h1><p class=\"meta\">{E(poet)} · {len(lines)} بيتاً</p>" + verses(lines[:2])
                    + '<p class="meta">القصيدة كاملة داخل التطبيق.</p>')
            page(f's/p/{n}.html', f'{name} — {poet}', f"{plain(' '.join(lines[0]))} · {poet}", body, f'/#/p/{n}',
                 img=img if ok else '', index=False, open_text='اقرأ القصيدة كاملة في التطبيق')
            extra += 1
except Exception as e:
    print('diwan pages skipped:', e)
print('diwan pages:', extra)

today = date.today().isoformat()
(OUT / 'sitemap.xml').write_text(
    '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    + f'<url><loc>{SITE}/</loc><lastmod>{today}</lastmod></url>\n'
    + ''.join(f'<url><loc>{SITE}/{u}</loc><lastmod>{today}</lastmod></url>\n' for u in urls) + '</urlset>\n', encoding='utf8')
(OUT / 'robots.txt').write_text(f'User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n', encoding='utf8')
print('static pages:', len(urls))
