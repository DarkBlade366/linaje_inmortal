"""Cut one garment out of a VRoid character: keeps only the faces whose material name has one of the
given words, with the skeleton, and saves it as a .glb that any body on the same skeleton can wear.
  blender --background --python extract_piece.py -- <character.glb> <out.glb> <word> [word...]
It also saves each kept material's colour texture next to <out.glb>, to repaint it."""
import bpy, bmesh, sys, os
a = sys.argv[sys.argv.index("--") + 1:]
src, out, words = a[0], a[1], a[2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
body = bpy.data.objects['Body']
keep = [i for i, m in enumerate(body.data.materials) if any(w in m.name for w in words)]
print('keeping materials', [body.data.materials[i].name for i in keep])
bm = bmesh.new(); bm.from_mesh(body.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in keep], context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
bm.to_mesh(body.data); bm.free()
# drop the materials no face uses any more
for i in reversed(range(len(body.data.materials))):
    if i not in keep: body.data.materials.pop(index=i)
for o in list(bpy.data.objects):
    if o not in (arm, body): bpy.data.objects.remove(o)
body.name = 'Garment'
base = os.path.splitext(out)[0]
for m in body.data.materials:
    for n in m.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image and n.outputs['Color'].links and 'Base Color' in [l.to_socket.name for l in n.outputs['Color'].links]:
            p = '%s_%s.png' % (base, m.name.split('_CLOTH')[-1].strip(' (Instance)_') or 'main')
            n.image.filepath_raw = p; n.image.file_format = 'PNG'; n.image.save(); print('texture', p, tuple(n.image.size))
print('garment verts', len(body.data.vertices), 'faces', len(body.data.polygons))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False, export_morph=False)
