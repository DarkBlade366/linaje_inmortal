"""Build the family main hall as a low-poly 3D model and export it as glTF.

Run with:  blender --background --python build_house.py -- <out.glb>

Every part is a separate named object (base, steps, rails, pillars, walls,
windows, doors, lanterns, roof, ridge), so the game can animate or swap them.
Sizes are in metres; the hall stands on the origin, its front facing -Y.
"""
import math
import sys

import bpy
import bmesh

# --- Sizes (change these to make the bigger levels of the building) ---
WIDTH = 9.0        # along X
DEPTH = 6.0        # along Y
BASE_H = 0.8       # stone platform height
BASE_MARGIN = 1.2  # platform beyond the walls
PILLAR_H = 3.2
PILLAR_R = 0.16
EAVE = 1.4         # roof overhang beyond the pillars
ROOF_H = 2.2
CORNER_LIFT = 0.35  # upturned roof corners
ROOF_SAG = 1.7      # >1 makes the slopes concave
STEPS = 3

COLORS = {
    "stone": (0.55, 0.53, 0.50),
    "stone_dark": (0.40, 0.39, 0.37),
    "wood": (0.30, 0.16, 0.10),
    "wood_red": (0.45, 0.15, 0.10),
    "plaster": (0.86, 0.83, 0.76),
    "paper": (0.95, 0.80, 0.50),
    "roof": (0.30, 0.31, 0.33),
    "lantern": (1.0, 0.70, 0.30),
}


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    r, g, b = COLORS[name]
    bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.9
    if name in ("lantern", "paper"):
        bsdf.inputs["Emission Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 0.6 if name == "paper" else 2.0
    return mat


def box(name, size, location, mat):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(material(mat))
    return ob


def cylinder(name, radius, height, location, mat, verts=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=height, location=location)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(material(mat))
    return ob


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    objects[0].name = name
    return objects[0]


def build_base():
    bw, bd = WIDTH + 2 * BASE_MARGIN, DEPTH + 2 * BASE_MARGIN
    base = box("base", (bw, bd, BASE_H), (0, 0, BASE_H / 2), "stone")
    # A darker top rim so the platform reads from above.
    rim = box("base_rim", (bw + 0.1, bd + 0.1, 0.12), (0, 0, BASE_H - 0.06), "stone_dark")
    join([base, rim], "base")
    step_h = BASE_H / STEPS
    parts = []
    for i in range(STEPS):
        depth = 0.45 * (STEPS - i)
        parts.append(box(f"step{i}", (3.0, depth, step_h * (i + 1)),
                         (0, -bd / 2 - depth / 2, step_h * (i + 1) / 2), "stone"))
    join(parts, "steps")


def build_rails():
    bw, bd = WIDTH + 2 * BASE_MARGIN, DEPTH + 2 * BASE_MARGIN
    z = BASE_H
    posts, bars = [], []
    x0, y0 = bw / 2 - 0.15, bd / 2 - 0.15
    # Front rail leaves a gap for the steps.
    for x in [i * 0.9 - x0 for i in range(int(bw / 0.9) + 1)]:
        if abs(x) > 1.6:
            posts.append(box("post", (0.14, 0.14, 0.75), (x, -y0, z + 0.375), "stone_dark"))
    for side in (-1, 1):
        for y in [i * 0.9 - y0 for i in range(int(bd / 0.9) + 1)]:
            posts.append(box("post", (0.14, 0.14, 0.75), (side * x0, y, z + 0.375), "stone_dark"))
        seg = (x0 - 1.6)
        bars.append(box("bar", (seg, 0.08, 0.08), (side * (1.6 + seg / 2), -y0, z + 0.65), "stone_dark"))
        bars.append(box("bar", (0.08, 2 * y0, 0.08), (side * x0, 0, z + 0.65), "stone_dark"))
    join(posts + bars, "rails")


def pillar_positions():
    xs = [-WIDTH / 2 + i * WIDTH / 4 for i in range(5)]
    ys = [-DEPTH / 2, DEPTH / 2]
    out = [(x, y) for x in xs for y in ys]
    out += [(-WIDTH / 2, 0.0), (WIDTH / 2, 0.0)]
    return out


def build_pillars():
    z = BASE_H + PILLAR_H / 2
    parts = [cylinder("pillar", PILLAR_R, PILLAR_H, (x, y, z), "wood_red") for x, y in pillar_positions()]
    join(parts, "pillars")
    # Beams running around the top of the pillars.
    zt = BASE_H + PILLAR_H - 0.15
    beams = [
        box("beam", (WIDTH + 0.6, 0.25, 0.3), (0, -DEPTH / 2, zt), "wood"),
        box("beam", (WIDTH + 0.6, 0.25, 0.3), (0, DEPTH / 2, zt), "wood"),
        box("beam", (0.25, DEPTH + 0.6, 0.3), (-WIDTH / 2, 0, zt), "wood"),
        box("beam", (0.25, DEPTH + 0.6, 0.3), (WIDTH / 2, 0, zt), "wood"),
    ]
    join(beams, "beams")


def build_walls():
    inset = 0.6  # the front walls stand behind a porch
    h = PILLAR_H - 0.3
    z = BASE_H + h / 2
    fy = -DEPTH / 2 + inset
    walls = [
        box("wall", (WIDTH, 0.18, h), (0, DEPTH / 2, z), "plaster"),
        box("wall", (0.18, DEPTH - inset, h), (-WIDTH / 2, inset / 2, z), "plaster"),
        box("wall", (0.18, DEPTH - inset, h), (WIDTH / 2, inset / 2, z), "plaster"),
    ]
    join(walls, "walls")
    # Front: wooden lattice panels; the middle bay is the door.
    bay = WIDTH / 4
    panels, doors = [], []
    for i in range(4):
        cx = -WIDTH / 2 + bay * (i + 0.5)
        target = doors if i in (1, 2) else panels
        target.append(box("panel", (bay - 0.1, 0.12, h), (cx, fy, z), "wood"))
        # The glowing paper behind the lattice, slightly in front so it shows.
        win_h = h * (0.55 if target is panels else 0.7)
        win_z = BASE_H + h - win_h / 2 - 0.25
        target.append(box("paper", (bay - 0.5, 0.14, win_h), (cx, fy - 0.01, win_z), "paper"))
        # Lattice bars over the paper.
        for k in range(1, 6):
            xk = cx - (bay - 0.5) / 2 + k * (bay - 0.5) / 6
            target.append(box("lattice", (0.04, 0.16, win_h), (xk, fy - 0.02, win_z), "wood"))
        for k in range(1, 4):
            zk = win_z - win_h / 2 + k * win_h / 4
            target.append(box("lattice", (bay - 0.5, 0.16, 0.04), (cx, fy - 0.02, zk), "wood"))
    join(panels, "windows")
    join(doors, "doors")


def build_lanterns():
    zt = BASE_H + PILLAR_H - 0.7
    for i, x in enumerate((-WIDTH / 8, WIDTH / 8)):
        body = cylinder(f"lantern_{i}", 0.18, 0.4, (x, -DEPTH / 2 - 0.05, zt), "lantern", verts=10)
        cord = box("cord", (0.02, 0.02, 0.45), (x, -DEPTH / 2 - 0.05, zt + 0.42), "wood")
        join([body, cord], f"lantern_{i}")


def roof_height(x, y, ax, ay):
    """Height of the hip roof at (x, y): a ridge along X, concave slopes,
    corners lifted up."""
    ridge_half = ax - ay  # how far the ridge runs along X
    dy = abs(y) / ay
    dx = max(0.0, abs(x) - ridge_half) / ay
    d = min(1.0, max(dx, dy))
    h = ROOF_H * (1.0 - d) ** ROOF_SAG
    corner = (abs(x) / ax) ** 6 * (abs(y) / ay) ** 6
    edge = max((abs(x) / ax) ** 10, (abs(y) / ay) ** 10)
    return h + CORNER_LIFT * (corner * 2.0 + edge * 0.25)


def build_roof():
    ax = WIDTH / 2 + EAVE
    ay = DEPTH / 2 + EAVE
    z0 = BASE_H + PILLAR_H
    n = 48
    mesh = bpy.data.meshes.new("roof")
    bm = bmesh.new()
    grid = []
    for j in range(n + 1):
        row = []
        for i in range(n + 1):
            x = -ax + 2 * ax * i / n
            y = -ay + 2 * ay * j / n
            row.append(bm.verts.new((x, y, z0 + roof_height(x, y, ax, ay))))
        grid.append(row)
    for j in range(n):
        for i in range(n):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new("roof", mesh)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(material("roof"))
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    mod = ob.modifiers.new("thick", "SOLIDIFY")
    mod.thickness = 0.18
    bpy.ops.object.modifier_apply(modifier="thick")
    bpy.ops.object.shade_smooth()
    # The ridge beam with two small raised ends.
    ridge_len = 2 * (ax - ay)
    zr = z0 + ROOF_H
    ridge = box("ridge", (ridge_len + 0.4, 0.3, 0.3), (0, 0, zr + 0.1), "stone_dark")
    ends = [box("ridge_end", (0.3, 0.3, 0.6), (s * (ridge_len / 2 + 0.2), 0, zr + 0.35), "stone_dark")
            for s in (-1, 1)]
    join([ridge] + ends, "ridge")


def main():
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "house.glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_base()
    build_rails()
    build_pillars()
    build_walls()
    build_lanterns()
    build_roof()
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
    print("wrote", out)


main()
