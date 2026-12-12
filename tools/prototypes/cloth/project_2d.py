"""Paint a 2D garment drawing (seen from the front, arms down) onto a 3D garment's own texture, so the
3D piece carries the drawing's folds and seams: every texel takes the colour of the drawing at the
place where its point of the garment is seen from the front.
  blender --background --python project_2d.py -- <garment.glb> <drawing.png> <material word> <size> <out.png>
The drawing is fitted by height: its top is the garment's neck and its bottom the garment's hem. The
back of the garment takes the drawing mirrored, as the drawing has no back view."""
import bpy, bmesh, sys, math
import numpy as np
from mathutils import Matrix
a = sys.argv[sys.argv.index("--") + 1:]
src, drawing, word, size, out = a[0], a[1], a[2], int(a[3]), a[4]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
ob = next(o for o in bpy.data.objects if o.type == 'MESH')
mi = next(i for i, m in enumerate(ob.data.materials) if word in m.name)

# the arms let down as in the drawing (the same angle the robe builder uses)
bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode='POSE')
for s, ang in (('L', 72), ('R', -72)):
    pb = arm.pose.bones[f'J_Bip_{s}_UpperArm']
    R = Matrix.Rotation(math.radians(ang), 4, 'Y')
    head = arm.matrix_world @ pb.bone.head_local
    pb.matrix = arm.matrix_world.inverted() @ (Matrix.Translation(head) @ R @ Matrix.Translation(-head)) @ (arm.matrix_world @ pb.bone.matrix_local)
bpy.ops.object.mode_set(mode='OBJECT')
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
ev = ob.evaluated_get(dg).to_mesh()
posed = np.array([tuple(ob.matrix_world @ v.co) for v in ev.vertices])
normals = np.array([tuple((ob.matrix_world.to_3x3() @ p.normal).normalized()) for p in ev.polygons])
ob.evaluated_get(dg).to_mesh_clear()

# the drawing: its opaque part, top (the neck) to bottom (the hem)
img = bpy.data.images.load(drawing)
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)[::-1]   # row 0 at the top
rows = np.where(px[:, :, 3].max(axis=1) > 0.5)[0]; cols = np.where(px[:, :, 3].max(axis=0) > 0.5)[0]
d_top, d_bot = rows.min(), rows.max(); d_cx = (cols.min() + cols.max()) / 2
# the garment's own top and bottom (over every material, the whole garment)
z_top, z_bot = posed[:, 2].max(), posed[:, 2].min()
ppm = (d_bot - d_top) / (z_top - z_bot)
# the sash: in the drawing, the darkest band across the middle of the body; on the garment, the
# middle of its own sash (the material named sash_word), so the two waists meet
mid = px[:, int(d_cx) - 20:int(d_cx) + 20, :3].mean(axis=(1, 2))
lo_r, hi_r = int(d_top + 0.25 * (d_bot - d_top)), int(d_top + 0.55 * (d_bot - d_top))
d_sash = lo_r + int(np.argmin(mid[lo_r:hi_r]))
sash_mats = [i for i, m in enumerate(ob.data.materials) if 'CLOTH_03' in m.name]
sash_z = [posed[v.vertices[k]][2] for v in ob.data.polygons if v.material_index in sash_mats for k in range(len(v.vertices))]
z_sash = (max(sash_z) + min(sash_z)) / 2 if sash_z else None
print('drawing rows', d_top, d_sash, d_bot, 'garment z', round(z_top, 3), z_sash and round(z_sash, 3), round(z_bot, 3), 'px per m', round(ppm, 1))


def row_of(z):
    """The drawing's row for a height: piecewise, so the neck, the sash and the hem all meet."""
    if z_sash is None: return d_top + (z_top - z) * ppm
    return np.where(z >= z_sash,
                    d_top + (z_top - z) / (z_top - z_sash) * (d_sash - d_top),
                    d_sash + (z_sash - z) / (z_sash - z_bot) * (d_bot - d_sash))


SHADOW_FLOOR = 0.38   # no grey of the drawing goes darker than this on the cloth


def sample(x, z, back):
    """The drawing's grey at a garment point seen from the front (the back mirrored)."""
    col = d_cx + (-x if not back else x) * ppm
    row = row_of(z)
    c = np.clip(np.round(col).astype(int), 0, W - 1); r = np.clip(np.round(row).astype(int), 0, H - 1)
    g = px[r, c, :3].mean(axis=-1); al = px[r, c, 3]
    # the drawing's deepest shadows (the inside of a sleeve) would print as black patches on the cloth
    g = np.maximum(g, SHADOW_FLOOR)
    # where the drawing has no cloth (past its outline), a mid grey
    return np.where(al > 0.5, g, 0.6)


bm = bmesh.new(); bm.from_mesh(ob.data)
uvl = bm.loops.layers.uv.active
tex = np.zeros((size, size), dtype=np.float32); cover = np.zeros((size, size), dtype=bool)
for f in bm.faces:
    if f.material_index != mi: continue
    back = normals[f.index][1] > 0.2
    ls = f.loops
    for i in range(1, len(ls) - 1):
        tri = [ls[0], ls[i], ls[i + 1]]
        uv = np.array([(l[uvl].uv.x * size, (1 - l[uvl].uv.y) * size) for l in tri])
        p3 = np.array([posed[l.vert.index] for l in tri])
        x0, y0 = np.floor(uv.min(0)).astype(int); x1, y1 = np.ceil(uv.max(0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = uv
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9: continue
        w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any(): continue
        x = w0 * p3[0, 0] + w1 * p3[1, 0] + w2 * p3[2, 0]
        z = w0 * p3[0, 2] + w1 * p3[1, 2] + w2 * p3[2, 2]
        g = sample(x, z, back)
        sub = tex[y0:y1 + 1, x0:x1 + 1]; cv = cover[y0:y1 + 1, x0:x1 + 1]
        sub[inside] = g[inside]; cv[inside] = True
print('painted texels', int(cover.sum()))
o = bpy.data.images.new('proj', size, size, alpha=True)
out_px = np.zeros((size, size, 4), dtype=np.float32)
out_px[:, :, 0] = out_px[:, :, 1] = out_px[:, :, 2] = tex; out_px[:, :, 3] = cover
o.pixels.foreach_set(out_px[::-1].ravel()); o.filepath_raw = out; o.file_format = 'PNG'; o.save()
