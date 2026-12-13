"""The family storehouse, built from the painted reference.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_storehouse.py -- <art_dir> <out_dir>

Writes storehouse.glb. The reference is art_bases/map/storehouse.jpeg: a
wooden granary raised on short stone pillars so air passes underneath;
walls of weathered vertical planks held by a post-and-beam frame; a tiled
gable roof with upturned ends; a plank door with a padlock and a blank
plaque in the middle of the long side, reached by wooden steps; a barred
vent high on each gable. Round it: sacks of grain, baskets of herbs, a
barrel and a handcart.

Metres, Z up, the front (the door) facing -Y (in Godot it faces +Z).
Origin: the middle of the building at ground level.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from mathutils import Vector  # noqa: E402

import kit  # noqa: E402
from kit import Part  # noqa: E402
from kit_roof import GableRoof  # noqa: E402

WEAR = "_worn"

BX, BY = 3.0, 2.0           # half length and half depth of the body
PILLAR = 0.65               # height of the stone pillars
FLOOR = 0.9                 # floor level (pillars plus the sill beams)
TOP = 3.2                   # top of the walls
DOOR = 0.55                 # half width of the door
DOOR_TOP = 2.75
ROOF = dict(xe=3.65, ye=2.95, z0=3.2, hr=1.75, sag=0.25, lift=0.4)
STEPS = 4
STEP_RUN = 0.3


def build_roof(M, roof):
    part = Part("roof")
    roof.surface(part, M["roof_tiles"])
    kit.solidify(part.build(), 0.16, M["soffit"])
    part = Part("ridges")
    roof.ridges(part, M, barge=0.26)
    roof.eave_details(part, M)
    part.build()


def build_body(M, roof):
    part = Part("body")
    W, D, PL = M["timber"], M["timber_dark"], M["planks"]
    # Stone pillars, a little narrower at the top.
    for x in (-2.75, -0.9, 0.9, 2.75):
        for y in (-1.75, 1.75):
            a, b = 0.24, 0.19
            part.hexa([(x - a, y - a, 0), (x + a, y - a, 0), (x + a, y + a, 0), (x - a, y + a, 0),
                       (x - b, y - b, PILLAR), (x + b, y - b, PILLAR), (x + b, y + b, PILLAR),
                       (x - b, y + b, PILLAR)], M["cut_stone"])
    # Sill frame and floor.
    for sy in (-1, 1):
        part.box((-BX - 0.2, sy * BY - 0.14, PILLAR), (BX + 0.2, sy * BY + 0.14, FLOOR), D)
    for sx in (-1, 1):
        part.box((sx * BX - 0.14, -BY - 0.2, PILLAR), (sx * BX + 0.14, BY + 0.2, FLOOR), D)
    for x in (-1.8, -0.6, 0.6, 1.8):
        part.box((x - 0.08, -BY - 0.22, PILLAR + 0.04), (x + 0.08, BY + 0.22, FLOOR - 0.04), D)
    part.box((-BX, -BY, FLOOR - 0.05), (BX, BY, FLOOR), PL)
    # Plank walls; the front one leaves room for the door.
    t = 0.05
    part.box((-BX, BY - t, FLOOR), (BX, BY + t, TOP), PL)
    for sx in (-1, 1):
        a, b = sorted((sx * (BX - t), sx * (BX + t)))
        part.box((a, -BY, FLOOR), (b, BY, TOP), PL)
        roof.gable_wall(part, PL, sx * (BX + t), BY, TOP, below=0.08)
        a, b = sorted((sx * DOOR, sx * BX))
        part.box((a, -BY - t, FLOOR), (b, -BY + t, TOP), PL)
    part.box((-DOOR, -BY - t, DOOR_TOP), (DOOR, -BY + t, TOP), PL)
    # Post-and-beam frame laid on the planks.
    o = t + 0.05
    posts = [(sx * BX, sy * BY) for sx in (-1, 1) for sy in (-1, 1)]
    posts += [(sx * (DOOR + 0.1), -BY) for sx in (-1, 1)] + [(sx * 1.6, BY) for sx in (-1, 1)]
    posts += [(sx * BX, 0.0) for sx in (-1, 1)]
    for x, y in posts:
        part.box_at((x, y, (FLOOR + TOP) / 2), (0.22, 0.22, TOP - FLOOR), W)
    for z, h in ((1.65, 0.14), (2.45, 0.14), (TOP - 0.1, 0.22)):
        for sy in (-1, 1):
            spans = [(-BX, BX)]
            if sy < 0 and z < DOOR_TOP:       # the front bands stop at the door
                spans = [(-BX, -DOOR - 0.1), (DOOR + 0.1, BX)]
            for x0, x1 in spans:
                part.box((x0, sy * (BY + o) - 0.05, z - h / 2), (x1, sy * (BY + o) + 0.05, z + h / 2), W)
        for sx in (-1, 1):
            part.box((sx * (BX + o) - 0.05, -BY, z - h / 2), (sx * (BX + o) + 0.05, BY, z + h / 2), W)
    for sx in (-1, 1):
        x = sx * (BX + t + 0.03)
        part.box_at((x, 0, TOP + 0.08), (0.08, 2 * BY + 0.3, 0.2), D)
        # Barred vent high on the gable.
        vz = TOP + 0.62
        part.box_at((x + sx * 0.01, 0, vz), (0.04, 0.62, 0.42), M["lacquer"])
        part.box_at((x + sx * 0.03, 0, vz + 0.24), (0.06, 0.78, 0.08), W)
        part.box_at((x + sx * 0.03, 0, vz - 0.24), (0.06, 0.78, 0.08), W)
        for yy in (-0.2, -0.07, 0.07, 0.2):
            part.box_at((x + sx * 0.04, yy, vz), (0.04, 0.04, 0.42), D)
    # Door, its frame, the padlock and the blank plaque above.
    y = -BY - t - 0.01
    u0, v0, u1, v1 = 0, 0, 1, 1
    vs = [(-DOOR, y, FLOOR), (DOOR, y, FLOOR), (DOOR, y, DOOR_TOP), (-DOOR, y, DOOR_TOP)]
    part.face(vs, M["plank_door"], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    part.box((-DOOR - 0.1, y - 0.08, DOOR_TOP), (DOOR + 0.1, y + 0.06, DOOR_TOP + 0.14), W)
    part.box((-DOOR - 0.05, y - 0.06, FLOOR - 0.02), (DOOR + 0.05, y + 0.06, FLOOR + 0.06), W)
    # Padlock: a hasp across the door edge, the shackle through its staple,
    # the body hanging below.
    I = M["iron"]
    part.box_at((0.42, y - 0.015, 1.86), (0.3, 0.02, 0.07), I)
    part.box_at((0.47, y - 0.04, 1.86), (0.03, 0.05, 0.09), I)
    for dx in (-0.032, 0.032):
        part.cylinder((0.47 + dx, y - 0.075, 1.74), 0.011, 0.12, I, 8)
    part.cylinder((0.43, y - 0.075, 1.86), 0.011, 0.08, I, 8, rot=(0, 90, 0))
    part.box_at((0.47, y - 0.075, 1.68), (0.12, 0.05, 0.12), I)
    part.cylinder((0.47, y - 0.1, 1.67), 0.012, 0.01, M["lacquer"], 8, rot=(90, 0, 0))
    part.box_at((0.0, y - 0.07, 3.0), (1.1, 0.05, 0.34), D)
    part.box_at((0.0, y - 0.1, 3.0), (0.96, 0.03, 0.24), W)
    part.build()


def build_steps(M):
    part = Part("steps")
    W, D = M["timber"], M["timber_dark"]
    y_top = -BY - 0.12
    run = STEPS * STEP_RUN + 0.1
    ang = math.degrees(math.atan2(FLOOR, run))
    length = math.hypot(FLOOR, run) + 0.1
    for sx in (-1, 1):
        part.box_at((sx * 0.5, y_top - run / 2, FLOOR / 2), (0.08, length, 0.2), D, rot=(ang, 0, 0))
    for i in range(STEPS):
        z = FLOOR * (STEPS - i) / (STEPS + 1)
        yy = y_top - (i + 0.6) * STEP_RUN
        part.box_at((0, yy, z), (0.92, 0.24, 0.05), W)
    part.build()


def build_yard(M, rng):
    part = Part("yard")
    # A patch of packed earth with a ragged edge.
    ring = []
    for k in range(28):
        a = 2 * math.pi * k / 28
        r = rng.uniform(0.9, 1.05)
        ring.append((math.cos(a) * 4.6 * r, math.sin(a) * 3.8 * r - 0.5, 0.01))
    part.face(ring, M["earth"], up=True)
    grass = [M["grass_a"], M["grass_b"]]
    for x in (-2.75, -0.9, 0.9, 2.75):
        for y in (-1.75, 1.75):
            for _ in range(2):
                part.tuft((x + rng.uniform(-0.35, 0.35), y + rng.uniform(-0.35, 0.35), 0.0),
                          rng.uniform(0.22, 0.34), grass, rng, 6)
    for _ in range(18):
        a = rng.uniform(0, 2 * math.pi)
        part.tuft((math.cos(a) * 4.3, math.sin(a) * 3.5 - 0.5, 0.0), rng.uniform(0.25, 0.4), grass, rng, 6)
    part.build()


def build_props(M, rng):
    part = Part("props")
    W, D = M["timber"], M["timber_dark"]
    # Sacks of grain piled by the steps: three below, two on top.
    for x, y, z in ((-1.95, -2.85, 0.14), (-1.4, -2.9, 0.14), (-2.5, -2.8, 0.14),
                    (-1.67, -2.86, 0.38), (-2.22, -2.83, 0.38)):
        part.ellipsoid((x, y, z), (0.27, 0.4, 0.16), M["sack"], 18, 10)
        part.ellipsoid((x, y - 0.4, z + 0.02), (0.09, 0.07, 0.07), M["sack"], 8, 5)
    # Two baskets of herbs.
    for x, y in ((-0.95, -3.55), (-0.3, -3.7)):
        part.cylinder((x, y, 0), 0.22, 0.28, M["straw"], 14, r_top=0.28)
        part.cylinder((x, y, 0.26), 0.3, 0.05, M["timber_dark"], 14)
        part.ellipsoid((x, y, 0.3), (0.26, 0.26, 0.09), M["herb_b"], 12, 5)
        for k in range(11):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0, 0.18)
            part.tuft((x + math.cos(a) * r, y + math.sin(a) * r, 0.33), 0.2,
                      [M["herb_a"], M["herb_c"], M["herb_b"]], rng, 4)
    # A barrel and a handcart on the other side.
    bx, by = 2.0, -2.75
    part.cylinder((bx, by, 0), 0.27, 0.35, W, 16, caps=False, r_top=0.32)
    part.cylinder((bx, by, 0.35), 0.32, 0.35, W, 16, caps=False, r_top=0.27)
    part.cylinder((bx, by, 0.0), 0.27, 0.0, W, 16)
    part.cylinder((bx, by, 0.7), 0.27, 0.02, D, 16)
    for z, r in ((0.08, 0.285), (0.35, 0.325), (0.62, 0.285)):
        part.cylinder((bx, by, z), r + 0.012, 0.05, M["iron"], 16, caps=False)
    cx, cy = 3.2, -3.4
    turn = Vector((math.cos(math.radians(20)), math.sin(math.radians(20)), 0))
    side = Vector((-turn.y, turn.x, 0))
    c = Vector((cx, cy, 0.55))
    part.box_at(c, (1.1, 0.7, 0.06), W, rot=(0, 0, 20))
    for s in (-1, 1):
        part.box_at(c + side * s * 0.33 + Vector((0, 0, 0.12)), (1.1, 0.05, 0.24), D, rot=(0, 0, 20))
        part.box_at(c - turn * 0.95 + side * s * 0.25 - Vector((0, 0, 0.18)), (0.9, 0.05, 0.05), D,
                    rot=(0, -22, 20))
        hub = c + side * s * 0.42 + turn * 0.15 - Vector((0, 0, 0.2))
        part.cylinder(hub, 0.36, 0.05, D, 14, rot=(90, 0, 20 + 180 * (s > 0)))
    part.build()


def build(out):
    kit.clear_scene()
    M = kit.materials(kit.load_table(), WEAR)
    M["wood"], M["wood_dark"] = M["timber"], M["timber_dark"]
    rng = random.Random(3)
    roof = GableRoof(**ROOF)
    build_roof(M, roof)
    build_body(M, roof)
    build_steps(M)
    build_yard(M, rng)
    build_props(M, rng)
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    build(os.path.join(out_dir, "storehouse.glb"))


main()
