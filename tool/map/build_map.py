"""Builds assets/data/map.json for «خريطة الشعر».
Coastlines and rivers: Natural Earth (public domain), 1:50m, cut to the Arab lands and al-Andalus.
Poets' places: tool/map/places.json (each poet's homeland as his biography in the app states it).
Run: python3 tool/map/build_map.py <folder holding ne_50m_land.geojson and ne_50m_rivers_lake_centerlines.geojson>"""
import json, math, sys
from pathlib import Path

W, E, S, N = -11.0, 70.0, 10.0, 45.0
K = math.cos(math.radians(30))
def proj(lon, lat): return (round((lon - W) * K * 100), round((N - lat) * 100))

def clip(ring):
    def cut(pts, inside, inter):
        out = []
        for i, p in enumerate(pts):
            q = pts[i - 1]
            if inside(p):
                if not inside(q): out.append(inter(q, p))
                out.append(p)
            elif inside(q): out.append(inter(q, p))
        return out
    def ix(x): return lambda a, b: (x, a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]))
    def iy(y): return lambda a, b: (a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]), y)
    pts = [tuple(p[:2]) for p in ring]
    for inside, inter in ((lambda p: p[0] >= W, ix(W)), (lambda p: p[0] <= E, ix(E)), (lambda p: p[1] >= S, iy(S)), (lambda p: p[1] <= N, iy(N))):
        if not pts: break
        pts = cut(pts, inside, inter)
    return pts

def simplify(pts, tol):
    if len(pts) < 3: return pts
    keep = [False] * len(pts); keep[0] = keep[-1] = True
    st = [(0, len(pts) - 1)]
    while st:
        a, b = st.pop()
        ax, ay = pts[a]; bx, by = pts[b]; dx, dy = bx - ax, by - ay; L = math.hypot(dx, dy) or 1e-9
        m, mi = 0, -1
        for i in range(a + 1, b):
            d = abs((pts[i][0] - ax) * dy - (pts[i][1] - ay) * dx) / L
            if d > m: m, mi = d, i
        if m > tol: keep[mi] = True; st += [(a, mi), (mi, b)]
    return [p for p, k in zip(pts, keep) if k]

src = Path(sys.argv[1])
land = []
for f in json.loads((src / 'ne_50m_land.geojson').read_text())['features']:
    g = f['geometry']
    polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
    for poly in polys:
        rings = []
        for ring in poly:
            c = clip(ring)
            if len(c) < 4: continue
            if c[0] == c[-1]: c = c[:-1]
            k = max(range(len(c)), key=lambda i: (c[i][0] - c[0][0]) ** 2 + (c[i][1] - c[0][1]) ** 2)
            s = simplify(c[:k + 1], 0.02) + simplify(c[k:] + [c[0]], 0.02)[1:-1]
            if len(s) < 3: continue
            flat = []
            for lon, lat in s: flat += proj(lon, lat)
            rings.append(flat)
        if rings: land.append(rings)
rivers = []
want = {'Nile', 'Tigris', 'Euphrates'}
for f in json.loads((src / 'ne_50m_rivers_lake_centerlines.geojson').read_text())['features']:
    if (f['properties'].get('name') or f['properties'].get('name_en')) not in want: continue
    g = f['geometry']
    for line in (g['coordinates'] if g['type'] == 'MultiLineString' else [g['coordinates']]):
        pts = [tuple(p[:2]) for p in line if W <= p[0] <= E and S <= p[1] <= N]
        pts = simplify(pts, 0.03)
        if len(pts) > 1:
            flat = []
            for lon, lat in pts: flat += proj(lon, lat)
            rivers.append(flat)
pl = json.loads(Path('tool/map/places.json').read_text(encoding='utf-8'))
places = []
for p in pl['places']:
    x, y = proj(p['lon'], p['lat'])
    places.append({'id': p['id'], 'name': p['name'], 'x': x, 'y': y, **({'big': 1} if p.get('big') else {})})
regions = [{'name': r['name'], 'x': proj(r['lon'], r['lat'])[0], 'y': proj(r['lon'], r['lat'])[1]} for r in pl['regions']]
ids = {p['id'] for p in places}
for n, i in pl['poets'].items(): assert i in ids, (n, i)
w, h = proj(E, S)
out = {'w': w, 'h': h, 'land': land, 'rivers': rivers, 'regions': regions, 'places': places, 'poets': pl['poets']}
Path('assets/data/map.json').write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
print('land polygons', len(land), 'points', sum(len(r) // 2 for p in land for r in p), 'rivers', len(rivers), 'places', len(places), 'poets', len(pl['poets']))
