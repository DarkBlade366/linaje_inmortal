"""Harvest a VRoid character's face (its eyes, brows, lashes, eye lines and mouth, with every expression)
fitted to one of our base bodies' heads, as a .glb with the body's skeleton.
  blender --background --python harvest_face.py -- <character.glb> <body.glb> <out dir> <prefix>
The face moves with the head as one piece, so it is carried there whole, expressions and all, instead
of being re-shaped bone by bone like the clothes."""
import bpy, sys, os, json
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SRC, BODY, OUT, PREFIX = a
os.makedirs(OUT, exist_ok=True)


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    return next(o for o in new if o.type == 'ARMATURE'), [o for o in new if o.type == 'MESH']


def head(arm):
    return arm.matrix_world @ arm.data.bones['J_Bip_C_Head'].matrix_local


bpy.ops.wm.read_factory_settings(use_empty=True)
body_arm, body_meshes = import_glb(BODY)
body_face = next(o for o in body_meshes if o.name.startswith('Face'))
src_arm, src_meshes = import_glb(SRC)
face = next(o for o in src_meshes if o.name.startswith('Face'))
for o in src_meshes:
    if o is not face: bpy.data.objects.remove(o)

# the face is carried from the character's head onto the body's head: same place, same size
# (measured by the distance between the eyes and the neck), facing the same way
def span(arm):
    return (arm.matrix_world @ arm.data.bones['J_Bip_C_Head'].head_local
            - arm.matrix_world @ arm.data.bones['J_Bip_C_Neck'].head_local).length


hs, hb = head(src_arm), head(body_arm)
k = span(body_arm) / span(src_arm)
def fwd(arm):
    """The way the character faces, flat on the ground: from the heel to the toes."""
    if 'J_Bip_L_ToeBase' not in arm.data.bones: return Vector((0, -1))
    w = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
    return (w('J_Bip_L_ToeBase') - w('J_Bip_L_Foot')).to_2d().normalized()


ang = fwd(src_arm).angle_signed(fwd(body_arm))
move = (Matrix.Translation(hb.translation) @ Matrix.Rotation(-ang, 4, 'Z') @ Matrix.Scale(k, 4)
        @ Matrix.Translation(-hs.translation))
face.data.transform(move @ face.matrix_world, shape_keys=True)
face.matrix_world = Matrix.Identity(4)
# then sized to the body's own face, axis by axis, so its edges meet the head exactly
def bbox(o):
    pts = [o.matrix_world @ v.co for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return (lo + hi) / 2, hi - lo
(cb, sb), (cs, ss) = bbox(body_face), bbox(face)
fit = (Matrix.Translation(cb) @ Matrix.Diagonal(Vector([sb[i] / ss[i] for i in range(3)] + [1]))
       @ Matrix.Translation(-cs))
face.data.transform(fit, shape_keys=True)
bpy.data.objects.remove(body_face)
for m in list(face.modifiers): face.modifiers.remove(m)

# bound to a copy of the body's skeleton, with the eye bones where the character has them
rig = bpy.data.objects.new('Armature', body_arm.data.copy())
bpy.context.scene.collection.objects.link(rig); rig.matrix_world = body_arm.matrix_world
face.parent = rig
mod = face.modifiers.new('rig', 'ARMATURE'); mod.object = rig
bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); face.select_set(True)
name = '%s__face' % PREFIX
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', use_selection=True,
                          export_animations=False, export_morph=True, export_morph_normal=False)
json.dump({'piece': name, 'source': os.path.basename(SRC), 'key': 'face', 'kind': 'face',
           'materials': [m.name for m in face.data.materials], 'springs': [],
           'shapes': [kb.name for kb in face.data.shape_keys.key_blocks] if face.data.shape_keys else []},
          open(os.path.join(OUT, name + '.json'), 'w'), ensure_ascii=False, indent=1)
print('FACE', name, len(face.data.vertices), 'scale', round(k, 3), 'turn', round(ang, 3))
