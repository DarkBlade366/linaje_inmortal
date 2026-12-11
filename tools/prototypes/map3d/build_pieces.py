"""Export the 3D pieces of one body, each in its own .glb on the shared
Quaternius skeleton, so the game can put any of them together.

Run: blender --background --python build_pieces.py -- <body> <out_dir>
     body: male | female

Writes <out_dir>/body.glb (skin, face, brows, skeleton and animations) and
one .glb per hairstyle, garment and pair of shoes. Every surface is named
after its colour zone: skin, hair, main, trim, under, belt, shoes; the game
paints each zone with the person's colours.
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_character as bc  # noqa: E402

GREY = (0.6, 0.6, 0.6)
HAIRS = {"short": "SimpleParted", "long": "Long", "bun": "Buns", "cropped": "Buzzed"}


def zones():
    return {z: bc.mat(z, GREY) for z in ("main", "trim", "under", "belt", "shoes")}


def fresh(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = bc.import_gltf(bc.BODY[kind])
    arm = [o for o in objs if o.type == "ARMATURE"][0]
    body = max((o for o in objs if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    eyes = [o for o in objs if o.name.startswith("Eyes")][0]
    brows = [o for o in objs if o.name.startswith("Eyebrows")][0]
    for o in objs:
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o, do_unlink=True)
    bc.slim(body, arm, kind)
    bc.doll_face(body, arm, eyes)
    return arm, body, eyes, brows


def export(objects, arm, path, animations=False):
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for o in objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_animation_mode="NLA_TRACKS" if animations else "ACTIONS",
                              export_animations=animations)


def add_animations(arm):
    keep = set(bpy.data.objects)
    for lib in bc.LIBS:
        bc.import_gltf(lib)
    for o in list(bpy.data.objects):
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    arm.animation_data_create()
    for act in bpy.data.actions:
        if act.name in bc.ANIMS:
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            tr.strips.new(act.name, 0, act)
            tr.mute = True


def build_body(kind, out):
    arm, body, eyes, brows = fresh(kind)
    body.data.materials.clear()
    body.data.materials.append(bc.mat("skin", GREY))
    brows.data.materials.clear()
    brows.data.materials.append(bc.mat("hair", GREY))
    face = bc.eyes(arm, eyes, "sharp" if kind == "male" else "gentle", (0.35, 0.22, 0.12), None)
    bpy.data.objects.remove(eyes, do_unlink=True)
    add_animations(arm)
    export([body, brows] + face, arm, os.path.join(out, "body.glb"), animations=True)


def build_hair(kind, out):
    for key, name in HAIRS.items():
        arm, body, eyes, brows = fresh(kind)
        hair = []
        for o in bc.import_gltf(bc.HAIR % name):
            if o.type == "MESH":
                o.data.materials.clear()
                o.data.materials.append(bc.mat("hair", GREY))
                bc.attach_to(arm, o, "Head")
                hair.append(o)
        export(hair, arm, os.path.join(out, "hair_%s.glb" % key))


def build_garments(kind, out):
    """Tops, bottoms and robes, cut from the body skin plus skirts and sleeves."""
    def piece(name, parts):
        arm, body, eyes, brows = fresh(kind)
        z = zones()
        pelvis, _ = bc.bone_world(arm, "pelvis")
        knee, _ = bc.bone_world(arm, "calf_l")
        made = []
        for part in parts:
            made += part(arm, body, z, pelvis, knee)
        export(made, arm, os.path.join(out, name + ".glb"))

    def upper(sleeves):
        def make(arm, body, z, pelvis, knee):
            def keep(g, zz):
                if not g.startswith(("spine", "clavicle", "upperarm", "lowerarm", "pelvis")):
                    return False
                if g.startswith("pelvis") and zz < pelvis.z - 0.02:
                    return False
                if sleeves == "none" and g.startswith(("upperarm", "lowerarm")):
                    return False
                if sleeves in ("half", "wide") and g.startswith("lowerarm"):
                    return False
                return True
            ob = bc.shell(body, "top", [z["main"], z["trim"]], lambda f, gof: 0, push=0.016, keep=keep)
            made = [ob]
            if sleeves == "wide":
                made += [bc.sleeve(arm, s, z["main"]) for s in ("l", "r")]
            return made
        return make

    def hem(length_to, flare, zone="main"):
        def make(arm, body, z, pelvis, knee):
            length = {"hip": 0.16, "knee": pelvis.z - knee.z + 0.02, "ankle": pelvis.z - 0.08}[length_to]
            return [bc.skirt(arm, body, length=length, flare=flare, material=z[zone])]
        return make

    def legs(to):
        def make(arm, body, z, pelvis, knee):
            def keep(g, zz):
                if not g.startswith(("thigh", "calf")):
                    return False
                return to == "ankle" or zz > knee.z - 0.15
            return [bc.shell(body, "legs", [z["under"]], lambda f, gof: 0, push=0.014, keep=keep)]
        return make

    def belt(arm, body, z, pelvis, knee):
        return [bc.belt(arm, body, z["belt"])]

    piece("top_jacket", [upper("full"), hem("hip", 0.2), belt])
    piece("top_wide", [upper("wide"), hem("hip", 0.25), belt])
    piece("top_vest", [upper("none"), hem("hip", 0.15)])
    piece("top_rolled", [upper("half"), hem("hip", 0.15), belt])
    piece("bottom_pants", [legs("ankle")])
    piece("bottom_short", [legs("calf")])
    piece("bottom_skirt_knee", [legs("ankle"), hem("knee", 0.3, "under")])
    piece("bottom_skirt_long", [legs("ankle"), hem("ankle", 0.35, "under")])
    piece("robe_knee", [upper("full"), legs("ankle"), hem("knee", 0.3), belt])
    piece("robe_long", [upper("full"), hem("ankle", 0.4), belt])
    piece("robe_long_wide", [upper("wide"), hem("ankle", 0.45), belt])


def build_shoes(kind, out):
    for name, top in (("shoes_low", 0.12), ("shoes_boots", 0.42), ("shoes_sandals", 0.05)):
        arm, body, eyes, brows = fresh(kind)
        z = zones()

        def keep(g, zz, top=top):
            return g.startswith(("foot", "ball", "calf")) and zz < top

        ob = bc.shell(body, name, [z["shoes"]], lambda f, gof: 0, push=0.018, keep=keep)
        export([ob], arm, os.path.join(out, name + ".glb"))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kind, out = args[0], args[1]
    os.makedirs(out, exist_ok=True)
    build_body(kind, out)
    build_hair(kind, out)
    build_garments(kind, out)
    build_shoes(kind, out)
    print("wrote pieces to", out)


main()
