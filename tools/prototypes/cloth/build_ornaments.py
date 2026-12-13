"""build_ornaments.py: makes the cultivation ornaments the 2D sheets had (
a bamboo hat, a topknot crown, a hairpin with dangling beads, a face veil, a jade pendant at the waist)
as 3D pieces fitted to one base body's head and waist, in the same shape as harvested pieces.

Usage: blender --background --python build_ornaments.py -- <body.glb> <out dir> [<only names starting with>]

Each piece is bound to the body's skeleton (its head or its hips); ends that should swing (the beads, the
tassel) get their own chain of bones, listed as springs in the piece's json.
What is cloth is painted with a plain white texture, so the dye shader colours it; metal, jade and straw
keep their own colour.
"""
import bpy, bmesh, json, math, os, sys
from mathutils.bvhtree import BVHTree
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index('--') + 1:]
BODY, OUT = a[0], a[1]
# ONLY=<prefix>: export only the pieces whose name starts with it (e.g. ONLY=beard), leaving the others
ONLY = a[2] if len(a) > 2 else ''
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=BODY)
new = [o for o in bpy.data.objects if o not in before]
arm = next(o for o in new if o.type == 'ARMATURE')
# the importer draws the bones with a sphere mesh 1 m wide round the feet: it is not the body. A girl's
# face lies 1 m up, and rays laying the veil on her face met the sphere and drew it out into a spike
shapes = {pb.custom_shape.name for pb in arm.pose.bones if pb.custom_shape}
meshes = [o for o in new if o.type == 'MESH' and o.name not in shapes]


def bone(name):
    return arm.matrix_world @ arm.data.bones[name].matrix_local


def head_box():
    """The bare head: every skin vertex mostly bound to the head bone."""
    pts = []
    for o in meshes:
        names = [g.name for g in o.vertex_groups]
        for v in o.data.vertices:
            if not v.groups: continue
            g = max(v.groups, key=lambda g: g.weight)
            if names[g.group] == 'J_Bip_C_Head' and g.weight > 0.5:
                pts.append(o.matrix_world @ v.co)
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def face_surface():
    """The head's skin as triangles in world space, for laying cloth on the face."""
    verts, polys = [], []
    for o in meshes:
        me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in me.vertices]
        polys += [[base + i for i in p.vertices] for p in me.polygons]
    return verts, polys


LO, HI = head_box()
C = (LO + HI) / 2
RX, RY, RZ = (HI.x - LO.x) / 2, (HI.y - LO.y) / 2, (HI.z - LO.z) / 2
HIPS = bone('J_Bip_C_Hips').translation


def material(name, rgba, dyed):
    m = bpy.data.materials.new(name); m.use_nodes = True
    bsdf = m.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = rgba
    bsdf.inputs['Roughness'].default_value = 1.0
    if dyed:  # a plain white texture: the dye shader paints it in the character's colour
        img = bpy.data.images.new(name + '_tex', 8, 8, alpha=True)
        img.pixels[:] = [1.0] * (8 * 8 * 4)
        img.pack()
        tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = img
        m.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    if rgba[3] < 1.0:
        m.blend_method = 'BLEND'
        bsdf.inputs['Alpha'].default_value = rgba[3]
    return m


CLOTH = lambda n: material(n + '_CLOTH', (1, 1, 1, 1), True)
GOLD = lambda: material('Gold_METAL', (0.85, 0.62, 0.18, 1), False)
JADE = lambda: material('Jade_STONE', (0.15, 0.6, 0.42, 1), False)
STRAW = lambda: material('Straw_STRAW', (0.78, 0.64, 0.38, 1), False)
VEIL = lambda: material('Veil_CLOTH', (1, 1, 1, 0.55), True)


def obj(name, bm, mats):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    for m in mats: me.materials.append(m)
    return o


def ring(bm, center, rx, ry, z, thick, height, segs=40, mat=0):
    """A band around the head: an elliptic strip with some thickness."""
    rows = []
    for k in range(segs):
        t = 2 * math.pi * k / segs
        d = Vector((math.cos(t), math.sin(t), 0))
        out = []
        for (r, dz) in ((1.0, -height / 2), (1.0, height / 2), (1 - thick, height / 2), (1 - thick, -height / 2)):
            out.append(bm.verts.new(Vector((center.x + d.x * rx * r, center.y + d.y * ry * r, z + dz))))
        rows.append(out)
    for k in range(segs):
        a_, b_ = rows[k], rows[(k + 1) % segs]
        for i in range(4):
            f = bm.faces.new((a_[i], b_[i], b_[(i + 1) % 4], a_[(i + 1) % 4])); f.material_index = mat


def strip(bm, start, direction, length, width, segs, mat=0, side=Vector((1, 0, 0))):
    """A ribbon hanging from start along direction, made of segs rows (one per swinging bone)."""
    rows = []
    for k in range(segs + 1):
        p = start + direction * (length * k / segs)
        rows.append((bm.verts.new(p - side * width / 2), bm.verts.new(p + side * width / 2)))
    for k in range(segs):
        f = bm.faces.new((rows[k][0], rows[k][1], rows[k + 1][1], rows[k + 1][0])); f.material_index = mat
    return [start + direction * (length * k / segs) for k in range(segs + 1)]


def cone(bm, base_c, radius, tip, segs=32, mat=0, ry=None):
    ry = ry or radius
    tipv = bm.verts.new(tip); rim = []
    for k in range(segs):
        t = 2 * math.pi * k / segs
        rim.append(bm.verts.new(base_c + Vector((math.cos(t) * radius, math.sin(t) * ry, 0))))
    for k in range(segs):
        f = bm.faces.new((rim[k], rim[(k + 1) % segs], tipv)); f.material_index = mat
    return rim


def sphere(bm, c, r, mat=0):
    res = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=r)
    for v in res['verts']: v.co += c
    for f in {f for v in res['verts'] for f in v.link_faces}: f.material_index = mat


def cylinder(bm, a_, b_, r, segs=10, mat=0):
    axis = (b_ - a_).normalized()
    side = axis.orthogonal().normalized(); up = axis.cross(side)
    ra, rb = [], []
    for k in range(segs):
        t = 2 * math.pi * k / segs
        d = side * math.cos(t) * r + up * math.sin(t) * r
        ra.append(bm.verts.new(a_ + d)); rb.append(bm.verts.new(b_ + d))
    for k in range(segs):
        f = bm.faces.new((ra[k], ra[(k + 1) % segs], rb[(k + 1) % segs], rb[k])); f.material_index = mat
    bm.faces.new(ra[::-1]).material_index = mat; bm.faces.new(rb).material_index = mat


def export(name, o, chains, sex, parent_bone='J_Bip_C_Head', extra=None):
    """Binds o to a copy of the body's skeleton: to parent_bone, and to its own swinging chains (each a
    list of points from root to tip, with the vertices nearest each point bound to that bone)."""
    if ONLY and not name.startswith(ONLY):
        bpy.data.objects.remove(o); return
    rig_data = arm.data.copy(); rig = bpy.data.objects.new('Armature', rig_data)
    bpy.context.scene.collection.objects.link(rig); rig.matrix_world = arm.matrix_world
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    inv = rig.matrix_world.inverted()
    springs = []
    for ci, pts in enumerate(chains):
        prev = rig.data.edit_bones[parent_bone]
        for k in range(len(pts) - 1):
            eb = rig.data.edit_bones.new('J_Sec_%s_%d_%d' % (name, ci, k + 1))
            eb.head = inv @ pts[k]; eb.tail = inv @ pts[k + 1]; eb.parent = prev; prev = eb
        springs.append({'root': 'J_Sec_%s_%d_1' % (name, ci), 'stiffness': 0.4, 'gravity': 0.3, 'drag': 0.2, 'radius': 0.01})
    bpy.ops.object.mode_set(mode='OBJECT')
    vg_parent = o.vertex_groups.new(name=parent_bone)
    bone_groups = {}
    for ci, pts in enumerate(chains):
        for k in range(len(pts) - 1):
            bone_groups[(ci, k)] = o.vertex_groups.new(name='J_Sec_%s_%d_%d' % (name, ci, k + 1))
    for v in o.data.vertices:
        p = o.matrix_world @ v.co
        best, bd = None, 0.03
        for ci, pts in enumerate(chains):
            for k in range(len(pts) - 1):
                seg = pts[k + 1] - pts[k]
                t = max(0.0, min(1.0, (p - pts[k]).dot(seg) / max(seg.length_squared, 1e-9)))
                d = (pts[k] + seg * t - p).length
                # the first row of a chain stays on its parent: it is sewn on
                if d < bd and not (k == 0 and t < 0.05): best, bd = (ci, k), d
        if best is None: vg_parent.add([v.index], 1.0, 'REPLACE')
        else: bone_groups[best].add([v.index], 1.0, 'REPLACE')
    o.parent = rig
    md = o.modifiers.new('rig', 'ARMATURE'); md.object = rig
    bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); o.select_set(True)
    piece = 'a__' + name
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, piece + '.glb'), export_format='GLB', use_selection=True,
                              export_animations=False, export_morph=False)
    json.dump({'piece': piece, 'source': 'build_ornaments.py', 'key': name, 'kind': 'accessory', 'sex': sex,
               'materials': [m.name for m in o.data.materials], 'faces': len(o.data.polygons), 'springs': springs,
               **(extra or {})},
              open(os.path.join(OUT, piece + '.json'), 'w'), indent=1)
    print('PIECE', piece, len(o.data.polygons), len(springs))
    bpy.data.objects.remove(o); bpy.data.objects.remove(rig)


front = Vector((0, -1, 0))  # VRoid bodies face -Y
brow_z = C.z + RZ * 0.05

# 2. bamboo hat: a wide flat cone over the head
bm = bmesh.new()
# it rests on the hair: its rim a little under the top of the head
rim_z = HI.z - RZ * 0.58
cone(bm, Vector((C.x, C.y, rim_z)), RX * 2.3, Vector((C.x, C.y, HI.z + RZ * 0.55)))
cone(bm, Vector((C.x, C.y, rim_z)), RX * 2.3, Vector((C.x, C.y, HI.z + RZ * 0.45)))  # its underside
export('bamboo_hat', obj('bamboo_hat', bm, [STRAW()]), [], 'm')

# 3. topknot crown: a small gold crown on the crown of the head with a pin through it
bm = bmesh.new()
top = Vector((C.x, C.y + RY * 0.25, HI.z - RZ * 0.02))
cylinder(bm, top, top + Vector((0, 0, RZ * 0.28)), RX * 0.28, segs=12)
cylinder(bm, top + Vector((-RX * 0.6, 0, RZ * 0.16)), top + Vector((RX * 0.6, 0, RZ * 0.16)), RX * 0.035, segs=8)
export('topknot_crown', obj('topknot_crown', bm, [GOLD()]), [], 'm')

# 4. buyao: a hairpin across the back of the head with beads hanging from its end on a swinging string
bm = bmesh.new()
pin_a = Vector((C.x - RX * 0.9, C.y + RY * 0.7, C.z + RZ * 0.55))
pin_b = Vector((C.x + RX * 1.05, C.y + RY * 0.8, C.z + RZ * 0.75))
cylinder(bm, pin_a, pin_b, RX * 0.03, segs=8, mat=0)
sphere(bm, pin_b, RX * 0.09, mat=1)
chain = [pin_b + Vector((0, 0, -RZ * 0.12 * k)) for k in range(5)]
for p in chain[1:]: sphere(bm, p, RX * 0.045, mat=1)
export('buyao', obj('buyao', bm, [GOLD(), JADE()]), [chain], 'f')

# 5. face veil: a sheer cloth from the bridge of the nose to below the chin, lying on the face and
# hanging free under it, its hem curved lower in the middle; drawn see-through (sheer)
face_tree = BVHTree.FromPolygons(*face_surface())
bm = bmesh.new()
rows, cols = 8, 16
grid = []
for r in range(rows + 1):
    line = []
    for c in range(cols + 1):
        u = c / cols
        x = C.x + RX * 0.66 * (2 * u - 1)
        top = C.z - RZ * 0.42
        hem = C.z - RZ * (0.92 + 0.28 * math.sin(math.pi * u))
        z = top + (hem - top) * r / rows
        hit = face_tree.ray_cast(Vector((x, C.y - RY * 3, z)), Vector((0, 1, 0)))[0]
        if hit is not None:
            y = hit.y - (0.004 + 0.006 * r / rows)
        elif r:
            y = grid[r - 1][c].co.y
        else:  # the top edge past the cheek follows its neighbour on the face
            y = line[-1].co.y if line else C.y - RY
        if r:
            # below the chin the ray meets the neck, far behind: cloth hangs, it never goes back in
            y = min(y, grid[r - 1][c].co.y)
        line.append(bm.verts.new(Vector((x, y, z))))
    grid.append(line)
for r in range(rows):
    for c in range(cols):
        # wound so its face looks out, away from the face (VRoid faces -Y): the other way it is lit from
        # behind and drawn dark
        bm.faces.new((grid[r][c], grid[r + 1][c], grid[r + 1][c + 1], grid[r][c + 1]))
bm.normal_update()
uv = bm.loops.layers.uv.new()
for f in bm.faces:
    for l in f.loops:
        l[uv].uv = ((l.vert.co.x - C.x) / (RX * 1.7) + 0.5, (l.vert.co.z - C.z) / (RZ * 1.4) + 1.0)
export('face_veil', obj('face_veil', bm, [VEIL()]), [], 'f', extra={'sheer': True})

# 6. jade pendant: a jade disc hanging at the left hip on a cord, with a tassel under it
bm = bmesh.new()
hip = HIPS + Vector((RX * 1.2, -RY * 1.1, -RZ * 0.1))
disc = hip + Vector((0, 0, -RZ * 0.5))
cylinder(bm, disc + Vector((0, -RX * 0.04, 0)), disc + Vector((0, RX * 0.04, 0)), RX * 0.22, segs=16, mat=0)
tassel = [disc + Vector((0, 0, -RX * 0.22 - RZ * 0.25 * k)) for k in range(4)]
strip(bm, hip, Vector((0, 0, -1)), RZ * 0.5 - RX * 0.22, RX * 0.03, 1, mat=1)
strip(bm, tassel[0], Vector((0, 0, -1)), RZ * 0.75, RX * 0.12, 3, mat=1)
export('jade_pendant', obj('jade_pendant', bm, [JADE(), CLOTH('Tassel')]), [tassel], 'both', parent_bone='J_Bip_C_Hips')


# 7-9. beards for grown men, worn over a beard painted on the face ('paint' in the card, paint_age.py) that
# covers the jaw they grow from. Anime beards are not hair cards but clumps of tapered, pointed locks with
# volume: each lock here is a thin four-sided ribbon from a root on the face to a point, laid on the face
# while over it and hanging plumb under the chin, kept off the chest by the thickness of a robe so it never
# goes into the clothes. Its strand texture carries the light (dark roots and grooves between strands, a
# band of shine, ragged tips), as VRoid's hair does, so the dye reads it as hair in any colour, white too.
STRAND_W, STRAND_H = 256, 512


def strands_material(name):
    """The dyed strand texture, in two columns: the inner locks (left half) darker than the outer ones
    (right half). Across a column, five strands with dark grooves between them; along it, from the root
    (v = 1) to the tip (v = 0), dark at the root, a band of shine a third of the way down, and ragged
    ends cut out by the alpha."""
    import random
    m = material(name + '_HAIR', (1, 1, 1, 1), False)
    img = bpy.data.images.new(name + '_tex', STRAND_W, STRAND_H, alpha=True)
    rnd = random.Random(7)
    half = STRAND_W // 2
    strands = 5
    tone = [[0.82 + 0.18 * rnd.random() for _ in range(strands)] for _ in range(2)]
    cut = [[0.80 + 0.12 * rnd.random() for _ in range(strands * 4)] for _ in range(2)]
    shine = [[0.30 + 0.08 * rnd.random() for _ in range(strands)] for _ in range(2)]
    px = []
    for y in range(STRAND_H):
        t = 1.0 - y / (STRAND_H - 1)  # 0 at the root (top row, v = 1), 1 at the tip
        for x in range(STRAND_W):
            col = x // half; u = (x % half) / half
            k = min(int(u * strands), strands - 1); f = u * strands - k
            groove = 0.42 + 0.58 * math.sin(math.pi * f) ** 0.5
            root = 0.50 + 0.50 * min(1.0, t / 0.55)
            band = 0.28 * math.exp(-((t - shine[col][k]) / 0.035) ** 2) * math.sin(math.pi * f)
            v = (groove * root * tone[col][k] + band) * (0.78 if col == 0 else 1.0)
            fine = min(int(u * strands * 4), strands * 4 - 1)
            a = 1.0 if t < cut[col][fine] else 0.0
            px += [min(v, 1.0)] * 3 + [a]
    img.pixels[:] = px
    img.pack()
    bsdf = m.node_tree.nodes['Principled BSDF']
    tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = img
    m.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    m.node_tree.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
    m.blend_method = 'CLIP'
    return m


def landmarks():
    """The nose's tip and the chin's bottom on the face's middle line, and how far forward each is."""
    prev = None; nose = None; chin = None
    z = C.z
    while z > C.z - RZ * 1.6:
        hit = face_tree.ray_cast(Vector((C.x, C.y - RY * 3, z)), Vector((0, 1, 0)))[0]
        if hit is not None:
            if nose is None or hit.y < nose.y: nose = hit
            # under the chin the ray jumps back to the neck
            if prev is not None and hit.y - prev.y > RY * 0.25 and chin is None: chin = prev
            prev = hit
        z -= RZ * 0.01
    return nose, chin


NOSE, CHIN = landmarks()
MOUTH_Z = CHIN.z + (NOSE.z - CHIN.z) * 0.42
# how far in front of the skin a lock hangs under the chin: a robe's thickness over the chest
ROBE = 0.028
NECK_BASE = bone('J_Bip_C_Neck').translation.z


def front_of(x, z):
    """The front of the body (face, neck or chest) at a height: the y a ray from the front meets."""
    hit = face_tree.ray_cast(Vector((x, C.y - RY * 3, z)), Vector((0, 1, 0)))[0]
    return None if hit is None else hit.y


def lock(bm, uv, x0, z0, length, width, column, flare=0.0, to_x=None, droop=0.0, lift=0.002, twist=0.0,
         bulge=0.0, segs=6):
    """One lock: from a root on the face at (x0, z0), length long, width wide at the root and pointed at
    the tip. flare moves the tip sideways, to_x draws it towards that x (locks meeting in a point), droop
    first sends it out sideways and then down (a moustache). It lies on the face where the face is and
    hangs plumb under it: each point is never behind the one above it, and over the chest stays ROBE in
    front of the skin. bulge rounds it forward in its middle, once (it is not carried down)."""
    pts = []
    prev_y = None
    # a root off the face's outline (the face narrows towards the jaw) moves in until it is on the face
    while front_of(x0, z0) is None and abs(x0 - C.x) > 0.002:
        x0 -= math.copysign(0.002, x0 - C.x)
    for k in range(segs + 1):
        t = k / segs
        x = x0 + flare * t * t + droop * math.sin(min(t * 2.2, 1.0) * math.pi / 2)
        if to_x is not None: x += (to_x - x0) * t ** 1.3
        z = z0 - length * (t if droop == 0 else max(0.0, t - 0.25) / 0.75)
        if droop: z -= length * 0.08 * min(t * 4, 1.0)
        f = front_of(x, z)
        # the clothes begin at the base of the neck: from there down the lock keeps a robe's thickness
        # off the skin; above it (on the face and under the jaw) it only lies on the skin. Where nothing
        # is in front of it (past the face's edge) it goes on as the point above it: lifting it off the
        # point above again would carry it forward a little more at every point
        if f is None: y = prev_y if prev_y is not None else CHIN.y - lift
        else: y = f - lift - ROBE * max(0.0, min(1.0, (NECK_BASE - z) / (RZ * 0.25)))
        if prev_y is not None: y = min(y, prev_y)
        prev_y = y
        pts.append(Vector((x, y - bulge * math.sin(math.pi * t), z)))
    axis = Vector((C.x, CHIN.y + RY * 0.6, 0))
    rings = []
    for k, p in enumerate(pts):
        tan = (pts[min(k + 1, segs)] - pts[max(k - 1, 0)]).normalized()
        out = Vector((p.x - axis.x, p.y - axis.y, 0)).normalized()
        side = tan.cross(out).normalized()
        a = twist * (k / segs)
        side = (side * math.cos(a) + out * math.sin(a)).normalized()
        out = side.cross(tan).normalized() * (1 if side.cross(tan).dot(out) >= 0 else -1)
        t = k / segs
        w = width * (1 - t) ** 0.75
        d = w * 0.35
        if k == segs:
            v = bm.verts.new(p); rings.append([v] * 4)
        else:
            rings.append([bm.verts.new(p - side * w / 2), bm.verts.new(p + out * d),
                          bm.verts.new(p + side * w / 2), bm.verts.new(p - out * d * 0.3)])
    u0 = 0.5 * column
    us = [u0, u0 + 0.25, u0 + 0.5, u0 + 0.25]
    for k in range(segs):
        for j in range(4):
            a, b = rings[k][j], rings[k][(j + 1) % 4]
            c, d = rings[k + 1][(j + 1) % 4], rings[k + 1][j]
            quad = [a, b, c, d] if c is not d else [a, b, c]
            if len(set(quad)) < 3: continue
            try: f = bm.faces.new(list(dict.fromkeys(quad)))
            except ValueError: continue
            vs = [1 - k / segs, 1 - k / segs, 1 - (k + 1) / segs, 1 - (k + 1) / segs]
            uu = [us[j], us[(j + 1) % 4], us[(j + 1) % 4], us[j]]
            seen = []
            for l in f.loops:
                i = quad.index(l.vert) if l.vert in quad else 0
                l[uv].uv = (uu[i], vs[i])


def finish(bm):
    """Faces looking out, and normals as of a rounded volume around the beard, so light runs over it as
    over one clump rather than over loose ribbons."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()


def round_normals(o, centre, radii):
    me = o.data
    ns = []
    for v in me.vertices:
        p = o.matrix_world @ v.co
        s = Vector(((p.x - centre.x) / radii.x ** 2, (p.y - centre.y) / radii.y ** 2, (p.z - centre.z) / radii.z ** 2)).normalized()
        ns.append((v.normal * 0.3 + s * 0.7).normalized())
    me.normals_split_custom_set_from_vertices(ns)
    return o


def hang_chain(x, z, length, links=3):
    y = (front_of(x, z) or CHIN.y) - 0.004
    return [Vector((x, y - ROBE * 0.6 * k / links, z - length * k / links)) for k in range(links + 1)]


def jaw(a):
    """A point along the jaw, a from -1 (by the right ear) through 0 (the chin) to 1 (by the left)."""
    return C.x + a * RX * 0.74, CHIN.z + RZ * (0.10 + 0.42 * a * a)


def moustache(bm, uv, length, width, n=2, column=1):
    """Locks from over the upper lip, out to the mouth's corners and down."""
    for side in (-1, 1):
        for i in range(n):
            x0 = C.x + side * RX * (0.04 + 0.07 * i)
            lock(bm, uv, x0, MOUTH_Z + RZ * (0.075 - 0.01 * i), length, width * (1 - 0.2 * i), column,
                 droop=side * RX * (0.16 + 0.04 * i), lift=0.004, twist=side * 0.3)


CENTRE = Vector((C.x, CHIN.y + RY * 0.55, CHIN.z - RZ * 0.15))

# 7. the immortal's beard: long, narrow and pointed, from the chin down onto the chest, with a long thin
# moustache hanging past it
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
L = RZ * 1.7
for i, a in enumerate((-0.42, -0.28, -0.14, 0.0, 0.14, 0.28, 0.42)):
    x0, z0 = jaw(a * 0.9)
    lock(bm, uv, x0, z0 + RZ * 0.04, L * (1 - 0.35 * abs(a)), RX * 0.22, 0, to_x=C.x, twist=a * 0.6, bulge=RY * 0.04)
for a in (-0.2, 0.0, 0.2):  # the outer layer, shorter, lighter, a little in front
    x0, z0 = jaw(a)
    lock(bm, uv, x0, z0 + RZ * 0.02, L * 0.75, RX * 0.16, 1, to_x=C.x, lift=0.008, twist=-a, bulge=RY * 0.05)
moustache(bm, uv, RZ * 0.95, RX * 0.08)
finish(bm)
o = round_normals(obj('beard_immortal', bm, [strands_material('BeardImmortal')]), CENTRE, Vector((RX * 0.7, RY * 0.6, RZ)))
export('beard_immortal', o, [hang_chain(C.x, CHIN.z, L * 0.85)], 'm', extra={'beard': True, 'beard_paint': 'short'})

# 8. the bushy beard: wide and full, from ear to ear along the jaw down to the top of the chest, its bottom
# round, in two layers with a moustache joined to it
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
L = RZ * 0.75
for i in range(11):
    a = -0.9 + 1.8 * i / 10
    x0, z0 = jaw(a)
    lock(bm, uv, x0, z0, L * (0.30 + 0.70 * (1 - a * a)), RX * 0.30, 0, flare=a * RX * 0.02,
         twist=a * 0.5, bulge=RY * 0.05)
for i in range(8):
    a = -0.82 + 1.64 * i / 7
    x0, z0 = jaw(a)
    lock(bm, uv, x0, z0 - RZ * 0.03, L * (0.22 + 0.55 * (1 - a * a)), RX * 0.22, 1, flare=a * RX * 0.03,
         lift=0.009, twist=-a * 0.4, bulge=RY * 0.06)
moustache(bm, uv, RZ * 0.30, RX * 0.13, n=3)
finish(bm)
o = round_normals(obj('beard_bushy', bm, [strands_material('BeardBushy')]), CENTRE, Vector((RX * 0.9, RY * 0.6, RZ * 0.7)))
export('beard_bushy', o, [hang_chain(C.x, CHIN.z, L * 0.8)], 'm', extra={'beard': True, 'beard_paint': 'full'})

# 9. the long moustache and goatee: two long thin locks a side from over the lip, out and down past the
# chin, and a narrow pointed goatee from the chin
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
moustache(bm, uv, RZ * 1.0, RX * 0.075)
for a in (-0.12, 0.0, 0.12):
    x0, z0 = jaw(a)
    lock(bm, uv, x0, z0 + RZ * 0.03, RZ * 0.75, RX * 0.14, 0 if a else 1, to_x=C.x, twist=a * 2, bulge=RY * 0.03)
finish(bm)
o = round_normals(obj('beard_moustache_goatee', bm, [strands_material('BeardThin')]), CENTRE, Vector((RX * 0.6, RY * 0.6, RZ)))
export('beard_moustache_goatee', o, [hang_chain(C.x, CHIN.z, RZ * 0.7, 2)], 'm',
       extra={'beard': True, 'beard_paint': 'shadow'})
