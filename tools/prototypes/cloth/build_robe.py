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

CHAINS = 20               # chains of cloth bones around the skirt
CLEAR = 0.03              # room between the skin and the skirt, at rest
FLARE = 0.10              # how much wider than the legs the skirt opens at the hem
PER_SEG = 2               # mesh rings per bone of a chain
OFFSET = 0.012            # how far the top sits off the skin
WAIST_Z = hips.z + 0.12   # the skirt starts here, above the hip joints
NECK_Z = neck.z - 0.005
ARM_X = up_arm.x + 0.10   # where the wide sleeve starts on the upper arm
SLEEVE_RINGS = 12         # rings from the start of the sleeve to the wrist
ELBOW_BLEND = 0.08        # half the stretch of sleeve (in 0..1) where the elbow hands it over
SLEEVE_STATIONS = 6       # chains hanging along each wide sleeve, from the shoulder to the cuff
SLEEVE_JOINTS = 3         # bones per sleeve chain, from the arm down to the hanging hem
SLEEVE_SAG = 0.15         # how far below the arm the cuff's hem hangs, at rest
SEAM_T = 0.15             # along the sleeve, where it stops turning with the arm's own roll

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
            for g, w in weigh(t, p, v0).items(): nv[dl][group(g)] = w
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

# The skirt's joints: the waist, the hip joints, the thigh in three, the knee, the shin in four.
hip_z = bone('J_Bip_L_UpperLeg').z; knee_z = bone('J_Bip_L_LowerLeg').z; hem_z = foot_z + 0.04
JZ = [WAIST_Z, hip_z] + [hip_z + (knee_z - hip_z) * k / 3 for k in (1, 2)] + [knee_z] + [knee_z + (hem_z - knee_z) * k / 4 for k in (1, 2, 3, 4)]
JOINTS = len(JZ) - 1      # bones per chain; the last height is the hem
RINGS = JOINTS * PER_SEG
def z_at(u):              # u in 0..JOINTS along a chain, as a height
    j = min(int(u), JOINTS - 1); f = u - j
    return JZ[j] + (JZ[j + 1] - JZ[j]) * f

# How far the body reaches out in each direction at each height (rest pose, arms are above the
# waist), so the skirt hugs the hips and only opens below them: no bulge at the pelvis.
ANG = 72
wc = center(waist)
bw = body.matrix_world
skin_pts = [bw @ v.co for v in body.data.vertices]
skin_pts = [p for p in skin_pts if hem_z < p.z < WAIST_Z + 0.02]
ZS = [WAIST_Z - k * 0.02 for k in range(int((WAIST_Z - hem_z) / 0.02) + 2)]
reach = [[0.0] * ANG for _ in ZS]
for p in skin_pts:
    zi = min(len(ZS) - 1, max(0, round((WAIST_Z - p.z) / 0.02)))
    d = (p - wc).to_2d()
    for ai in range(ANG):
        th = ai / ANG * 2 * math.pi
        r = d.x * math.cos(th) + d.y * math.sin(th)
        if r > reach[zi][ai]: reach[zi][ai] = r
for zi in range(len(ZS)):   # smooth a little around, so the hem is not jagged
    row = reach[zi]; reach[zi] = [(row[(i - 1) % ANG] + 2 * row[i] + row[(i + 1) % ANG]) / 4 for i in range(ANG)]
prof = [[0.0] * ANG for _ in ZS]
for zi, z in enumerate(ZS):
    flare = FLARE * max(0.0, (hip_z - z) / (hip_z - hem_z))
    for ai in range(ANG):
        above = prof[zi - 1][ai] if zi else 0.0
        prof[zi][ai] = max(reach[zi][ai] + CLEAR + flare, above)   # never narrower going down
def radius(th, z):
    f = (th % (2 * math.pi)) / (2 * math.pi) * ANG; a0 = int(f) % ANG; a1 = (a0 + 1) % ANG; fa = f - int(f)
    g = min(len(ZS) - 1.001, max(0.0, (WAIST_Z - z) / 0.02)); z0 = int(g); fz = g - z0
    r0 = prof[z0][a0] * (1 - fa) + prof[z0][a1] * fa; r1 = prof[z0 + 1][a0] * (1 - fa) + prof[z0 + 1][a1] * fa
    return r0 * (1 - fz) + r1 * fz

# 2. Wide sleeves from the upper arm to the wrist, open and hanging at the end. The part above the
# arm goes with it; the part that hangs below hangs from chains of cloth bones (x_SleeveL/R_CC_J)
# that the game simulates, so a raised arm lets its sleeve fall instead of holding it up stiff.
sleeve_chains = []   # (side letter, station t, parent bone, root, bottom)
for l in sleeves:
    c = center(l); side = 1 if c.x > 0 else -1; s = 'L' if side > 0 else 'R'
    end_x = side * (hand.x + 0.01)
    rb = max(-(W(v) - c).z for v in l)            # how far the arm's skin reaches below its axis
    def axis_at(t, c=c, end_x=end_x): return Vector((c.x + (end_x - c.x) * t, c.y, c.z))
    def depth_at(t, rb=rb): return rb * (1.0 + 1.5 * t) + SLEEVE_SAG * t
    def place(p, t, c=c, axis_at=axis_at):
        r = p - c; r.x = 0
        q = axis_at(t) + r * (1.0 + 1.5 * t)
        if r.z < 0: q.z -= SLEEVE_SAG * t * (-r.z / max(0.01, r.length))
        return q
    # the upper arm carries the sleeve up to the elbow; it changes hands only across the elbow
    elbow_t = (abs(bone(f'J_Bip_{s}_LowerArm').x) - abs(c.x)) / (abs(end_x) - abs(c.x))
    stations = [(k + 0.5) / SLEEVE_STATIONS for k in range(SLEEVE_STATIONS)]
    for k, ts in enumerate(stations):
        parent = f'x_Swing{s}_Upper' if ts < elbow_t else f'x_Swing{s}_Lower'
        root = axis_at(ts); bottom = root - Vector((0, 0, depth_at(ts)))
        sleeve_chains.append((s, k, parent, root, bottom))
    def weigh(t, p, v0, s=s, e=elbow_t, place=place, axis_at=axis_at, depth_at=depth_at, stations=stations):
        k = min(1.0, max(0.0, (t - (e - ELBOW_BLEND)) / (2 * ELBOW_BLEND)))
        # past the shoulder seam the sleeve goes with helpers that do not roll with the arm
        loose = min(1.0, t / SEAM_T)
        arm = {}
        for g, x in ((f'J_Bip_{s}_UpperArm', (1 - k) * (1 - loose)), (f'J_Bip_{s}_LowerArm', k * (1 - loose)),
                     (f'x_Swing{s}_Upper', (1 - k) * loose), (f'x_Swing{s}_Lower', k * loose)):
            if x > 0: arm[g] = x
        q = place(p, t); d = axis_at(t).z - q.z
        hang = min(1.0, max(0.0, d / depth_at(t))) * min(1.0, t / stations[0]) if t > 0 else 0.0
        if hang <= 0: return arm
        j = min(SLEEVE_JOINTS - 1, int(hang * SLEEVE_JOINTS))
        f = min(SLEEVE_STATIONS - 1.0, max(0.0, t * SLEEVE_STATIONS - 0.5)); k0 = int(f); k1 = min(SLEEVE_STATIONS - 1, k0 + 1); b = f - k0
        w = {g: x * (1 - hang) for g, x in arm.items()}
        for kk, kw in ((k0, 1 - b), (k1, b)):
            if kw > 0: w[f'x_Sleeve{s}_{kk:02d}_{j}'] = w.get(f'x_Sleeve{s}_{kk:02d}_{j}', 0.0) + kw * hang
        return w
    extrude(l, SLEEVE_RINGS, place, weigh)

# 3. The skirt: rings from the waist to just above the feet, hugging the hips and opening below.
def angle(p): return math.atan2(p.y - wc.y, p.x - wc.x) % (2 * math.pi)
def skirt_at(p, t):
    u = t * JOINTS; z = z_at(u); th = angle(p)
    r0 = (p - wc).to_2d().length
    r = max(radius(th, z), r0) if u >= 1 else r0 + (max(radius(th, z), r0) - r0) * u
    return Vector((wc.x + r * math.cos(th), wc.y + r * math.sin(th), z))
names = {g.index: g.name for g in robe.vertex_groups}
def skirt_weights(t, p, v0):
    if t == 0: return {}
    # from the waist seam to the hip joints the skirt goes over from the waist's own skin weights
    # (spine and hips bend there) to its chains, so the seam never opens over the lower back
    u = t * JOINTS
    seam = {names[g]: w for g, w in v0[dl].items() if g in names} if u < 1 else {}
    f = angle(p) / (2 * math.pi) * CHAINS
    c0 = int(f) % CHAINS; c1 = (c0 + 1) % CHAINS; b = f - int(f)
    j = min(JOINTS - 1, int(t * JOINTS - 1e-6))
    w = {}
    keep = 1.0 - u if seam else 0.0
    for g, gw in seam.items(): w[g] = w.get(g, 0.0) + gw * keep
    for c, cw in ((c0, 1 - b), (c1, b)):
        if cw > 0: w[f'x_Skirt_{c:02d}_{j}'] = w.get(f'x_Skirt_{c:02d}_{j}', 0.0) + cw * (1.0 - keep)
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
def chain_point(th, u):
    z = z_at(u)
    rr = max((p - wc).to_2d().dot(Vector((math.cos(th), math.sin(th)))) for p in waist_pts)
    r = max(radius(th, z), rr) if u >= 1 else rr + (max(radius(th, z), rr) - rr) * u
    return Vector((wc.x + r * math.cos(th), wc.y + r * math.sin(th), z))
for c in range(CHAINS):
    th = c / CHAINS * 2 * math.pi
    parent = eb['J_Bip_C_Hips']
    for j in range(JOINTS):
        b = eb.new(f'x_Skirt_{c:02d}_{j}'); b.head = ainv @ chain_point(th, j); b.tail = ainv @ chain_point(th, j + 1)
        b.parent = parent; b.use_connect = j > 0; parent = b
# the helpers that follow where each arm points without its roll (posed by the game)
for s in ('L', 'R'):
    for nm, real, par in (('Upper', 'UpperArm', 'Shoulder'), ('Lower', 'LowerArm', 'UpperArm')):
        rb = eb[f'J_Bip_{s}_{real}']
        b = eb.new(f'x_Swing{s}_{nm}'); b.head = rb.head.copy(); b.tail = rb.tail.copy(); b.roll = rb.roll
        b.parent = eb[f'J_Bip_{s}_{par}'] if par != 'UpperArm' else eb[f'x_Swing{s}_Upper']
for s, k, parent, root, bottom in sleeve_chains:
    par = eb[parent]
    for j in range(SLEEVE_JOINTS):
        b = eb.new(f'x_Sleeve{s}_{k:02d}_{j}')
        b.head = ainv @ root.lerp(bottom, j / SLEEVE_JOINTS); b.tail = ainv @ root.lerp(bottom, (j + 1) / SLEEVE_JOINTS)
        b.parent = par; b.use_connect = j > 0; par = b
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
