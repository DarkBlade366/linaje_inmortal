"""Thin the pieces' meshes for the phone, in one Blender run:
blender --background --python pack_meshes.py -- <list.txt>

Each line of the list is "<in.glb> <out.glb> <ratio>". The mesh keeps <ratio>
of its triangles (1 leaves it as it is); UVs, skin weights and material names
follow. The pieces are written without their images: the game paints them
from the shared dye maps.
"""
import bpy, sys

a = sys.argv[sys.argv.index("--") + 1:]
for line in open(a[0]):
    if not line.strip():
        continue
    src, out, ratio = line.split()
    ratio = float(ratio)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    before = after = 0
    for o in list(bpy.context.scene.objects):
        if o.type != 'MESH':
            continue
        before += len(o.data.polygons)
        if ratio < 1.0:
            m = o.modifiers.new('slim', 'DECIMATE')
            m.decimate_type = 'COLLAPSE'
            m.ratio = ratio
            m.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = o
            # the skin binding stays last
            while o.modifiers[0].name != 'slim':
                bpy.ops.object.modifier_move_up(modifier='slim')
            bpy.ops.object.modifier_apply(modifier='slim')
        after += len(o.data.polygons)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True,
                              export_animations=False, export_morph=False, export_image_format='NONE')
    print('PACKED', out, before, '->', after, flush=True)
