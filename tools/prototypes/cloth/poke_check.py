"""Checks that no skin shows through any garment of a packed library.

python3 poke_check.py <pack dir> <out dir> [body ...]

Each garment is worn alone on its body, photographed from the front, the side and the back, with the
skin that always shows (head, neck, hands) flat blue and the rest flat red. Skin poking through cloth
shows as a small red patch closed in by cloth on every side; legs and arms are large patches that
meet the background, so they do not count. Every garment with such a patch is listed with its count of
red pixels, and a close-up of each patch is saved.

Open footwear (sandals, 'open' in curation.json) is meant to show the foot: there a patch of skin closed
in between a strap and the sole is a toe, not skin poking through, and is not listed. Instead the foot
must still show: its skin is photographed also with nothing hidden (NO_HIDE), and the foot's skin of that
picture that the rule turned into background (nothing left there: toes cut off) is counted; more than
TOES_HOLE pixels from any side lists the shoe as TOES. Skin turned into cloth is not counted: that is skin
which poked out through a strap, now under it (counting all the skin lost listed good sandals).

Every garment is also checked the other way: skin above the foot that the rule turned into background
(more than HOLE_PX pixels) is listed as HOLE, a rule hiding skin no cloth covers; in every pose of POSES
too, against the same pose photographed with nothing hidden (only holes onto the background are seen: one
showing the body's far side through it is not).
POSES=<pose>,...: every garment is also checked, the same way, in each of these poses (retarget.gd: a
frame of a Quaternius animation like ual1:Sitting_Idle_Loop@0.8, or a pose made there like meditate).
POSES=close takes the poses a character is seen in up close (CLOSE). In a pose only skin poking through
is looked for: the rule hiding skin and the open shoes are the rest pose's (the same in every pose).
Exit status 1 if anything is listed.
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
# open footwear: the share of the foot's skin (seen from a side) the rule may hide, and how high above
# the sole the foot is taken to reach, in pixels (the camera shows every body at 900 / 1.95 px a metre)
TOES_HOLE = 40
HOLE_PX = 40
# a side view this much the same as the front view (shared share of their silhouettes) was not turned
TURN_SAME = 0.97
SHOOT_TRIES = 3
FOOT_PX = 45
ROOT = os.path.dirname(os.path.abspath(__file__))
OPEN = {n for n, m in json.load(open(os.environ.get('CLOTH_CURATION') or os.path.join(ROOT, 'curation.json')))['pieces'].items()
        if m.get('open')}
# ONLY=<piece>,...: check only these garments (add_piece.py trying one)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
# the poses a character is seen in up close: standing and breathing, sitting down, sitting, getting up,
# meditating cross-legged and the fist in the palm; each move at its start, middle and end
CLOSE = ('ual1:Idle_Loop@0.6,ual1:Idle_Loop@1.8,ual1:Sitting_Enter@0.3,ual1:Sitting_Enter@0.7,'
         'ual1:Sitting_Enter@1.3,ual1:Sitting_Idle_Loop@0.8,ual1:Sitting_Exit@0.2,ual1:Sitting_Exit@0.5,'
         'ual1:Sitting_Exit@0.9,meditate,salute')
POSES = [p for p in (CLOSE if os.environ.get('POSES') == 'close' else os.environ.get('POSES', '')).split(',') if p]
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


def foot_band(cell):
    """The rows of the foot: those within FOOT_PX of the lowest thing in the picture (None if empty)."""
    w, h = cell.size
    px = cell.load()
    low = max((y for y in range(h - 1, -1, -1) for x in range(0, w, 3) if not background(px[x, y])), default=None)
    return None if low is None else range(max(0, low - FOOT_PX), low + 1)


def skin_gone(cell, bare):
    """The skin pixels of the picture with nothing hidden (bare) that are background in the picture with
    the rule (cell), above the foot (the foot's own are counted by foot_holes)."""
    band = foot_band(bare)
    top = band.start if band is not None else bare.size[1]
    a, b = cell.load(), bare.load()
    return sum(1 for y in range(top) for x in range(bare.size[0]) if red(b[x, y]) and background(a[x, y]))


def foot_holes(cell, bare):
    """The foot's skin pixels of the picture with nothing hidden (bare), and how many of them are
    background in the picture with the rule (cell): skin gone with nothing in its place."""
    band = foot_band(bare)
    if band is None: return 0, 0
    a, b = cell.load(), bare.load()
    skin = [(x, y) for y in band for x in range(bare.size[0]) if red(b[x, y])]
    return len(skin), sum(1 for x, y in skin if background(a[x, y]))


def save_patches(cell, body, n, tag, yaw):
    """Lists every patch of skin poking through in one picture, with a close-up of each; how many."""
    found = patches(cell)
    for size, (x0, y0, x1, y1) in found:
        print(*(['POKE', body, n] + ([tag] if tag else []) + ['yaw', yaw, 'pixels', size, 'at', (x0, y0)]))
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        cell.crop((cx - 40, cy - 40, cx + 40, cy + 40)).resize((240, 240), Image.NEAREST).save(
            os.path.join(OUT, '%s__%s__%s%d__%d_%d.png' % (body, n, tag.replace(':', '-').replace('@', '-') + '__' if tag else '', yaw, cx, cy)))
    return len(found)


def silhouette(cell):
    """The set of pixels that are not background."""
    px = cell.load()
    return {(x, y) for y in range(0, cell.size[1], 3) for x in range(0, cell.size[0], 3) if not background(px[x, y])}


def unturned(im, n):
    """The rows of a sheet whose side view is the same picture as its front view: a view not drawn turned
    (under load the viewer once took the picture before drawing the turned camera, and the check then read
    the whole difference between a front and a side view as skin gone)."""
    rows = []
    for k in range(n):
        a = silhouette(im.crop((0, k * CH, CW, (k + 1) * CH)))
        b = silhouette(im.crop((CW, k * CH, 2 * CW, (k + 1) * CH)))
        if a and len(a & b) > TURN_SAME * len(a | b): rows.append(k)
    return rows


def shoot(people, sheet, nohide=False):
    pj = sheet[:-4] + '_people.json'; json.dump(people, open(pj, 'w'))
    env = dict(os.environ, PEOPLE=pj, PACK=PACK, CELL='1', POKE_TEST='1', YAWS=','.join(map(str, YAWS)))
    if nohide: env['NO_HIDE'] = '1'
    why = ''
    for attempt in range(SHOOT_TRIES):
        # a sheet left from an earlier try must not be read as this one's
        if os.path.exists(sheet): os.remove(sheet)
        r = subprocess.run(['nice', 'timeout', '1500', 'godot', '--path', GAME, '-s',
                            os.path.join(ROOT, 'wardrobe.gd'), '--', sheet, 'x', 'x'],
                           env=env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, check=False)
        if not os.path.exists(sheet):
            # under load the viewer once ended without writing the sheet (a girl's salute): try again
            tail = ' | '.join((r.stderr or '').strip().splitlines()[-3:])
            why = 'no sheet written (exit %s%s)' % (r.returncode, ': ' + tail if tail else '')
            print('RESHOOT', os.path.basename(sheet), why, file=sys.stderr)
            continue
        im = Image.open(sheet).convert('RGB')
        bad_rows = unturned(im, len(people))
        if not bad_rows: return im
        why = 'rows %s still not turned' % bad_rows
        print('RESHOOT', os.path.basename(sheet), 'rows not turned', bad_rows, file=sys.stderr)
    sys.exit('%s: %s after %d tries' % (sheet, why, SHOOT_TRIES))


os.makedirs(OUT, exist_ok=True)
bad = 0
for body in BODIES:
    people, names = [], []
    d = os.path.join(PACK, body)
    for f in sorted(os.listdir(d)):
        if not f.endswith('.json') or (ONLY and f[:-5] not in ONLY): continue
        meta = json.load(open(os.path.join(d, f)))
        if meta.get('kind') not in KINDS: continue
        n = f[:-5]
        zones = max(len(p.get('zones', [])) for p in meta.get('paints', {}).values()) if meta.get('paints') else 1
        people.append({'body': body, 'pieces': [n], 'colours': {n: [[150, 150, 160]] * max(zones, 1)},
                       'skin': [255, 0, 0], 'eyes': [80, 60, 40], 'expression': 'Fcl_ALL_Neutral', 'names': {}})
        names.append(n)
    if not people: continue
    im = shoot(people, os.path.join(OUT, body + '_sheet.png'))
    bare = shoot(people, os.path.join(OUT, body + '_bare.png'), nohide=True)
    for k, n in enumerate(names):
        for j, yaw in enumerate(YAWS):
            cell = im.crop((j * CW, k * CH, (j + 1) * CW, (k + 1) * CH))
            bare_cell = bare.crop((j * CW, k * CH, (j + 1) * CW, (k + 1) * CH))
            # skin hidden with nothing in its place, anywhere: a rule hiding too much (it took a child's
            # forearms once, and nothing listed it)
            gone = skin_gone(cell, bare_cell)
            if gone > HOLE_PX:
                bad += 1
                print('HOLE', body, n, 'yaw', yaw, 'skin gone', gone)
            if n in OPEN:
                whole, holes = foot_holes(cell, bare_cell)
                if whole == 0:
                    bad += 1
                    print('NOFOOT', body, n, 'yaw', yaw, 'no foot skin in the picture with nothing hidden')
                elif holes > TOES_HOLE:
                    bad += 1
                    print('TOES', body, n, 'yaw', yaw, 'foot skin gone', holes, 'of', whole)
                continue
            bad += save_patches(cell, body, n, '', yaw)
    for pose in POSES:
        tag = pose.replace(':', '-').replace('@', '-')
        posed = shoot([dict(p, pose=pose) for p in people], os.path.join(OUT, '%s_%s_sheet.png' % (body, tag)))
        # the skin the pose's family hides must still be under cloth in the pose: a hole is looked for too
        posed_bare = shoot([dict(p, pose=pose) for p in people], os.path.join(OUT, '%s_%s_bare.png' % (body, tag)),
                           nohide=True)
        for k, n in enumerate(names):
            if n in OPEN: continue  # an open shoe shows the toes in every pose
            for j, yaw in enumerate(YAWS):
                box = (j * CW, k * CH, (j + 1) * CW, (k + 1) * CH)
                gone = skin_gone(posed.crop(box), posed_bare.crop(box))
                if gone > HOLE_PX:
                    bad += 1
                    print('HOLE', body, n, pose, 'yaw', yaw, 'skin gone', gone)
                bad += save_patches(posed.crop(box), body, n, pose, yaw)
    print('CHECKED', body, len(names), 'garments', 'in %d poses' % len(POSES) if POSES else '')
print('POKES', bad)
sys.exit(1 if bad else 0)
