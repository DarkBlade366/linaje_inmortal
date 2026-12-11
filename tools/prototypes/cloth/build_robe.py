"""Scholar robe v2 for a VRoid body: the top is cut from the body's own skin (so it follows it
like a tight garment), wide sleeves and a long skirt are grown from it, and the skirt hangs from
chains of cloth bones (x_Skirt_CC_J) that the game simulates and pushes off the legs.
Args: <vrm.glb> <piece.png> <l,t,r,b,w,h of the 2D figure> <out.glb>"""
import bpy, bmesh, sys, math
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a[0])
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = bpy.data.objects['Body']
face = bpy.data.objects['Face']
bone = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
hips = bone('J_Bip_C_Hips'); neck = bone('J_Bip_C_Neck'); foot_z = bone('J_Bip_L_Foot').z
up_arm = bone('J_Bip_L_UpperArm'); hand = bone('J_Bip_L_Hand')

CHAINS, JOINTS, RINGS = 20, 8, 16
OFFSET = 0.012            # how far the top sits off the skin
WAIST_Z = hips.z + 0.12   # the skirt starts here, above the hip joints
NECK_Z = neck.z - 0.005
ARM_X = up_arm.x + 0.10   # where the wide sleeve starts on the upper arm

# 1. Top: a copy of the skin, cut by planes at the neck, the waist and the arms, pushed out.
robe = body.copy(); robe.data = body.data.copy(); robe.name = 'robe'; bpy.context.collection.objects.link(robe)
mw = robe.matrix_world; inv = mw.inverted()
skin_mat = [i for i, m in enumerate(robe.data.materials) if 'SKIN' in m.name][0]
bm = bmesh.new(); bm.from_mesh(robe.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != skin_mat], context='FACES')
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
def cut(co, no):
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=inv @ co, plane_no=(inv.to_3x3() @ no).normalized(), clear_outer=True)
cut(Vector((0, 0, NECK_Z)), Vector((0, 0, 1)))
cut(Vector((0, 0, WAIST_Z)), Vector((0, 0, -1)))
cut(Vector((ARM_X, 0, 0)), Vector((1, 0, 0)))
cut(Vector((-ARM_X, 0, 0)), Vector((-1, 0, 0)))
# keep only the biggest connected piece (drops stray bits like hair tips)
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
dl = bm.verts.layers.deform.verify()
gi = {g.name: g.index for g in robe.vertex_groups}
def group(n):
    if n not in gi: gi[n] = robe.vertex_groups.new(name=n).index
    return gi[n]
W = lambda v: mw @ v.co

def boundary_loops():
    seen = set(); loops = []
    for e in [e for e in bm.edges if e.is_boundary]:
        if e in seen: continue
        loop = []; cur = e; v = e.verts[0]
        while cur and cur not in seen:
            seen.add(cur); loop.append(v); v = cur.other_vert(v)
            nxt = [x for x in v.link_edges if x.is_boundary and x not in seen]
            cur = nxt[0] if nxt else None
        loops.append(loop)
    return loops
def center(l): return sum((W(v) for v in l), Vector()) / len(l)

def extrude(loop, rings, place, weigh):
    prev = loop; start = [W(v) for v in loop]
    for k in range(1, rings + 1):
        t = k / rings; ring = []
        for v0, p in zip(loop, start):
            nv = bm.verts.new(inv @ place(p, t))
            for g, w in weigh(t, p).items(): nv[dl][group(g)] = w
            ring.append(nv)
        for i in range(len(loop)):
            j = (i + 1) % len(loop)
            try: bm.faces.new((prev[i], prev[j], ring[j], ring[i]))
            except ValueError: pass
        prev = ring

loops = sorted(boundary_loops(), key=lambda l: center(l).z)
print('loops', [(round(center(l).x, 2), round(center(l).z, 2), len(l)) for l in loops])
waist = loops[0]
waist_pts = [W(v) for v in waist]
sleeves = [l for l in loops if abs(center(l).x) > 0.15]

# 2. Wide sleeves from the upper arm to the wrist, open and hanging at the end.
for l in sleeves:
    c = center(l); side = 1 if c.x > 0 else -1; s = 'L' if side > 0 else 'R'
    end_x = side * (hand.x + 0.01)
    def place(p, t, c=c, end_x=end_x):
        r = p - c; r.x = 0
        q = Vector((c.x + (end_x - c.x) * t, c.y, c.z)) + r * (1.0 + 1.5 * t)
        if r.z < 0: q.z -= 0.15 * t * (-r.z / max(0.01, r.length))
        return q
    def weigh(t, p, s=s):
        if t < 0.3: return {f'J_Bip_{s}_UpperArm': 1 - t / 0.3, f'J_Bip_{s}_LowerArm': t / 0.3}
        return {f'J_Bip_{s}_LowerArm': 1.0}
    extrude(l, 9, place, weigh)

# 3. The skirt: rings from the waist to just above the feet, flaring out.
wc = center(waist)
def skirt_at(p, t):
    r = p - wc; r.z = 0
    q = Vector((wc.x, wc.y, 0)) + r * (1.0 + 0.95 * t ** 0.8)
    q.z = WAIST_Z + (foot_z + 0.04 - WAIST_Z) * t
    return q
def angle(p): return math.atan2(p.y - wc.y, p.x - wc.x) % (2 * math.pi)
def skirt_weights(t, p):
    if t == 0: return {}
    f = angle(p) / (2 * math.pi) * CHAINS
    c0 = int(f) % CHAINS; c1 = (c0 + 1) % CHAINS; b = f - int(f)
    j = min(JOINTS - 1, int(t * JOINTS - 1e-6))
    w = {}
    for c, cw in ((c0, 1 - b), (c1, b)):
        if cw > 0: w[f'x_Skirt_{c:02d}_{j}'] = cw
    return w
extrude(waist, RINGS, skirt_at, skirt_weights)
for v in bm.verts:
    d = v[dl]; s = sum(d.values())
    if s > 0:
        for k in list(d.keys()): d[k] /= s
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(robe.data); bm.free()
robe.data.materials.clear()

# 4. The cloth bones of the skirt, one chain per angle, following the skirt's rest shape.
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones; ainv = arm.matrix_world.inverted()
rad = []
for c in range(CHAINS):
    th = (c + 0.0) / CHAINS * 2 * math.pi
    # the waist radius in that direction: the loop vertex closest in angle
    dirv = Vector((math.cos(th), math.sin(th), 0))
    rr = max((p - wc).to_2d().dot(dirv.to_2d()) for p in waist_pts)  # reach of the waist that way
    p0 = Vector((wc.x, wc.y, 0)) + dirv * rr
    parent = eb['J_Bip_C_Hips']
    for j in range(JOINTS):
        t0 = j / JOINTS; t1 = (j + 1) / JOINTS
        h = Vector((wc.x, wc.y, 0)) + dirv * rr * (1.0 + 0.95 * t0 ** 0.8); h.z = WAIST_Z + (foot_z + 0.04 - WAIST_Z) * t0
        tl = Vector((wc.x, wc.y, 0)) + dirv * rr * (1.0 + 0.95 * t1 ** 0.8); tl.z = WAIST_Z + (foot_z + 0.04 - WAIST_Z) * t1
        b = eb.new(f'x_Skirt_{c:02d}_{j}'); b.head = ainv @ h; b.tail = ainv @ tl
        b.parent = parent; b.use_connect = j > 0; parent = b
bpy.ops.object.mode_set(mode='OBJECT')

# 5. UVs: the 2D piece projected from the front, with the arms let down as in the drawing.
for s, ang in (('L', 72), ('R', -72)):
    pb = arm.pose.bones[f'J_Bip_{s}_UpperArm']
    R = Matrix.Rotation(math.radians(ang), 4, 'Y')
    head = arm.matrix_world @ pb.bone.head_local
    pb.matrix = arm.matrix_world.inverted() @ (Matrix.Translation(head) @ R @ Matrix.Translation(-head)) @ (arm.matrix_world @ pb.bone.matrix_local)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
ev = robe.evaluated_get(dg).to_mesh()
posed = [robe.matrix_world @ v.co for v in ev.vertices]
robe.evaluated_get(dg).to_mesh_clear()
bb = [int(x) for x in a[2].split(',')]
top_z = max((face.matrix_world @ v.co).z for v in face.data.vertices)
px_per_m = (bb[3] - bb[1]) / (top_z - (foot_z - 0.12))
cx = (bb[0] + bb[2]) / 2
for l in list(robe.data.uv_layers): robe.data.uv_layers.remove(l)
uv = robe.data.uv_layers.new(name='front'); robe.data.uv_layers.active = uv
for poly in robe.data.polygons:
    for li in poly.loop_indices:
        p = posed[robe.data.loops[li].vertex_index]
        uv.data[li].uv = ((cx - p.x * px_per_m) / bb[4], 1 - (bb[3] - (p.z - (foot_z - 0.12)) * px_per_m) / bb[5])
for pb in arm.pose.bones: pb.matrix_basis = Matrix()
mat = bpy.data.materials.new('robe'); mat.use_nodes = True
tex = mat.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = bpy.data.images.load(a[1])
mat.node_tree.links.new(tex.outputs['Color'], mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
mat.node_tree.links.new(tex.outputs['Alpha'], mat.node_tree.nodes['Principled BSDF'].inputs['Alpha'])
robe.data.materials.append(mat)
print('robe verts', len(robe.data.vertices), 'faces', len(robe.data.polygons))

for o in list(bpy.data.objects):
    if o not in (arm, robe): bpy.data.objects.remove(o)
robe.parent = arm
bpy.ops.export_scene.gltf(filepath=a[3], export_format='GLB', export_animations=False, export_morph=False)
