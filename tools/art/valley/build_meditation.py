"""The meditation place, unbuilt and at its three levels, built from the painted references.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_meditation.py -- <art_dir> <out_dir> [levels]

Writes meditation_0.glb (not yet built) to meditation_3.glb. The references
are art_bases/map/meditation_level1..3.jpeg. It is the family's communal
place to meditate, open to the sky so the meditating figures can be seen.
  0 - not built: a grassy clearing under the old pine, a few stones
      marking where the plaza will be.
  1 - humble: a small round plaza of worn flagstones with grass in the
      joints, eight flat sitting stones with straw mats, a little stone
      incense burner in the middle.
  2 - improved: a larger raised plaza, neatly paved, ringed by a stone wall
      with a low parapet at the back and two flights of steps at the front;
      twelve mats, a bronze burner on a round base, two stone lanterns, a
      lily pond.
  3 - prosperous: all of level 2 and, behind the plaza, a small open
      pavilion on a stone platform: tiled roof on eight red columns, low
      railings, a wooden floor with silk cushions and a bronze burner; open
      on every side so whoever meditates inside is seen.
The old pine stands in the same place at every level. Each level stands on
its own patch of ground, no bigger than it needs, its edge sinking just
under the grass around it.

Metres, Z up, the front facing -Y (in Godot it faces +Z). Origin: the
centre of the plaza, at ground level.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402
from mathutils import Vector, noise  # noqa: E402

import kit  # noqa: E402
from kit import Part  # noqa: E402
from kit_roof import HipGableRoof  # noqa: E402

WEAR = "_worn"
PINE = (-6.3, 0.3)                 # foot of the old pine, at the back left
# Patch of ground per level: centre x, centre y, radius.
PATCH = {0: (-2.6, 1.4, 3.4), 1: (-0.6, 0.4, 5.2), 2: (0.0, 0.4, 7.0), 3: (0.0, 2.4, 9.0)}
PLAZA_R = {1: 2.7, 2: 4.0, 3: 4.0}
RAISE = 0.45                       # height of the raised plaza (levels 2 and 3)
POND = (5.0, -1.2, 1.0)           # centre and radius of the lily pond (levels 2 and 3)
PAV_Y = (4.9, 9.1)                 # front and back of the pavilion platform (level 3)
PAV_X = 3.4                        # half width of the platform
PAV_FLOOR = 0.75
PAV_COLS_X = (-2.9, -0.95, 0.95, 2.9)
PAV_COL_TOP = 3.75                 # a grown person stands well clear of the beams
LEVEL = 0
SEAT_RING = {1: 2.15, 2: 3.0, 3: 3.0}  # radius of the ring of seats
MAT_R = 0.5                        # a mat 1 m across: room to sit cross-legged


def ss(a, b, v):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def patch_fade(x, y):
    """1 inside the level's patch of ground, 0 past its ragged edge."""
    cx, cy, r = PATCH[LEVEL]
    a = math.atan2(y - cy, x - cx)
    edge = r * (1 + 0.1 * noise.noise(Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, 3.0))))
    return 1 - ss(edge * 0.72, edge, math.hypot(x - cx, y - cy))


def ground(x, y):
    """Nearly flat ground with soft bumps, sinking just under the grass
    around it at the patch's edge."""
    f = patch_fade(x, y)
    bumps = 0.06 * noise.noise(Vector((x * 0.5, y * 0.5, 1.3)))
    # Flat where the plaza is laid, so no grass pokes through the paving.
    if LEVEL >= 1:
        bumps *= ss(PLAZA_R[LEVEL] + 0.1, PLAZA_R[LEVEL] + 0.9, math.hypot(x, y))
    return bumps * f - 0.05 * (1 - f)


def lump(part, c, r, mat, rng, segs=10, rings=7, rough=0.22):
    """A rough stone: an ellipsoid pushed in and out by noise."""
    c = Vector(c)
    seed = Vector((rng.uniform(0, 100), rng.uniform(0, 100), rng.uniform(0, 100)))
    pts = []
    for i in range(rings + 1):
        t = math.pi * i / rings
        row = []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            d = Vector((math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), -math.cos(t)))
            k = 1 + rough * noise.noise(d * 1.4 + seed)
            row.append(c + Vector((d.x * r[0] * k, d.y * r[1] * k, max(d.z * r[2] * k, -r[2] * 0.35))))
        pts.append(row)
    for i in range(rings):
        for s in range(segs):
            q = (s + 1) % segs
            part.face([pts[i][s], pts[i][q], pts[i + 1][q], pts[i + 1][s]], mat)


def blossom(part, c, r, mat, rng):
    """A small flower head: a flat star of five petals."""
    c = Vector(c)
    turn = rng.uniform(0, 2 * math.pi)
    for k in range(5):
        a = turn + 2 * math.pi * k / 5
        d = Vector((math.cos(a), math.sin(a), 0.25))
        side = Vector((-math.sin(a), math.cos(a), 0)) * r * 0.45
        part.face([c, c + d * r * 0.6 - side, c + d * r, c + d * r * 0.6 + side], mat)


def rot_to(d):
    """Euler (degrees) turning +Z onto direction d."""
    q = Vector((0, 0, 1)).rotation_difference(Vector(d).normalized())
    return tuple(math.degrees(a) for a in q.to_euler("XYZ"))


def disc(part, c, r, z, mat, segs=40, rag=0.0, seed=0.0):
    """A flat round surface facing up, its rim ragged by `rag`."""
    ring = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        rr = r * (1 + rag * noise.noise(Vector((math.cos(a) * 2.0, math.sin(a) * 2.0, seed))))
        ring.append((c[0] + math.cos(a) * rr, c[1] + math.sin(a) * rr, z))
    for k in range(segs):
        part.face([(c[0], c[1], z), ring[k], ring[(k + 1) % segs]], mat, up=True)


# --- ground and the old pine -----------------------------------------------
def build_ground(M, rng):
    cx, cy, r = PATCH[LEVEL]
    part = Part("ground")
    span = r * 1.15
    xs = np.arange(cx - span, cx + span + 1e-6, 0.2)
    ys = np.arange(cy - span, cy + span + 1e-6, 0.2)
    Z = [[ground(x, y) for x in xs] for y in ys]
    F = [[patch_fade(x, y) for x in xs] for y in ys]
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if max(F[j][i], F[j][i + 1], F[j + 1][i], F[j + 1][i + 1]) <= 0.0:
                continue
            q = [(xs[i], ys[j], Z[j][i]), (xs[i + 1], ys[j], Z[j][i + 1]),
                 (xs[i + 1], ys[j + 1], Z[j + 1][i + 1]), (xs[i], ys[j + 1], Z[j + 1][i])]
            part.face(q, M["turf"], up=True)
    part.build()

    plaza = PLAZA_R.get(LEVEL, 1.9)

    def free(x, y):
        if patch_fade(x, y) < 0.6 or math.hypot(x, y) < plaza + 0.3:
            return False
        if LEVEL >= 2 and math.hypot(x - POND[0], y - POND[1]) < POND[2] + 0.3:
            return False
        if LEVEL == 3 and abs(x) < PAV_X + 0.4 and PAV_Y[0] - 0.9 < y < PAV_Y[1] + 0.4:
            return False
        return math.hypot(x - PINE[0], y - PINE[1]) > 0.5

    deco = Part("ground_deco")
    grass = [M["grass_a"], M["grass_b"]]
    n = 0
    for _ in range(4000):
        if n >= int(8 * r * r / 4):
            break
        x, y = rng.uniform(cx - r, cx + r), rng.uniform(cy - r, cy + r)
        if free(x, y):
            deco.tuft((x, y, ground(x, y) - 0.03), rng.uniform(0.25, 0.5), grass, rng, 7)
            n += 1
    n = 0
    for _ in range(2000):
        if n >= int(1.4 * r * r / 4):
            break
        x, y = rng.uniform(cx - r, cx + r), rng.uniform(cy - r, cy + r)
        if free(x, y):
            mat = rng.choice((M["flower_white"], M["flower_purple"], M["flower_white"]))
            for _k in range(3):
                blossom(deco, (x + rng.uniform(-0.15, 0.15), y + rng.uniform(-0.15, 0.15),
                               ground(x, y) + rng.uniform(0.18, 0.3)), 0.06, mat, rng)
            n += 1
    deco.build()


def build_pine(M, rng):
    """The old pine: a leaning, twisting trunk, a few long branches reaching
    out over the plaza and flat clouds of needles on them, as painted."""
    part = Part("pine")
    bx, by = PINE
    base = Vector((bx, by, ground(bx, by) - 0.1))
    # Trunk: leaning towards the plaza, twisting as it climbs.
    trunk = [base]
    for k, (dx, dy, dz) in enumerate(((0.15, 0.05, 0.9), (0.45, 0.1, 0.8), (0.35, -0.15, 0.75), (0.1, -0.05, 0.7),
                                      (0.4, 0.1, 0.6), (0.2, -0.1, 0.5))):
        trunk.append(trunk[-1] + Vector((dx, dy, dz)))
    radii = [0.34, 0.27, 0.23, 0.19, 0.15, 0.11, 0.07]

    def limb(pts, rs):
        for k in range(len(pts) - 1):
            d = pts[k + 1] - pts[k]
            part.cylinder(pts[k], rs[k], d.length, M["bark"], 9, caps=False, r_top=rs[k + 1], rot=rot_to(d))
            part.ellipsoid(pts[k + 1], (rs[k + 1],) * 3, M["bark"], 9, 5)

    limb(trunk, radii)
    for a in (0.3, 1.9, 3.4, 4.8):
        d = Vector((math.cos(a), math.sin(a), -0.25))
        limb([base + Vector((0, 0, 0.25)), base + d * 0.8 + Vector((0, 0, 0.15))], [0.16, 0.05])

    def needles(c, d, length):
        """A spray of pine needles: thin blades fanning out from `c` along
        direction `d`, tipped up a little."""
        d = Vector(d).normalized()
        side = d.cross(Vector((0, 0, 1)))
        if side.length < 0.1:
            side = Vector((1, 0, 0))
        side.normalize()
        for k in range(7):
            t = (k - 3) / 3
            tip = c + (d + side * t * 0.55 + Vector((0, 0, 0.25 + 0.15 * abs(t)))).normalized() * length
            w = side * 0.018
            part.face([c - w, c + w, tip], M["pine_c"] if k % 2 else M["pine_b"])

    def cloud(c, size):
        """A flat cloud of needles, as painted: a few broad pads, dark
        beneath and lighter on top, fringed all round with sprays of
        needles so the edge reads as a pine and not a bush."""
        pads = []
        for _ in range(int(4 * size) + 2):
            o = Vector((rng.uniform(-1, 1) * 0.6 * size, rng.uniform(-1, 1) * 0.45 * size, rng.uniform(-0.04, 0.06)))
            r = rng.uniform(0.32, 0.46) * (0.7 + 0.3 * size)
            pads.append((c + o, r))
            lump(part, c + o, (r, r * 0.9, r * 0.3), rng.choice((M["pine_a"], M["pine_b"])), rng, 12, 5, 0.18)
            lump(part, c + o + Vector((0, 0, r * 0.12)), (r * 0.75, r * 0.68, r * 0.24), M["pine_c"], rng, 10, 4, 0.2)
        for p, r in pads:
            for k in range(9):
                a = 2 * math.pi * k / 9 + rng.uniform(-0.2, 0.2)
                d = Vector((math.cos(a), math.sin(a), 0))
                root = p + d * r * 0.8 + Vector((0, 0, rng.uniform(-0.02, 0.06)))
                needles(root, d, rng.uniform(0.22, 0.32))
            for k in range(3):
                a = rng.uniform(0, 2 * math.pi)
                root = p + Vector((math.cos(a), math.sin(a), 0)) * r * 0.35 + Vector((0, 0, r * 0.32))
                needles(root, Vector((math.cos(a), math.sin(a), 1.2)), 0.2)

    # Branches out over the plaza (+x) and a few back, each with clouds.
    for k, (at, dx, dy, dz, length, size) in enumerate(((2, 1.0, -0.6, 0.15, 2.0, 1.2), (3, -0.9, 0.35, 0.25, 1.3, 0.9),
                                                       (4, 0.8, 0.6, 0.15, 1.4, 0.9), (5, -0.6, -0.6, 0.3, 1.1, 0.8),
                                                       (3, 0.2, -1.0, 0.2, 1.4, 0.9))):
        start = trunk[at]
        d = Vector((dx, dy, dz)).normalized()
        mid = start + d * length * 0.5 + Vector((0, 0, 0.18 * (k % 2)))
        end = start + d * length + Vector((0, 0, -0.1))
        limb([start, mid, end], [radii[at] * 0.55, 0.07, 0.035])
        cloud(end + Vector((0, 0, 0.15)), size)
        if length > 1.6:
            cloud(mid + Vector((0, 0, 0.2)), size * 0.6)
    cloud(trunk[-1] + Vector((0, 0, 0.12)), 1.0)
    part.build()


# --- plaza ---------------------------------------------------------------------
def mat_seat(part, M, x, y, z, rng, stone=True):
    """A sitting place sized for one person sitting cross-legged: a broad
    flat stone (level 1) or a low round slab, and a woven straw mat on it."""
    if stone:
        lump(part, (x, y, z + 0.05), (0.66, 0.6, 0.15), M["stone_light"], rng, 14, 6, 0.12)
        top = z + 0.19
    else:
        part.cylinder((x, y, z), 0.6, 0.08, M["stone_light"], 24)
        top = z + 0.08
    part.cylinder((x, y, top), MAT_R, 0.035, M["straw_mat"], 28)
    # Coils of the woven straw, raised a little, and a bound edge.
    for k in (0.12, 0.23, 0.34, 0.44):
        part.cylinder((x, y, top + 0.035), k, 0.012, M["straw"], 28, caps=False)
    part.cylinder((x, y, top), MAT_R + 0.01, 0.045, M["straw"], 28, caps=False)


def smoke(part, M, x, y, z, height, rng):
    """Two thin wisps of incense smoke curling up and thinning out."""
    for w in range(2):
        phase = rng.uniform(0, 6.28)
        pts = []
        n = 14
        for k in range(n + 1):
            t = k / n
            pts.append(Vector((x + 0.16 * t * math.sin(phase + t * 7) + 0.04 * w,
                               y + 0.1 * t * math.cos(phase + t * 6),
                               z + height * t * (0.85 + 0.15 * w))))
        for k in range(n):
            a, b = pts[k], pts[k + 1]
            # Widest a little way up, fading to nothing at the top.
            wa = 0.035 * math.sin(math.pi * (k / n) ** 0.7)
            wb = 0.035 * math.sin(math.pi * ((k + 1) / n) ** 0.7)
            part.face([a - Vector((wa, 0, 0)), a + Vector((wa, 0, 0)), b + Vector((wb, 0, 0)),
                       b - Vector((wb, 0, 0))], M["smoke"])


def burner_stone(part, M, x, y, z, rng):
    for a in (0.5, 2.6, 4.7):
        part.cylinder((x + math.cos(a) * 0.17, y + math.sin(a) * 0.17, z), 0.05, 0.12, M["stone_light"], 8)
    part.cylinder((x, y, z + 0.1), 0.2, 0.26, M["stone_light"], 16, r_top=0.26)
    part.cylinder((x, y, z + 0.34), 0.23, 0.01, M["ash"], 16)
    smoke(part, M, x, y, z + 0.36, 1.3, rng)


def burner_bronze(part, M, x, y, z, rng, size=1.0):
    s = size
    for a in (0.5, 2.6, 4.7):
        part.cylinder((x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, z), 0.06 * s, 0.22 * s, M["bronze"], 8,
                      r_top=0.04 * s)
    part.ellipsoid((x, y, z + 0.42 * s), (0.42 * s, 0.42 * s, 0.28 * s), M["bronze"], 18, 9)
    part.cylinder((x, y, z + 0.56 * s), 0.38 * s, 0.07 * s, M["bronze"], 18)
    part.cylinder((x, y, z + 0.62 * s), 0.36 * s, 0.01, M["ash"], 18)
    for sx in (-1, 1):
        part.box_at((x + sx * 0.3 * s, y, z + 0.72 * s), (0.05 * s, 0.05 * s, 0.22 * s), M["bronze"])
        part.box_at((x + sx * 0.3 * s, y, z + 0.84 * s), (0.05 * s, 0.2 * s, 0.05 * s), M["bronze"])
    for k in range(3):
        sx = (k - 1) * 0.07 * s
        part.cylinder((x + sx, y, z + 0.6 * s), 0.012, 0.45 * s, M["incense"], 6)
        part.ellipsoid((x + sx, y, z + 0.6 * s + 0.45 * s), (0.018, 0.018, 0.018), M["ember"], 6, 3)
    smoke(part, M, x, y, z + 1.05 * s, 1.5, rng)


def stone_lantern(part, M, x, y, z):
    S = M["stone_light"]
    part.cylinder((x, y, z), 0.3, 0.14, S, 6)
    part.cylinder((x, y, z + 0.14), 0.11, 0.62, S, 8)
    part.cylinder((x, y, z + 0.76), 0.25, 0.08, S, 6)
    part.box_at((x, y, z + 1.0), (0.34, 0.34, 0.4), S)
    for sx, sy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        part.box_at((x + sx * 0.175, y + sy * 0.175, z + 1.0), (0.2 if sx == 0 else 0.02, 0.02 if sx == 0 else 0.2, 0.22),
                    M["paper"])
    part.cylinder((x, y, z + 1.2), 0.38, 0.22, S, 6, r_top=0.05)
    part.ellipsoid((x, y, z + 1.46), (0.07, 0.07, 0.09), S, 8, 5)


def build_marker(M, rng):
    """Level 0: before any plaza, the one old flat stone under the pine where
    someone of the family has always sat to meditate, its mat worn thin, a
    few fallen stones and needles round it."""
    part = Part("markers")
    x, y = PINE[0] + 1.7, PINE[1] - 1.1
    gz = ground(x, y)
    lump(part, (x, y, gz + 0.04), (0.7, 0.62, 0.16), M["stone_light"], rng, 14, 6, 0.12)
    part.cylinder((x, y, gz + 0.18), 0.46, 0.025, M["straw_mat"], 24)
    part.cylinder((x, y, gz + 0.205), 0.3, 0.01, M["straw"], 24, caps=False)
    for k in range(5):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(1.0, 1.8)
        sx, sy = x + math.cos(a) * d, y + math.sin(a) * d
        sz = rng.uniform(0.14, 0.26)
        lump(part, (sx, sy, ground(sx, sy) + sz * 0.2), (sz, sz * 0.85, sz * 0.55), M["stone_light"], rng, 9, 5, 0.25)
    part.build()


def flagstones(part, M, r, z, rng):
    """Old irregular flagstones laid in the ground: a jittered grid of slabs,
    each a little raised and tilted, earth and grass in the joints."""
    disc(part, (0, 0), r + 0.05, z - 0.03, M["soil"], 48, 0.05, 5.0)
    step = 0.62
    n = int(r / step) + 2
    for j in range(-n, n + 1):
        for i in range(-n, n + 1):
            cx = (i + 0.5 * (j % 2)) * step + rng.uniform(-0.08, 0.08)
            cy = j * step * 0.9 + rng.uniform(-0.08, 0.08)
            if math.hypot(cx, cy) > r - 0.2:
                continue
            corners = 6
            turn = rng.uniform(0, 1)
            pts = []
            for k in range(corners):
                a = 2 * math.pi * (k + turn) / corners
                rr = step * 0.5 * rng.uniform(0.78, 0.98)
                pts.append(Vector((cx + math.cos(a) * rr, cy + math.sin(a) * rr * 0.92, 0)))
            h = z + rng.uniform(0.0, 0.025)
            tilt = Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0))
            top = [p + Vector((0, 0, h + tilt.x * (p.x - cx) * 3 + tilt.y * (p.y - cy) * 3)) for p in pts]
            part.face(top, M["paving"], up=True)
            for k in range(corners):
                a, b = top[k], top[(k + 1) % corners]
                part.face([Vector((a.x, a.y, z - 0.04)), Vector((b.x, b.y, z - 0.04)), b, a], M["stone_light"])


def build_plaza_1(M, rng):
    """Level 1: worn irregular flagstones laid in the ground, grass in the
    joints, eight sitting stones round the edge, a small stone burner."""
    part = Part("plaza")
    r = PLAZA_R[1]
    flagstones(part, M, r, 0.04, rng)
    # Grass growing in the joints.
    for _ in range(45):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.4, r - 0.1)
        part.tuft((math.cos(a) * d, math.sin(a) * d, 0.03), rng.uniform(0.12, 0.22),
                  [M["grass_a"], M["grass_b"]], rng, 5)
    for k in range(8):
        a = 2 * math.pi * k / 8 + math.pi / 8
        mat_seat(part, M, math.cos(a) * SEAT_RING[1], math.sin(a) * SEAT_RING[1], 0.02, rng)
    burner_stone(part, M, 0, 0, 0.04, rng)
    # Stepping stones out to the front.
    for k in range(4):
        y = -r - 0.45 - k * 0.62
        lump(part, (0.15 * math.sin(k * 1.7), y, ground(0, y) + 0.02), (0.3, 0.24, 0.07), M["paving"], rng, 10, 5, 0.15)
    part.build()


def build_plaza_2(M, rng, level):
    """Levels 2 and 3: a raised round plaza, ringed by a wall of cut stone,
    a low parapet at the back (open at level 3 towards the pavilion), two
    flights of steps at the front, twelve seats, a bronze burner on a round
    base, two stone lanterns."""
    part = Part("plaza")
    r = RAISE
    R = PLAZA_R[level]
    disc(part, (0, 0), R, r, M["paving"], 64)
    # Paving rings: a darker band round the centre and one near the edge.
    for rr in (1.3, R - 0.4):
        ring = []
        for k in range(64):
            a = 2 * math.pi * k / 64
            ring.append((math.cos(a), math.sin(a)))
        for k in range(64):
            (c0, s0), (c1, s1) = ring[k], ring[(k + 1) % 64]
            part.face([(c0 * rr, s0 * rr, r + 0.005), (c1 * rr, s1 * rr, r + 0.005),
                       (c1 * (rr + 0.12), s1 * (rr + 0.12), r + 0.005), (c0 * (rr + 0.12), s0 * (rr + 0.12), r + 0.005)],
                      M["cut_stone"], up=True)
    # The retaining wall all round, and its coping.
    segs = 72
    flights = (-math.radians(125), -math.radians(55))
    for k in range(segs):
        a0, a1 = 2 * math.pi * k / segs, 2 * math.pi * (k + 1) / segs
        o0 = (math.cos(a0) * R, math.sin(a0) * R)
        o1 = (math.cos(a1) * R, math.sin(a1) * R)
        part.face([(o0[0], o0[1], -0.3), (o1[0], o1[1], -0.3), (o1[0], o1[1], r), (o0[0], o0[1], r)], M["cut_stone"])
        mid = (a0 + a1) / 2
        angle = math.atan2(math.sin(mid), math.cos(mid))
        in_flight = any(abs(angle - f) < 0.22 for f in flights)
        back = 0.35 < angle < math.pi - 0.35
        gate = level == 3 and abs(angle - math.pi / 2) < 0.3
        if back and not gate:
            # Parapet: a low wall of cut stone on the back half.
            i0 = (math.cos(a0) * (R - 0.3), math.sin(a0) * (R - 0.3))
            i1 = (math.cos(a1) * (R - 0.3), math.sin(a1) * (R - 0.3))
            h = r + 0.45
            part.face([(o0[0], o0[1], r), (o1[0], o1[1], r), (o1[0], o1[1], h), (o0[0], o0[1], h)], M["cut_stone"])
            part.face([(i1[0], i1[1], r), (i0[0], i0[1], r), (i0[0], i0[1], h), (i1[0], i1[1], h)], M["cut_stone"])
            part.face([(o0[0], o0[1], h), (o1[0], o1[1], h), (i1[0], i1[1], h), (i0[0], i0[1], h)], M["stone_light"])
        elif not in_flight:
            # Coping stones along the rim.
            part.box_at((math.cos(mid) * (R - 0.12), math.sin(mid) * (R - 0.12), r + 0.04),
                        (0.28, 2 * math.pi * R / segs + 0.02, 0.08), M["stone_light"], rot=(0, 0, math.degrees(mid)))
    # Two flights of steps down from the front: treads with a lip, risers,
    # and a low cheek wall with coping on each side.
    for f in flights:
        d = Vector((math.cos(f), math.sin(f), 0))
        side = Vector((-d.y, d.x, 0))
        rz = math.degrees(f)
        n = 3
        for k in range(n):
            h = r - (k + 1) * r / (n + 0.5)
            c = d * (R + 0.2 + k * 0.36)
            part.box_at((c.x, c.y, (h - 0.3) / 2), (0.4, 1.3, h + 0.3), M["cut_stone"], rot=(0, 0, rz))
            lip = c - d * 0.17
            part.box_at((lip.x, lip.y, h + 0.015), (0.1, 1.32, 0.03), M["stone_light"], rot=(0, 0, rz))
        for s_ in (-1, 1):
            a0 = d * (R - 0.05) + side * s_ * 0.78
            a1 = d * (R + 0.2 + n * 0.36) + side * s_ * 0.78
            m = (a0 + a1) / 2
            ln = (a1 - a0).length
            part.box_at((m.x, m.y, r * 0.5 - 0.05), (ln, 0.26, r + 0.2), M["cut_stone"], rot=(0, 0, rz))
            part.box_at((m.x, m.y, r + 0.1), (ln + 0.06, 0.32, 0.08), M["stone_light"], rot=(0, 0, rz))
            part.ellipsoid((a1.x, a1.y, r + 0.2), (0.12, 0.12, 0.12), M["stone_light"], 10, 6)
    # Seats: twelve in a ring, more at level 3 inside.
    for k in range(12):
        a = 2 * math.pi * k / 12 + math.pi / 12
        mat_seat(part, M, math.cos(a) * SEAT_RING[level], math.sin(a) * SEAT_RING[level], r + 0.005, rng, stone=False)
    part.cylinder((0, 0, r), 0.75, 0.14, M["stone_light"], 24)
    part.cylinder((0, 0, r + 0.14), 0.62, 0.08, M["stone_light"], 24)
    burner_bronze(part, M, 0, 0, r + 0.22, rng)
    for f in flights:
        d = Vector((math.cos(f), math.sin(f), 0))
        side = Vector((-d.y, d.x, 0))
        c = d * (R + 1.0) + side * (-1.0 if f < -math.pi / 2 else 1.0) * 1.35
        stone_lantern(part, M, c.x, c.y, ground(c.x, c.y))
    # Stepping stones from each flight.
    for f in flights:
        d = Vector((math.cos(f), math.sin(f), 0))
        for k in range(3):
            c = d * (R + 1.75 + k * 0.62)
            lump(part, (c.x, c.y, ground(c.x, c.y) + 0.02), (0.3, 0.24, 0.07), M["paving"], rng, 10, 5, 0.15)
    part.build()


def build_pond(M, rng):
    part = Part("pond")
    px, py, pr = POND
    gz = ground(px, py)
    part.cylinder((px, py, gz - 0.3), pr, 0.3, M["tunnel"], 24, caps=False)
    disc(part, (px, py), pr, gz + 0.06, M["water"], 32)
    for k in range(16):
        a = 2 * math.pi * k / 16
        s = rng.uniform(0.16, 0.24)
        lump(part, (px + math.cos(a) * pr, py + math.sin(a) * pr, gz + 0.06), (s, s * 0.9, s * 0.6),
             M["stone_light"], rng, 8, 5, 0.25)
    lump(part, (px + 0.5, py + 0.75, gz + 0.25), (0.4, 0.35, 0.45), M["rock"], rng, 12, 7, 0.25)
    for _ in range(6):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.15, pr - 0.25)
        x, y = px + math.cos(a) * d, py + math.sin(a) * d
        part.cylinder((x, y, gz + 0.075), rng.uniform(0.1, 0.16), 0.01, M["lily"], 12)
    for _ in range(2):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.1, pr - 0.35)
        blossom(part, (px + math.cos(a) * d, py + math.sin(a) * d, gz + 0.12), 0.1, M["flower_pink"], rng)
    part.build()


# --- pavilion (level 3) ----------------------------------------------------------
def cushion(part, M, x, y, z, silk):
    """A round silk meditation cushion: plump, a piped seam round its middle,
    a gold button pulling the top down."""
    part.ellipsoid((x, y, z + 0.09), (0.44, 0.44, 0.1), silk, 24, 8)
    part.cylinder((x, y, z + 0.07), 0.445, 0.03, M["silk_gold"], 24, caps=False)
    part.ellipsoid((x, y, z + 0.18), (0.05, 0.05, 0.025), M["gold"], 10, 4)



def build_pavilion(M, rng):
    y0, y1 = PAV_Y
    yc = (y0 + y1) / 2
    f = PAV_FLOOR
    roof = HipGableRoof(xe=PAV_X + 0.95, ye=(y1 - y0) / 2 + 0.75, z0=PAV_COL_TOP + 0.1, hr=1.9, xg=2.1, yb=1.2,
                        sag=0.32, verge=0.25,
                        lift=0.5, origin=(0.0, yc))
    part = Part("pavilion_roof")
    roof.surface(part, M["roof_tiles"])
    kit.solidify(part.build(), 0.16, M["soffit"])
    ridges = Part("pavilion_ridges")
    roof.ridges(ridges, M, curl=0.6, main=(0.3, 0.3, 0.25), hip_r=0.15, roll_r=0.12, foot_r=0.11)
    roof.eave_details(ridges, M)
    roof.gables(ridges, M, emblem=0.0)
    ridges.build()

    part = Part("pavilion")
    C, D = M["pillar_red"], M["timber_dark"]
    # Platform of cut stone, steps down to the plaza at the front.
    part.box((-PAV_X, y0, -0.3), (PAV_X, y1, f - 0.08), M["cut_stone"])
    part.box((-PAV_X - 0.08, y0 - 0.08, f - 0.12), (PAV_X + 0.08, y1 + 0.08, f - 0.04), M["stone_light"])
    part.box((-PAV_X + 0.15, y0 + 0.15, f - 0.04), (PAV_X - 0.15, y1 - 0.15, f), M["planks"])
    for k in range(3):
        y = y0 - 0.3 - k * 0.3
        part.box((-1.0, y, -0.3), (1.0, y0, f - 0.08 - (k + 1) * (f - RAISE) / 3.2), M["cut_stone"])
    cx = PAV_COLS_X[-1]
    fy, by = y0 + 0.45, y1 - 0.45
    cols = [(x, y) for x in PAV_COLS_X for y in (fy, by)]
    for x, y in cols:
        part.cylinder((x, y, f), 0.2, 0.12, M["stone_light"], 12, r_top=0.17)
        part.cylinder((x, y, f + 0.12), 0.13, PAV_COL_TOP - f - 0.12, C, 14)
    # Beams round the top, brackets under the eaves.
    for y in (fy, by):
        part.box((-cx - 0.2, y - 0.11, PAV_COL_TOP - 0.25), (cx + 0.2, y + 0.11, PAV_COL_TOP + 0.05), C)
        part.box((-cx - 0.2, y - 0.08, PAV_COL_TOP - 0.55), (cx + 0.2, y + 0.08, PAV_COL_TOP - 0.42), C)
    for x in (-cx, cx):
        part.box((x - 0.11, fy - 0.2, PAV_COL_TOP - 0.25), (x + 0.11, by + 0.2, PAV_COL_TOP + 0.05), C)
    for x, y in cols:
        part.box_at((x, y, PAV_COL_TOP + 0.12), (0.32, 0.32, 0.14), D)
    # Low railings between the side and back columns; the front is open.
    def railing(a, b):
        a, b = Vector(a), Vector(b)
        d = b - a
        n = max(int(d.length / 0.22), 1)
        for k in range(1, n):
            p = a + d * (k / n)
            part.box_at((p.x, p.y, f + 0.27), (0.04, 0.04, 0.5), C)
        for z in (f + 0.08, f + 0.52):
            part.box_at(((a.x + b.x) / 2, (a.y + b.y) / 2, z), (abs(d.x) + 0.06, abs(d.y) + 0.06, 0.06), C)
    for x in (-cx, cx):
        railing((x, fy), (x, by))
    for xa, xb in ((PAV_COLS_X[0], PAV_COLS_X[1]), (PAV_COLS_X[2], PAV_COLS_X[3])):
        railing((xa, by), (xb, by))
    # A blank plaque over the front.
    part.box_at((0, fy - 0.12, PAV_COL_TOP - 0.15), (1.2, 0.06, 0.44), M["gold"])
    part.box_at((0, fy - 0.15, PAV_COL_TOP - 0.15), (1.05, 0.06, 0.34), M["lacquer"])
    # Plump silk cushions round a small bronze burner, room for one person
    # sitting cross-legged on each.
    silks = [M["silk_red"], M["silk_blue"], M["silk_gold"]]
    for k in range(8):
        a = 2 * math.pi * k / 8 + math.pi / 8
        cushion(part, M, math.cos(a) * 1.85, yc + math.sin(a) * 1.15, f, silks[k % 3])
    burner_bronze(part, M, 0, yc, f, rng, 0.6)
    part.build()


def build(level, out):
    global LEVEL
    LEVEL = level
    kit.clear_scene()
    M = kit.materials(kit.load_table(), WEAR)
    M["wood"], M["wood_dark"] = M["timber"], M["timber_dark"]
    build_ground(M, random.Random(1))
    build_pine(M, random.Random(2))
    if level == 0:
        build_marker(M, random.Random(3))
    elif level == 1:
        build_plaza_1(M, random.Random(3))
    else:
        build_plaza_2(M, random.Random(3), level)
        build_pond(M, random.Random(4))
    if level == 3:
        build_pavilion(M, random.Random(5))
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    levels = [int(a) for a in args[2:]] or [0, 1, 2, 3]
    for level in levels:
        build(level, os.path.join(out_dir, "meditation_%d.glb" % level))


main()
