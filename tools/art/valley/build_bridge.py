"""The old stone footbridge over the valley stream, built from the painted reference.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_bridge.py -- <art_dir> <out_dir>

Writes bridge.glb. The reference is art_bases/map/bridge.jpeg: one gentle
arch of grey cut stone with moss in the joints, low parapets with square
posts and capped tops, a humped deck of worn flagstones widening onto the
earth paths of both banks.

The model has two kinds of nodes:
  bridge*  the bridge itself, which goes into the valley as it is;
  site*    a short stretch of stream, banks, stones and reeds, only so the
           bridge can be judged in the photo booth. In the valley the
           stream is part of the terrain, so these nodes are left out there.

Metres, Z up, the front facing -Y (in Godot it faces +Z). The stream flows
along Y, the bridge spans X. Origin: the middle of the bridge, at bank level.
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

WEAR = "_worn"
L = 3.9            # half length of the deck, centre to where it meets the bank
TOP = 1.15         # height of the deck at its crown, above the banks
W = 1.9            # width of the bridge, outside to outside
PARAPET = 0.18     # thickness of the parapet walls
BED = -0.8         # bottom of the stream bed
WATER = -0.5       # the water's surface
ARCH = 1.45        # half the span of the arch opening
ARCH_TOP = 0.78    # height of the arch's crown (the underside)
BANK = (1.4, 3.1)  # the banks slope down between these distances from the middle
SITE_R = 12.0      # radius of the stretch of ground shot with the bridge
STREAM_END = (6.0, 8.8)  # the stream bed rises to bank level between these |y|
SITE_DROP = -1.35  # past the site's edge the ground sinks under the booth's lowered grass


def ss(a, b, v):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def site_fade(x, y):
    """1 on the stretch of ground round the bridge, 0 past its ragged edge."""
    a = math.atan2(y, x)
    edge = SITE_R * (1 + 0.08 * noise.noise(Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, 7.0))))
    return 1 - ss(edge * 0.75, edge, math.hypot(x, y))


def channel(x, y):
    """How far down the stream cuts at (x, y): 1 in the bed, 0 up on the banks.
    The stream wanders a little as it goes."""
    cx = 0.35 * math.sin(y * 0.45) + 0.2 * math.sin(y * 1.1 + 1.0)
    # Narrowing towards both ends of the shot stretch, so the stream tapers
    # off into the grass instead of ending square.
    k = 0.3 + 0.7 * (1 - ss(4.0, 8.0, abs(y)))
    return 1 - ss(BANK[0] * k, BANK[1] * k, abs(x - cx))


def ground(x, y):
    f = site_fade(x, y)
    bumps = 0.07 * noise.noise(Vector((x * 0.6, y * 0.6, 2.1)))
    # The bed rises to bank level towards both ends of the stretch, so the
    # stream sinks out of sight rather than ending in a cut.
    cut = (BED - 0.05) * channel(x, y) * (1 - ss(STREAM_END[0], STREAM_END[1], abs(y)))
    return (cut + bumps) * f + SITE_DROP * (1 - f)


def deck(x):
    """Height of the deck's walking surface: flat at the crown and at the
    ends, smooth in between."""
    t = min(abs(x) / L, 1.0)
    return 0.02 + (TOP - 0.02) * 0.5 * (1 + math.cos(math.pi * t))


def arch(x):
    """Height of the arch's underside, or None outside the opening."""
    if abs(x) >= ARCH:
        return None
    return BED + (ARCH_TOP - BED) * math.sqrt(1 - (x / ARCH) ** 2)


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


# --- the bridge ----------------------------------------------------------------
def xs_along(step=0.1):
    n = int(round(2 * L / step))
    return [-L + 2 * L * k / n for k in range(n + 1)]


def build_body(M):
    """The stone body: both faces, the arch's underside and the deck."""
    part = Part("bridge")
    xs = xs_along()
    hw = W / 2

    def bottom(x, y):
        a = arch(x)
        if a is not None:
            return a
        return min(ground(x, y), deck(x)) - 0.35

    for y, flip in ((-hw, False), (hw, True)):
        for a, b in zip(xs, xs[1:]):
            q = [(a, y, bottom(a, y)), (b, y, bottom(b, y)), (b, y, deck(b) - 0.06), (a, y, deck(a) - 0.06)]
            part.face(list(reversed(q)) if flip else q, M["cut_stone"])
    # Underside of the arch, facing down into the opening.
    ax = [x for x in xs if abs(x) < ARCH] + [ARCH]
    ax = [-ARCH] + ax
    for a, b in zip(ax, ax[1:]):
        za, zb = arch(a) or BED, arch(b) or BED
        part.face([(a, hw, za), (b, hw, zb), (b, -hw, zb), (a, -hw, za)], M["cut_stone"])
    # Deck: worn flagstones, with a raised stone kerb along each side under
    # the parapets.
    s_at = {xs[0]: 0.0}
    for a, b in zip(xs, xs[1:]):
        s_at[b] = s_at[a] + math.hypot(b - a, deck(b) - deck(a))
    t = M["paving"].tile
    for a, b in zip(xs, xs[1:]):
        q = [(a, -hw, deck(a) - 0.06), (a, hw, deck(a) - 0.06), (b, hw, deck(b) - 0.06), (b, -hw, deck(b) - 0.06)]
        uv = [(s_at[a] / t, -hw / t), (s_at[a] / t, hw / t), (s_at[b] / t, hw / t), (s_at[b] / t, -hw / t)]
        if (Vector(q[1]) - Vector(q[0])).cross(Vector(q[2]) - Vector(q[1])).z < 0:
            q.reverse()
            uv.reverse()
        part.face(q, M["paving"], uv)
    for a, b in zip(xs, xs[1:]):
        for y0, y1 in ((-hw - 0.05, -hw + PARAPET + 0.04), (hw - PARAPET - 0.04, hw + 0.05)):
            za, zb = deck(a), deck(b)
            part.hexa([(a, y0, za - 0.2), (b, y0, zb - 0.2), (b, y1, zb - 0.2), (a, y1, za - 0.2),
                       (a, y0, za + 0.03), (b, y0, zb + 0.03), (b, y1, zb + 0.03), (a, y1, za + 0.03)],
                      M["stone_light"])
    part.build()


def build_ring(M):
    """The arch ring: wedge-shaped stones standing a little proud of both
    faces, and a moulded band along each face under the deck."""
    part = Part("bridge_ring")
    hw = W / 2
    n = 15
    for k in range(n):
        t0 = math.pi * k / n
        t1 = math.pi * (k + 1) / n
        for y, out in ((-hw, -1), (hw, 1)):
            pts = []
            for t in (t0 + 0.015, t1 - 0.015):
                x = -ARCH * math.cos(t)
                z = BED + (ARCH_TOP - BED) * math.sin(t)
                nrm = Vector((math.cos(t) * -1 / ARCH, 0, math.sin(t) / (ARCH_TOP - BED))).normalized()
                pts.append((Vector((x, y, z)), nrm))
            (p0, n0), (p1, n1) = pts
            depth = 0.36
            inner = [p0, p1]
            outer = [p1 + n1 * depth, p0 + n0 * depth]
            o = Vector((0, out * 0.07, 0))
            i = Vector((0, -out * 0.25, 0))
            c = [inner[0] + i, inner[1] + i, outer[0] + i, outer[1] + i,
                 inner[0] + o, inner[1] + o, outer[0] + o, outer[1] + o]
            part.hexa(c, M["stone_light"])
    # Band under the deck edge.
    xs = xs_along(0.25)
    for a, b in zip(xs, xs[1:]):
        for y0, y1 in ((-hw - 0.07, -hw + 0.02), (hw - 0.02, hw + 0.07)):
            za, zb = deck(a) - 0.24, deck(b) - 0.24
            part.hexa([(a, y0, za), (b, y0, zb), (b, y1, zb), (a, y1, za),
                       (a, y0, za + 0.12), (b, y0, zb + 0.12), (b, y1, zb + 0.12), (a, y1, za + 0.12)],
                      M["stone_light"])
    part.build()


def build_parapets(M):
    """Low parapets: square posts with stepped caps, panels between them
    with a recessed face, a coping along the top; a scroll stone at each end."""
    part = Part("bridge_parapets")
    hw = W / 2
    yc = hw - PARAPET / 2 - 0.02
    end = L - 0.55
    n = 8
    posts = [-end + 2 * end * k / n for k in range(n + 1)]
    H = 0.72
    for side in (-1, 1):
        y = side * yc
        for x in posts:
            z = deck(x)
            part.box_at((x, y, z + H / 2), (0.24, 0.24, H), M["cut_stone"])
            part.box_at((x, y, z + H + 0.04), (0.3, 0.3, 0.08), M["stone_light"])
            part.box_at((x, y, z + H + 0.14), (0.2, 0.2, 0.12), M["stone_light"])
            part.ellipsoid((x, y, z + H + 0.22), (0.08, 0.08, 0.06), M["stone_light"], 8, 4)
        for a, b in zip(posts, posts[1:]):
            # Each piece follows the deck between two posts: a sheared box.
            def slab(x0, x1, y0, y1, z0, z1, mat):
                za, zb = deck(x0), deck(x1)
                part.hexa([(x0, y0, za + z0), (x1, y0, zb + z0), (x1, y1, zb + z0), (x0, y1, za + z0),
                           (x0, y0, za + z1), (x1, y0, zb + z1), (x1, y1, zb + z1), (x0, y1, za + z1)], mat)
            x0, x1 = a + 0.12, b - 0.12
            slab(x0, x1, y - PARAPET / 2, y + PARAPET / 2, 0.0, 0.55, M["cut_stone"])
            # Recessed panel on the outer face, and the coping on top.
            yo = y + side * PARAPET / 2
            slab(x0 + 0.08, x1 - 0.08, min(yo, yo + side * 0.015), max(yo, yo + side * 0.015), 0.14, 0.44,
                 M["stone_light"])
            slab(x0, x1, y - PARAPET / 2 - 0.03, y + PARAPET / 2 + 0.03, 0.55, 0.62, M["stone_light"])
        # Scroll stones where the parapet ends.
        for sx in (-1, 1):
            x = sx * (end + 0.35)
            z = deck(x)
            part.box_at((x, y, z + 0.18), (0.42, PARAPET, 0.36), M["cut_stone"])
            part.cylinder((x + sx * 0.12, y - 0.1, z + 0.36), 0.14, 0.2, M["stone_light"], 12, rot=(-90, 0, 0))
    part.build()


def build_approach(M, rng):
    """Flagstones laid where the deck meets each bank, then the earth path."""
    part = Part("bridge_approach")
    for sx in (-1, 1):
        for k in range(4):
            x = sx * (L + 0.25 + k * 0.55)
            for j in range(2):
                y = (j - 0.5) * 0.8 + rng.uniform(-0.08, 0.08)
                if k == 3 and j == 1:
                    continue
                lump(part, (x + rng.uniform(-0.06, 0.06), y, ground(x, y) + 0.03), (0.3, 0.36, 0.06), M["paving"],
                     rng, 10, 5, 0.12)
    part.build()


# --- the site (only for the photo booth) ---------------------------------------
def build_site(M, rng):
    span = SITE_R * 1.05
    xs = np.arange(-span, span + 1e-6, 0.25)
    ys = np.arange(-span, span + 1e-6, 0.25)
    Z = [[ground(x, y) for x in xs] for y in ys]
    F = [[site_fade(x, y) for x in xs] for y in ys]
    turf, bank = Part("site_ground"), Part("site_banks")
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if max(F[j][i], F[j][i + 1], F[j + 1][i], F[j + 1][i + 1]) <= 0.0:
                continue
            q = [(xs[i], ys[j], Z[j][i]), (xs[i + 1], ys[j], Z[j][i + 1]),
                 (xs[i + 1], ys[j + 1], Z[j + 1][i + 1]), (xs[i], ys[j + 1], Z[j + 1][i + 1 - 1])]
            q[3] = (xs[i], ys[j + 1], Z[j + 1][i])
            # Grass right down to the water; the bed under the (opaque)
            # water is pebbly rock.
            if max(p[2] for p in q) < WATER - 0.05:
                bank.face(q, M["rock_wet"], up=True)
            else:
                turf.face(q, M["turf"], up=True)
    turf.build()
    bank.build()

    # The water: one surface along the stream, its painted streaks running
    # with the flow; the banks rise through it towards the edge.
    water = Part("site_water")
    # It stops a little before the bed comes up through it, so its ends are
    # the curved line where the rising bed meets it, not a straight cut.
    yv = np.arange(-7.6, 7.6 + 1e-6, 0.4)
    for a, b in zip(yv, yv[1:]):
        ca = 0.35 * math.sin(a * 0.45) + 0.2 * math.sin(a * 1.1 + 1.0)
        cb = 0.35 * math.sin(b * 0.45) + 0.2 * math.sin(b * 1.1 + 1.0)
        w = BANK[1]
        q = [(ca - w, a, WATER), (ca + w, a, WATER), (cb + w, b, WATER), (cb - w, b, WATER)]
        uv = [(0, a / 2.5), (2 * w / 2.5, a / 2.5), (2 * w / 2.5, b / 2.5), (0, b / 2.5)]
        water.face(q, M["stream"], uv, up=True)
    water.build()

    stones = Part("site_stones")
    # Pebbles and rounded stones in the bed, a few breaking the surface with
    # foam round them; boulders on the banks.
    for _ in range(70):
        y = rng.uniform(-STREAM_END[0], STREAM_END[0])
        x = 0.35 * math.sin(y * 0.45) + 0.2 * math.sin(y * 1.1 + 1.0) + rng.uniform(-1.2, 1.2)
        s = rng.uniform(0.08, 0.2)
        lump(stones, (x, y, ground(x, y) + s * 0.3), (s, s * 0.85, s * 0.5),
             rng.choice((M["stone_light"], M["rock_wet"])), rng, 8, 5, 0.2)
    for x, y, s in ((0.7, -2.4, 0.34), (-0.6, 2.8, 0.3), (0.2, 3.9, 0.26), (-0.9, -3.6, 0.28)):
        gz = ground(x, y)
        lump(stones, (x, y, gz + s * 0.6), (s * 1.3, s, s * 0.9), M["rock"], rng, 12, 7, 0.25)
        # Broken foam where the water parts round the stone and trails off
        # downstream (the stream flows towards -Y).
        for k in range(9):
            a = rng.uniform(0, 2 * math.pi)
            d = s * rng.uniform(1.0, 1.4)
            fx, fy = x + math.cos(a) * d, y + math.sin(a) * d - (0.25 if math.sin(a) < 0 else 0)
            fr = rng.uniform(0.05, 0.11)
            stones.ellipsoid((fx, fy, WATER + 0.01), (fr, fr * 1.6, 0.015), M["foam"], 8, 3)
    for x, y, s in ((-2.6, -1.9, 0.5), (2.9, 1.8, 0.45), (2.4, -2.8, 0.35), (-2.9, 2.6, 0.38)):
        lump(stones, (x, y, ground(x, y) + s * 0.4), (s * 1.2, s, s * 0.85), M["rock"], rng, 12, 7, 0.28)
    stones.build()

    reeds = Part("site_reeds")
    grass = [M["grass_a"], M["grass_b"]]
    for _ in range(26):
        y = rng.uniform(-STREAM_END[0], STREAM_END[0])
        side = rng.choice((-1, 1))
        x = 0.35 * math.sin(y * 0.45) + 0.2 * math.sin(y * 1.1 + 1.0) + side * rng.uniform(1.6, 2.3)
        if abs(y) < W / 2 + 0.4 and abs(x) < L:
            continue
        gz = ground(x, y)
        reeds.tuft((x, y, gz - 0.03), rng.uniform(0.5, 0.9), grass, rng, 9)
        if rng.random() < 0.5:
            # A bulrush: a thin stem and its brown head.
            reeds.cylinder((x, y, gz - 0.03), 0.008, 0.72, M["grass_b"], 5)
            reeds.cylinder((x, y, gz + 0.5), 0.022, 0.16, M["straw"], 6)
    for _ in range(260):
        x, y = rng.uniform(-8.5, 8.5), rng.uniform(-8.5, 8.5)
        if math.hypot(x, y) > 8.5 or channel(x, y) > 0.2 or (abs(y) < 1.3 and abs(x) < L + 2.2):
            continue
        reeds.tuft((x, y, ground(x, y) - 0.03), rng.uniform(0.2, 0.4), grass, rng, 6)
    reeds.build()

    # Earth paths running on from each end of the bridge.
    path = Part("site_paths")
    for sx in (-1, 1):
        prev = None
        for k in range(14):
            x = sx * (L + 0.2 + k * 0.2)
            w = 0.75 * (1.0 - max(0, k - 9) * 0.15)
            row = [(x, y, max(ground(x, y), -0.03) + 0.02) for y in (-w, -w / 2, 0, w / 2, w)]
            if prev:
                for j in range(4):
                    path.face([prev[j], prev[j + 1], row[j + 1], row[j]], M["earth"], up=True)
            prev = row
    path.build()


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    table = kit.load_table()
    kit.write_textures(table, os.path.join(out_dir, "textures"))
    kit.clear_scene()
    M = kit.materials(table, WEAR)
    build_body(M)
    build_ring(M)
    build_parapets(M)
    build_approach(M, random.Random(1))
    build_site(M, random.Random(2))
    out = os.path.join(out_dir, "bridge.glb")
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


main()
