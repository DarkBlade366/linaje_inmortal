"""Checks that no skin shows through any garment of a packed library.

python3 poke_check.py <pack dir> <out dir> [body ...]

Each garment is worn alone on its body, photographed from the front, the side and the back, with the
skin that always shows (head, neck, hands) flat blue and the rest flat red. Skin poking through cloth
shows as a small red patch closed in by cloth on every side; legs and arms are large patches that
meet the background, and toes between sandal straps touch the background too, so neither counts. Every garment with such a patch is listed
with its count of red pixels, and a close-up of each patch is saved. Exit status 1 if any is found.
"""
import json, os, subprocess, sys
from PIL import Image

PACK, OUT = sys.argv[1], sys.argv[2]
BODIES = sys.argv[3:] or ['hombre', 'mujer', 'nino', 'nina']
KINDS = ('tops', 'bottoms', 'onepiece', 'shoes')
YAWS = (0, 90, 180)
CW, CH = 500, 900
BACKGROUND = (204, 212, 219)
# a patch this small, closed in by cloth, is skin through the cloth
MAX_PATCH = 400
# how much of the ring around a patch must be cloth
CLOSED = 0.9
ROOT = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(ROOT, '..', '..', '..'))


def red(p):
    """The skin a garment should cover, drawn flat red; the skin that always shows is flat blue."""
    r, g, b = p[:3]
    return r > 200 and g < 50 and b < 50


def blue(p):
    r, g, b = p[:3]
    return b > 200 and r < 50 and g < 50


def background(p):
    return all(abs(p[i] - BACKGROUND[i]) < 14 for i in range(3))


def patches(im):
    """Red patches closed in by cloth: (pixels, box) each."""
    w, h = im.size
    px = im.load()
    seen = set()
    found = []
    for y in range(h):
        for x in range(w):
            if (x, y) in seen or not red(px[x, y]): continue
            stack = [(x, y)]; seen.add((x, y)); part = []
            while stack:
                cx, cy = stack.pop(); part.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and red(px[nx, ny]):
                        seen.add((nx, ny)); stack.append((nx, ny))
            if len(part) > MAX_PATCH: continue
            inside = set(part)
            ring = set()
            for cx, cy in part:
                for dx in (-2, -1, 0, 1, 2):
                    for dy in (-2, -1, 0, 1, 2):
                        q = (cx + dx, cy + dy)
                        if q not in inside and 0 <= q[0] < w and 0 <= q[1] < h: ring.add(q)
            if not ring: continue
            open_ = sum(1 for q in ring if background(px[q]))
            cloth = sum(1 for q in ring if not background(px[q]) and not red(px[q]) and not blue(px[q]))
            if open_ == 0 and cloth / len(ring) >= CLOSED:
                xs = [p[0] for p in part]; ys = [p[1] for p in part]
                found.append((len(part), (min(xs), min(ys), max(xs) + 1, max(ys) + 1)))
    return found


os.makedirs(OUT, exist_ok=True)
bad = 0
for body in BODIES:
    people, names = [], []
    d = os.path.join(PACK, body)
    for f in sorted(os.listdir(d)):
        if not f.endswith('.json'): continue
        meta = json.load(open(os.path.join(d, f)))
        if meta.get('kind') not in KINDS: continue
        n = f[:-5]
        zones = max(len(p.get('zones', [])) for p in meta.get('paints', {}).values()) if meta.get('paints') else 1
        people.append({'body': body, 'pieces': [n], 'colours': {n: [[150, 150, 160]] * max(zones, 1)},
                       'skin': [255, 0, 0], 'eyes': [80, 60, 40], 'expression': 'Fcl_ALL_Neutral', 'names': {}})
        names.append(n)
    if not people: continue
    pj = os.path.join(OUT, body + '_people.json'); json.dump(people, open(pj, 'w'))
    sheet = os.path.join(OUT, body + '_sheet.png')
    env = dict(os.environ, PEOPLE=pj, PACK=PACK, CELL='1', POKE_TEST='1', YAWS=','.join(map(str, YAWS)))
    subprocess.run(['nice', 'timeout', '1500', 'godot', '--path', GAME, '-s',
                    os.path.join(ROOT, 'wardrobe.gd'), '--', sheet, 'x', 'x'],
                   env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    im = Image.open(sheet).convert('RGB')
    for k, n in enumerate(names):
        for j, yaw in enumerate(YAWS):
            cell = im.crop((j * CW, k * CH, (j + 1) * CW, (k + 1) * CH))
            for size, (x0, y0, x1, y1) in patches(cell):
                bad += 1
                print('POKE', body, n, 'yaw', yaw, 'pixels', size, 'at', (x0, y0))
                cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
                cell.crop((cx - 40, cy - 40, cx + 40, cy + 40)).resize((240, 240), Image.NEAREST).save(
                    os.path.join(OUT, '%s__%s__%d__%d_%d.png' % (body, n, yaw, cx, cy)))
    print('CHECKED', body, len(names), 'garments')
print('POKES', bad)
sys.exit(1 if bad else 0)
