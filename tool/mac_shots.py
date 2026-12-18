"""Mac App Store pictures (2880x1800) from the pictures the app draws of itself (shots/shot_*.png, 2560x1600 or near)."""
import glob, os, sys
from PIL import Image

os.makedirs('mac_store', exist_ok=True)
n = 0
ORDER = ['today', 'poet', 'poem', 'qasaid', 'map', 'browse', 'mutun', 'night_today']
for f in [f'shots/shot_{x}.png' for x in ORDER if os.path.exists(f'shots/shot_{x}.png')]:
    im = Image.open(f).convert('RGB')
    W, H = 2880, 1800
    k = max(W / im.width, H / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = (im.width - W) // 2, 0
    im.crop((x, y, x + W, y + H)).save(f'mac_store/{n + 1}.png')
    n += 1
    print('made', n, f)
if n == 0:
    sys.exit('no pictures')
