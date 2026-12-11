"""Plain Chinese trousers (ku) for a VRoid body, worn under a robe: cut from the body's own skin
from the waist to the ankles and set a little off it, so they follow the legs like a fitted
garment and no leg skin can ever show, however far the legs part.
Args: <vrm.glb> <out.glb>"""
import bpy, bmesh, sys
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a[0])
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = bpy.data.objects['Body']
bone = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
hips = bone('J_Bip_C_Hips'); ankle_z = bone('J_Bip_L_Foot').z

OFFSET = 0.008            # how far the trousers sit off the skin (inside the robe's own 0.012)
TOP_Z = hips.z + 0.13     # the waistband, under the robe's sash
BOTTOM_Z = ankle_z + 0.03 # the cuffs, just above the ankle bone

pants = body.copy(); pants.data = body.data.copy(); pants.name = 'pants'; bpy.context.collection.objects.link(pants)
mw = pants.matrix_world; inv = mw.inverted()
skin_mat = [i for i, m in enumerate(pants.data.materials) if 'SKIN' in m.name][0]
bm = bmesh.new(); bm.from_mesh(pants.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != skin_mat], context='FACES')
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
def cut(co, no):
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=inv @ co, plane_no=(inv.to_3x3() @ no).normalized(), clear_outer=True)
cut(Vector((0, 0, TOP_Z)), Vector((0, 0, 1)))
cut(Vector((0, 0, BOTTOM_Z)), Vector((0, 0, -1)))
# the hands hang beside the thighs at rest: keep only the biggest piece (the legs and the seat)
bm.verts.ensure_lookup_table()
seen = set(); parts = []
for v in bm.verts:
    if v in seen: continue
    st = [v]; part = []
    while st:
        x = st.pop()
        if x in seen: continue
        seen.add(x); part.append(x); st += [e.other_vert(x) for e in x.link_edges]
    parts.append(part)
parts.sort(key=len)
for p in parts[:-1]: bmesh.ops.delete(bm, geom=p, context='VERTS')
bm.normal_update()
for v in bm.verts: v.co += v.normal * OFFSET
bm.to_mesh(pants.data); bm.free()
pants.data.materials.clear()
img = bpy.data.images.new('pants_cloth', 4, 4); img.pixels = [1.0] * 64
mat = bpy.data.materials.new('pants'); mat.use_nodes = True
tex = mat.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = img
mat.node_tree.links.new(tex.outputs['Color'], mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
pants.data.materials.append(mat)
img.pack()
print('pants verts', len(pants.data.vertices), 'pieces dropped', len(parts) - 1)
for o in list(bpy.data.objects):
    if o not in (arm, pants): bpy.data.objects.remove(o)
pants.parent = arm
bpy.ops.export_scene.gltf(filepath=a[1], export_format='GLB', export_animations=False, export_morph=False)
