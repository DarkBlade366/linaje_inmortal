"""Build one dressed character on the Quaternius base (same 65-bone skeleton as
the animation libraries) and export it with its animations as one .glb.

Run: blender --background --python build_character.py -- <spec.json> <out.glb>

spec = {
  "body": "male" | "female",
  "hair": "Long" | "Buns" | "SimpleParted" | ...,   (Quaternius hairstyles)
  "eyes": "gentle" | "sharp",
  "robe": "disciple" | "cultivator",
  "colors": {"skin": [r,g,b], "hair": [...], "eyes": [...], "main": [...],
             "trim": [...], "pants": [...], "belt": [...], "boots": [...]}
}
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.geometry import intersect_point_line

ROOT = os.path.expanduser("~/WorkSpace/Personal/LinajeInmortal/art_bases/quaternius")
UBC = ROOT + "/ubc/Universal Base Characters[Standard]"
BODY = {
    "male": UBC + "/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf",
    "female": UBC + "/Base Characters/Godot - UE/Superhero_Female_FullBody.gltf",
}
HAIR = UBC + "/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/Hair_%s.gltf"
LIBS = [
    ROOT + "/ual1/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb",
    ROOT + "/ual2/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb",
]
ANIMS = {"Idle_Loop", "Walk_Loop", "Walk_Formal_Loop", "Idle_Talking_Loop", "Sword_Regular_Combo",
         "Farm_Watering", "Idle_FoldArms_Loop"}
TEX_DIR = os.path.dirname(os.path.abspath(sys.argv[-1]))

# How much each part of the superhero body is pulled toward its bones (1 = as is).
SLIM = {
    "male": {"arm": 0.70, "leg": 0.82, "torso": 0.76, "neck": 0.8},
    "female": {"arm": 0.76, "leg": 0.88, "torso": 0.86, "neck": 0.85},
}
NO_SHELL = ("Head", "neck_01", "hand_", "index_", "middle_", "pinky_", "ring_", "thumb_")


def mat(name, rgb, image=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    if image:
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(image)
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        m.node_tree.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        m.blend_method = "CLIP" if hasattr(m, "blend_method") else None
        m.surface_render_method = "DITHERED"
    return m


def dominant_group(ob, v):
    best, w = None, 0.0
    for g in v.groups:
        if g.weight > w:
            best, w = ob.vertex_groups[g.group].name, g.weight
    return best or ""


def bone_world(arm, name):
    b = arm.data.bones[name]
    return arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local


def part_of(group):
    if group.startswith(("upperarm", "lowerarm")):
        return "arm"
    if group.startswith(("thigh", "calf")):
        return "leg"
    if group.startswith(("spine", "pelvis", "clavicle")):
        return "torso"
    if group.startswith("neck"):
        return "neck"
    return None


def slim(body, arm, kind):
    """Pull each vertex toward its bone so the superhero turns slender."""
    factors = SLIM[kind]
    spine_top, _ = bone_world(arm, "neck_01")
    pelvis, _ = bone_world(arm, "pelvis")
    mw, inv = body.matrix_world, body.matrix_world.inverted()
    for v in body.data.vertices:
        g = dominant_group(body, v)
        part = part_of(g)
        if not part:
            continue
        p = mw @ v.co
        if part == "torso":
            # Toward the vertical spine line, horizontally only.
            axis_pt = Vector((pelvis.x, pelvis.y, p.z))
            axis_pt.y = pelvis.y + (spine_top.y - pelvis.y) * max(0.0, min(1.0, (p.z - pelvis.z) / (spine_top.z - pelvis.z)))
            q = axis_pt + (p - axis_pt) * factors["torso"]
            q.z = p.z
        else:
            a, b = bone_world(arm, g)
            c, t = intersect_point_line(p, a, b)
            q = c + (p - c) * factors[part]
        v.co = inv @ q


def doll_face(body, arm, real_eyes):
    """Soften the realistic face into a smooth anime one: smooth away the nose,
    lips and brow ridge, keep the outline of the head."""
    bb = [real_eyes.matrix_world @ Vector(c) for c in real_eyes.bound_box]
    eye_z = sum(p.z for p in bb) / 8
    front = min(p.y for p in bb)
    head, _ = bone_world(arm, "Head")
    mw, inv = body.matrix_world, body.matrix_world.inverted()
    bm = bmesh.new()
    bm.from_mesh(body.data)
    deform = bm.verts.layers.deform.active
    names = [g.name for g in body.vertex_groups]
    face = []
    for v in bm.verts:
        d = v[deform]
        if not d:
            continue
        g = names[max(d.keys(), key=lambda k: d[k])]
        p = mw @ v.co
        if g == "Head" and p.y < front + 0.045 and p.z < eye_z + 0.05:
            face.append(v)
    for _ in range(40):
        bmesh.ops.smooth_vert(bm, verts=face, factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(body.data)
    bm.free()


def shell(body, name, materials, assign, push=0.012, keep=lambda g: True):
    """A garment made from a copy of the body skin, pushed outward."""
    ob = body.copy()
    ob.data = body.data.copy()
    ob.name = name
    bpy.context.collection.objects.link(ob)
    ob.data.materials.clear()
    for m in materials:
        ob.data.materials.append(m)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    deform = bm.verts.layers.deform.active
    names = [g.name for g in ob.vertex_groups]

    def group_of(v):
        d = v[deform]
        if not d:
            return ""
        gi = max(d.keys(), key=lambda k: d[k])
        return names[gi]

    mw = ob.matrix_world

    def kept(v):
        g = group_of(v)
        if g.startswith(NO_SHELL):
            return False
        try:
            return keep(g, (mw @ v.co).z)
        except TypeError:
            return keep(g)

    gone = [v for v in bm.verts if not kept(v)]
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    for f in bm.faces:
        f.material_index = assign(f, group_of)
    for v in bm.verts:
        v.co += v.normal * push
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def ring_mesh(name, rings, segments, weight_fn, material, arm):
    """A tube from a list of rings: each ring is (center, rx, ry, z-or-axis frame)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    grid = []
    for ring in rings:
        row = [bm.verts.new(p) for p in ring]
        grid.append(row)
    for j in range(len(grid) - 1):
        for i in range(segments):
            a, b = grid[j][i], grid[j][(i + 1) % segments]
            c, d = grid[j + 1][(i + 1) % segments], grid[j + 1][i]
            bm.faces.new((a, b, c, d))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.materials.append(material)
    for v in me.vertices:
        for bone, w in weight_fn(v.co).items():
            g = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
            g.add([v.index], w, "REPLACE")
    ob.parent = arm
    ob.matrix_parent_inverse = arm.matrix_world.inverted()
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    # Smooth look and both sides visible.
    for p in me.polygons:
        p.use_smooth = True
    return ob


def skirt(arm, body, length, flare, material, segments=28):
    """A skirt from the waist down: its front and back follow the pelvis,
    its sides follow each thigh, more so toward the hem."""
    pelvis, _ = bone_world(arm, "pelvis")
    thigh_l, knee_l = bone_world(arm, "thigh_l")
    xs = [ (body.matrix_world @ v.co) for v in body.data.vertices
           if dominant_group(body, v).startswith(("pelvis", "thigh")) ]
    top = pelvis.z + 0.06
    near = [p for p in xs if abs(p.z - (pelvis.z - 0.05)) < 0.03]
    rx = max(abs(p.x - pelvis.x) for p in near) + 0.03
    ry = max(abs(p.y - pelvis.y) for p in near) + 0.04
    rings = []
    n = 8
    for j in range(n + 1):
        t = j / n
        z = top - length * t
        k = 1.0 + flare * t ** 1.4
        rings.append([Vector((pelvis.x + math.cos(a) * rx * k * (1.0 if t > 0 else 0.92),
                              pelvis.y + math.sin(a) * ry * k, z))
                      for a in [i * math.tau / segments for i in range(segments)]])

    def weights(co):
        t = max(0.0, min(1.0, (top - co.z) / length))
        side = (co.x - pelvis.x) / (rx * 1.8)
        leg = min(0.75, t * 0.9)
        left = max(0.0, min(1.0, 0.5 + side * 1.6))
        # glTF from UE: "_l" is on +X of the armature space here.
        return {"pelvis": 1.0 - leg, "thigh_l": leg * left, "thigh_r": leg * (1.0 - left)}

    return ring_mesh("skirt", rings, segments, weights, material, arm)


def sleeve(arm, side, material, segments=16):
    """A wide sleeve from the elbow, opening past the wrist."""
    elbow, wrist = bone_world(arm, "lowerarm_" + side)
    axis = (wrist - elbow)
    length = axis.length * 1.25
    axis.normalize()
    up = Vector((0, 0, 1))
    u = axis.cross(up).normalized()
    w = axis.cross(u).normalized()
    rings = []
    for j in range(6):
        t = j / 5
        center = elbow + axis * (length * t - 0.03)
        r = 0.065 + 0.065 * t ** 1.3
        drop = 0.03 * t ** 2  # the opening hangs a little lower
        rings.append([center + u * math.cos(a) * r + w * (math.sin(a) * r * 1.2) - Vector((0, 0, drop * (1 + math.sin(a))))
                      for a in [i * math.tau / segments for i in range(segments)]])
    return ring_mesh("sleeve_" + side, rings, segments, lambda co: {"lowerarm_" + side: 1.0}, material, arm)


def belt(arm, body, material, segments=28):
    pelvis, _ = bone_world(arm, "pelvis")
    z = pelvis.z + 0.10
    near = [body.matrix_world @ v.co for v in body.data.vertices
            if abs((body.matrix_world @ v.co).z - z) < 0.02 and dominant_group(body, v).startswith(("spine", "pelvis"))]
    rx = max(abs(p.x - pelvis.x) for p in near) + 0.035
    ry = max(abs(p.y - pelvis.y) for p in near) + 0.035
    rings = [[Vector((pelvis.x + math.cos(a) * rx, pelvis.y + math.sin(a) * ry, zz))
              for a in [i * math.tau / segments for i in range(segments)]] for zz in (z - 0.04, z + 0.04)]
    return ring_mesh("belt", rings, segments, lambda co: {"spine_01": 0.5, "pelvis": 0.5}, material, arm)


def eye_texture(path, shape, iris):
    """Draw an anime eye (white, big iris, pupil, shine, heavy upper lash)."""
    from array import array
    W, H = 256, 128
    px = array("f", [0.0] * (W * H * 4))

    def put(x, y, rgba):
        if 0 <= x < W and 0 <= y < H:
            i = (y * W + x) * 4
            a = rgba[3]
            for c in range(3):
                px[i + c] = px[i + c] * (1 - a) + rgba[c] * a
            px[i + 3] = max(px[i + 3], a)

    open_h = 0.62 if shape == "gentle" else 0.42
    for y in range(H):
        for x in range(W):
            u = (x - W / 2) / (W / 2)
            v = (y - H / 2) / (H / 2)
            top = open_h * (1 - u * u) ** 0.8
            bot = -open_h * 0.75 * (1 - u * u) ** 1.2
            inside = bot < v < top
            if inside:
                put(x, y, (0.97, 0.96, 0.94, 1))
                d = math.hypot(u * 1.9 - 0.0, (v - 0.02) * 1.0)
                if d < open_h * 0.95:
                    shade = 0.65 + 0.35 * (v + 1) / 2
                    put(x, y, (iris[0] * shade, iris[1] * shade, iris[2] * shade, 1))
                if d < open_h * 0.42:
                    put(x, y, (0.05, 0.04, 0.05, 1))
                if math.hypot(u * 1.9 + 0.18, v - open_h * 0.45) < 0.11:
                    put(x, y, (1, 1, 1, 1))
            # The lash line along the top lid, thicker at the outer end.
            if abs(v - top) < 0.07 + 0.05 * max(0, u) and abs(u) < 1.02:
                put(x, y, (0.07, 0.05, 0.05, 1))
    img = bpy.data.images.new("eye_" + shape, W, H, alpha=True)
    img.pixels = px[:]
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return path


def eyes(arm, real_eyes, shape, iris, skin_mat):
    """Anime eye decals on the face, in front of the real eyeballs."""
    path = eye_texture(os.path.join(TEX_DIR, "eye_%s.png" % shape), shape, iris)
    m = mat("eye", (1, 1, 1), path)
    bb = [real_eyes.matrix_world @ Vector(c) for c in real_eyes.bound_box]
    cx = sum(p.x for p in bb) / 8
    cz = sum(p.z for p in bb) / 8
    front = min(p.y for p in bb)
    half = (max(p.x for p in bb) - min(p.x for p in bb)) / 2
    obs = []
    for s in (-1, 1):
        x = cx + s * half * 0.55
        w, h = 0.034, 0.017
        me = bpy.data.meshes.new("eye")
        bm = bmesh.new()
        # Slightly curved so it hugs the face.
        cols = 6
        vs = []
        for j in range(2):
            row = []
            for i in range(cols + 1):
                t = i / cols
                xx = x + (t - 0.5) * w * 2
                yy = front - 0.004 + 0.010 * ((t - 0.5) * 2) ** 2 * (-s * (t - 0.5) * 2 > 0 and 1.6 or 0.8)
                row.append(bm.verts.new((xx, yy, cz + (j - 0.5) * h * 2 + 0.002)))
            vs.append(row)
        uv = bm.loops.layers.uv.new()
        for i in range(cols):
            f = bm.faces.new((vs[0][i], vs[0][i + 1], vs[1][i + 1], vs[1][i]))
            for loop, (a, b) in zip(f.loops, ((i, 0), (i + 1, 0), (i + 1, 1), (i, 1))):
                uu = a / cols
                loop[uv].uv = (uu if s < 0 else 1 - uu, b)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("eye", me)
        bpy.context.collection.objects.link(ob)
        me.materials.append(m)
        g = ob.vertex_groups.new(name="Head")
        g.add(list(range(len(me.vertices))), 1.0, "REPLACE")
        ob.parent = arm
        ob.modifiers.new("Armature", "ARMATURE").object = arm
        obs.append(ob)
    return obs


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def attach_to(arm, ob, bone):
    """Bind a mesh fully to one bone of the character."""
    mw = ob.matrix_world.copy()
    ob.parent = None
    ob.matrix_world = mw
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    g = ob.vertex_groups.new(name=bone)
    g.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
    for mod in list(ob.modifiers):
        ob.modifiers.remove(mod)
    ob.parent = arm
    ob.matrix_parent_inverse = arm.matrix_world.inverted()
    ob.modifiers.new("Armature", "ARMATURE").object = arm


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    spec = json.load(open(args[0]))
    out = args[1]
    col = {k: tuple(v) for k, v in spec["colors"].items()}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = import_gltf(BODY[spec["body"]])
    arm = [o for o in objs if o.type == "ARMATURE"][0]
    body = max((o for o in objs if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    real_eyes = [o for o in objs if o.name.startswith("Eyes")][0]
    brows = [o for o in objs if o.name.startswith("Eyebrows")][0]
    for o in objs:
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o, do_unlink=True)
    skin = mat("skin", col["skin"])
    body.data.materials.clear()
    body.data.materials.append(skin)
    slim(body, arm, spec["body"])
    doll_face(body, arm, real_eyes)
    brows.data.materials.clear()
    brows.data.materials.append(mat("brows", col["hair"]))
    eyes(arm, real_eyes, spec["eyes"], col["eyes"], skin)
    bpy.data.objects.remove(real_eyes, do_unlink=True)

    main_m, trim_m, pants_m, belt_m, boots_m = (mat("main", col["main"]), mat("trim", col["trim"]),
                                                mat("pants", col["pants"]), mat("belt", col["belt"]),
                                                mat("boots", col["boots"]))
    pelvis, _ = bone_world(arm, "pelvis")
    neck, _ = bone_world(arm, "neck_01")

    def assign(f, group_of):
        g = group_of(f.verts[0])
        c = f.calc_center_median()
        if g.startswith(("foot", "ball")) or (g.startswith("calf") and c.z < 0.28):
            return 4
        if g.startswith(("thigh", "calf")):
            return 2
        # The crossed collar: a band from each shoulder down to the waist, in front.
        if g.startswith(("spine", "clavicle")) and c.y < pelvis.y:
            t = (neck.z - c.z) / (neck.z - pelvis.z)
            line = pelvis.x + 0.13 * (1 - t) - 0.05
            if abs(c.z - (neck.z - 0.02)) < 0.03:
                return 1
        return 0

    robe = spec["robe"]
    keep = (lambda g: not g.startswith("lowerarm")) if robe == "cultivator" else (lambda g: True)
    shell(body, "clothes", [main_m, trim_m, pants_m, belt_m, boots_m], assign, keep=keep)
    if robe == "cultivator":
        skirt(arm, body, length=pelvis.z - 0.08, flare=0.45, material=main_m)
        for s in ("l", "r"):
            sleeve(arm, s, main_m)
    else:
        skirt(arm, body, length=(pelvis.z - 0.08) * 0.55, flare=0.35, material=main_m)
    belt(arm, body, belt_m)

    for o in import_gltf(HAIR % spec["hair"]):
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(mat("hair", col["hair"]))
            attach_to(arm, o, "Head")
        elif o.type == "ARMATURE":
            pass
    for o in list(bpy.data.objects):
        if o.type == "ARMATURE" and o != arm:
            bpy.data.objects.remove(o, do_unlink=True)

    keep_objs = set(bpy.data.objects)
    for lib in LIBS:
        import_gltf(lib)
    for o in list(bpy.data.objects):
        if o not in keep_objs:
            bpy.data.objects.remove(o, do_unlink=True)
    arm.animation_data_create()
    for act in bpy.data.actions:
        if act.name in ANIMS:
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            tr.strips.new(act.name, 0, act)
            tr.mute = True
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animation_mode="NLA_TRACKS")
    print("wrote", out)


if __name__ == "__main__":
    main()
