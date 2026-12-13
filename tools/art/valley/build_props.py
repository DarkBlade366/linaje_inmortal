"""The valley's small pieces, built from the painted reference (art_bases/map/props.jpeg).

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_props.py -- <art_dir> <out_dir>

Writes props.glb: seven pieces standing apart, each its own node with its
pivot at its foot, so the valley can copy them wherever it wants:
  prop_boulders      - three mossy boulders, the tallest about 1.6 m;
  prop_stones        - a cluster of round river stones and pebbles;
  prop_stone_lantern - a stone lantern about 2.1 m tall, lit inside;
  prop_post_lantern  - a lit wooden lantern under a tiled cap, hung from
                       the arm of a post about 2.7 m tall;
  prop_red_lantern   - a round red paper lantern hung from a bent pole;
  prop_fence         - one length of rail fence, 3 m between posts, with
                       crossed braces lashed with rope;
  prop_shrine        - a small stone shrine under a tiled roof, an incense
                       pot inside.
Every piece but the fence and the red lantern has a child node
<name>_soil: the patch of earth and grass at its foot.

Metres, Z up, the front facing -Y (in Godot it faces +Z).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from mathutils import Vector  # noqa: E402

import kit  # noqa: E402
from kit import Part  # noqa: E402
from kit_nature import limb, lump, rot_to, soil  # noqa: E402
from kit_roof import GableRoof  # noqa: E402

WEAR = "_worn"
# Where each piece stands in the booth (Blender plan x, y), in two rows.
SLOTS = {
    "boulders": (-6.0, 3.0), "stones": (-2.0, 3.0), "stone_lantern": (1.6, 3.0), "post_lantern": (4.6, 3.0),
    "red_lantern": (-6.0, -3.0), "fence": (-1.2, -3.0), "shrine": (3.6, -3.0),
}
ALONG_X = (0, 90, 0)


def underside(part, start, drop, mat):
    """Gives the faces added since `start` (a thin roof) an underside
    `drop` below, facing down, so the roof is not hollow seen from below."""
    for vs, _, _ in list(part.faces[start:]):
        part.faces.append(([v - Vector((0, 0, drop)) for v in reversed(vs)], mat, None))


def cap(part, c, half, z0, h, mat, under, lift=0.08, n=6, rows=6):
    """A square stone cap with concave slopes rising to a point and the
    corners turned up, as on the stone lantern."""
    cx, cy = c
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))

    def ring(t):
        s = half * (1 - t) + 0.04 * t
        z = z0 + h * t ** 1.7
        pts = []
        for k in range(4):
            a, b = corners[k], corners[(k + 1) % 4]
            for j in range(n):
                u = j / n
                x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
                pts.append(Vector((cx + x * s, cy + y * s, z + lift * abs(2 * u - 1) ** 4 * (1 - t) ** 2)))
        return pts

    rings = [ring(i / rows) for i in range(rows + 1)]
    m = 4 * n
    for i in range(rows):
        for k in range(m):
            q = (k + 1) % m
            part.face([rings[i][k], rings[i][q], rings[i + 1][q], rings[i + 1][k]], mat, up=True)
    part.face(rings[-1], mat, up=True)
    rim = [p - Vector((0, 0, 0.06)) for p in rings[0]]
    for k in range(m):
        q = (k + 1) % m
        part.face([rim[k], rim[q], rings[0][q], rings[0][k]], mat)
    centre = Vector((cx, cy, z0 - 0.06))
    for k in range(m):
        part.face([centre, rim[(k + 1) % m], rim[k]], under)


def tiled_cap(part, M, xe, ye, z0, hr, origin, ridge):
    """A small tiled gable roof: tiles, a ridge, rolls down the gable edges
    and a plain underside."""
    roof = GableRoof(xe=xe, ye=ye, z0=z0, hr=hr, sag=0.25, lift=0.12 * xe, origin=origin)
    start = len(part.faces)
    roof.surface(part, M["roof_tiles_small"], rows=6, step=0.12)
    underside(part, start, 0.035, M["soffit"])
    roof.ridges(part, M, main=ridge, roll_r=ridge[0] * 0.4, tips=False, barge=0.0)
    return roof


def lash(part, M, c, axis, r):
    """A few turns of rope round a pole at `c`."""
    for k in (-1, 0, 1):
        part.cylinder(Vector(c) + Vector(axis).normalized() * (k * 0.035 - 0.012), r + 0.012, 0.024, M["cord"], 10,
                      rot=rot_to(axis))


# --- stones -------------------------------------------------------------------
def mossy(part, M, c, r, rng):
    """An angular boulder; its texture is stained green with moss."""
    lump(part, c, r, M["rock"], rng, 8, 6, 0.32, 0.3)


def boulders(M, rng):
    part = Part("prop_boulders")
    mossy(part, M, (-0.25, 0.15, 0.55), (0.62, 0.5, 1.05), rng)
    mossy(part, M, (0.55, 0.05, 0.3), (0.5, 0.45, 0.68), rng)
    mossy(part, M, (0.05, -0.45, 0.12), (0.36, 0.3, 0.3), rng)
    for _ in range(14):
        a = rng.uniform(0, 2 * math.pi)
        rr = rng.uniform(0.7, 1.3)
        part.tuft((math.cos(a) * rr, math.sin(a) * rr * 0.8, 0.0), rng.uniform(0.25, 0.45), [M["grass_a"], M["grass_b"]],
                  rng)
    return part


def stones(M, rng):
    part = Part("prop_stones")
    for (x, y, rx, ry, rz) in ((-0.35, 0.1, 0.42, 0.34, 0.26), (0.3, 0.2, 0.3, 0.26, 0.2), (0.25, -0.28, 0.32, 0.25, 0.18),
                               (-0.1, -0.4, 0.18, 0.15, 0.11)):
        lump(part, (x, y, rz * 0.45), (rx, ry, rz), M["pebble"], rng, 14, 8, 0.12, 0.5)
        if rx > 0.25:
            lump(part, (x, y, rz * 0.75), (rx * 0.6, ry * 0.6, rz * 0.7), M["moss"], rng, 14, 8, 0.12, 0.5)
    for _ in range(9):
        a = rng.uniform(0, 2 * math.pi)
        rr = rng.uniform(0.5, 0.95)
        s = rng.uniform(0.04, 0.08)
        lump(part, (math.cos(a) * rr, math.sin(a) * rr * 0.8, s * 0.3), (s, s * 0.8, s * 0.55), M["pebble"], rng, 8, 5,
             0.15, 0.6)
    for _ in range(8):
        a = rng.uniform(0, 2 * math.pi)
        rr = rng.uniform(0.6, 1.0)
        part.tuft((math.cos(a) * rr, math.sin(a) * rr * 0.8, 0.0), rng.uniform(0.2, 0.32), [M["grass_a"], M["grass_b"]],
                  rng)
    return part


# --- lanterns -----------------------------------------------------------------
def stone_lantern(M, rng):
    """Square plinth in two steps, a carved collar, a tall shaft with a band,
    a platform, a firebox with lit windows, a pointed cap and a finial."""
    part = Part("prop_stone_lantern")
    S = M["stone_light"]
    part.box((-0.36, -0.36, 0.0), (0.36, 0.36, 0.14), S)
    part.box((-0.29, -0.29, 0.14), (0.29, 0.29, 0.27), S)
    part.cylinder((0, 0, 0.27), 0.27, 0.12, S, 16, r_top=0.17)
    for k in range(8):
        a = 2 * math.pi * k / 8
        part.ellipsoid((math.cos(a) * 0.22, math.sin(a) * 0.22, 0.32), (0.07, 0.07, 0.06), S, 8, 5)
    part.box((-0.12, -0.12, 0.39), (0.12, 0.12, 1.08), S)
    part.box((-0.16, -0.16, 0.7), (0.16, 0.16, 0.77), S)
    part.box((-0.27, -0.27, 1.08), (0.27, 0.27, 1.18), S)
    part.box((-0.2, -0.2, 1.18), (0.2, 0.2, 1.22), S)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        part.box((sx * 0.2 - 0.035, sy * 0.2 - 0.035, 1.22), (sx * 0.2 + 0.035, sy * 0.2 + 0.035, 1.56), S)
    part.box((-0.17, -0.17, 1.24), (0.17, 0.17, 1.54), M["paper"])
    for sx, sy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        part.box_at((sx * 0.175, sy * 0.175, 1.39), (0.02 if sx else 0.34, 0.02 if sy else 0.34, 0.025), S)
    part.box((-0.25, -0.25, 1.56), (0.25, 0.25, 1.61), S)
    cap(part, (0, 0), 0.4, 1.66, 0.3, S, S, 0.09)
    part.cylinder((0, 0, 1.92), 0.05, 0.08, S, 10)
    part.ellipsoid((0, 0, 2.06), (0.08, 0.08, 0.09), S, 12, 7)
    part.cylinder((0, 0, 2.13), 0.04, 0.08, S, 10, r_top=0.0)
    return part


def post_lantern(M, rng):
    """A rough square post with an arm at the top; from the arm hangs a
    lantern of dark wood and lit paper with a small tiled cap."""
    part = Part("prop_post_lantern")
    W = M["wood_dark"]
    part.box((-0.08, -0.08, -0.05), (0.08, 0.08, 2.75), M["timber_dark"])
    part.box((-0.85, -0.06, 2.42), (0.2, 0.06, 2.54), M["timber_dark"])
    part.box_at((-0.22, 0, 2.27), (0.07, 0.07, 0.42), M["timber_dark"], (0, 45, 0))
    lash(part, M, (0, 0, 2.48), (1, 0, 0), 0.085)
    x = -0.6
    part.cylinder((x, 0, 2.28), 0.01, 0.14, M["cord"], 6)
    tiled_cap(part, M, 0.28, 0.28, 2.18, 0.14, (x, 0), (0.06, 0.05, 0.03))
    lo, hi = 1.66, 2.16
    part.box((x - 0.2, -0.2, hi - 0.03), (x + 0.2, 0.2, hi), W)
    part.box((x - 0.2, -0.2, lo), (x + 0.2, 0.2, lo + 0.04), W)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        part.box((x + sx * 0.17 - 0.025, sy * 0.17 - 0.025, lo), (x + sx * 0.17 + 0.025, sy * 0.17 + 0.025, hi), W)
    part.box((x - 0.15, -0.15, lo + 0.04), (x + 0.15, 0.15, hi - 0.03), M["paper"])
    for sx, sy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        for z in (lo + 0.17, lo + 0.31):
            part.box_at((x + sx * 0.155, sy * 0.155, z), (0.015 if sx else 0.3, 0.015 if sy else 0.3, 0.018), W)
        part.box_at((x + sx * 0.155, sy * 0.155, (lo + hi) / 2), (0.015 if sx else 0.018, 0.015 if sy else 0.018, 0.46), W)
    return part


def red_lantern(M, rng):
    """A bent pole crooked over at the top; from its tip a cord holds a round
    red paper lantern ribbed in black, with gold caps and a gold tassel."""
    part = Part("prop_red_lantern")
    pole = [Vector(p) for p in ((0, 0, -0.05), (0.06, 0, 1.0), (0.0, 0, 1.9), (0.1, 0, 2.55))]
    limb(part, pole, (0.06, 0.055, 0.05, 0.045), M["timber_dark"], 8)
    arm = [Vector(p) for p in ((-0.05, 0, 2.35), (0.4, 0, 2.62), (0.85, 0, 2.74), (1.2, 0, 2.8))]
    limb(part, arm, (0.04, 0.035, 0.03, 0.025), M["timber_dark"], 7)
    lash(part, M, (0.02, 0, 2.38), (0.2, 0, 1), 0.05)
    lash(part, M, (1.0, 0, 2.77), (1, 0, 0.12), 0.027)
    x, zc, rx, rz = 1.0, 1.92, 0.3, 0.27
    part.cylinder((x, 0, zc + rz + 0.02), 0.008, 2.77 - (zc + rz + 0.02), M["cord"], 6)
    part.ellipsoid((x, 0, zc), (rx, rx, rz), M["lantern_red"], 20, 12)
    for k in range(10):
        a = 2 * math.pi * k / 10
        pts = [Vector((x + math.cos(a) * rx * 1.01 * math.sin(t), math.sin(a) * rx * 1.01 * math.sin(t),
                       zc - rz * 1.01 * math.cos(t))) for t in (math.pi * i / 10 for i in range(1, 10))]
        part.sweep_round(pts, 0.006, M["lacquer"], 5, 0.0)
    for z, s in ((zc + rz - 0.03, 1), (zc - rz - 0.02, -1)):
        part.cylinder((x, 0, z), 0.12, 0.05, M["gold"], 14)
        part.cylinder((x, 0, z + (0.05 if s > 0 else 0)), 0.12, 0.015, M["lacquer"], 14)
    part.cylinder((x, 0, zc - rz - 0.14), 0.012, 0.12, M["gold"], 6)
    part.cylinder((x, 0, zc - rz - 0.42), 0.045, 0.28, M["gold"], 10, r_top=0.018)
    return part


# --- fence and shrine ---------------------------------------------------------
def fence(M, rng):
    """Two round posts 3 m apart, a top and a bottom rail running past them,
    and two crossed braces between the rails, every joint lashed."""
    part = Part("prop_fence")
    T = M["timber"]
    for sx in (-1.5, 1.5):
        part.cylinder((sx, 0, -0.05), 0.09, 1.3, T, 10)
        part.ellipsoid((sx, 0, 1.25), (0.09, 0.09, 0.04), T, 10, 4)
    for z in (0.32, 0.98):
        part.cylinder((-1.75, -0.12, z), 0.055, 3.5, T, 9, rot=ALONG_X)
        for sx in (-1.5, 1.5):
            lash(part, M, (sx, -0.12, z), (0, 0, 1), 0.09)
    for x0, x1 in ((-1.4, 0.0), (0.0, 1.4)):
        for za, zb in ((0.32, 0.98), (0.98, 0.32)):
            a, b = Vector((x0, -0.2, za)), Vector((x1, -0.2, zb))
            d = b - a
            part.cylinder(a, 0.04, d.length, T, 8, rot=rot_to(d))
        lash(part, M, ((x0 + x1) / 2, -0.2, 0.65), (0, 1, 0), 0.04)
    for _ in range(10):
        x = rng.uniform(-1.7, 1.7)
        part.tuft((x, rng.uniform(-0.3, 0.2), 0.0), rng.uniform(0.2, 0.38), [M["grass_a"], M["grass_b"]], rng)
    return part


def shrine(M, rng):
    """A stone base with a step, three stone walls open to the front, a
    lintel, a small tiled roof and a bronze incense pot inside."""
    part = Part("prop_shrine")
    S, P = M["stone_light"], M["plinth"]
    part.box((-0.66, -0.5, 0.0), (0.66, 0.55, 0.3), P)
    part.box((-0.35, -0.78, 0.0), (0.35, -0.5, 0.15), P)
    part.box((-0.5, 0.3, 0.3), (0.5, 0.45, 1.2), S)
    for sx in (-1, 1):
        part.box((sx * 0.5 - 0.08, -0.38, 0.3), (sx * 0.5 + 0.08, 0.45, 1.2), S)
    part.box((-0.58, -0.42, 1.12), (0.58, -0.3, 1.24), S)
    roof = tiled_cap(part, M, 0.78, 0.66, 1.26, 0.42, (0, 0.03), (0.12, 0.1, 0.06))
    for sx in (-1, 1):
        roof.gable_wall(part, S, sx * 0.55, 0.38, 1.2, below=0.05)
    part.cylinder((0, 0.05, 0.3), 0.14, 0.04, S, 12)
    for a in (0.5, 2.6, 4.7):
        part.cylinder((math.cos(a) * 0.07, 0.05 + math.sin(a) * 0.07, 0.34), 0.02, 0.05, M["bronze"], 6)
    part.ellipsoid((0, 0.05, 0.46), (0.11, 0.11, 0.08), M["bronze"], 14, 8)
    part.cylinder((0, 0.05, 0.52), 0.085, 0.03, M["bronze"], 14)
    part.cylinder((0, 0.05, 0.55), 0.08, 0.005, M["ash"], 14)
    for k in range(3):
        part.cylinder(((k - 1) * 0.03, 0.05, 0.55), 0.006, 0.2, M["incense"], 5)
        part.ellipsoid(((k - 1) * 0.03, 0.05, 0.75), (0.01, 0.01, 0.01), M["ember"], 5, 3)
    return part


# --- output -------------------------------------------------------------------
PROPS = (("boulders", boulders, 1.2), ("stones", stones, 0.95), ("stone_lantern", stone_lantern, 0.6),
         ("post_lantern", post_lantern, 0.4), ("red_lantern", red_lantern, 0.0), ("fence", fence, 0.0),
         ("shrine", shrine, 0.95))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    kit.clear_scene()
    M = kit.materials(kit.load_table(), WEAR)
    for k, (name, make, soil_r) in enumerate(PROPS):
        piece = make(M, random.Random(20 + k)).build()
        piece.location = (SLOTS[name][0], SLOTS[name][1], 0.0)
        if soil_r:
            soil("prop_" + name, M, soil_r, random.Random(60 + k)).build().parent = piece
    out = os.path.join(out_dir, "props.glb")
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


main()
