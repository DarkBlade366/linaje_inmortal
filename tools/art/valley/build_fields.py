"""The herb fields (terraces) at their three levels, built from the painted references.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_fields.py -- <art_dir> <out_dir> [levels]

Writes fields_1.glb, fields_2.glb and fields_3.glb. The references are
art_bases/map/fields_level1..3.jpeg: beds of tilled soil held by dry stone
walls of river stones, stepping up a grassy slope as the fields grow.
  1 - humble: one low bed on flat ground, young seedlings, a bucket and a
      ladle.
  2 - improved: a small hill rises behind it with a second terrace cut into
      it; a spring among rocks on the hilltop fills a pool, and a bamboo
      channel carries its water to the terrace. Leafy herbs with a few
      flowers, stone steps, a scarecrow and a tool shed.
  3 - prosperous: the hill grows big; a third terrace near its top with a
      fenced bed of glowing spirit herbs; a crag with a small waterfall
      fills a stone basin that feeds every terrace; lush flowering rows; the
      shed opened into a drying shelter.
Each level stands on its own patch of ground, no bigger than it needs, its
edge sinking just under the grass around it. The first bed and the shed
keep their places from one level to the next.

Metres, Z up, the front facing -Y (in Godot it faces +Z). Origin: in front
of the first bed, at ground level.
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
SHED = (5.4, 1.0)              # centre of the tool shed (levels 2 and 3)
SHED_HALF = (1.6, 1.25)        # the flat yard it stands on
RARE = (-0.4, 1.2, 3.9, 5.5)   # the fenced bed of spirit herbs on the top terrace
FOOTPRINTS = ((-3.0, 1.8, -2.6, 0.0),   # x0, x1, y0 (front wall), y1 (back)
              (-1.0, 3.8, 0.6, 3.0),
              (-3.8, 1.2, 3.6, 5.8))
FIRST_H = 0.3                  # the first bed sits low on flat ground
WALL = 0.55                    # height of a higher terrace's front wall

# Each level stands on its own patch of ground, only as big as it needs:
# patch centre and radius, the hill (centre, radii, peak) or None, and the
# spring the water comes from (pool centre, size) or None.
SITES = {
    1: dict(patch=(-0.4, -1.3, 4.6), hill=None, spring=None),
    2: dict(patch=(1.0, 0.9, 7.0), hill=(0.4, 4.2, 4.3, 3.2, 1.7), spring=(0.0, 4.7, 1.0)),
    3: dict(patch=(0.4, 2.6, 9.6), hill=(-0.8, 6.2, 7.0, 5.6, 3.2), spring=(-1.6, 7.0, 1.5)),
}
LEVEL = 1
TERRACES = []
SHED_Z = 0.0


def ss(a, b, v):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def patch_fade(x, y):
    """1 inside the level's patch of ground, 0 past its ragged edge."""
    cx, cy, r = SITES[LEVEL]["patch"]
    a = math.atan2(y - cy, x - cx)
    edge = r * (1 + 0.1 * noise.noise(Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, 2.0))))
    return 1 - ss(edge * 0.72, edge, math.hypot(x - cx, y - cy))


def hill(x, y):
    h = SITES[LEVEL]["hill"]
    if h is None:
        return 0.0
    cx, cy, rx, ry, peak = h
    d = min(math.hypot((x - cx) / rx, (y - cy) / ry), 1.0)
    return peak * 0.5 * (1 + math.cos(math.pi * d))


def slope(x, y):
    """The bare ground: the level's hill with soft bumps, sinking just
    below the surrounding grass at the patch's edge."""
    f = patch_fade(x, y)
    bumps = 0.08 * noise.noise(Vector((x * 0.45, y * 0.45, 0.7)))
    return (hill(x, y) + bumps) * f - 0.05 * (1 - f)


def ground(x, y, terraces=None):
    """The ground with each terrace's footprint cut down below its soil, so
    a hill stands up behind it as a bank of earth; the shed's yard levelled."""
    terraces = TERRACES if terraces is None else terraces
    z = slope(x, y)
    if LEVEL > 1:
        dx = abs(x - SHED[0]) - SHED_HALF[0]
        dy = abs(y - SHED[1]) - SHED_HALF[1]
        d = max(dx, dy, 0.0)
        z = SHED_Z + (z - SHED_Z) * ss(0.0, 0.9, d)
    for x0, x1, y0, y1, h in terraces:
        if x0 - 0.1 < x < x1 + 0.1 and y0 - 0.1 < y < y1 + 0.1:
            z = min(z, h - 0.08)
    return z


def set_level(level):
    """Lay out the level: its patch, its hill, and the soil height of each
    terrace (a wall's height above the ground at its front, and always a
    wall's height above the one below)."""
    global LEVEL, TERRACES, SHED_Z
    LEVEL = level
    TERRACES = []
    for i, (x0, x1, y0, y1) in enumerate(FOOTPRINTS[:level]):
        if i == 0:
            h = FIRST_H
        else:
            front = max(slope(x, y0) for x in np.linspace(x0, x1, 9))
            h = max(front + WALL, TERRACES[-1][4] + WALL)
        TERRACES.append((x0, x1, y0, y1, round(h, 2)))
    SHED_Z = round(max(slope(SHED[0], SHED[1]), 0.0), 2) if level > 1 else 0.0


def paths(level):
    """Earth paths as polylines (x, y) and their width: along the front, and
    from level 2 up to the second terrace's steps and on to the shed."""
    lines = [([(-3.6, -3.25), (-1.5, -3.4), (0.5, -3.3), (2.2, -3.2), (3.3, -3.0)], 0.8)]
    if level > 1:
        lines[0][0].extend([(4.6, -2.7), (5.6, -2.9)])
        lines.append(([(2.75, -3.2), (2.85, -1.6), (2.6, -0.1), (1.2, 0.15), (-0.45, 0.2)], 0.65))
        lines.append(([(2.85, -1.0), (4.2, -0.6), (5.0, -0.35)], 0.6))
    return lines


def path_dist(x, y, level):
    """How far inside a path the point is (positive: on the path)."""
    best = -1e9
    for pts, width in paths(level):
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            vx, vy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy)))
            d = math.hypot(x - ax - vx * t, y - ay - vy * t)
            best = max(best, width / 2 - d)
    return best


def on_path(x, y, level):
    return path_dist(x, y, level) > -0.1


def build_paths(M, level):
    """Each path is a ribbon of earth laid on the ground, its edges rounded."""
    part = Part("paths")
    for pts, width in paths(level):
        dense = []
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            n = max(int(math.hypot(bx - ax, by - ay) / 0.2), 1)
            dense += [(ax + (bx - ax) * k / n, ay + (by - ay) * k / n) for k in range(n)]
        dense.append(pts[-1])
        prev = None
        for i, (x, y) in enumerate(dense):
            a = dense[max(i - 1, 0)]
            b = dense[min(i + 1, len(dense) - 1)]
            tx, ty = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(tx, ty)
            nx, ny = -ty / ln, tx / ln
            # Narrowing to a point at the ends, ragged along the sides.
            end = min(i, len(dense) - 1 - i)
            w = width / 2 * (0.85 + 0.15 * noise.noise(Vector((x * 1.3, y * 1.3, 4.0)))) * min(1.0, 0.4 + end * 0.2)
            row = [(x + nx * w * f, y + ny * w * f) for f in (-1.0, -0.5, 0.0, 0.5, 1.0)]
            row = [(px, py, max(ground(px, py), 0.0) + 0.025) for px, py in row]
            if prev is not None:
                for k in range(4):
                    part.face([prev[k], prev[k + 1], row[k + 1], row[k]], M["earth"], up=True)
            prev = row
    part.build()


def build_ground(M, level, rng):
    terraces = TERRACES
    cx, cy, r = SITES[level]["patch"]
    part = Part("ground")
    span = r * 1.15
    xs = np.arange(cx - span, cx + span + 1e-6, 0.18)
    ys = np.arange(cy - span, cy + span + 1e-6, 0.18)
    Z = [[ground(x, y) for x in xs] for y in ys]
    F = [[patch_fade(x, y) for x in xs] for y in ys]
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if max(F[j][i], F[j][i + 1], F[j + 1][i], F[j + 1][i + 1]) <= 0.0:
                continue
            q = [(xs[i], ys[j], Z[j][i]), (xs[i + 1], ys[j], Z[j][i + 1]),
                 (xs[i + 1], ys[j + 1], Z[j + 1][i + 1]), (xs[i], ys[j + 1], Z[j + 1][i])]
            mx = (xs[i] + xs[i + 1]) / 2
            my = (ys[j] + ys[j + 1]) / 2
            n = kit.newell([Vector(p) for p in q])
            # Bare earth where the hill was cut back behind a terrace, or
            # levelled for the shed.
            bank = abs(n.z) < 0.5 and any(x0 - 0.4 < mx < x1 + 0.4 and y0 - 0.4 < my < y1 + 0.7
                                          for x0, x1, y0, y1, _ in terraces)
            yard = level > 1 and abs(mx - SHED[0]) < SHED_HALF[0] - 0.1 and abs(my - SHED[1]) < SHED_HALF[1] - 0.1
            mat = M["earth"] if bank or yard else M["turf"]
            part.face(q, mat, up=True)
    part.build()

    spring = SITES[level]["spring"]

    def free(x, y, margin=0.3):
        if patch_fade(x, y) < 0.6 or on_path(x, y, level):
            return False
        if any(x0 - margin < x < x1 + margin and y0 - margin < y < y1 + 0.2 for x0, x1, y0, y1, _ in terraces):
            return False
        if spring and math.hypot(x - spring[0], y - spring[1]) < 1.6 * spring[2]:
            return False
        return not (level > 1 and abs(x - SHED[0]) < 1.8 and abs(y - SHED[1]) < 1.5)

    deco = Part("ground_deco")
    grass = [M["grass_a"], M["grass_b"]]
    n = 0
    for _ in range(4000):
        if n >= int(9 * r * r / 4):
            break
        x, y = rng.uniform(cx - r, cx + r), rng.uniform(cy - r, cy + r)
        if not free(x, y):
            continue
        deco.tuft((x, y, ground(x, y) - 0.03), rng.uniform(0.25, 0.5), grass, rng, 7)
        n += 1
    # Wild flowers in the grass.
    n = 0
    for _ in range(2000):
        if n >= int(1.6 * r * r / 4):
            break
        x, y = rng.uniform(cx - r, cx + r), rng.uniform(cy - r, cy + r)
        if not free(x, y):
            continue
        z = ground(x, y)
        mat = rng.choice((M["flower_white"], M["flower_purple"], M["flower_white"]))
        for k in range(3):
            fx, fy = x + rng.uniform(-0.15, 0.15), y + rng.uniform(-0.15, 0.15)
            blossom(deco, (fx, fy, z + rng.uniform(0.18, 0.3)), 0.06, mat, rng)
        n += 1
    # A few stones near the edge.
    for k in range(3 + level):
        a = 2 * math.pi * (k + 0.3) / (3 + level) + rng.uniform(-0.3, 0.3)
        x, y = cx + math.cos(a) * r * 0.66, cy + math.sin(a) * r * 0.66
        if not free(x, y, 0.8):
            continue
        rr = rng.uniform(0.4, 0.65)
        lump(deco, (x, y, ground(x, y) + rr * 0.3), (rr, rr * 0.8, rr * 0.65), M["rock"], rng)
    deco.build()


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


# --- terraces ---------------------------------------------------------------
def build_terraces(M, level, rng):
    walls = Part("walls")
    caps = Part("wall_caps")
    soil = Part("soil")
    for x0, x1, y0, y1, h in TERRACES:
        # The wall: a block of river stones from below ground up to the soil,
        # the soil heaped a little above it so the crops stand clear.
        walls.box((x0, y0, -0.6), (x1, y1, h - 0.04), M["plinth"])
        soil.face([(x0 + 0.1, y0 + 0.1, h + 0.04), (x1 - 0.1, y0 + 0.1, h + 0.04),
                   (x1 - 0.1, y1 - 0.1, h + 0.04), (x0 + 0.1, y1 - 0.1, h + 0.04)], M["soil"], up=True)
        for (ax, ay), (bx, by) in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)),
                                   ((x0, y1), (x0, y0))):
            # The soil's sloping edge down to the top of the wall.
            nx, ny = (by - ay), -(bx - ax)
            ln = math.hypot(nx, ny)
            nx, ny = nx / ln * 0.1, ny / ln * 0.1
            soil.face([(ax, ay, h - 0.04), (bx, by, h - 0.04), (bx - nx, by - ny, h + 0.04),
                       (ax - nx, ay - ny, h + 0.04)], M["soil"], up=True)
        # A rim of capping stones round the top, mossy with grass.
        edge = [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x0, y0), (x0, y1))]
        for (ax, ay), (bx, by) in edge:
            length = math.hypot(bx - ax, by - ay)
            n = max(int(length / 0.42), 2)
            for k in range(n + 1):
                t = k / n
                x, y = ax + (bx - ax) * t, ay + (by - ay) * t
                r = rng.uniform(0.19, 0.25)
                lump(caps, (x, y, h - 0.06), (r, r * 0.85, r * 0.5), M["stone_light"], rng, 8, 5, 0.25)
    walls.build()
    caps.build()
    soil.build()


def furrows(level):
    """Rows of herbs: (terrace index, y of the row, x0, x1)."""
    rows = []
    for i, (x0, x1, y0, y1, h) in enumerate(TERRACES):
        k = 0
        y = y0 + 0.55
        while y < y1 - 0.35:
            lo, hi = x0 + 0.45, x1 - 0.45
            if level == 3 and i == 2:
                hi = RARE[0] - 0.35
            rows.append((i, y, lo, hi, h))
            y += 0.55
            k += 1
    return rows


def leafy(part, base, size, mats, rng, leaves=6):
    """A herb plant: pointed leaves fanning up and out from one root."""
    b = Vector(base)
    turn = rng.uniform(0, 2 * math.pi)
    for k in range(leaves):
        a = turn + 2 * math.pi * k / leaves + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        rise = rng.uniform(0.55, 0.95)
        length = size * rng.uniform(0.75, 1.0)
        mid = b + d * length * 0.45 + Vector((0, 0, length * rise * 0.55))
        tip = b + d * length + Vector((0, 0, length * rise * 0.7))
        w = length * 0.22
        part.face([b, mid - side * w, tip, mid + side * w], mats[k % len(mats)])


def blossom(part, c, r, mat, rng):
    """A small flower head: a flat star of five petals."""
    c = Vector(c)
    turn = rng.uniform(0, 2 * math.pi)
    for k in range(5):
        a = turn + 2 * math.pi * k / 5
        d = Vector((math.cos(a), math.sin(a), 0.25))
        side = Vector((-math.sin(a), math.cos(a), 0)) * r * 0.45
        part.face([c, c + d * r * 0.6 - side, c + d * r, c + d * r * 0.6 + side], mat)


def build_crops(M, level, rng):
    part = Part("crops")
    leaves = [M["herb_leaf"], M["herb_leaf_light"]]
    flowers = {2: [M["flower_white"], M["flower_purple"]],
               3: [M["flower_white"], M["flower_purple"], M["flower_red"]]}
    for i, y, lo, hi, h in furrows(level):
        # The ridge of earth the row grows on.
        part.sweep_round([(lo - 0.1, y, h + 0.04), (hi + 0.1, y, h + 0.04)], 0.17, M["soil"], 8, 0.5)
        # Young seedlings at level 1; grown, some flowering, after.
        size = 0.36 if level == 1 else 0.5 if level == 2 else 0.58
        gap = 0.42 if level == 1 else 0.36
        bloom = 0.0 if level == 1 else 0.35 if level == 2 else 0.6
        row_flower = rng.choice(flowers[level]) if level > 1 else None
        x = lo + rng.uniform(0, 0.1)
        while x < hi:
            px, py = x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05)
            s = size * rng.uniform(0.8, 1.15)
            leafy(part, (px, py, h + 0.16), s, leaves, rng, 5 if level == 1 else 7)
            if level > 1:
                leafy(part, (px, py, h + 0.16 + s * 0.3), s * 0.6, leaves, rng, 5)
            if row_flower is not None and rng.random() < bloom:
                for _ in range(rng.randint(2, 4)):
                    blossom(part, (px + rng.uniform(-0.12, 0.12), py + rng.uniform(-0.12, 0.12),
                                   h + 0.16 + s * rng.uniform(0.75, 1.05)), 0.07, row_flower, rng)
            x += gap
    part.build()


def build_rare_bed(M, rng):
    """Level 3: a small bed of glowing spirit herbs inside a bamboo fence."""
    x0, x1, y0, y1 = RARE
    h = TERRACES[2][4]
    part = Part("rare_bed")
    glow = [M["spirit_herb"], M["herb_leaf_light"]]
    y = y0 + 0.35
    while y < y1 - 0.2:
        x = x0 + 0.3
        while x < x1 - 0.2:
            leafy(part, (x + rng.uniform(-0.05, 0.05), y, h + 0.06), rng.uniform(0.4, 0.5),
                  [M["spirit_herb"]], rng, 7)
            leafy(part, (x, y, h + 0.2), 0.28, glow, rng, 5)
            x += 0.38
        y += 0.4
    # Fence: bamboo posts with two rails.
    B = M["bamboo"]
    corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    for k in range(4):
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        length = math.hypot(bx - ax, by - ay)
        n = max(int(length / 0.3), 1)
        for i in range(n + 1):
            t = i / n
            part.cylinder((ax + (bx - ax) * t, ay + (by - ay) * t, h - 0.05), 0.025, 0.62, B, 6)
        for z in (0.28, 0.5):
            ang = math.degrees(math.atan2(by - ay, bx - ax))
            part.cylinder((ax, ay, h + z), 0.022, length, B, 6, rot=(0, 90, ang))
    part.build()


# --- water --------------------------------------------------------------------
def trestle(part, M, x, y, z_ground, z_top, across):
    """Two crossed bamboo legs holding a channel."""
    for s in (-1, 1):
        dx = across[0] * s * 0.18
        dy = across[1] * s * 0.18
        top = Vector((x, y, z_top))
        foot = Vector((x + dx, y + dy, z_ground - 0.05))
        d = top - foot
        part.cylinder(foot, 0.025, d.length + 0.08, M["bamboo"], 6, rot=_rot_to(d))


def _rot_to(d):
    """Euler (degrees) turning +Z onto direction d."""
    d = Vector(d).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    e = q.to_euler("XYZ")
    return tuple(math.degrees(a) for a in e)


def channel(part, M, pts):
    """A split bamboo channel along a polyline, water running in it, on
    crossed legs. The last point spills into the field below it."""
    pts = [Vector(p) for p in pts]
    B, W = M["bamboo"], M["water"]
    for a, b in zip(pts, pts[1:]):
        d = b - a
        part.cylinder(a, 0.1, d.length, B, 10, rot=_rot_to(d))
        # The nodes of the cane, darker rings every half metre.
        for k in range(1, int(d.length / 0.55) + 1):
            part.cylinder(a + d.normalized() * (k * 0.55), 0.108, 0.04, M["bamboo_node"], 10, caps=False,
                          rot=_rot_to(d))
        part.sweep([a + Vector((0, 0, 0.1)), b + Vector((0, 0, 0.1))], 0.13, 0.012, 0.0, W)
        flat = Vector((d.x, d.y, 0)).normalized()
        across = (-flat.y, flat.x)
        n = max(int(d.length / 1.4), 1)
        for k in range(1, n + 1):
            t = (k - 0.5) / n
            p = a + d * t
            trestle(part, M, p.x, p.y, ground(p.x, p.y), p.z - 0.06, across)
    # The spill: a thin ribbon of water falling from the end.
    end = pts[-1]
    d = (pts[-1] - pts[-2])
    flat = Vector((d.x, d.y, 0)).normalized()
    side = Vector((-flat.y, flat.x, 0)) * 0.05
    land = ground(end.x + flat.x * 0.25, end.y + flat.y * 0.25) + 0.1
    for k in range(4):
        z0 = end.z + 0.05 - (end.z - land) * k / 4
        z1 = end.z + 0.05 - (end.z - land) * (k + 1) / 4
        o0 = flat * (0.1 + 0.18 * math.sqrt(k / 4))
        o1 = flat * (0.1 + 0.18 * math.sqrt((k + 1) / 4))
        q = [end + o0 - side + Vector((0, 0, z0 - end.z)), end + o0 + side + Vector((0, 0, z0 - end.z)),
             end + o1 + side + Vector((0, 0, z1 - end.z)), end + o1 - side + Vector((0, 0, z1 - end.z))]
        part.face(q, W)
        part.face([v - flat * 0.02 for v in reversed(q)], W)  # both sides, kept apart
    part.cylinder((end.x + flat.x * 0.28, end.y + flat.y * 0.28, land), 0.16, 0.015, W, 10)


def descend(pts, z0, z1, clear=0.4):
    """Heights for a channel along (x, y) points, falling evenly from z0 to
    z1 but never closer than `clear` to the ground below it."""
    total = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts, pts[1:]))
    out, run = [], 0.0
    for i, (x, y) in enumerate(pts):
        if i:
            run += math.hypot(x - pts[i - 1][0], y - pts[i - 1][1])
        z = z0 + (z1 - z0) * run / total
        if 0 < i < len(pts) - 1:
            z = max(z, ground(x, y) + clear)
        out.append((x, y, z))
    return out


def build_spring(M, level, rng):
    """Where the water comes from: a crag of grey rock on the hilltop, a
    trickle (level 2) or a small waterfall (level 3) falling from a cleft
    into a pool ringed with stones. Returns the point the channel leaves
    the pool from, at the water's height."""
    px, py, size = SITES[level]["spring"]
    gz = ground(px, py)
    part = Part("spring")
    W = M["water"]
    # The crag behind the pool.
    tall = 1.2 if level == 2 else 2.4
    def rock(x, y, rr, top):
        """A rock from just below the ground where it stands up to `top`."""
        bottom = ground(x, y) - 0.15
        rz = (top - bottom) / 1.35
        lump(part, (x, y, bottom + 0.35 * rz), (rr, rr * 0.8, rz), M["rock"], rng, 12, 8, 0.22)

    # The crag rises behind the pool, higher than it, split by a cleft.
    for dx, dy, r, h in ((-0.95, 1.05, 0.7, 1.0), (0.95, 1.05, 0.7, 0.85), (-1.5, 0.45, 0.55, 0.45),
                         (1.45, 0.45, 0.5, 0.4), (0.0, 1.9, 0.95, 1.2), (-0.6, 2.4, 0.8, 0.8),
                         (0.7, 2.3, 0.75, 0.7)):
        rock(px + dx * size, py + dy * size, r * size, gz + tall * h)
    for _ in range(4 + 2 * level):
        a = rng.uniform(0.2, 2.9)
        x, y = px + math.cos(a) * 1.3 * size, py + 0.6 * size + math.sin(a) * 0.9 * size
        lump(part, (x, y, ground(x, y) + 0.12), (0.3, 0.3, 0.25), rng.choice((M["bush"], M["bush_light"])),
             rng, 10, 6, 0.35)
    # The pool: water a hand below a ring of rounded stones.
    pr = 0.55 * size
    wz = gz + 0.12
    part.cylinder((px, py, gz - 0.25), pr, 0.3, M["tunnel"], 16, caps=False)
    part.cylinder((px, py, wz - 0.02), pr, 0.02, W, 16)
    for k in range(14):
        a = 2 * math.pi * k / 14
        r = rng.uniform(0.15, 0.21) * (1 + 0.3 * (size - 1))
        lump(part, (px + math.cos(a) * pr, py + math.sin(a) * pr, wz - 0.02), (r, r * 0.9, r * 0.6),
             M["stone_light"], rng, 8, 5, 0.25)
    # The fall fills the cleft between the two front rocks: wet dark rock
    # behind it so no gap shows, a ledge the water spills over, a curved
    # sheet of water from the ledge to the pool, paler strands running down
    # its face and foam where it lands.
    fw = (0.28 if level == 2 else 0.45) * size      # half width at the ledge
    lip_y = py + 0.95 * size
    lip_z = gz + tall * 0.9
    foot = Vector((px, py + 0.2 * size, wz))
    lump(part, (px, lip_y + 0.25, (lip_z + wz) / 2), (fw * 1.3, 0.35, (lip_z - wz) / 2 + 0.2), M["rock_wet"],
         rng, 12, 8, 0.15)
    lump(part, (px, lip_y + 0.3, lip_z - 0.12), (fw * 1.4, 0.4, 0.16), M["rock"], rng, 12, 6, 0.15)
    # Water running over the top of the ledge.
    part.face([(px - fw, lip_y + 0.45, lip_z + 0.09), (px + fw, lip_y + 0.45, lip_z + 0.09),
               (px + fw, lip_y, lip_z + 0.07), (px - fw, lip_y, lip_z + 0.07)], W, up=True)
    rows, cols = 10, 6

    def sheet(t, u, front=0.0):
        """A point on the falling sheet: t from the ledge (0) to the pool
        (1), u across it (-1 to 1); it bows forward and spreads as it falls."""
        z = lip_z + 0.07 + (foot.z - lip_z - 0.07) * t
        y = lip_y - (lip_y - foot.y) * (t ** 0.6) - 0.1 * math.sin(math.pi * t) - front
        half = fw * (1 + 0.35 * t)
        x = px + u * half
        y -= 0.12 * (1 - u * u) * fw / 0.45            # rounder in the middle
        return Vector((x, y, z))

    # The sheet carries the painted falling water: across it the paint
    # repeats every 1.2 m, down it the streaks follow the fall.
    length = sum((sheet((i + 1) / rows, 0) - sheet(i / rows, 0)).length for i in range(rows))
    for i in range(rows):
        for j in range(cols):
            t0, t1 = i / rows, (i + 1) / rows
            u0, u1 = -1 + 2 * j / cols, -1 + 2 * (j + 1) / cols
            pts = [sheet(t0, u1), sheet(t0, u0), sheet(t1, u0), sheet(t1, u1)]
            uvs = [((p.x - px) / 1.2 + 0.5, 1 - length * t / 1.2) for p, t in zip(pts, (t0, t0, t1, t1))]
            part.face(pts, M["waterfall"], uvs)
    # Foam where it lands: a ring of white puffs on the pool.
    for k in range(10 if level == 2 else 16):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0.0, fw * 1.4)
        size_f = rng.uniform(0.08, 0.16) * (1 + 0.4 * (level - 2))
        lump(part, (foot.x + math.cos(a) * r, foot.y + math.sin(a) * r * 0.6 - 0.05, wz + 0.02),
             (size_f, size_f, size_f * 0.45), M["foam"], rng, 8, 5, 0.25)
    part.build()
    return (px, py - pr * 0.8, wz)


def build_water(M, level, rng):
    """The spring on the hilltop, and bamboo channels from its pool to the
    terraces: level 2 straight down into the second terrace; level 3 one
    channel into the top terrace and one down the left side, branching into
    the second and the first."""
    part = Part("water")
    hs = [t[4] for t in TERRACES]
    sx, sy, sz = build_spring(M, level, rng)
    start = (sx, sy, sz - 0.02)
    if level == 2:
        channel(part, M, [start] + descend([(sx, sy), (sx + 0.1, 3.4), (0.3, 2.4)], sz - 0.02, hs[1] + 0.45)[1:])
    else:
        channel(part, M, [start] + descend([(sx, sy), (sx, 5.4)], sz - 0.02, hs[2] + 0.45)[1:])
        side = [(sx, sy), (-3.0, 6.6), (-4.5, 5.6), (-4.7, 3.6), (-4.6, 2.0)]
        main = descend(side + [(-0.6, 2.0)], sz - 0.02, hs[1] + 0.45)
        channel(part, M, [start] + main[1:])
        joint = main[-2]
        channel(part, M, [joint] + descend([joint[:2], (-4.6, -0.6), (-2.6, -0.6)], joint[2], hs[0] + 0.45)[1:])
    part.build()


# --- steps, scarecrow, shed ---------------------------------------------------
def steps(part, M, x, y_front, z_from, z_to, width=0.85, n=None):
    """Stone steps climbing in +Y from z_from to z_to, ending at y_front."""
    n = n or max(int(round((z_to - z_from) / 0.22)), 2)
    rise = (z_to - z_from) / n
    run = 0.32
    for k in range(n):
        y = y_front - (n - k) * run
        part.box((x - width / 2, y, z_from - 0.3), (x + width / 2, y_front, z_from + rise * (k + 1)),
                 M["cut_stone"])


def scarecrow(part, M, x, y, z):
    S, C = M["straw"], M["cloth_faded"]
    part.box_at((x, y, z + 0.9), (0.07, 0.07, 1.8), M["timber_dark"])
    part.cylinder((x, y, z + 0.55), 0.24, 0.7, C, 10, r_top=0.13)           # robe
    part.box_at((x, y, z + 1.22), (1.1, 0.13, 0.13), C)                       # sleeves
    for s in (-1, 1):
        part.cylinder((x + s * 0.55, y, z + 1.22), 0.05, 0.16, S, 6, r_top=0.0, rot=(0, s * 90, 0))
    part.box_at((x, y - 0.0, z + 1.03), (0.3, 0.15, 0.05), S)                 # belt of straw
    part.ellipsoid((x, y, z + 1.48), (0.14, 0.13, 0.16), M["sack"], 10, 6)    # head
    part.cylinder((x, y, z + 1.58), 0.34, 0.24, S, 14, r_top=0.02)            # conical hat
    part.cylinder((x, y, z + 1.56), 0.35, 0.02, S, 14)


def tool(part, M, base, kind, lean):
    m = kit._euler(lean).to_matrix()
    part.cylinder(base, 0.024, 1.25, M["timber"], 8, rot=lean)
    head = Vector(base) + m @ Vector((0, 0, 1.25))
    if kind == "hoe":
        part.box_at(head + m @ Vector((0, -0.08, 0)), (0.2, 0.18, 0.025), M["iron"], rot=lean)
    elif kind == "rake":
        part.box_at(head, (0.42, 0.04, 0.04), M["iron"], rot=lean)
        for k in range(7):
            part.box_at(head + m @ Vector((-0.18 + k * 0.06, 0, 0.05)), (0.015, 0.015, 0.1), M["iron"],
                        rot=lean)
    else:
        part.box_at(Vector(base) + m @ Vector((0, 0, -0.04)), (0.22, 0.03, 0.28), M["iron"], rot=lean)


def basket(part, M, x, y, z, rng, full=True):
    part.cylinder((x, y, z), 0.2, 0.3, M["straw"], 14, r_top=0.25)
    part.cylinder((x, y, z + 0.28), 0.26, 0.04, M["timber_dark"], 14)
    if full:
        part.ellipsoid((x, y, z + 0.3), (0.22, 0.22, 0.08), M["herb_b"], 12, 5)
        for _ in range(8):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0, 0.15)
            part.tuft((x + math.cos(a) * r, y + math.sin(a) * r, z + 0.32), 0.18,
                      [M["herb_a"], M["herb_leaf_light"]], rng, 4)


def bucket(part, M, x, y, z):
    part.cylinder((x, y, z), 0.19, 0.36, M["timber"], 14, r_top=0.23)
    part.cylinder((x, y, z + 0.33), 0.2, 0.01, M["water"], 14)
    for dz, r in ((0.06, 0.2), (0.28, 0.225)):
        part.cylinder((x, y, z + dz), r + 0.01, 0.04, M["iron"], 14, caps=False)


def ladle(part, M, x, y, z, turn):
    part.cylinder((x, y, z + 0.05), 0.022, 0.75, M["timber"], 8, rot=(0, 84, turn))
    part.ellipsoid((x, y, z + 0.06), (0.11, 0.11, 0.06), M["timber_dark"], 10, 5)


def build_shed(M, level, rng):
    """A small tiled shed on four posts. Level 2: planked at the back and
    sides with tools leaning inside. Level 3: open at the sides, with herb
    racks and bundles hanging from the beam to dry."""
    sx, sy = SHED
    z = SHED_Z
    roof = GableRoof(1.6, 1.25, z + 2.25, 0.9, sag=0.25, lift=0.35)
    roofs = Part("shed_roof").place(sx, sy, 0, 0)
    roof.surface(roofs, M["roof_tiles"])
    kit.solidify(roofs.build(), 0.13, M["soffit"])
    ridges = Part("shed_ridges").place(sx, sy, 0, 0)
    roof.ridges(ridges, M, barge=0.18)
    roof.eave_details(ridges, M)
    ridges.build()

    part = Part("shed")
    W, D = M["timber"], M["timber_dark"]
    hx, hy = 1.15, 0.8
    for a in (-1, 1):
        for b in (-1, 1):
            part.cylinder((sx + a * hx, sy + b * hy, z - 0.05), 0.15, 0.15, M["stone_light"], 10, r_top=0.12)
            part.box_at((sx + a * hx, sy + b * hy, z + 1.15), (0.16, 0.16, 2.2), W)
        part.box_at((sx + a * hx, sy, z + 2.2), (0.16, 2 * hy + 0.3, 0.18), D)
    for b in (-1, 1):
        part.box_at((sx, sy + b * hy, z + 2.2), (2 * hx + 0.3, 0.18, 0.18), D)
    # Plank back wall (and sides at level 2).
    part.box((sx - hx, sy + hy - 0.05, z + 0.06), (sx + hx, sy + hy + 0.03, z + 2.1), M["planks"])
    if level == 2:
        for a in (-1, 1):
            part.box((sx + a * hx - 0.04, sy - hy * 0.2, z + 0.06), (sx + a * hx + 0.04, sy + hy, z + 1.9),
                     M["planks"])
    # Tools leaning on the back wall, a peg rail above them.
    part.box_at((sx, sy + hy - 0.1, z + 1.65), (1.6, 0.05, 0.06), D)
    for k, kind in enumerate(("hoe", "rake", "shovel", "hoe")):
        tool(part, M, (sx - 0.7 + k * 0.42, sy + hy - 0.45, z + 0.06), kind, (-14, 0, 0))
    basket(part, M, sx - 1.55, sy - 0.75, z, rng)
    basket(part, M, sx + 1.5, sy - 0.6, z, rng, False)
    bucket(part, M, sx + 1.55, sy + 0.1, z)
    if level == 3:
        # Two racks of shallow trays with herbs drying.
        for rx in (sx - 0.62, sx + 0.25):
            for a in (-1, 1):
                for b in (-1, 1):
                    part.box_at((rx + a * 0.3, sy + 0.25 + b * 0.22, z + 0.65), (0.05, 0.05, 1.2), D)
            for tz in (0.35, 0.75, 1.15):
                part.box_at((rx, sy + 0.25, z + tz), (0.68, 0.52, 0.04), M["straw"])
                for _ in range(5):
                    part.ellipsoid((rx + rng.uniform(-0.22, 0.22), sy + 0.25 + rng.uniform(-0.15, 0.15),
                                    z + tz + 0.04), (0.1, 0.07, 0.03),
                                   rng.choice((M["herb_b"], M["herb_a"], M["herb_c"])), 8, 4)
        # Bundles hanging from the front beam.
        for k in range(5):
            bx = sx - 0.8 + k * 0.4
            part.box((bx - 0.008, sy - hy - 0.01, z + 1.88), (bx + 0.008, sy - hy + 0.01, z + 2.12), M["cord"])
            part.cylinder((bx, sy - hy, z + 1.62), 0.075, 0.27, rng.choice((M["herb_a"], M["herb_b"])), 8,
                          r_top=0.015)
            part.cylinder((bx, sy - hy, z + 1.86), 0.02, 0.04, M["cord"], 6)
        for k in range(3):
            basket(part, M, sx + 0.95 - k * 0.02, sy - 0.2 + k * 0.0, z + k * 0.31, rng, k == 2)
    part.build()


def build_props(M, level, rng):
    part = Part("props")
    x0, x1, y0, y1, h1 = TERRACES[0]
    # By the first bed: a bucket of water and a ladle.
    bucket(part, M, 2.25, -2.75, ground(2.25, -2.75))
    ladle(part, M, 2.55, -3.25, ground(2.55, -3.25), -35)
    if level >= 2:
        x0b, x1b, y0b, y1b, h2 = TERRACES[1]
        steps(part, M, -0.45, y0b, ground(-0.45, y0b - 0.5) + 0.02, h2 + 0.04)
        scarecrow(part, M, -2.4, -1.25, h1 + 0.04)
        basket(part, M, -3.5, -3.05, ground(-3.5, -3.05), rng)
    if level == 3:
        x0c, x1c, y0c, y1c, h3 = TERRACES[2]
        steps(part, M, -3.0, y0c, ground(-3.0, y0c - 0.5) + 0.02, h3 + 0.04)
        basket(part, M, 0.35, -3.1, ground(0.35, -3.1), rng)
        basket(part, M, -0.2, -3.25, ground(-0.2, -3.25), rng, False)
    part.build()


def build(level, out):
    kit.clear_scene()
    set_level(level)
    print("level", level, "terraces", TERRACES, "shed", SHED_Z)
    M = kit.materials(kit.load_table(), WEAR)
    M["wood"], M["wood_dark"] = M["timber"], M["timber_dark"]
    build_ground(M, level, random.Random(1))
    build_paths(M, level)
    build_terraces(M, level, random.Random(2))
    build_crops(M, level, random.Random(3))
    build_props(M, level, random.Random(10 + level))
    if level >= 2:
        build_water(M, level, random.Random(30 + level))
        build_shed(M, level, random.Random(20 + level))
    if level == 3:
        build_rare_bed(M, random.Random(4))
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    levels = [int(a) for a in args[2:]] or [1, 2, 3]
    for level in levels:
        build(level, os.path.join(out_dir, "fields_%d.glb" % level))


main()
