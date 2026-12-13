"""The Hall of Lamps, repaired and damaged, built from the painted references.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_hall.py -- <art_dir> <out_dir>

Writes hall_repaired.glb and hall_damaged.glb. The references are
art_bases/map/house_main_hall.jpeg and house_main_hall_damaged.jpeg: a
single-eave hip-and-gable roof (hip below, small gable on top) with
upturned corners and bracket sets under the eaves, a front porch on free
columns, lattice doors and windows, a stone platform with a balustrade and
steps flanked by sloped cheek walls, two lanterns and a plaque.

Metres, Z up, the front facing -Y (in Godot it faces +Z). Origin: the
middle of the platform at ground level.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import kit  # noqa: E402
from kit import Mat, Part  # noqa: E402
from kit_roof import HipGableRoof  # noqa: E402

# --- Plan -------------------------------------------------------------------
COL_X = (-4.5, -1.5, 1.5, 4.5)
Y_BACK, Y_WALL, Y_PORCH = 3.0, -3.0, -4.8
FLOOR = 1.0       # top of the platform
COL_TOP = 4.6     # top of the columns
COL_R = 0.18
PLAT = (-6.1, 6.1, -6.3, 4.4)   # x0, x1, y0, y1 of the platform
STEP_HALF = 1.5
STEPS = 5
TREAD = 0.35

# --- Roof -------------------------------------------------------------------
YC = (Y_BACK + Y_PORCH) / 2     # the ridge line
XE, YE = 5.8, 5.2               # half size at the eaves
Z0, HR, SAG = 5.3, 3.3, 0.35    # eave height, ridge above it, concave slopes
XG, YB = 3.3, 2.35              # gable plane, depth where the gable ends
VERGE = 0.3                     # the gable part overhangs the gable this much
LIFT = 0.55                     # upturned corners


def make_roof(damaged):
    return HipGableRoof(XE, YE, Z0, HR, XG, YB, SAG, VERGE, LIFT, origin=(0.0, YC),
                        droop=-0.6 if damaged else 1.0)


_REF = make_roof(False)
K, ZB, ZR = _REF.k, _REF.zb, _REF.zr
zf, verge = _REF.zf, _REF.verge


# --------------------------------------------------------------------------
# Materials
# --------------------------------------------------------------------------

# --------------------------------------------------------------------------
# Parts
# --------------------------------------------------------------------------

def build_roof(M, roof):
    part = Part("roof")
    roof.surface(part, M["roof_tiles"])
    return kit.solidify(part.build(), 0.2, M["soffit"])


def build_ridges(M, roof):
    part = Part("ridges")
    roof.ridges(part, M)
    part.build()


def build_gables(M, roof):
    part = Part("gables")
    roof.gables(part, M, emblem_h=1.3)
    part.build()


def columns():
    pos = [(x, y) for x in COL_X for y in (Y_BACK, Y_WALL, Y_PORCH)]
    return pos + [(-4.5, 0.0), (4.5, 0.0)]


def build_columns(M):
    part = Part("columns")
    for x, y in columns():
        part.cylinder((x, y, FLOOR), 0.32, 0.07, M["stone_light"], 16)
        part.cylinder((x, y, FLOOR + 0.07), 0.27, 0.11, M["stone_light"], 16, r_top=0.22)
        part.cylinder((x, y, FLOOR + 0.18), COL_R, COL_TOP - FLOOR - 0.18, M["wood"], 16,
                      r_top=COL_R * 0.92)
    part.build()


def beam_x(part, x0, x1, y, z0, z1, mat, w=0.3):
    part.box((x0, y - w / 2, z0), (x1, y + w / 2, z1), mat)


def beam_y(part, y0, y1, x, z0, z1, mat, w=0.3):
    part.box((x - w / 2, y0, z0), (x + w / 2, y1, z1), mat)


def build_frame(M):
    part = Part("beams")
    W = M["wood"]
    lz = (COL_TOP - 0.35, COL_TOP)
    for y in (Y_BACK, Y_WALL, Y_PORCH):
        beam_x(part, -4.65, 4.65, y, *lz, W)
    for x in (-4.5, 4.5):
        beam_y(part, Y_PORCH - 0.15, Y_BACK + 0.15, x, *lz, W)
    for x in (-1.5, 1.5):
        beam_y(part, Y_PORCH, Y_WALL, x, *lz, W, 0.24)
    # Sills and the band across the walls.
    beam_x(part, -4.5, 4.5, Y_BACK, FLOOR, FLOOR + 0.15, W)
    for sx in (-1, 1):
        beam_y(part, Y_WALL, Y_BACK, sx * 4.5, FLOOR, FLOOR + 0.15, W)
        beam_y(part, Y_WALL, Y_BACK, sx * 4.5, 3.5, 3.68, W, 0.28)
        beam_x(part, *sorted((sx * 1.5, sx * 4.5)), Y_WALL, FLOOR, FLOOR + 0.15, W)
    beam_x(part, -4.5, 4.5, Y_BACK, 3.5, 3.68, W, 0.28)
    beam_x(part, -4.5, 4.5, Y_WALL, 3.5, 3.68, W, 0.28)
    # Door posts and threshold, window sills and posts.
    for sx in (-1, 1):
        xa, xb = sorted((sx * 1.25, sx * 1.5))
        part.box((xa, Y_WALL - 0.15, FLOOR), (xb, Y_WALL + 0.15, 3.5), W)
        x_in, x_out = sorted((sx * 1.68, sx * 4.32))
        part.box((x_in, Y_WALL - 0.16, 2.0), (x_out, Y_WALL + 0.16, 2.1), W)
        for xp in (sx * 1.68, sx * 4.32):
            part.box((xp - 0.07, Y_WALL - 0.14, 2.1), (xp + 0.07, Y_WALL + 0.14, 3.5), W)
    part.box((-1.25, Y_WALL - 0.15, FLOOR), (1.25, Y_WALL + 0.15, FLOOR + 0.12), W)
    # Eave purlin resting on the brackets.
    pz = (COL_TOP + 0.76, COL_TOP + 1.15)
    beam_x(part, -4.9, 4.9, Y_PORCH, *pz, M["wood_dark"], 0.32)
    beam_x(part, -4.9, 4.9, Y_BACK, *pz, M["wood_dark"], 0.32)
    for x in (-4.5, 4.5):
        beam_y(part, Y_PORCH - 0.3, Y_BACK + 0.3, x, *pz, M["wood_dark"], 0.32)
    part.build()


def bracket(part, x, y, axes, mat):
    """Bracket set (dougong) on a column top; axes: 'x', 'y' or both."""
    z = COL_TOP
    part.box_at((x, y, z + 0.09), (0.38, 0.38, 0.18), mat)
    for ax in axes:
        size = lambda along, across, h: (along, across, h) if ax == "x" else (across, along, h)
        off = lambda a: (x + a, y) if ax == "x" else (x, y + a)
        part.box_at((x, y, z + 0.26), size(0.95, 0.17, 0.16), mat)
        for a in (-0.38, 0.0, 0.38):
            part.box_at((*off(a), z + 0.41), size(0.2, 0.22, 0.14), mat)
        part.box_at((x, y, z + 0.56), size(1.45, 0.17, 0.16), mat)
        for a in (-0.62, 0.0, 0.62):
            part.box_at((*off(a), z + 0.69), size(0.2, 0.24, 0.14), mat)


def build_brackets(M):
    part = Part("brackets")
    mat = M["wood_dark"]
    ring = set()
    for x in COL_X:
        ring.add((x, Y_PORCH))
        ring.add((x, Y_BACK))
    for x in (-4.5, 4.5):
        for y in (Y_PORCH, Y_WALL, 0.0, Y_BACK):
            ring.add((x, y))
    for x in (-3.0, 0.0, 3.0):
        ring.add((x, Y_PORCH))
        ring.add((x, Y_BACK))
    for x in (-4.5, 4.5):
        for y in (-3.9, -1.5, 1.5):
            ring.add((x, y))
    for x, y in sorted(ring):
        on_side = abs(x) == 4.5
        on_end = y in (Y_PORCH, Y_BACK)
        axes = ("x", "y") if (on_side and on_end) else (("y",) if on_side else ("x",))
        bracket(part, x, y, axes, mat)
    part.build()


def build_walls(M):
    part = Part("walls")
    P = M["plaster"]
    part.box((-4.5, Y_BACK - 0.12, FLOOR + 0.15), (4.5, Y_BACK + 0.12, COL_TOP - 0.35), P)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 4.38, sx * 4.62))
        part.box((x0, Y_WALL, FLOOR + 0.15), (x1, Y_BACK, COL_TOP - 0.35), P)
        xa, xb = sorted((sx * 1.5, sx * 4.5))
        part.box((xa, Y_WALL - 0.12, FLOOR + 0.15), (xb, Y_WALL + 0.12, 2.0), P)
    part.box((-4.5, Y_WALL - 0.12, 3.68), (4.5, Y_WALL + 0.12, COL_TOP - 0.35), P)
    # Lattice doors and windows, set back in the wall.
    y = Y_WALL - 0.02
    quad = lambda x0, x1, z0, z1: [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]
    uv = [(0, 0), (1, 0), (1, 1), (0, 1)]
    part.face(quad(-1.25, 1.25, FLOOR + 0.12, 3.5), M["door"], uv)
    # The windows show the lattice part of the same door painting.
    u0, u1, v0, v1 = 75 / 1024, 950 / 1024, 1 - 600 / 1024, 1 - 75 / 1024
    uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    for x0, x1 in ((-4.25, -1.75), (1.75, 4.25)):
        part.face(quad(x0, x1, 2.1, 3.5), M["window"], uv)
    part.build()


def build_base(M):
    part = Part("base")
    x0, x1, y0, y1 = PLAT
    S = M["cut_stone"]
    part.box((x0 - 0.15, y0 - 0.15, -0.4), (x1 + 0.15, y1 + 0.15, 0.12), S)
    part.box((x0, y0, 0.12), (x1, y1, FLOOR - 0.1), S)
    part.box((x0 - 0.07, y0 - 0.07, FLOOR - 0.1), (x1 + 0.07, y1 + 0.07, FLOOR), M["stone_light"])
    t = M["paving"].tile
    top = [(x0 - 0.07, y0 - 0.07), (x1 + 0.07, y0 - 0.07), (x1 + 0.07, y1 + 0.07), (x0 - 0.07, y1 + 0.07)]
    part.face([(x, y, FLOOR + 0.003) for x, y in top], M["paving"], [(x / t, y / t) for x, y in top])
    h = FLOOR / STEPS
    for i in range(STEPS):
        ya = y0 - (STEPS - i) * TREAD
        part.box((-STEP_HALF, ya, -0.3), (STEP_HALF, y0, (i + 1) * h), S)
    yf = y0 - STEPS * TREAD
    for sx in (-1, 1):
        xa, xb = sorted((sx * STEP_HALF, sx * (STEP_HALF + 0.45)))
        part.hexa([(xa, yf - 0.05, -0.3), (xb, yf - 0.05, -0.3), (xb, y0, -0.3), (xa, y0, -0.3),
                   (xa, yf - 0.05, 0.28), (xb, yf - 0.05, 0.28), (xb, y0, FLOOR + 0.12),
                   (xa, y0, FLOOR + 0.12)], M["stone_light"])
    part.build()


def rail_posts():
    """Posts of the balustrade, side by side, as (side name, list of (x, y))."""
    x0, x1, y0, y1 = PLAT
    xi, yi0, yi1 = x1 - 0.22, y0 + 0.22, y1 - 0.22
    sides = []
    left = [(-xi + k * (xi - STEP_HALF - 0.25) / 4, yi0) for k in range(5)]
    sides.append(("front_left", left))
    sides.append(("front_right", [(-x, y) for x, y in reversed(left)]))
    sides.append(("right", [(xi, yi0 + k * (yi1 - yi0) / 9) for k in range(10)]))
    sides.append(("left", [(-xi, yi0 + k * (yi1 - yi0) / 9) for k in range(10)]))
    sides.append(("back", [(-xi + k * 2 * xi / 10, yi1) for k in range(11)]))
    return sides


def build_rails(M, damaged, rng):
    part = Part("rails")
    S = M["stone_light"]
    z = FLOOR
    broken = {("front_right", 2), ("front_right", 3)} if damaged else set()
    for side, posts in rail_posts():
        for k, (x, y) in enumerate(posts):
            if (side, k) in broken:
                part.box_at((x, y, z + 0.15), (0.17, 0.17, 0.3), S, (0, 0, 8))
                part.box_at((x + rng.uniform(-0.5, 0.5), y + 0.55, z + 0.09),
                            (0.17, 0.17, 0.62), S, (88, 0, rng.uniform(0, 180)))
                continue
            part.box_at((x, y, z + 0.42), (0.17, 0.17, 0.84), S)
            part.box_at((x, y, z + 0.88), (0.24, 0.24, 0.08), S)
            part.ellipsoid((x, y, z + 1.0), (0.08, 0.08, 0.11), S, 10, 6)
        for k in range(len(posts) - 1):
            if (side, k) in broken or (side, k + 1) in broken:
                continue
            (xa, ya), (xb, yb) = posts[k], posts[k + 1]
            cx, cy = (xa + xb) / 2, (ya + yb) / 2
            length = math.hypot(xb - xa, yb - ya)
            rot = (0, 0, math.degrees(math.atan2(yb - ya, xb - xa)))
            part.box_at((cx, cy, z + 0.7), (length, 0.1, 0.1), S, rot)
            part.box_at((cx, cy, z + 0.12), (length, 0.12, 0.1), S, rot)
            part.box_at((cx, cy, z + 0.4), (length, 0.05, 0.42), S, rot)
    part.build()


def build_eaves(M, roof, damaged, rng):
    part = Part("eaves")
    roof.eave_details(part, M, rng if damaged else None, 0.14)
    part.build()


def build_details(M, damaged):
    part = Part("details")
    # Plaque over the doors: dark lacquer in a gold frame.
    rot = (10, 7, 0) if damaged else (10, 0, 0)
    part.box_at((0, Y_WALL - 0.2, 3.98), (1.66, 0.06, 0.62), M["gold"], rot)
    part.box_at((0, Y_WALL - 0.24, 3.98), (1.46, 0.06, 0.46), M["lacquer"], rot)
    # Two hanging lanterns in the porch.
    for i, x in enumerate((-1.0, 1.0)):
        y = (Y_WALL + Y_PORCH) / 2
        part.box((x - 0.015, y - 0.015, 3.82), (x + 0.015, y + 0.015, COL_TOP - 0.35), M["cord"])
        part.cylinder((x, y, 3.72), 0.11, 0.1, M["wood_dark"], 12)
        part.ellipsoid((x, y, 3.45), (0.22, 0.22, 0.3), M["paper"])
        part.cylinder((x, y, 3.12), 0.1, 0.08, M["wood_dark"], 12)
        part.box((x - 0.03, y - 0.03, 2.9), (x + 0.03, y + 0.03, 3.12), M["tassel"])
    part.build()


def build_damage(M, roof, rng):
    """Missing tiles, slipped tiles, weeds, dead leaves and fallen planks."""
    part = Part("damage")
    holes = [(-2.4, -1.7, 0.75, 0.5), (1.1, -3.4, 0.6, 0.42), (2.7, -1.2, 0.7, 0.45),
             (-0.6, -4.3, 0.5, 0.35), (-5.0, 0.6, 0.5, 0.6), (2.0, 2.8, 0.7, 0.5)]
    for cx, cy, rx, ry in holes:
        rs = [rng.uniform(0.65, 1.15) for _ in range(14)]
        ring = [roof.on(cx + rx * r * math.cos(a), cy + ry * r * math.sin(a), 0.03)
                for r, a in zip(rs, (2 * math.pi * k / 14 for k in range(14)))]
        centre = roof.on(cx, cy, 0.03)
        for k in range(14):
            part.face([centre, ring[k], ring[(k + 1) % 14]], M["roof_hole"], up=True)
        for _ in range(2):
            a = rng.uniform(0, 2 * math.pi)
            p = roof.on(cx + rx * 1.2 * math.cos(a), cy + ry * 1.2 * math.sin(a), 0.05)
            part.box_at(p, (0.3, 0.22, 0.05), M["roof_tiles"], (rng.uniform(-25, 25), 0, rng.uniform(0, 180)))
    # Slipped tiles and planks on the porch, the steps and the ground.
    x0, x1, y0, y1 = PLAT
    for _ in range(9):
        p = (rng.uniform(-4.0, 4.0), rng.uniform(Y_PORCH - 1.2, Y_WALL - 0.3), FLOOR + 0.03)
        part.box_at(p, (0.3, 0.22, 0.05), M["roof_tiles"], (0, 0, rng.uniform(0, 180)))
    for _ in range(6):
        p = (rng.uniform(x0 - 0.8, x1 + 0.8), y0 - rng.uniform(0.6, 2.5), 0.03)
        part.box_at(p, (0.3, 0.22, 0.05), M["roof_tiles"], (0, 0, rng.uniform(0, 180)))
    part.box_at((-2.9, Y_PORCH + 0.6, FLOOR + 0.04), (1.7, 0.2, 0.06), M["wood"], (0, 0, 24))
    part.box_at((3.1, Y_WALL - 0.7, FLOOR + 0.09), (1.4, 0.18, 0.06), M["wood"], (0, 12, -38))
    # Weeds: round the foot of the platform, in its joints, on the steps and the roof.
    grass = [M["grass_a"], M["grass_b"]]
    for _ in range(34):
        side = rng.randrange(4)
        if side == 0:
            p = (rng.uniform(x0, x1), y0 - 0.2, 0.0)
        elif side == 1:
            p = (rng.uniform(x0, x1), y1 + 0.2, 0.0)
        else:
            p = ((x0 - 0.2) if side == 2 else (x1 + 0.2), rng.uniform(y0, y1), 0.0)
        if abs(p[0]) < STEP_HALF + 0.5 and side == 0:
            continue
        part.tuft(p, rng.uniform(0.35, 0.6), grass, rng)
    for _ in range(10):
        p = (rng.uniform(x0 + 0.2, x1 - 0.2), rng.choice((y0 + 0.35, y1 - 0.35)), FLOOR)
        part.tuft(p, rng.uniform(0.2, 0.35), grass, rng, 5)
    for i in range(STEPS):
        if rng.random() < 0.7:
            y = y0 - (STEPS - i) * TREAD + 0.08
            part.tuft((rng.choice((-1, 1)) * rng.uniform(0.9, 1.4), y, (i + 1) * FLOOR / STEPS), 0.25, grass, rng, 5)
    for sx in (-1, 1):
        for d in (0.6, 1.7):
            part.tuft(roof.at(sx * (XG + verge(d)), -d, zf(d) + 0.2), 0.4, grass, rng, 6)
        part.tuft(Vector((sx * rng.uniform(0.5, 2.5), YC, ZR + 0.38)), 0.45, grass, rng, 6)
        for i in (5, 11):
            d = YB + (YE - YB) * i / 16
            part.tuft(roof.at(sx * (XG + (d - YB) / K), -d, zf(d) + 0.2), 0.35, grass, rng, 5)
    # Dead leaves on the steps and the porch.
    leaves = [M["leaf_a"], M["leaf_b"]]
    for _ in range(40):
        if rng.random() < 0.5:
            i = rng.randrange(STEPS)
            c = Vector((rng.uniform(-1.4, 1.4), y0 - (STEPS - i) * TREAD + rng.uniform(0.05, 0.3),
                        (i + 1) * FLOOR / STEPS + 0.006))
        else:
            c = Vector((rng.uniform(-4, 4), rng.uniform(Y_PORCH - 1.3, Y_WALL - 0.2), FLOOR + 0.006))
        a = rng.uniform(0, math.pi)
        d1 = Vector((math.cos(a), math.sin(a), 0)) * 0.08
        d2 = Vector((-math.sin(a), math.cos(a), 0)) * 0.05
        part.face([c - d1, c - d2, c + d1, c + d2], rng.choice(leaves), up=True)
    part.build()


def build(damaged, out):
    kit.clear_scene()
    M = kit.materials(kit.load_table(), "_old" if damaged else "")
    roof = make_roof(damaged)
    rng = random.Random(7)
    build_roof(M, roof)
    build_ridges(M, roof)
    build_gables(M, roof)
    build_columns(M)
    build_frame(M)
    build_brackets(M)
    build_walls(M)
    build_base(M)
    build_rails(M, damaged, rng)
    build_eaves(M, roof, damaged, rng)
    build_details(M, damaged)
    if damaged:
        build_damage(M, roof, rng)
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    build(False, os.path.join(out_dir, "hall_repaired.glb"))
    build(True, os.path.join(out_dir, "hall_damaged.glb"))


main()
