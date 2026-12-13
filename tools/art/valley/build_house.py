"""The Zhao family residence, built from the painted reference.

Run (one Blender at a time, niced):
  nice blender --background --factory-startup --python build_house.py -- <art_dir> <out_dir>

Writes house_family.glb. The reference is art_bases/map/house_family.jpeg:
a walled courtyard of packed earth; at the back a one-storey main house on
a low stone platform, with a hip-and-gable roof simpler than the Hall's, a
porch on wooden columns, a plank door and lattice windows; two smaller side
houses with gable roofs, their gables to the front and their doors to the
courtyard; a plastered wall with a tiled coping all round and a roofed gate
in the middle of the front wall. Lived in but worn: a water jar, a woodpile,
a bench, a rack of drying herbs, a mortar and a broom.

Metres, Z up, the front (the gate) facing -Y (in Godot it faces +Z).
Origin: the middle of the courtyard at ground level.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import kit  # noqa: E402
from kit import Part  # noqa: E402
from kit_roof import GableRoof, HipGableRoof  # noqa: E402

WEAR = "_worn"

# --- Compound ---------------------------------------------------------------
WX, WY = 10.0, 9.0          # half size of the wall ring (wall centre lines)
WALL_T = 0.5
WALL_H = 2.3
PLINTH = 0.55
GATE_HALF = 1.3             # half width of the gate opening
GATE_POST = 0.45            # width of each gate pillar

# --- Main house ---------------------------------------------------------------
MH_FLOOR = 0.45
MH_X = 4.2                  # half width of the body
MH_Y0, MH_Y1 = 3.0, 7.0     # front and back walls
MH_PORCH = 1.6              # line of the porch columns
MH_TOP = 3.9                # top of the columns
MH_COLS = (-4.2, -1.4, 1.4, 4.2)
MH_PLAT = (-5.0, 5.0, 0.9, 7.6)
MH_DOOR = 0.8               # half width of the double door
MH_ROOF = dict(xe=5.5, ye=3.55, z0=4.1, hr=2.5, xg=2.6, yb=1.55, sag=0.3, verge=0.25, lift=0.45)

# --- Side houses (built facing -Y, then turned to face the courtyard) ---------
SH_X, SH_Y = 2.7, 1.8       # half length and half depth of the body
SH_FLOOR = 0.25
SH_TOP = 2.75
SH_ROOF = dict(xe=3.15, ye=2.45, z0=2.75, hr=1.55, sag=0.25, lift=0.35)
SIDES = (("west", -7.0, -3.0, 90.0), ("east", 7.0, -3.0, -90.0))

# Upper lattice of the painted hall doors, used for the windows.
WINDOW_UV = (75 / 1024, 1 - 600 / 1024, 950 / 1024, 1 - 75 / 1024)


def quad_x(part, mat, x0, x1, y, z0, z1, uv=(0, 0, 1, 1), back=True):
    """A flat picture (door, window) on the plane y, facing -Y; with `back`
    also seen from behind."""
    u0, v0, u1, v1 = uv
    vs = [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]
    part.face(vs, mat, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    if back:
        part.face(list(reversed([(x, y + 0.06, z) for x, _, z in vs])), mat,
                  list(reversed([(u1, v0), (u0, v0), (u0, v1), (u1, v1)])))


def roof_pieces(name, roof, M, solid=0.18, rafters=True, step=0.22, ridges=None):
    part = Part(name + "_roof")
    roof.surface(part, M["roof_tiles"])
    kit.solidify(part.build(), solid, M["soffit"])
    part = Part(name + "_ridges")
    roof.ridges(part, M, **(ridges or {}))
    roof.eave_details(part, M, step=step, rafters=rafters)
    return part


# --------------------------------------------------------------------------
# Main house
# --------------------------------------------------------------------------

def build_main_house(M):
    yc = (MH_PORCH + MH_Y1) / 2
    roof = HipGableRoof(**MH_ROOF, origin=(0.0, yc))
    ridges = roof_pieces("main", roof, M, ridges=dict(curl=0.45, main=(0.34, 0.34, 0.28),
                                                      hip_r=0.17, roll_r=0.14, foot_r=0.12))
    roof.gables(ridges, M, emblem=0.0)
    ridges.build()

    part = Part("main_house")
    W, P, D = M["timber"], M["plaster_cream"], M["timber_dark"]
    f, top = MH_FLOOR, MH_TOP
    x0, x1, y0, y1 = MH_PLAT
    part.box((x0, y0, 0), (x1, y1, f), M["cut_stone"])
    for i in range(3):
        h = (i + 1) * f / 3
        part.box((-1.4, y0 - (3 - i) * 0.32, 0), (1.4, y0, h), M["cut_stone"])
    # Columns on stone bases.
    cols = [(x, MH_PORCH) for x in MH_COLS] + [(x, y) for x in (-MH_X, MH_X) for y in (MH_Y0, MH_Y1)]
    for x, y in cols:
        part.cylinder((x, y, f), 0.25, 0.12, M["stone_light"], 14, r_top=0.2)
        part.cylinder((x, y, f + 0.12), 0.15, top - f - 0.12, W, 14, r_top=0.14)
        part.box_at((x, y, top + 0.1), (0.34, 0.34, 0.2), D)
    # Lintels on the columns, ties from the porch to the wall, purlins on top.
    for y in (MH_PORCH, MH_Y0, MH_Y1):
        part.box((-MH_X - 0.15, y - 0.14, top - 0.3), (MH_X + 0.15, y + 0.14, top), W)
        part.box((-MH_X - 0.4, y - 0.15, top + 0.2), (MH_X + 0.4, y + 0.15, top + 0.48), D)
    for x in MH_COLS:
        part.box((x - 0.12, MH_PORCH, top - 0.3), (x + 0.12, MH_Y0, top - 0.06), W)
    for x in (-MH_X, MH_X):
        part.box((x - 0.14, MH_PORCH - 0.3, top + 0.2), (x + 0.14, MH_Y1 + 0.3, top + 0.48), D)
        part.box((x - 0.14, MH_Y0, top - 0.3), (x + 0.14, MH_Y1, top), W)
    # Walls: back and sides whole, the front around the door and two windows.
    wt = 0.12
    zt = top - 0.3
    part.box((-MH_X, MH_Y1 - wt, f), (MH_X, MH_Y1 + wt, zt), P)
    for sx in (-1, 1):
        a, b = sorted((sx * (MH_X - wt), sx * (MH_X + wt)))
        part.box((a, MH_Y0, f), (b, MH_Y1, zt), P)
        part.box((a - 0.02, MH_Y0, 2.3), (b + 0.02, MH_Y1, 2.45), W)    # half-timber band
        for yy in (4.35, 5.65):
            part.box((a - 0.02, yy - 0.07, f), (b + 0.02, yy + 0.07, zt), W)
    y = MH_Y0
    wx0, wx1, wz0, wz1 = 1.75, 3.55, 1.45, 3.0
    for sx in (-1, 1):
        lo = lambda a, b: sorted((sx * a, sx * b))
        wall = lambda a, b, z0, z1: part.box((lo(a, b)[0], y - wt, z0), (lo(a, b)[1], y + wt, z1), P)
        wall(MH_DOOR + 0.15, MH_X, f, wz0)          # under the window
        wall(MH_DOOR + 0.15, wx0, wz0, wz1)         # between door and window
        wall(wx1, MH_X, wz0, wz1)                   # beside the window
        # Door posts, window frame and sill.
        pa, pb = lo(MH_DOOR, MH_DOOR + 0.15)
        part.box((pa, y - 0.16, f), (pb, y + 0.16, wz1), W)
        wa, wb = lo(wx0, wx1)
        part.box((wa - 0.08, y - 0.16, wz0 - 0.1), (wb + 0.08, y + 0.16, wz0), W)
        for xp in (wa, wb):
            part.box((xp - 0.07, y - 0.15, wz0), (xp + 0.07, y + 0.15, wz1), W)
        quad_x(part, M["window"], wa + 0.07, wb - 0.07, y - 0.02, wz0, wz1, WINDOW_UV)
        # The two leaves of the door, the right one mirrored.
        u = (0, 0, 1, 1) if sx < 0 else (1, 0, 0, 1)
        da, db = lo(0.0, MH_DOOR)
        quad_x(part, M["plank_door"], da, db, y - 0.03, f, 2.8, u)
    part.box((-MH_DOOR - 0.15, y - wt, 2.8), (MH_DOOR + 0.15, y + wt, wz1), P)
    part.box((-MH_DOOR - 0.15, y - 0.16, 2.8), (MH_DOOR + 0.15, y + 0.16, 2.92), W)   # lintel
    part.box((-MH_X, y - wt, wz1), (MH_X, y + wt, zt), P)
    part.box((-MH_X, y - 0.15, wz1), (MH_X, y + 0.15, wz1 + 0.14), W)
    part.box((-MH_DOOR, y - 0.16, f), (MH_DOOR, y + 0.16, f + 0.1), W)                # threshold
    part.build()


# --------------------------------------------------------------------------
# Side houses
# --------------------------------------------------------------------------

def build_side_house(M, name, cx, cy, turn):
    roof = GableRoof(**SH_ROOF)
    roofs = Part(name + "_roof").place(cx, cy, 0, turn)
    roof.surface(roofs, M["roof_tiles"])
    kit.solidify(roofs.build(), 0.16, M["soffit"])
    ridges = Part(name + "_ridges").place(cx, cy, 0, turn)
    roof.ridges(ridges, M)
    roof.eave_details(ridges, M)
    ridges.build()

    part = Part(name + "_house").place(cx, cy, 0, turn)
    W, P, D = M["timber"], M["plaster_cream"], M["timber_dark"]
    f, top, wt = SH_FLOOR, SH_TOP, 0.11
    part.box((-SH_X - 0.2, -SH_Y - 0.2, 0), (SH_X + 0.2, SH_Y + 0.2, f), M["cut_stone"])
    part.box((-SH_X, SH_Y - wt, f), (SH_X, SH_Y + wt, top), P)
    for sx in (-1, 1):
        a, b = sorted((sx * (SH_X - wt), sx * (SH_X + wt)))
        part.box((a, -SH_Y, f), (b, SH_Y, top), P)
        roof.gable_wall(part, P, sx * (SH_X + wt), SH_Y, top, below=0.1)
        # Half-timbering on the gable ends: a band, the tie beam, a king post.
        xo = sx * (SH_X + wt + 0.02)
        part.box_at((xo, 0, 1.45), (0.06, 2 * SH_Y, 0.13), W)
        part.box_at((xo, 0, top + 0.06), (0.08, 2 * SH_Y + 0.3, 0.2), D)
        kz = roof.zf(0.0) - top - 0.35
        part.box_at((xo, 0, top + 0.16 + kz / 2), (0.07, 0.16, kz), W)
        for sy in (-1, 1):
            part.box_at((xo, sy * 0.62, top + 0.16 + kz * 0.32), (0.07, 0.11, kz * 0.72), W,
                        rot=(sy * 32, 0, 0))
        for sy in (-1, 1):
            part.box_at((sx * SH_X, sy * SH_Y, (f + top) / 2), (0.24, 0.24, top - f), W)
    # Front: a window, a plank door, the wall round them.
    y = -SH_Y
    dx0, dx1, dz = 0.35, 1.35, 2.3
    wx0, wx1, wz0, wz1 = -1.95, -0.65, 1.2, 2.2
    for x0, x1, z0, z1 in ((-SH_X, wx0, f, top), (wx0, wx1, f, wz0), (wx0, wx1, wz1, top),
                           (wx1, dx0, f, top), (dx0, dx1, dz, top), (dx1, SH_X, f, top)):
        part.box((x0, y - wt, z0), (x1, y + wt, z1), P)
    for xp in (dx0, dx1):
        part.box((xp - 0.07, y - 0.15, f), (xp + 0.07, y + 0.15, dz + 0.1), W)
    part.box((dx0 - 0.07, y - 0.15, dz), (dx1 + 0.07, y + 0.15, dz + 0.14), W)
    quad_x(part, M["plank_door"], dx0 + 0.07, dx1 - 0.07, y - 0.03, f, dz)
    part.box((wx0 - 0.08, y - 0.15, wz0 - 0.09), (wx1 + 0.08, y + 0.15, wz0), W)
    part.box((wx0 - 0.08, y - 0.15, wz1), (wx1 + 0.08, y + 0.15, wz1 + 0.09), W)
    for xp in (wx0, wx1):
        part.box((xp - 0.07, y - 0.14, wz0), (xp + 0.07, y + 0.14, wz1), W)
    quad_x(part, M["window"], wx0 + 0.07, wx1 - 0.07, y - 0.02, wz0, wz1, WINDOW_UV)
    part.box((-SH_X, y - 0.14, top - 0.2), (SH_X, y + 0.14, top + 0.05), D)
    part.box((-SH_X, SH_Y - 0.14, top - 0.2), (SH_X, SH_Y + 0.14, top + 0.05), D)
    part.box((dx0 - 0.1, y - 0.55, 0), (dx1 + 0.1, y - 0.2, 0.14), M["stone_light"])   # door step
    part.build()


# --------------------------------------------------------------------------
# Wall ring and gate
# --------------------------------------------------------------------------

def wall_segments():
    """(centre x, centre y, half length, turn): the wall runs along local x."""
    gx = GATE_HALF + GATE_POST
    half_front = (WX - gx) / 2
    return [(0.0, WY, WX + WALL_T / 2, 0.0),
            (-WX, 0.0, WY + WALL_T / 2, 90.0),
            (WX, 0.0, WY + WALL_T / 2, 90.0),
            (-gx - half_front, -WY, half_front + WALL_T / 2, 0.0),
            (gx + half_front, -WY, half_front + WALL_T / 2, 0.0)]


def build_walls(M):
    walls = Part("walls")
    copings = Part("copings")
    ridges = Part("coping_ridges")
    for cx, cy, half, turn in wall_segments():
        for p in (walls, copings, ridges):
            p.place(cx, cy, 0, turn)
        walls.box((-half, -WALL_T / 2 - 0.06, 0), (half, WALL_T / 2 + 0.06, PLINTH), M["plinth"])
        walls.box((-half, -WALL_T / 2, PLINTH), (half, WALL_T / 2, WALL_H), M["plaster_cream"])
        roof = GableRoof(half + 0.18, 0.5, WALL_H + 0.02, 0.3, sag=0.1, lift=0.06)
        roof.surface(copings, M["roof_tiles"], rows=3, step=0.5)
        roof.ridges(ridges, M, main=(0.22, 0.18, 0.12), roll_r=0.08, tips=False, barge=0)
        roof.eave_details(ridges, M, step=0.25, rafters=False)
    walls.build()
    kit.solidify(copings.build(), 0.08, M["soffit"])
    ridges.build()


def build_gate(M):
    roof = GableRoof(GATE_HALF + GATE_POST + 0.55, 1.05, 2.95, 0.8, sag=0.22, lift=0.3,
                     origin=(0.0, -WY))
    ridges = roof_pieces("gate", roof, M, solid=0.14,
                         ridges=dict(main=(0.26, 0.22, 0.16), roll_r=0.07, barge=0.18))
    ridges.build()
    part = Part("gate")
    W, P, D = M["timber"], M["plaster_cream"], M["timber_dark"]
    for sx in (-1, 1):
        a, b = sorted((sx * GATE_HALF, sx * (GATE_HALF + GATE_POST)))
        part.box((a - 0.04, -WY - 0.4, 0), (b + 0.04, -WY + 0.4, PLINTH), M["plinth"])
        part.box((a, -WY - 0.35, PLINTH), (b, -WY + 0.35, 2.75), P)
        part.box((a, -WY - 0.37, 2.75), (b, -WY + 0.37, 2.95), D)
        # The leaves, the right one mirrored.
        u = (0, 0, 1, 1) if sx < 0 else (1, 0, 0, 1)
        da, db = sorted((0.0, sx * GATE_HALF))
        quad_x(part, M["plank_door"], da, db, -WY, 0.12, 2.42, u)
    part.box((-GATE_HALF, -WY - 0.12, 2.42), (GATE_HALF, -WY + 0.12, 2.75), D)             # lintel
    part.box((-GATE_HALF, -WY - 0.3, 0), (GATE_HALF, -WY + 0.3, 0.12), M["stone_light"])   # sill
    for i in range(2):
        part.box((-GATE_HALF - 0.2, -WY - 0.3 - (2 - i) * 0.4, 0),
                 (GATE_HALF + 0.2, -WY - 0.3, (i + 1) * 0.06), M["stone_light"])
    part.build()


# --------------------------------------------------------------------------
# Courtyard and the things in it
# --------------------------------------------------------------------------

def build_ground(M, rng):
    part = Part("courtyard")
    e = WALL_T / 2
    part.face([(-WX + e, -WY + e, 0.015), (WX - e, -WY + e, 0.015),
               (WX - e, WY - e, 0.015), (-WX + e, WY - e, 0.015)], M["earth"], up=True)
    part.face([(-1.5, -WY - 1.4, 0.012), (1.5, -WY - 1.4, 0.012),
               (1.5, -WY - 0.3, 0.012), (-1.5, -WY - 0.3, 0.012)], M["earth"], up=True)
    # Stepping stones from the gate to the steps of the main house.
    y = -WY + 0.7
    while y < MH_PLAT[2] - 1.3:
        x = 0.28 if round(y / 0.7) % 2 else -0.28
        part.cylinder((x + rng.uniform(-0.1, 0.1), y + rng.uniform(-0.06, 0.06), 0.0),
                      rng.uniform(0.2, 0.27), 0.04, M["stone_light"], 11)
        y += 0.7
    # Weeds at the foot of the walls and round the edges.
    grass = [M["grass_a"], M["grass_b"]]
    for _ in range(34):
        side = rng.randrange(4)
        t = rng.uniform(-1, 1)
        x, yy = {0: (t * (WX - 0.4), WY - 0.4), 1: (t * (WX - 0.4), -WY + 0.4),
                 2: (-WX + 0.4, t * (WY - 0.4)), 3: (WX - 0.4, t * (WY - 0.4))}[side]
        if side == 1 and abs(x) < GATE_HALF + 0.6:
            continue
        part.tuft((x, yy, 0.0), rng.uniform(0.25, 0.4), grass, rng, 6)
    for _ in range(14):
        part.tuft((rng.uniform(-6, 6), rng.uniform(-7.5, 0.3), 0.0), 0.22, grass, rng, 5)
    part.build()


def build_props(M, rng):
    part = Part("props")
    W, D = M["timber"], M["timber_dark"]
    # Water jar by the west house door.
    jx, jy = -4.6, -0.7
    part.cylinder((jx, jy, 0), 0.26, 0.12, M["clay"], 16, r_top=0.38)
    part.ellipsoid((jx, jy, 0.48), (0.44, 0.44, 0.4), M["clay"], 16, 9)
    part.cylinder((jx, jy, 0.82), 0.28, 0.14, M["clay"], 16, r_top=0.3)
    part.cylinder((jx, jy, 0.95), 0.33, 0.05, M["clay"], 16)
    part.cylinder((jx, jy, 0.99), 0.25, 0.02, M["lacquer"], 16)       # dark water
    # Woodpile in the front-west corner: logs along Y, three layers.
    for layer, n in enumerate((9, 8, 6)):
        for i in range(n):
            x = -8.9 + 0.27 * (i + layer * 0.5)
            z = 0.13 + layer * 0.235
            part.cylinder((x, -6.55 - rng.uniform(0, 0.08), z), 0.13, 1.35 + rng.uniform(-0.05, 0.08),
                          W if (i + layer) % 3 else D, 9, rot=(90, 0, 0))
    part.box_at((-7.3, -7.2, 0.5), (0.08, 0.08, 1.0), D, rot=(0, -12, 0))  # chopping stake
    # Bench in the courtyard.
    bx, by = 3.4, -2.6
    part.box_at((bx, by, 0.47), (1.9, 0.42, 0.08), W)
    for sx in (-1, 1):
        for sy in (-1, 1):
            part.box_at((bx + sx * 0.75, by + sy * 0.13, 0.22), (0.09, 0.09, 0.44), D)
        part.box_at((bx + sx * 0.75, by, 0.15), (0.08, 0.3, 0.06), D)
    # Rack of drying herbs: two A-frames, a pole, hanging bunches.
    rx0, rx1, ry, rz = 0.6, 3.4, -6.1, 1.65
    for x in (rx0, rx1):
        for sy in (-1, 1):
            a = Vector((x, ry + sy * 0.45, 0))
            b = Vector((x, ry, rz))
            mid = (a + b) / 2
            part.box_at(mid, (0.07, 0.07, (b - a).length), D, rot=(sy * math.degrees(math.atan2(0.45, rz)), 0, 0))
    part.cylinder((rx0 - 0.15, ry, rz - 0.02), 0.04, rx1 - rx0 + 0.3, W, 8, rot=(0, 90, 0))
    herbs = [M["herb_a"], M["herb_b"], M["herb_c"], M["herb_a"], M["herb_b"]]
    for k, x in enumerate(np.linspace(rx0 + 0.45, rx1 - 0.45, 5)):
        part.box((x - 0.01, ry - 0.01, rz - 0.3), (x + 0.01, ry + 0.01, rz - 0.02), M["cord"])
        part.cylinder((x, ry, rz - 0.92), 0.025, 0.62, herbs[k], 10, r_top=0.16)
        part.cylinder((x, ry, rz - 0.36), 0.05, 0.06, M["cord"], 8)
    # Mortar and pestle, and a broom against the east house.
    mx, my = 5.2, -6.5
    part.cylinder((mx, my, 0), 0.28, 0.12, M["stone_light"], 14, r_top=0.26)
    part.cylinder((mx, my, 0.12), 0.26, 0.34, M["stone_light"], 14, r_top=0.32)
    part.cylinder((mx, my, 0.44), 0.22, 0.02, M["lacquer"], 14)
    part.cylinder((mx, my, 0.3), 0.05, 0.75, W, 8, rot=(18, 10, 0))
    part.cylinder((6.0, -6.35, 0.05), 0.03, 1.5, W, 8, rot=(-14, 0, 0))
    part.cylinder((6.0, -6.15, 0.0), 0.2, 0.55, M["straw"], 10, r_top=0.05, rot=(-14, 0, 0))
    part.build()


# --------------------------------------------------------------------------

def build(out):
    kit.clear_scene()
    M = kit.materials(kit.load_table(), WEAR)
    # The roofs' shared pieces (rafters, gables, barge boards) take the
    # house's greyer timber instead of the Hall's red wood.
    M["wood"], M["wood_dark"] = M["timber"], M["timber_dark"]
    rng = random.Random(5)
    build_main_house(M)
    for name, cx, cy, turn in SIDES:
        build_side_house(M, name, cx, cy, turn)
    build_walls(M)
    build_gate(M)
    build_ground(M, rng)
    build_props(M, rng)
    kit.export_glb(out)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kit.ART, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    kit.write_textures(kit.load_table(), os.path.join(out_dir, "textures"))
    build(os.path.join(out_dir, "house_family.glb"))


main()
