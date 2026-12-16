"""Store pictures of «ابن الشابرة», in the manner of «تبيان القرآن» but in the app's own colours
(ink blue and gold): each page inside a tilted phone on a patterned ground, the app's mark and a line of words.
usage: art.py <shots dir> <out dir> <prefix phone_|ipad_> <width> <height>
The list of pictures and their words is in art.json beside this file. Shots are named <shot>.png."""
import json, math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SRC, OUT, PRE, W, H = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
BOLD = os.environ.get('BOLD', 'assets/fonts/Tajawal-Bold.ttf')
ICON = os.environ.get('ICON', 'assets/images/logo.png')
PAD = PRE.startswith('ipad')
items = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'art.json'), encoding='utf-8'))
os.makedirs(OUT, exist_ok=True)


def font(size):
    return ImageFont.truetype(BOLD, size, layout_engine=ImageFont.Layout.RAQM)


def ground(dark):
    """A calm ground with a faint lattice of crossing arcs."""
    top, bot = ((16, 26, 46), (6, 10, 20)) if dark else ((247, 245, 238), (234, 230, 218))
    g = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(g)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    lay = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lay)
    r = W // 5
    ink = (217, 184, 102, 24) if dark else (27, 53, 96, 18)
    for row in range(-1, H // r + 2):
        for col in range(-1, W // r + 2):
            cx, cy = col * r + (r // 2 if row % 2 else 0), int(row * r * 0.866)
            ld.ellipse([cx - r, cy - r, cx + r, cy + r], outline=ink, width=max(2, W // 600))
    g.paste(lay, (0, 0), lay)
    return g


def phone(shot, width, dark):
    """The page inside a phone: dark edge, thin golden rim."""
    sw = width
    sh = int(shot.height * sw / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    b = int(sw * (0.022 if PAD else 0.032))          # the edge around the screen
    rad = int(sw * (0.045 if PAD else 0.13))
    fw, fh = sw + 2 * b, sh + 2 * b
    S = 2
    body = Image.new('RGBA', (fw * S, fh * S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    rim = (184, 145, 58, 255) if not dark else (217, 184, 102, 255)
    bd.rounded_rectangle([0, 0, fw * S - 1, fh * S - 1], (rad + b) * S, fill=rim)
    e = max(3, int(sw * 0.006)) * S
    bd.rounded_rectangle([e, e, fw * S - 1 - e, fh * S - 1 - e], (rad + b) * S - e, fill=(12, 18, 32, 255))
    body = body.resize((fw, fh), Image.LANCZOS)
    mask = Image.new('L', (sw * S, sh * S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw * S - 1, sh * S - 1], rad * S, fill=255)
    mask = mask.resize((sw, sh), Image.LANCZOS)
    body.paste(shot, (b, b), mask)
    return body


def put(canvas, img, cx, cy, angle, shadow=True):
    r = img.rotate(angle, resample=Image.BICUBIC, expand=True)
    x, y = int(cx - r.width / 2), int(cy - r.height / 2)
    if shadow:
        sh = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
        a = r.split()[3].point(lambda v: int(v * 0.45))
        sh.paste((8, 16, 34, 255), (x + W // 60, y + W // 28), a)
        sh = sh.filter(ImageFilter.GaussianBlur(W // 40))
        canvas.alpha_composite(sh)
    canvas.alpha_composite(r, (x, y)) if 0 <= x and 0 <= y and x + r.width <= W and y + r.height <= H else canvas.paste(r, (x, y), r)


def words(d, text, top, color):
    """One or two lines, as large as fits."""
    maxw = W * 0.86
    size = int(W * 0.074)
    lines = [text]
    while True:
        f = font(size)
        if d.textlength(text, font=f, direction='rtl', language='ar') <= maxw:
            lines = [text]
            break
        ws = text.split()
        best = None
        for k in range(1, len(ws)):
            a, b = ' '.join(ws[:k]), ' '.join(ws[k:])
            m = max(d.textlength(a, font=f, direction='rtl', language='ar'), d.textlength(b, font=f, direction='rtl', language='ar'))
            if best is None or m < best[0]:
                best = (m, a, b)
        if best and best[0] <= maxw and size <= int(W * 0.066):
            lines = [best[1], best[2]]
            break
        size -= 3
    f = font(size)
    y = top
    for ln in lines:
        d.text((W // 2, y), ln, font=f, fill=color, anchor='ma', direction='rtl', language='ar')
        y += int(size * 1.45)
    return y


n = 0
for it in items:
    f = os.path.join(SRC, it['shot'] + '.png')
    if not os.path.exists(f):
        print('missing', f)
        continue
    dark = bool(it.get('dark'))
    shot = Image.open(f).convert('RGB')
    c = ground(dark).convert('RGBA')
    d = ImageDraw.Draw(c)
    # the app's mark
    isz = int(W * 0.115)
    ic = Image.open(ICON).convert('RGBA').resize((isz, isz), Image.LANCZOS)
    m = Image.new('L', (isz, isz), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, isz - 1, isz - 1], int(isz * 0.23), fill=255)
    iy = int(H * 0.035)
    c.paste(ic, ((W - isz) // 2, iy), m)
    ty = words(d, it['title'], iy + isz + int(H * 0.018), (230, 200, 120) if dark else (20, 40, 74))
    # the phones: one behind, leaning the other way, and the main one in front
    room = H - ty
    pw = int(W * (0.60 if PAD else 0.74))
    main = phone(shot, pw, dark)
    tilt = it.get('tilt', -6 if n % 2 == 0 else 6)
    back = it.get('back')
    if back and os.path.exists(os.path.join(SRC, back + '.png')):
        b = phone(Image.open(os.path.join(SRC, back + '.png')).convert('RGB'), int(pw * 0.92), dark)
        side = -1 if tilt < 0 else 1
        put(c, b, W // 2 + side * int(W * 0.40), ty + int(room * 0.62), tilt * 2.2)
    put(c, main, W // 2, ty + int(H * 0.03) + main.height // 2 + (int(H * 0.012) if abs(tilt) > 0 else 0), tilt)
    n += 1
    c.convert('RGB').save(os.path.join(OUT, f'{PRE}{n:02d}.jpg'), quality=93)
    print('made', PRE, n, it['shot'])
if n == 0:
    sys.exit('no pictures made')
