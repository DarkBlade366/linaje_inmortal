"""The valley's trees, built from the painted reference (art_bases/map/trees.jpeg).

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_trees.py -- <art_dir> <out_dir>

Writes trees.glb: six trees standing apart, each its own node with its pivot
at the foot of the trunk, so the valley can copy them wherever it wants:
  tree_pine_tall   - an old pine some 8 m tall, its trunk bending, long
                     level boughs carrying flat clouds of needles;
  tree_pine_young  - a young pine about 4 m tall, twisting, a few clouds;
  tree_bamboo      - a grove of bamboo, 5 to 7 m, leaves in drooping sprays;
  tree_broad       - a broad leafy tree about 7 m tall, a dome of clumps;
  tree_plum        - a plum in flower, a gnarled dark trunk, pink blossom;
  tree_shrub       - a round shrub about 1.3 m tall.
Each has a child node <name>_soil: the patch of bare earth and grass at its
foot, which the valley can leave out where its ground already has its own.

Metres, Z up, the front facing -Y (in Godot it faces +Z).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from mathutils import Vector, noise  # noqa: E402

import kit  # noqa: E402
from kit import Part  # noqa: E402

WEAR = "_worn"
UP = Vector((0, 0, 1))
# Where each tree stands in the booth (Blender plan x, y): two rows, staggered
# so a close shot of one is not blocked by another.
SLOTS = {
    "pine_tall": (-10.0, 6.0), "pine_young": (0.0, 6.0), "bamboo": (10.0, 6.0),
    "broad": (-5.0, -6.0), "plum": (4.0, -6.0), "shrub": (12.0, -6.0),
}


# --- shared shapes ---------------------------------------------------------
def rot_to(d):
    """Euler (degrees) turning +Z onto direction d."""
    q = UP.rotation_difference(Vector(d).normalized())
    return tuple(math.degrees(a) for a in q.to_euler("XYZ"))


def side_of(d):
    """A level unit vector square to direction d."""
    s = Vector(d).cross(UP)
    if s.length < 0.1:
        s = Vector((1, 0, 0))
    return s.normalized()


def lump(part, c, r, mat, rng, segs=10, rings=7, rough=0.22, flat=0.35):
    """A rough blob: an ellipsoid pushed in and out by noise, its bottom
    cut flat at `flat` of its height (1 keeps it round)."""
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
            row.append(c + Vector((d.x * r[0] * k, d.y * r[1] * k, max(d.z * r[2] * k, -r[2] * flat))))
        pts.append(row)
    for i in range(rings):
        for s in range(segs):
            q = (s + 1) % segs
            part.face([pts[i][s], pts[i][q], pts[i + 1][q], pts[i + 1][s]], mat)


def disc(part, r, z, mat, rag, seed, segs=28):
    """A flat round patch facing up, its rim ragged by `rag`."""
    ring = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        rr = r * (1 + rag * noise.noise(Vector((math.cos(a) * 2.0, math.sin(a) * 2.0, seed))))
        ring.append((math.cos(a) * rr, math.sin(a) * rr, z))
    for k in range(segs):
        part.face([(0, 0, z), ring[k], ring[(k + 1) % segs]], mat, up=True)


def limb(part, pts, rs, mat, segs=9):
    """A round limb along a polyline, tapering through radii `rs`, with a
    ball at each bend so the joints do not gape."""
    for k in range(len(pts) - 1):
        d = pts[k + 1] - pts[k]
        part.cylinder(pts[k], rs[k], d.length, mat, segs, caps=False, r_top=rs[k + 1], rot=rot_to(d))
        if k < len(pts) - 2 or rs[k + 1] > 0.03:
            part.ellipsoid(pts[k + 1], (rs[k + 1],) * 3, mat, segs, 5)


def bough(start, d, length, n, rng, wander=0.3, lift=0.0):
    """Points of a branch that wanders as it grows."""
    pts = [Vector(start)]
    d = Vector(d).normalized()
    for _ in range(n):
        d = (d + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1) + lift)) * wander).normalized()
        pts.append(pts[-1] + d * (length / n))
    return pts


def taper(r0, r1, n):
    return [r0 + (r1 - r0) * k / n for k in range(n + 1)]


def roots(part, mat, r, rng, n=5):
    """Roots flaring from the foot of the trunk into the ground."""
    for k in range(n):
        a = 2 * math.pi * k / n + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        far = rng.uniform(2.4, 3.2)
        limb(part, [Vector((0, 0, r * 1.5)), d * r * 1.3 + Vector((0, 0, r * 0.35)), d * r * far + Vector((0, 0, -0.05))],
             [r * 0.5, r * 0.36, r * 0.08], mat)


def leaves(part, c, d, size, mats, rng, n=6, spread=0.7, droop=0.0):
    """A fan of pointed leaves from `c` along `d`: each a flat diamond."""
    d = Vector(d).normalized()
    side = side_of(d)
    for k in range(n):
        t = (k - (n - 1) / 2) / max((n - 1) / 2, 1)
        way = (d + side * t * spread + Vector((0, 0, rng.uniform(-0.15, 0.25) - droop))).normalized()
        length = size * rng.uniform(0.75, 1.0)
        w = side_of(way) * length * 0.2
        mid = c + way * length * 0.4
        part.face([c, mid - w, c + way * length, mid + w], mats[k % len(mats)])


def lance(part, c, way, length, mat, droop):
    """A long narrow leaf (bamboo) that bends down towards its tip."""
    way = Vector(way).normalized()
    w = side_of(way) * length * 0.075
    mid = c + way * length * 0.4 + Vector((0, 0, -droop * 0.25))
    tip = c + way * length + Vector((0, 0, -droop))
    part.face([c, mid - w, tip, mid + w], mat)


def soil(name, M, r, rng):
    """The patch of earth and grass at a tree's foot (a child node)."""
    part = Part(name + "_soil")
    disc(part, r, 0.015, M["soil"], 0.25, rng.uniform(0, 50))
    for _ in range(int(r * 12)):
        a = rng.uniform(0, 2 * math.pi)
        rr = r * rng.uniform(0.45, 1.05)
        part.tuft((math.cos(a) * rr, math.sin(a) * rr, 0.0), rng.uniform(0.16, 0.32), [M["grass_a"], M["grass_b"]], rng)
    for _ in range(3):
        a = rng.uniform(0, 2 * math.pi)
        rr = r * rng.uniform(0.6, 0.95)
        s = rng.uniform(0.06, 0.12)
        lump(part, (math.cos(a) * rr, math.sin(a) * rr, 0.02), (s, s * 0.8, s * 0.6), M["rock"], rng, 8, 5)
    return part


# --- pines -----------------------------------------------------------------
def needles(part, M, c, d, length):
    """A spray of pine needles: thin blades fanning out from `c` along
    direction `d`, tipped up a little."""
    d = Vector(d).normalized()
    side = side_of(d)
    for k in range(7):
        t = (k - 3) / 3
        tip = c + (d + side * t * 0.55 + Vector((0, 0, 0.25 + 0.15 * abs(t)))).normalized() * length
        w = side * 0.02
        part.face([c - w, c + w, tip], M["pine_c"] if k % 2 else M["pine_b"])


def cloud(part, M, c, size, rng):
    """A flat cloud of needles, as painted: broad pads, dark beneath and
    lighter on top, fringed all round with sprays of needles so the edge
    reads as a pine and not a bush."""
    pads = []
    for _ in range(int(6 * size) + 3):
        o = Vector((rng.uniform(-1, 1) * 0.75 * size, rng.uniform(-1, 1) * 0.55 * size, rng.uniform(-0.05, 0.12)))
        r = rng.uniform(0.38, 0.55) * (0.7 + 0.3 * size)
        pads.append((c + o, r))
        lump(part, c + o, (r, r * 0.9, r * 0.3), rng.choice((M["pine_a"], M["pine_b"])), rng, 12, 5, 0.18)
        lump(part, c + o + Vector((0, 0, r * 0.12)), (r * 0.75, r * 0.68, r * 0.24), M["pine_c"], rng, 10, 4, 0.2)
    for p, r in pads:
        for k in range(9):
            a = 2 * math.pi * k / 9 + rng.uniform(-0.2, 0.2)
            d = Vector((math.cos(a), math.sin(a), 0))
            needles(part, M, p + d * r * 0.8 + Vector((0, 0, rng.uniform(-0.02, 0.06))), d, rng.uniform(0.24, 0.34))


def pine(name, M, rng, steps, radii, tiers, crown):
    """A pine: a bending trunk through `steps`, level boughs from it as
    (trunk point, heading in radians, length, cloud size), each ending in a
    cloud of needles (long ones carry a second cloud midway), and a crown."""
    part = Part(name)
    trunk = [Vector((0, 0, -0.1))]
    for s in steps:
        trunk.append(trunk[-1] + Vector(s))
    limb(part, trunk, radii, M["bark"], 10)
    roots(part, M["bark"], radii[0], rng)
    for at, heading, length, size in tiers:
        start = trunk[at]
        d = Vector((math.cos(heading), math.sin(heading), 0.22))
        pts = bough(start, d, length, 3, rng, 0.18, 0.3)
        pts[-1].z -= 0.1 * length
        limb(part, pts, taper(radii[at] * 0.55, 0.035, 3), M["bark"], 7)
        cloud(part, M, pts[-1] + Vector((0, 0, 0.15)), size, rng)
        if length > 1.8:
            cloud(part, M, pts[1] + Vector((0, 0, 0.22)), size * 0.65, rng)
    cloud(part, M, trunk[-1] + Vector((0, 0, 0.1)), crown, rng)
    return part


def pine_tall(M, rng):
    return pine("tree_pine_tall", M, rng,
                ((0.1, 0.0, 1.1), (0.35, 0.05, 1.0), (0.25, -0.05, 1.0), (-0.15, 0.05, 1.0), (-0.3, 0.0, 0.9),
                 (-0.1, 0.05, 0.9), (0.2, 0.0, 0.8), (0.25, -0.05, 0.7), (0.1, 0.0, 0.6)),
                (0.44, 0.37, 0.31, 0.27, 0.23, 0.19, 0.15, 0.11, 0.08, 0.05),
                ((3, -0.25, 3.2, 1.6), (3, 3.0, 2.9, 1.5), (4, 1.4, 2.2, 1.2), (5, 4.3, 2.4, 1.3),
                 (5, 0.5, 2.3, 1.3), (6, 2.5, 1.9, 1.1), (7, -0.7, 1.5, 1.0), (7, 3.6, 1.4, 0.9),
                 (8, 1.9, 0.9, 0.8)),
                1.1)


def pine_young(M, rng):
    return pine("tree_pine_young", M, rng,
                ((0.15, 0.0, 0.7), (0.25, 0.05, 0.6), (-0.1, -0.05, 0.6), (-0.25, 0.05, 0.6), (0.05, 0.0, 0.55),
                 (0.15, -0.05, 0.5)),
                (0.2, 0.17, 0.14, 0.12, 0.1, 0.075, 0.05),
                ((2, -0.1, 1.5, 1.0), (2, 3.2, 1.3, 0.95), (3, 1.7, 1.0, 0.85), (4, 4.5, 1.1, 0.85),
                 (5, 0.6, 0.8, 0.75)),
                0.95)


# --- bamboo ----------------------------------------------------------------
def bamboo(M, rng):
    """A grove of bamboo: culms ringed at each node, leaning a little out
    from the clump and bowing as they rise; short branches in their upper
    half carry drooping sprays of long narrow leaves."""
    part = Part("tree_bamboo")
    mats = (M["bamboo_leaf"], M["bamboo_leaf_light"])
    for _ in range(22):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random())
        base = Vector((math.cos(a) * r * 1.2, math.sin(a) * r * 0.9, -0.05))
        h = rng.uniform(5.0, 7.2) * (1.0 - 0.15 * r)
        rad = rng.uniform(0.035, 0.055)
        lean = Vector((base.x * 0.07 + rng.uniform(-0.04, 0.04), base.y * 0.07 + rng.uniform(-0.04, 0.04), 1.0)).normalized()
        out = Vector((lean.x, lean.y, 0))
        n = int(h / 0.4)
        pts = [base + lean * h * (i / n) + out * h * 0.9 * (i / n) ** 2 for i in range(n + 1)]
        for i in range(n):
            t = i / n
            d = pts[i + 1] - pts[i]
            r0 = rad * (1 - 0.4 * t)
            part.cylinder(pts[i], r0, d.length, M["bamboo"], 7, caps=False, r_top=rad * (1 - 0.4 * (i + 1) / n), rot=rot_to(d))
            part.cylinder(pts[i + 1] - d.normalized() * 0.015, r0 * 1.18, 0.03, M["bamboo_node"], 7, rot=rot_to(d))
            if t > 0.3:
                turn = rng.uniform(0, 2 * math.pi)
                way = (Vector((math.cos(turn), math.sin(turn), 0)) + d.normalized() * 0.8).normalized()
                twig = pts[i + 1] + way * rng.uniform(0.35, 0.6)
                limb(part, [pts[i + 1], twig], [0.008, 0.004], M["bamboo"], 4)
                for q in (pts[i + 1] + way * 0.2, twig):
                    for k in range(7):
                        fan = 2 * math.pi * k / 7 + rng.uniform(-0.3, 0.3)
                        lw = (way + Vector((math.cos(fan), math.sin(fan), -0.2)) * 0.9).normalized()
                        lance(part, q, lw, rng.uniform(0.32, 0.46), mats[k % 2], rng.uniform(0.08, 0.16))
        tip = pts[-1]
        for k in range(11):
            fan = 2 * math.pi * k / 11 + rng.uniform(-0.3, 0.3)
            lw = Vector((math.cos(fan), math.sin(fan), 0.6))
            lance(part, tip, lw, rng.uniform(0.36, 0.5), mats[k % 2], rng.uniform(0.1, 0.2))
    for _ in range(22):
        a = rng.uniform(0, 2 * math.pi)
        rr = rng.uniform(0.2, 1.4)
        part.tuft((math.cos(a) * rr * 1.1, math.sin(a) * rr * 0.85, 0.0), rng.uniform(0.25, 0.45),
                  [M["bamboo_leaf"], M["grass_a"]], rng, 5)
    return part


# --- leafy trees -----------------------------------------------------------
def clump(part, M, p, r, light, rng):
    """A clump of leaves: a lumpy mass, a lighter cap where the sun falls,
    and a ragged fringe of leaves round it so the edge is not smooth."""
    lump(part, p, (r, r * 0.95, r * 0.78), M["foliage_dark"] if light < 0.2 else M["foliage"], rng, 14, 8, 0.2, 0.8)
    if light > 0.0:
        lump(part, p + Vector((0.08 * r, -0.12 * r, r * 0.32)), (r * 0.66, r * 0.62, r * 0.5), M["foliage_light"], rng, 12, 6, 0.22)
    for k in range(9):
        a = 2 * math.pi * k / 7 + rng.uniform(-0.25, 0.25)
        d = Vector((math.cos(a), math.sin(a), rng.uniform(-0.3, 0.4)))
        root = p + Vector((d.x * r * 0.85, d.y * r * 0.85, d.z * r * 0.6))
        leaves(part, root, d, r * 0.42, (M["leaf_green"], M["leaf_green_light"]), rng, 4, 0.9)


def canopy(part, M, centre, radii, count, size, rng, low=-0.35):
    """A dome of clumps over an ellipsoid shell (open a little beneath, so
    the limbs show), filled inside so it cannot be seen through."""
    lump(part, centre, (radii[0] * 0.8, radii[1] * 0.8, radii[2] * 0.7), M["foliage_dark"], rng, 14, 8, 0.2)
    for i in range(count):
        # Spread evenly over the shell (a spiral), then jitter.
        z = 1 - (1 - low) * (i + 0.5) / count
        a = i * 2.39996 + rng.uniform(-0.3, 0.3)
        ring = math.sqrt(max(0.0, 1 - z * z))
        d = Vector((ring * math.cos(a), ring * math.sin(a), z))
        p = centre + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * rng.uniform(0.82, 1.0)
        clump(part, M, p, size * rng.uniform(0.8, 1.15), z + 0.2 * (-d.y), rng)


def broad(M, rng):
    """A broad leafy tree: a stout trunk forking at head height into five
    limbs that spread up and out, under a dome of leafy clumps."""
    part = Part("tree_broad")
    trunk = [Vector(p) for p in ((0, 0, -0.1), (0.05, 0.0, 1.0), (0.12, 0.04, 2.0), (0.1, 0.02, 2.5))]
    limb(part, trunk, (0.48, 0.41, 0.36, 0.33), M["bark"], 11)
    roots(part, M["bark"], 0.48, rng, 6)
    fork = trunk[-1]
    for k in range(5):
        a = 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 1.0))
        pts = bough(fork, d, rng.uniform(2.6, 3.2), 4, rng, 0.15, 0.2)
        limb(part, pts, taper(0.2, 0.05, 4), M["bark"], 8)
        for j in (2, 3):
            side = (pts[j] - pts[j - 1]).normalized() + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0.3))
            twig = bough(pts[j], side, 1.1, 2, rng, 0.2)
            limb(part, twig, taper(0.06, 0.02, 2), M["bark"], 6)
    canopy(part, M, Vector((0.1, 0.0, 5.0)), (3.4, 3.1, 2.3), 95, 0.7, rng)
    return part


def shrub(M, rng):
    """A round shrub: a few stems at the foot under a mound of clumps."""
    part = Part("tree_shrub")
    for k in range(5):
        a = 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 1.0))
        limb(part, bough((0, 0, -0.05), d, 0.6, 2, rng, 0.2), (0.05, 0.035, 0.02), M["bark"], 6)
    canopy(part, M, Vector((0.0, 0.0, 0.62)), (1.05, 0.95, 0.6), 34, 0.32, rng, low=-0.45)
    return part


# --- plum in flower ----------------------------------------------------------
def flower(part, c, r, mat, rng):
    """A plum blossom: five round petals in a cup, facing roughly up and
    out, with a dark eye."""
    c = Vector(c)
    n = Vector((rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), 1.0)).normalized()
    a = side_of(n) if abs(n.z) < 0.99 else Vector((1, 0, 0))
    a = (a - n * a.dot(n)).normalized()
    b = n.cross(a)
    turn = rng.uniform(0, 2 * math.pi)
    for k in range(5):
        t = turn + 2 * math.pi * k / 5
        d = a * math.cos(t) + b * math.sin(t)
        s = a * -math.sin(t) + b * math.cos(t)
        cup = n * r * 0.25
        part.face([c, c + d * r * 0.45 - s * r * 0.4 + cup * 0.5, c + d * r + cup,
                   c + d * r * 0.45 + s * r * 0.4 + cup * 0.5], mat)


def plum(M, rng):
    """A plum in flower: a short gnarled trunk, dark crooked branches that
    fork and fork again into thin twigs, pink blossom and red buds along
    the outer branches."""
    part = Part("tree_plum")
    bark = M["bark_dark"]
    trunk = [Vector(p) for p in ((0, 0, -0.1), (0.22, 0.0, 0.6), (0.05, 0.05, 1.2), (0.28, -0.05, 1.75))]
    limb(part, trunk, (0.27, 0.22, 0.19, 0.16), bark, 10)
    roots(part, bark, 0.27, rng, 5)
    petals = (M["blossom"], M["blossom"], M["blossom_light"])

    def blossom_on(q, few):
        for _ in range(1 if few else rng.randint(1, 2)):
            o = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1))).normalized() * rng.uniform(0.04, 0.1)
            flower(part, q + o, rng.uniform(0.075, 0.095), rng.choice(petals), rng)
        if rng.random() < 0.3:
            o = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0, 1))).normalized() * 0.08
            part.ellipsoid(q + o, (0.02, 0.02, 0.026), M["bud"], 6, 4)

    def twig(p, d, length):
        """A thin straight shoot with blossom along it, as plums flower."""
        d = Vector(d).normalized()
        tip = p + d * length
        limb(part, [p, tip], [0.016, 0.006], bark, 4)
        for k in (1, 3):
            blossom_on(p + d * length * k / 3, k < 3)

    def grow(p, d, length, r, depth):
        pts = bough(p, d, length, 3, rng, 0.3, 0.2)
        limb(part, pts, taper(r, r * 0.6, 3), bark, max(4, 8 - 2 * depth))
        if depth >= 2:
            for q in pts[1:]:
                for _ in range(1):
                    way = (d.normalized() + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.0, 1.0)))).normalized()
                    twig(q, way, rng.uniform(0.35, 0.6))
            return
        for _ in range(rng.randint(2, 3)):
            nd = (d.normalized() + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.0, 0.7))) * 0.7).normalized()
            grow(pts[rng.randint(1, 3)], nd, length * 0.65, r * 0.6, depth + 1)
        for q in pts[2:]:
            way = (d.normalized() + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0.8))).normalized()
            twig(q, way, rng.uniform(0.3, 0.5))

    for heading, rise, length in ((2.7, 0.7, 1.7), (0.1, 0.65, 1.8), (1.4, 1.3, 1.5), (4.3, 0.9, 1.4), (3.6, 1.5, 1.3)):
        grow(trunk[-1], Vector((math.cos(heading), math.sin(heading), rise)), length, 0.085, 0)
    return part


# --- output ------------------------------------------------------------------
TREES = (("pine_tall", pine_tall, 1.5), ("pine_young", pine_young, 1.0), ("bamboo", bamboo, 1.7),
         ("broad", broad, 1.8), ("plum", plum, 1.1), ("shrub", shrub, 1.05))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    kit.clear_scene()
    M = kit.materials(kit.load_table(), WEAR)
    for k, (name, make, soil_r) in enumerate(TREES):
        tree = make(M, random.Random(10 + k)).build()
        tree.location = (SLOTS[name][0], SLOTS[name][1], 0.0)
        patch = soil("tree_" + name, M, soil_r, random.Random(50 + k)).build()
        patch.parent = tree
    out = os.path.join(out_dir, "trees.glb")
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


main()
