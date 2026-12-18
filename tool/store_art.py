"""The store pictures: each page of the app inside a tilted phone on a ground of fine slanted lines,
with the app's mark, a large line of words and a smaller one under it.
usage: store_art.py <shots dir> <out dir> [width height]
The list of pictures and their words is in tool/store_art.json."""
import json, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
W, H = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (1290, 2796)
BOLD, VERSE = 'assets/fonts/Tajawal-Bold.ttf', 'assets/fonts/Amiri-Bold.ttf'
MED = 'assets/fonts/Tajawal-Medium.ttf'
ICON = os.environ.get('ICON', 'tool/launcher/main_icon.png')
items = json.load(open('tool/store_art.json', encoding='utf-8'))
os.makedirs(OUT, exist_ok=True)


def font(path, size):
    return ImageFont.truetype(path, size, layout_engine=ImageFont.Layout.RAQM)


def ground(dark):
    """A warm ground: a soft glow behind the phone and fine slanted golden lines over all of it."""
    top, bot = ((44, 30, 18), (14, 10, 7)) if dark else ((252, 247, 238), (236, 224, 202))
    g = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(g)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    g = g.convert('RGBA')
    glow = Image.new('RGBA', (W // 4, H // 4), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([W // 4 * 0.08, H // 4 * 0.30, W // 4 * 0.92, H // 4 * 0.86], fill=(214, 160, 70, 70 if dark else 60))
    glow = glow.filter(ImageFilter.GaussianBlur(W // 22)).resize((W, H), Image.BILINEAR)
    g.alpha_composite(glow)
    lay = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lay)
    step = W // 17
    ink = (226, 180, 96, 44) if dark else (150, 104, 40, 40)
    for k in range(-H, W + H, step):
        ld.line([(k, 0), (k + int(H * 0.55), H)], fill=ink, width=max(2, W // 520))
    for k in range(-H, W + H, step * 4):
        ld.line([(k + step // 3, 0), (k + step // 3 + int(H * 0.55), H)], fill=(ink[0], ink[1], ink[2], ink[3] + 22), width=max(3, W // 330))
    g.alpha_composite(lay)
    return g


def phone(shot, width, dark):
    """The page inside a phone: dark edge, thin golden rim."""
    # room at the top for the island, in the page's own colour
    pad = int(shot.width * 0.10)
    roomy = Image.new('RGB', (shot.width, shot.height + pad), shot.getpixel((6, 6)))
    roomy.paste(shot, (0, pad))
    shot = roomy
    sw = width
    sh = int(shot.height * sw / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    b = int(sw * 0.030)
    rad = int(sw * 0.125)
    fw, fh = sw + 2 * b, sh + 2 * b
    S = 2
    body = Image.new('RGBA', (fw * S, fh * S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    bd.rounded_rectangle([0, 0, fw * S - 1, fh * S - 1], (rad + b) * S, fill=(214, 170, 90, 255) if dark else (190, 146, 74, 255))
    e = max(3, int(sw * 0.006)) * S
    bd.rounded_rectangle([e, e, fw * S - 1 - e, fh * S - 1 - e], (rad + b) * S - e, fill=(20, 16, 12, 255))
    body = body.resize((fw, fh), Image.LANCZOS)
    mask = Image.new('L', (sw * S, sh * S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw * S - 1, sh * S - 1], rad * S, fill=255)
    mask = mask.resize((sw, sh), Image.LANCZOS)
    body.paste(shot, (b, b), mask)
    # the small island at the top of the screen
    iw, ih = int(sw * 0.30), int(sw * 0.085)
    ImageDraw.Draw(body).rounded_rectangle([b + (sw - iw) // 2, b + int(sw * 0.028), b + (sw + iw) // 2, b + int(sw * 0.028) + ih], ih // 2, fill=(10, 8, 6, 255))
    return body


def put(canvas, img, cx, cy, angle):
    r = img.rotate(angle, resample=Image.BICUBIC, expand=True)
    x, y = int(cx - r.width / 2), int(cy - r.height / 2)
    sh = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    a = r.split()[3].point(lambda v: int(v * 0.5))
    sh.paste((24, 14, 4, 255), (x + W // 50, y + W // 22), a)
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(W // 34)))
    lay = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    lay.paste(r, (x, y), r)
    canvas.alpha_composite(lay)


def fit(d, text, path, size, maxw):
    while size > 20:
        f = font(path, size)
        if d.textlength(text, font=f, direction='rtl', language='ar') <= maxw:
            return f
        size -= 3
    return font(path, size)


n = 0
for it in items:
    f = os.path.join(SRC, 'shot_' + it['shot'] + '.png')
    if not os.path.exists(f):
        print('missing', f)
        continue
    dark = bool(it.get('dark'))
    c = ground(dark)
    d = ImageDraw.Draw(c)
    y = int(H * 0.045)
    if n == 0 and os.path.exists(ICON):
        isz = int(W * 0.15)
        ic = Image.open(ICON).convert('RGBA').resize((isz, isz), Image.LANCZOS)
        m = Image.new('L', (isz, isz), 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, isz - 1, isz - 1], int(isz * 0.23), fill=255)
        c.paste(ic, ((W - isz) // 2, y), m)
        y += isz + int(H * 0.012)
    else:
        y += int(H * 0.012)
    gold, ink = ((240, 200, 120), (236, 226, 208)) if dark else ((150, 92, 24), (46, 32, 14))
    ft = fit(d, it['title'], VERSE, int(W * 0.118), W * 0.90)
    d.text((W // 2, y), it['title'], font=ft, fill=ink, anchor='ma', direction='rtl', language='ar')
    y += int(ft.size * 1.9)
    if it.get('sub'):
        fs = fit(d, it['sub'], MED, int(W * 0.050), W * 0.88)
        d.text((W // 2, y), it['sub'], font=fs, fill=gold, anchor='ma', direction='rtl', language='ar')
        y += int(fs.size * 1.9)
    # a short golden stroke under the words
    d.rounded_rectangle([W // 2 - W // 14, y, W // 2 + W // 14, y + max(6, W // 190)], 4, fill=gold)
    y += int(H * 0.022)
    pw = int(W * 0.76)
    tilt = it.get('tilt', -5 if n % 2 == 0 else 5)
    back = it.get('back')
    if back and os.path.exists(os.path.join(SRC, 'shot_' + back + '.png')):
        b = phone(Image.open(os.path.join(SRC, 'shot_' + back + '.png')).convert('RGB'), int(pw * 0.90), dark)
        side = -1 if tilt < 0 else 1
        put(c, b, W // 2 + side * int(W * 0.42), y + int((H - y) * 0.66), tilt * 2.4)
    main = phone(Image.open(f).convert('RGB'), pw, dark)
    put(c, main, W // 2, y + int(H * 0.035) + main.height // 2, tilt)
    n += 1
    c.convert('RGB').save(os.path.join(OUT, f'{n:02d}.png'))
    print('made', n, it['shot'])
if n == 0:
    sys.exit('no pictures made')
