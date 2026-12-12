"""Paint where a garment's trim goes (a band along its open edges: the crossed collar, the cuffs, the
hem) as a grey mask on its own texture, so the game can dye the trim another colour.
  blender --background --python trim_mask.py -- <garment.glb> <material word> <size> <out.png> <rule>...
A rule is name:width, name one of lapel, neck, cuff, hem; width is the band's width in metres.
The band is measured on the 3D garment (distance from the open edge) and painted texel by texel
in its UV space, so its border is smooth whatever the size of the faces."""
import bpy, bmesh, sys
import numpy as np
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, word, size, out = a[0], a[1], int(a[2]), a[3]
rules = dict((r.split(':')[0], float(r.split(':')[1])) for r in a[4:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.data.objects if o.type == 'MESH')
mi = next(i for i, m in enumerate(ob.data.materials) if word in m.name)
bm = bmesh.new(); bm.from_mesh(ob.data); bm.transform(ob.matrix_world)
uvl = bm.loops.layers.uv.active
faces = [f for f in bm.faces if f.material_index == mi]
fset = set(faces)
lo = min(v.co.z for f in faces for v in f.verts)


arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
def bone_z(n): return (arm.matrix_world @ arm.data.bones[n].head_local).z
neck_z = bone_z('J_Bip_C_Neck')
# the top of the sash, from the sash's own faces when the garment has one
sash = [i for i, m in enumerate(ob.data.materials) if 'CLOTH_03' in m.name]
sash_top = max((v.co.z for f in bm.faces if f.material_index in sash for v in f.verts), default=bone_z('J_Bip_C_Spine') + 0.1)


def kind(e, m):
    """Which open edge a boundary edge is on (the body faces -Y; the arms lie along X at rest)."""
    if abs(m.x) > 0.45: return 'cuff'
    if m.z < lo + 0.04: return 'hem'
    # the neck hole: the collar band goes all around it
    if m.z > neck_z - 0.10 and abs(m.x) < 0.09: return 'neck'
    return None


pts = {k: [] for k in rules}
for e in bm.edges:
    if len([f for f in e.link_faces if f in fset]) != 1: continue
    for t in np.linspace(0, 1, 6):
        m = e.verts[0].co.lerp(e.verts[1].co, t); k = kind(e, m)
        if k in pts: pts[k].append(tuple(m))
# the crossed collar is not an open edge of the mesh: it is the line where the left panel lies over
# the right one, from the wearer's left side of the neck (+X) down to the right, at the sash
LAPEL = None
if 'lapel' in rules:
    a0 = np.array([0.055, neck_z - 0.05]); a1 = np.array([-0.11, sash_top])
    LAPEL = (a0, a1)
print({k: len(v) for k, v in pts.items()}, 'neck', round(neck_z, 3), 'sash top', round(sash_top, 3))


def lapel_dist(co):
    """Distance from the crossed collar's line, seen from the front, for the front of the garment only."""
    if co.y > -0.02: return 9.0
    p = np.array([co.x, co.z]); a0, a1 = LAPEL; d = a1 - a0
    t = np.clip(np.dot(p - a0, d) / np.dot(d, d), 0, 1)
    return float(np.linalg.norm(p - (a0 + d * t)))

# per vertex: how much it belongs to the band (1 on the edge, 0 past the band's width)
val = {}
for f in faces:
    for v in f.verts:
        if v.index in val: continue
        best = 0.0
        for k, p in pts.items():
            if not p: continue
            dist = np.min(np.linalg.norm(np.array(p) - np.array(tuple(v.co)), axis=1))
            best = max(best, 1.0 - dist / rules[k])
        if LAPEL is not None: best = max(best, 1.0 - lapel_dist(v.co) / rules['lapel'])
        val[v.index] = max(0.0, best)

mask = np.zeros((size, size), dtype=np.float32)
for f in faces:
    ls = f.loops
    for i in range(1, len(ls) - 1):
        tri = [ls[0], ls[i], ls[i + 1]]
        vv = np.array([val[l.vert.index] for l in tri])
        if vv.max() <= 0: continue
        uv = np.array([(l[uvl].uv.x * size, (1 - l[uvl].uv.y) * size) for l in tri])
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
        inside = (w0 >= -0.01) & (w1 >= -0.01) & (w2 >= -0.01)
        v = w0 * vv[0] + w1 * vv[1] + w2 * vv[2]
        # a crisp but anti-aliased border: the band is where the value is above a third
        b = np.clip((v - 0.30) / 0.06, 0, 1) * inside
        sub = mask[y0:y1 + 1, x0:x1 + 1]
        np.maximum(sub, b, out=sub)
print('band texels', int((mask > 0.5).sum()))
img = bpy.data.images.new('mask', size, size, alpha=False)
px = np.repeat(np.flipud(mask)[:, :, None], 4, axis=2); px[:, :, 3] = 1
img.pixels.foreach_set(px.ravel()); img.filepath_raw = out; img.file_format = 'PNG'; img.save()
