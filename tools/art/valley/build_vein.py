"""The spirit stone vein at its three levels, built from the painted references.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_vein.py -- <art_dir> <out_dir>

Writes vein_1.glb, vein_2.glb and vein_3.glb. The references are
art_bases/map/vein_level1..3.jpeg: the same grey rocky hillside with turf
and shrubs on top, a tunnel cut into its foot and blue spirit crystals
glowing in the rock.
  1 - humble: a frame of rough logs, a pickaxe, a bucket, a pile of rock.
  2 - improved: a squared timber frame, a second smaller tunnel, rails
      with an ore cart, a tool rack, timber props.
  3 - prosperous: a small tiled roof over the main mouth with lanterns,
      two carts, a winch with a basket and a sorting table.
The hillside is the same at every level; only what stands before it grows.

Metres, Z up, the tunnel facing -Y (in Godot it faces +Z). Origin: the
foot of the cliff in front of the main tunnel, at ground level.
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
from kit_roof import GableRoof  # noqa: E402

WEAR = "_worn"
MAIN = (-0.8, 1.8, 2.1)       # tunnel x, width, height
SIDE = (3.4, 1.25, 1.65)      # the second tunnel (levels 2 and 3)


def ss(a, b, v):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def hill(x, y):
    """Height of the hillside: a rock face rising from y = 0 (sheer where
    the tunnels are cut, sloping and ragged elsewhere), turf on a rounded
    top that falls away at the sides and the back."""
    cut = max(1 - ss(w / 2 + 0.2, w / 2 + 1.3, abs(x - tx)) for tx, w, _ in (MAIN, SIDE))
    rag = noise.noise(Vector((x * 0.7, 5.0, 0.0)))
    a = -0.45 + 0.35 * cut + 0.25 * rag * (1 - cut)
    b = 1.1 - 0.9 * cut + 0.45 * rag * (1 - cut)
    front = ss(a, b, y)
    sides = 1 - ss(2.8, 7.0, abs(x) + 0.3 * max(y - 2.0, 0.0))
    back = 1 - ss(4.8, 7.9, y)
    top = 3.6 + 1.1 * ss(0.8, 4.0, y) + 0.5 * noise.noise(Vector((x * 0.3, y * 0.3, 1.7)))
    bumps = noise.noise(Vector((x * 0.55, y * 0.55, 0.3)))
    return max(top * front * sides * back + 0.4 * bumps * front * sides, 0.0)


def face_y(x, z):
    """Where the rock face reaches height z at x (to set things on it)."""
    for y in np.arange(-0.6, 4.0, 0.02):
        if hill(x, y) >= z:
            return float(y)
    return 4.0


def tunnels(level):
    return [MAIN, SIDE] if level >= 2 else [MAIN]


# --------------------------------------------------------------------------
# Hillside
# --------------------------------------------------------------------------

def build_hill(M, level, rng):
    part = Part("hill")
    xs = np.arange(-7.5, 7.5 + 1e-6, 0.2)
    ys = np.concatenate([np.arange(-0.6, 1.4, 0.08), np.arange(1.4, 8.3, 0.35)])
    Z = [[hill(x, y) for x in xs] for y in ys]
    holes = tunnels(level)
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            q = [(xs[i], ys[j], Z[j][i]), (xs[i + 1], ys[j], Z[j][i + 1]),
                 (xs[i + 1], ys[j + 1], Z[j + 1][i + 1]), (xs[i], ys[j + 1], Z[j + 1][i])]
            cx = sum(p[0] for p in q) / 4
            cy = sum(p[1] for p in q) / 4
            cz = sum(p[2] for p in q) / 4
            if any(abs(cx - tx) < w / 2 + 0.12 and cz < h + 0.12 and cy < 1.6 for tx, w, h in holes):
                continue
            n = kit.newell([Vector(p) for p in q])
            steep = abs(n.z) < 0.55 and cz > 0.25
            part.face(q, M["rock"] if steep else M["turf"], up=True)
    part.build()

    # Shrubs and tufts on top, boulders at the foot.
    deco = Part("hill_deco")
    for _ in range(8):
        x, y = rng.uniform(-4.5, 4.5), rng.uniform(1.4, 4.5)
        z = hill(x, y)
        for k in range(rng.randint(2, 4)):
            r = rng.uniform(0.3, 0.55)
            lump(deco, (x + rng.uniform(-0.5, 0.5), y + rng.uniform(-0.4, 0.4), z + r * 0.45),
                 (r, r, r * 0.8), rng.choice((M["bush"], M["bush_light"])), rng, 12, 8, 0.35)
    grass = [M["grass_a"], M["grass_b"]]
    for _ in range(70):
        x, y = rng.uniform(-6, 6), rng.uniform(1.1, 6.5)
        z = hill(x, y)
        if z > 0.3:
            deco.tuft((x, y, z - 0.03), rng.uniform(0.3, 0.55), grass, rng, 7)
    for _ in range(26):
        x = rng.uniform(-6.5, 6.5)
        if any(abs(x - tx) < w / 2 + 0.6 for tx, w, _ in holes):
            continue
        deco.tuft((x, rng.uniform(-0.9, -0.3), 0.0), rng.uniform(0.25, 0.45), grass, rng, 6)
    for x, y, r in ((-4.6, -0.7, 0.75), (-3.9, -1.2, 0.45), (5.4, -0.5, 0.65), (-6.0, -0.2, 0.55)):
        lump(deco, (x, y, r * 0.35), (r, r * 0.8, r * 0.7), M["rock"], rng)
    deco.build()


def lump(part, c, r, mat, rng, segs=10, rings=7, rough=0.22):
    """A rough rock: an ellipsoid pushed in and out by noise."""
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


def crystal(part, base, length, radius, rot, mat):
    """A six-sided spirit crystal with a pointed tip."""
    part.cylinder(base, radius, length * 0.75, mat, 6, rot=rot)
    from mathutils import Matrix
    tip = Vector(base) + (kit._euler(rot).to_matrix() @ Vector((0, 0, length * 0.75)))
    part.cylinder(tip, radius, length * 0.25, mat, 6, r_top=0.0, rot=rot)


def crystal_heap(part, M, cx, cy, z, n, spread, rng, size=1.0):
    """Loose spirit stones: small pointed crystals lying every which way."""
    for _ in range(n):
        rot = (rng.uniform(30, 150), rng.uniform(-60, 60), rng.uniform(0, 360))
        crystal(part, (cx + rng.uniform(-spread[0], spread[0]), cy + rng.uniform(-spread[1], spread[1]),
                       z + rng.uniform(-0.03, 0.05)),
                rng.uniform(0.16, 0.28) * size, rng.uniform(0.04, 0.065) * size, rot, M["crystal"])


def build_crystals(M, level, rng):
    part = Part("crystals")
    spots = [(0.9, 1.4)]
    if level >= 2:
        spots += [(-3.0, 1.9), (2.1, 2.3), (4.6, 1.2), (-2.4, 0.8)]
    if level >= 3:
        spots += [(-4.3, 2.4), (5.2, 2.6), (1.0, 2.9)]
    for x, z in spots:
        y = face_y(x, z)
        for k in range(rng.randint(3, 5)):
            rot = (rng.uniform(25, 60), rng.uniform(-30, 30), 0)
            crystal(part, (x + rng.uniform(-0.18, 0.18), y + 0.05, z + rng.uniform(-0.15, 0.15)),
                    rng.uniform(0.25, 0.5), rng.uniform(0.05, 0.09), rot, M["crystal"])
    part.build()


# --------------------------------------------------------------------------
# Tunnel mouths
# --------------------------------------------------------------------------

def inner_box(part, lo, hi, wall, floor):
    """A box seen from inside, open at the front (y = lo.y)."""
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    c = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
         (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    for f in [(4, 5, 6, 7), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]:
        part.face(list(reversed([c[i] for i in f])), wall)
    # Earth just inside the mouth, then the floor fades into the dark.
    ym = y0 + 0.6
    part.face([(x0, y0, z0 + 0.01), (x1, y0, z0 + 0.01), (x1, ym, z0 + 0.01), (x0, ym, z0 + 0.01)], floor, up=True)
    part.face([(x0, ym, z0 + 0.01), (x1, ym, z0 + 0.01), (x1, y1, z0 + 0.01), (x0, y1, z0 + 0.01)], wall, up=True)


def log_frame(part, M, tx, w, h, y):
    """Level 1: two rough log posts, a log lintel lashed with rope."""
    W = M["timber"]
    for sx in (-1, 1):
        part.cylinder((tx + sx * (w / 2 + 0.08), y, 0), 0.13, h + 0.2, W, 10, r_top=0.11,
                      rot=(0, sx * 3, 0))
        part.cylinder((tx + sx * (w / 2 + 0.08), y, h + 0.12), 0.15, 0.14, M["cord"], 10)
        part.box_at((tx + sx * (w / 2 - 0.22), y, h - 0.28), (0.09, 0.09, 0.65), W, rot=(0, -sx * 45, 0))
    part.cylinder((tx - w / 2 - 0.55, y, h + 0.2), 0.14, w + 1.1, W, 10, rot=(0, 90, 0))


def square_frame(part, M, tx, w, h, y, braces=True, size=0.24):
    W, D = M["timber"], M["timber_dark"]
    for sx in (-1, 1):
        part.box_at((tx + sx * (w / 2 + size / 2), y, (h + 0.1) / 2), (size, size, h + 0.1), W)
        if braces:
            part.box_at((tx + sx * (w / 2 - 0.2), y, h - 0.22), (0.1, 0.12, 0.62), D, rot=(0, -sx * 45, 0))
    part.box_at((tx, y, h + 0.24), (w + 0.9, size + 0.04, 0.3), W)


def build_mouths(M, level):
    part = Part("mouths")
    for k, (tx, w, h) in enumerate(tunnels(level)):
        inner_box(part, (tx - w / 2 - 0.25, 0.08, 0.0), (tx + w / 2 + 0.25, 4.2, h + 0.45),
                  M["tunnel"], M["earth"])
        if level == 1:
            log_frame(part, M, tx, w, h, -0.15)
            square_frame(part, M, tx, w * 0.9, h * 0.92, 1.1, braces=False, size=0.16)
        else:
            square_frame(part, M, tx, w, h, -0.15, braces=True)
            for d in (0.9, 1.9):
                square_frame(part, M, tx, w * 0.95, h * 0.95, d, braces=False, size=0.18)
    part.build()


# --------------------------------------------------------------------------
# What stands before the mouths
# --------------------------------------------------------------------------

def build_ground(M, rng):
    part = Part("ground")
    ring = []
    for k in range(30):
        a = 2 * math.pi * k / 30
        r = rng.uniform(0.88, 1.05)
        ring.append((0.6 + math.cos(a) * 5.6 * r, -2.4 + math.sin(a) * 2.6 * r, 0.015))
    part.face(ring, M["earth"], up=True)
    part.build()


def rock_pile(part, M, cx, cy, n, rng, spread=0.7):
    for _ in range(n):
        r = rng.uniform(0.1, 0.28)
        lump(part, (cx + rng.gauss(0, spread * 0.5), cy + rng.gauss(0, spread * 0.35), r * 0.4),
             (r, r * 0.85, r * 0.7), M["rock"], rng, 8, 5, 0.3)


def bucket(part, M, x, y):
    part.cylinder((x, y, 0), 0.19, 0.36, M["timber"], 14, r_top=0.23)
    part.cylinder((x, y, 0.34), 0.2, 0.01, M["tunnel"], 14)
    for z, r in ((0.06, 0.2), (0.28, 0.225)):
        part.cylinder((x, y, z), r + 0.01, 0.04, M["iron"], 14, caps=False)


def pickaxe(part, M, base, lean=(-18, 0, 0)):
    m = kit._euler(lean).to_matrix()
    part.cylinder(base, 0.028, 0.95, M["timber"], 8, rot=lean)
    head = Vector(base) + m @ Vector((0, 0, 0.9))
    part.box_at(head, (0.55, 0.05, 0.06), M["iron"], rot=lean)
    for s in (-1, 1):
        part.cylinder(head + m @ Vector((s * 0.27, 0, 0)), 0.03, 0.12, M["iron"], 6, r_top=0.0,
                      rot=(lean[0], s * 90 + 20 * s, 0))


def shovel(part, M, base, lean=(-14, 0, 0)):
    m = kit._euler(lean).to_matrix()
    part.cylinder(base, 0.025, 1.0, M["timber"], 8, rot=lean)
    part.box_at(Vector(base) + m @ Vector((0, 0, -0.05)), (0.24, 0.03, 0.3), M["iron"], rot=lean)


def rails(part, M, tx, y0, y1):
    for s in (-1, 1):
        part.box((tx + s * 0.34 - 0.03, y1, 0.08), (tx + s * 0.34 + 0.03, y0, 0.14), M["iron"])
    y = y1 + 0.2
    while y < y0:
        part.box((tx - 0.52, y - 0.08, 0.0), (tx + 0.52, y + 0.08, 0.08), M["timber_dark"])
        y += 0.55


def cart(part, M, tx, y, rng):
    P, I = M["planks"], M["iron"]
    z0 = 0.3
    part.box((tx - 0.42, y - 0.55, z0), (tx + 0.42, y + 0.55, z0 + 0.06), P)
    for s in (-1, 1):
        part.box((tx + s * 0.42 - 0.03, y - 0.55, z0), (tx + s * 0.42 + 0.03, y + 0.55, z0 + 0.5), P)
        part.box((tx - 0.42, y + s * 0.55 - 0.03, z0), (tx + 0.42, y + s * 0.55 + 0.03, z0 + 0.5), P)
        for t in (-1, 1):
            part.box_at((tx + s * 0.43, y + t * 0.56, z0 + 0.25), (0.06, 0.06, 0.52), I)
            part.cylinder((tx + s * 0.38, y + t * 0.36, 0.17), 0.16, 0.06, I, 12, rot=(0, 90, 0))
    for s in (-1, 1):
        part.box((tx - 0.45, y + s * 0.57 - 0.02, z0 + 0.42), (tx + 0.45, y + s * 0.57 + 0.02, z0 + 0.5), I)
    part.box((tx - 0.38, y - 0.5, z0 + 0.36), (tx + 0.38, y + 0.5, z0 + 0.42), M["rock"])
    crystal_heap(part, M, tx, y, z0 + 0.45, 22, (0.3, 0.42), rng, 1.2)


def timber_stack(part, M, cx, cy, rows=(3, 2, 1)):
    for k, n in enumerate(rows):
        for i in range(n):
            x = cx + (i - (n - 1) / 2) * 0.22
            part.box_at((x, cy, 0.1 + k * 0.19), (0.18, 1.3, 0.18), M["timber"])


def hanging_lantern(part, M, x, y, z):
    part.box((x - 0.01, y - 0.01, z), (x + 0.01, y + 0.01, z + 0.25), M["cord"])
    part.cylinder((x, y, z - 0.03), 0.09, 0.04, M["timber_dark"], 10)
    part.ellipsoid((x, y, z - 0.25), (0.15, 0.15, 0.22), M["paper"], 12, 7)
    part.cylinder((x, y, z - 0.5), 0.08, 0.04, M["timber_dark"], 10)


def build_props(M, level, rng):
    part = Part("props")
    tx, w, h = MAIN
    if level == 1:
        pickaxe(part, M, (tx + w / 2 + 0.4, -0.75, 0.0))
        bucket(part, M, 2.6, -2.2)
        rock_pile(part, M, 1.9, -1.0, 16, rng)
        # A small iron lantern hanging from the post.
        x = tx + w / 2 + 0.26
        part.box((x - 0.02, -0.22, h - 0.15), (x + 0.12, -0.18, h - 0.11), M["iron"])
        part.box((x + 0.06, -0.28, h - 0.55), (x + 0.2, -0.14, h - 0.32), M["paper"])
        part.box((x + 0.05, -0.29, h - 0.32), (x + 0.21, -0.13, h - 0.28), M["iron"])
    else:
        rails(part, M, tx, 1.6, -5.2)
        cart(part, M, tx, -1.9, rng)
        bucket(part, M, tx - 1.45, -1.3)
        rock_pile(part, M, 2.2, -1.6, 24, rng, 1.0)
        timber_stack(part, M, 4.6, -1.6)
        timber_stack(part, M, 1.6, -3.2, (2, 1))
        # Tool rack: two posts, a bar, a pickaxe and a shovel.
        rx, ry = 1.0, -0.9
        for s in (-1, 1):
            part.box_at((rx + s * 0.45, ry, 0.45), (0.08, 0.08, 0.9), M["timber_dark"], rot=(-10, 0, 0))
        part.box_at((rx, ry + 0.08, 0.82), (1.05, 0.07, 0.07), M["timber"])
        pickaxe(part, M, (rx - 0.2, ry - 0.2, 0.0), (-10, 0, 0))
        shovel(part, M, (rx + 0.2, ry - 0.2, 0.0), (-10, 0, 0))
    if level == 3:
        cart(part, M, tx, -3.4, rng)
        # Winch with a rope and a basket.
        wx, wy = -3.9, -1.9
        for s in (-1, 1):
            for t in (-1, 1):
                part.box_at((wx + s * 0.55, wy + t * 0.22, 0.5), (0.1, 0.1, 1.05), M["timber_dark"],
                            rot=(t * 14, 0, 0))
        part.cylinder((wx - 0.62, wy, 0.95), 0.16, 1.24, M["timber"], 12, rot=(0, 90, 0))
        part.cylinder((wx - 0.3, wy, 0.95), 0.2, 0.6, M["cord"], 12, rot=(0, 90, 0))
        part.box_at((wx - 0.78, wy - 0.15, 0.8), (0.06, 0.06, 0.35), M["iron"])
        part.box((wx - 0.01, wy - 0.21, 0.45), (wx + 0.01, wy - 0.19, 0.95), M["cord"])
        part.cylinder((wx, wy - 0.2, 0.18), 0.2, 0.27, M["straw"], 12, r_top=0.24)
        # Sorting table with bowls of sorted stones, baskets below.
        sx_, sy_ = -2.4, -3.3
        part.box_at((sx_, sy_, 0.72), (1.5, 0.7, 0.07), M["timber"])
        for a in (-1, 1):
            for b in (-1, 1):
                part.box_at((sx_ + a * 0.65, sy_ + b * 0.28, 0.35), (0.08, 0.08, 0.7), M["timber_dark"])
        for k in range(5):
            bx = sx_ - 0.55 + k * 0.28
            by = sy_ + (0.12 if k % 2 else -0.12)
            part.cylinder((bx, by, 0.755), 0.12, 0.07, M["straw"], 10, r_top=0.14)
            crystal_heap(part, M, bx, by, 0.8, 4, (0.05, 0.05), rng, 0.6)
        for bx, by in ((-1.4, -3.9), (-3.4, -3.7)):
            part.cylinder((bx, by, 0), 0.24, 0.3, M["straw"], 12, r_top=0.3)
            part.cylinder((bx, by, 0.27), 0.27, 0.02, M["rock"], 12)
            crystal_heap(part, M, bx, by, 0.3, 8, (0.13, 0.13), rng, 0.8)
    part.build()


def build_shelter(M):
    """Level 3: a small tiled roof on four posts over the main mouth."""
    tx, w, h = MAIN
    yc = -1.35
    roof = GableRoof(1.75, 1.55, 2.95, 1.0, sag=0.25, lift=0.35)
    roofs = Part("shelter_roof").place(tx, yc, 0, 90)
    roof.surface(roofs, M["roof_tiles"])
    kit.solidify(roofs.build(), 0.14, M["soffit"])
    ridges = Part("shelter_ridges").place(tx, yc, 0, 90)
    roof.ridges(ridges, M, barge=0.2)
    roof.eave_details(ridges, M)
    ridges.build()
    part = Part("shelter")
    W, D = M["timber"], M["timber_dark"]
    for sx in (-1, 1):
        for y in (-2.55, -0.35):
            part.cylinder((tx + sx * 1.15, y, 0), 0.2, 0.18, M["stone_light"], 10, r_top=0.16)
            part.box_at((tx + sx * 1.15, y, 1.55), (0.2, 0.2, 2.8), W)
        part.box_at((tx + sx * 1.15, -1.45, 2.85), (0.2, 2.6, 0.22), D)
    for y in (-2.55, -0.35):
        part.box_at((tx, y, 2.85), (2.7, 0.22, 0.22), D)
    for sx in (-1, 1):
        hanging_lantern(part, M, tx + sx * 0.75, -2.6, 2.72)
    part.build()


def build(level, out):
    kit.clear_scene()
    M = kit.materials(kit.load_table(), WEAR)
    M["wood"], M["wood_dark"] = M["timber"], M["timber_dark"]
    build_hill(M, level, random.Random(1))
    build_crystals(M, level, random.Random(2))
    build_mouths(M, level)
    build_ground(M, random.Random(4))
    build_props(M, level, random.Random(10 + level))
    if level == 3:
        build_shelter(M)
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    for level in (1, 2, 3):
        build(level, os.path.join(out_dir, "vein_%d.glb" % level))


main()
