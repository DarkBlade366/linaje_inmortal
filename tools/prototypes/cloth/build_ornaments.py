"""build_ornaments.py: makes the cultivation ornaments the 2D sheets had (
a bamboo hat, a topknot crown, a hairpin with dangling beads, a jade pendant at the waist)
as 3D pieces fitted to one base body's head and waist, in the same shape as harvested pieces.

Usage: blender --background --python build_ornaments.py -- <body.glb> <out dir> [<only names starting with>]

Each piece is bound to the body's skeleton (its head or its hips); ends that should swing (the beads, the
tassel) get their own chain of bones, listed as springs in the piece's json.
What is cloth is painted with a plain white texture, so the dye shader colours it; metal, jade and straw
keep their own colour.

It also makes two hairstyles tied into a bun (10, 11), over the library's scalp cap of the body
(HAIR_LIB=<lib dir> for another library than art_bases/generador/lib): a__hair_low_bun (women) and
a__hair_topknot (men); "hair" as the last argument builds only these.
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
# the importer draws the bones with a sphere mesh 1 m wide round the feet: it is not the body. Rays cast
# at the body would meet it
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
    """The body's skin as triangles in world space, for laying the beards' locks on the face."""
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

# 5. jade pendant: a carved jade bi (a ring-shaped disc) hanging at the left hip on a cord, with a knot and
# a bead over it and a round tassel under it. The disc has a thickness and rounded edges (a lathe of a
# rounded profile), so from above and from the side it reads as a stone and not as a flat coin; it leans
# a little forward, away from the hip, so from above some of its face shows. A small cloudy texture of its
# own (JADE_TEX) gives the stone its veins and keeps its colour (it is not dyed); the tassel is dyed.
PENDANT_R = RX * 0.23      # the bi's outer radius (2.5 cm on the man, as wide as the flat disc was)
PENDANT_HOLE = 0.36        # its hole's radius, a share of the outer one
PENDANT_THICK = RX * 0.075 # how thick the stone is (8 mm on the man)
PENDANT_TILT = math.radians(14)
JADE_TEX = 64


def jade_material():
    """Jade that keeps its own colour: a deep green clouded with lighter, milky veins, a 64 px texture."""
    import random
    m = material('Jade_STONE', (1, 1, 1, 1), False)
    rnd = random.Random(5)
    waves = [(rnd.uniform(1, 4), rnd.uniform(1, 4), rnd.uniform(0, 6.28)) for _ in range(5)]
    img = bpy.data.images.new('Jade_STONE_tex', JADE_TEX, JADE_TEX, alpha=False)
    px = []
    for y in range(JADE_TEX):
        for x in range(JADE_TEX):
            u, v = x / JADE_TEX * 6.283, y / JADE_TEX * 6.283
            n = sum(math.sin(fu * u + fv * v + ph) for fu, fv, ph in waves) / len(waves)
            # soft clouds and a few milky veins: stronger, the clouds read as the bands of malachite
            cloud = 0.5 + 0.5 * math.sin(2.0 * n + u * 0.3)
            vein = math.exp(-(n * 7) ** 2)
            k = 0.86 + 0.12 * cloud + 0.18 * vein
            px += [min(1.0, 0.13 * k + 0.10 * vein), min(1.0, 0.55 * k), min(1.0, 0.38 * k + 0.05 * vein), 1.0]
    img.pixels[:] = px
    img.pack()
    bsdf = m.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = 0.35
    tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = img
    m.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    return m


def bi_disc(bm, uv, centre, r_out, r_in, thick, tilt, segs=20, mat=0):
    """A ring-shaped disc facing the front (-Y), leaning tilt forward at its bottom: the lathe of a
    rounded profile (flat faces, rounded outer and inner edges), segs round. Returns its vertices."""
    half = thick / 2
    rr = min(half, (r_out - r_in) * 0.3)  # the edges' rounding
    # (radius, depth forward) round the profile: the outer edge from the front face round to the back
    # one, then the inner edge from the back face round to the front one; the flat faces join them
    prof = [(r_out - rr + rr * math.cos(a), half * math.sin(a))
            for a in (math.pi / 2, math.pi / 6, -math.pi / 6, -math.pi / 2)]
    prof += [(r_in + rr - rr * math.cos(a), half * math.sin(a))
             for a in (-math.pi / 2, 0, math.pi / 2)]
    rot = Matrix.Rotation(tilt, 3, 'X')
    rings = []
    for k in range(segs):
        t = 2 * math.pi * k / segs
        d = Vector((math.cos(t), 0, math.sin(t)))
        rings.append([bm.verts.new(centre + rot @ (d * r + Vector((0, -dep, 0)))) for r, dep in prof])
    n = len(prof)
    for k in range(segs):
        a_, b_ = rings[k], rings[(k + 1) % segs]
        for i in range(n):
            j = (i + 1) % n
            if prof[i] == prof[j]: continue
            f = bm.faces.new((a_[i], a_[j], b_[j], b_[i])); f.material_index = mat
            for l in f.loops:  # the stone's texture laid flat across its face
                p = rot.inverted() @ (l.vert.co - centre)
                l[uv].uv = (p.x / (2 * r_out) + 0.5, p.z / (2 * r_out) + 0.5)
    return [v for r in rings for v in r]


def tube(bm, uv, pts, radius, segs=6, mat=0, taper=None, splay=0.0):
    """A round tube along pts, closed at its ends; taper(t) scales its radius along it (a tassel's head
    narrow, its threads flaring out to splay times as wide at the bottom)."""
    rings = []
    for k, p in enumerate(pts):
        t = k / (len(pts) - 1)
        tan = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
        side = tan.orthogonal().normalized(); up = tan.cross(side)
        r = radius * (taper(t) if taper else 1.0) * (1 + splay * t * t)
        ring = [bm.verts.new(p + (side * math.cos(2 * math.pi * j / segs) + up * math.sin(2 * math.pi * j / segs)) * r)
                for j in range(segs)]
        rings.append(ring)
    for k in range(len(pts) - 1):
        for j in range(segs):
            f = bm.faces.new((rings[k][j], rings[k][(j + 1) % segs], rings[k + 1][(j + 1) % segs], rings[k + 1][j]))
            f.material_index = mat
            for l, (uu, vv) in zip(f.loops, ((j / segs, k), ((j + 1) / segs, k), ((j + 1) / segs, k + 1), (j / segs, k + 1))):
                l[uv].uv = (uu, 1 - vv / (len(pts) - 1))
    for ring in (rings[0][::-1], rings[-1]):
        f = bm.faces.new(ring); f.material_index = mat
        for l in f.loops: l[uv].uv = (0.5, 0.5)


def tassel_material():
    """The tassel's threads: a white dye texture with fine lighter and darker threads along it (all within
    one colour zone: they shade the dye, they are not a second colour)."""
    m = material('Tassel_CLOTH', (1, 1, 1, 1), False)
    w, h = 32, 32
    img = bpy.data.images.new('Tassel_CLOTH_tex', w, h, alpha=True)
    px = []
    for y in range(h):
        for x in range(w):
            k = 0.88 + 0.12 * math.sin(2 * math.pi * x * 4 / w) ** 2
            px += [k, k, k, 1.0]
    img.pixels[:] = px
    img.pack()
    tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = img
    m.node_tree.links.new(tex.outputs['Color'], m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    return m


bm = bmesh.new(); uv = bm.loops.layers.uv.new()
hip = HIPS + Vector((RX * 1.2, -RY * 1.1, -RZ * 0.1))
# the disc's back face where the old flat disc's was, its centre as low as before
disc = hip + Vector((0, -PENDANT_THICK / 2 + RX * 0.04, -RZ * 0.5))
bi_disc(bm, uv, disc, PENDANT_R, PENDANT_R * PENDANT_HOLE, PENDANT_THICK, PENDANT_TILT, mat=0)
rot = Matrix.Rotation(PENDANT_TILT, 3, 'X')
top_of_hole = disc + rot @ Vector((0, 0, PENDANT_R * PENDANT_HOLE * 0.85))
top_of_disc = disc + rot @ Vector((0, 0, PENDANT_R))
cord_r = RX * 0.018
# the cord from the belt to the knot over the disc, then through the hole: it goes down into the hole and
# round the disc's top (a loop over the stone's top, front and back)
knot = top_of_disc + Vector((0, 0, RZ * 0.10))
tube(bm, uv, [hip, hip + (knot - hip) * 0.5, knot], cord_r, mat=1)
tube(bm, uv, [knot, top_of_disc + rot @ Vector((0, -PENDANT_THICK * 0.6, PENDANT_R * 0.15)), top_of_hole], cord_r, mat=1)
tube(bm, uv, [knot, top_of_disc + rot @ Vector((0, PENDANT_THICK * 0.6, PENDANT_R * 0.15)), top_of_hole], cord_r, mat=1)
sphere(bm, knot, cord_r * 2.6, mat=1)  # the knot
# under the disc: a jade bead, the tassel's head (a knot), and its threads flaring out, swinging
bottom = disc + rot @ Vector((0, 0, -PENDANT_R))
bead = bottom + Vector((0, 0, -RX * 0.07))
tube(bm, uv, [bottom, bead], cord_r, mat=1)
sphere(bm, bead, RX * 0.055, mat=0)
head = bead + Vector((0, 0, -RX * 0.06))
tassel = [head + Vector((0, 0, -RZ * 0.22 * k)) for k in range(4)]
tube(bm, uv, [bead, head], cord_r * 1.3, mat=1)
tube(bm, uv, [head + Vector((0, 0, -k * RZ * 0.66 / 6)) for k in range(7)], RX * 0.045, segs=8, mat=1,
     taper=lambda t: 0.75 if t == 0 else (1.0 if t < 0.2 else 1.0 - 0.15 * t), splay=0.7)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
for f in bm.faces: f.smooth = True  # a polished stone and a round cord: shaded smooth, not faceted
o = obj('jade_pendant', bm, [jade_material(), tassel_material()])
export('jade_pendant', o, [tassel], 'both', parent_bone='J_Bip_C_Hips')


# 7-9. beards for grown men, worn over a beard painted on the face ('paint' in the card, paint_age.py) that
# covers the jaw they grow from. Anime beards are not hair cards but clumps of tapered, pointed locks with
# volume: each lock here is a thin four-sided ribbon from a root on the face to a point, laid on the face
# while over it and hanging plumb under the chin, kept off the chest by the thickness of a robe so it never
# goes into the clothes. Its strand texture carries the light (dark roots and grooves between strands, a
# band of shine, ragged tips), as VRoid's hair does, so the dye reads it as hair in any colour, white too.
STRAND_W, STRAND_H = 256, 512


def strands_material(name, strands=5, groove_floor=0.42, cut_from=0.80, cut_spread=0.12, shine_width=0.035,
                     shine=0.28, root_floor=0.50, inner=0.78, fine=0, fine_depth=0.0, splits=None, point=0.0):
    """The dyed strand texture, in two columns: the inner locks (left half) darker than the outer ones
    (right half). Across a column, strands with dark grooves between them (as dark as groove_floor);
    along it, from the root (v = 1) to the tip (v = 0), dark at the root, a band of shine a third of the
    way down, and ragged ends cut out by the alpha, each of splits cuts across the column (four a strand
    unless given) at its own length between cut_from and cut_from + cut_spread of the way down, its middle
    point longer than its sides by point. The root is as dark as root_floor, the inner column inner times
    the outer; fine > 0 scores each strand with that many finer grooves, fine_depth deep.
    dye.gdshader whitens what is a third lighter than the texture's average (a dye map's R over 0.82):
    a texture of wide range (dark roots, a strong band of shine) came out in white ovals on dark hair."""
    import random
    m = material(name + '_HAIR', (1, 1, 1, 1), False)
    img = bpy.data.images.new(name + '_tex', STRAND_W, STRAND_H, alpha=True)
    rnd = random.Random(7)
    half = STRAND_W // 2
    tone = [[0.82 + 0.18 * rnd.random() for _ in range(strands)] for _ in range(2)]
    splits = splits or strands * 4
    cut = [[cut_from + cut_spread * rnd.random() for _ in range(splits)] for _ in range(2)]
    shine_at = [[0.30 + 0.08 * rnd.random() for _ in range(strands)] for _ in range(2)]
    px = []
    for y in range(STRAND_H):
        t = 1.0 - y / (STRAND_H - 1)  # 0 at the root (top row, v = 1), 1 at the tip
        for x in range(STRAND_W):
            col = x // half; u = (x % half) / half
            k = min(int(u * strands), strands - 1); f = u * strands - k
            groove = groove_floor + (1 - groove_floor) * math.sin(math.pi * f) ** 0.5
            if fine: groove *= 1 - fine_depth * (0.5 - 0.5 * math.cos(2 * math.pi * u * strands * fine))
            root = root_floor + (1 - root_floor) * min(1.0, t / 0.55)
            band = shine * math.exp(-((t - shine_at[col][k]) / shine_width) ** 2) * math.sin(math.pi * f)
            v = (groove * root * tone[col][k] + band) * (inner if col == 0 else 1.0)
            sp = min(int(u * splits), splits - 1); fs = u * splits - sp
            a = 1.0 if t < cut[col][sp] - point * abs(fs - 0.5) * 2 else 0.0
            px += [min(v, 1.0)] * 3 + [a]
    img.pixels[:] = px
    img.pack()
    bsdf = m.node_tree.nodes['Principled BSDF']
    tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = img
    m.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    m.node_tree.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
    m.blend_method = 'CLIP'
    return m


# the beards lie on the skin by rays cast at it (this went out with the face veil in block 4, and the
# beards could not be built without it)
face_tree = BVHTree.FromPolygons(*face_surface())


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


def lock_path(x0, z0, length, flare=0.0, to_x=None, droop=0.0, lift=0.002, bulge=0.0, segs=6, curl=0.0,
              flick=0.0):
    """The middle line of a lock from a root on the face at (x0, z0), length long. flare moves the tip
    sideways, to_x draws it towards that x (locks meeting in a point), droop first sends it out sideways
    and then down (a moustache). It lies on the face where the face is and hangs plumb under it: each
    point is never behind the one above it, and over the chest stays ROBE in front of the skin. bulge
    rounds it forward in its middle, once (it is not carried down). curl bends its last part sideways
    and flick forward, so the tips of neighbouring locks part and do not end in one straight row."""
    pts = []
    prev_y = None
    # a root off the face's outline (the face narrows towards the jaw) moves in until it is on the face
    while front_of(x0, z0) is None and abs(x0 - C.x) > 0.002:
        x0 -= math.copysign(0.002, x0 - C.x)
    for k in range(segs + 1):
        t = k / segs
        x = x0 + flare * t * t + droop * math.sin(min(t * 2.2, 1.0) * math.pi / 2)
        if to_x is not None: x += (to_x - x0) * t ** 1.3
        end = max(0.0, t - 0.55) / 0.45
        x += curl * end * end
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
        pts.append(Vector((x, y - bulge * math.sin(math.pi * t) - flick * end * end, z)))
    return pts


def lock(bm, uv, x0, z0, length, width, column, flare=0.0, to_x=None, droop=0.0, lift=0.002, twist=0.0,
         bulge=0.0, segs=6):
    """One lock: along lock_path(), width wide at the root and pointed at the tip, a four-sided ribbon."""
    pts = lock_path(x0, z0, length, flare, to_x, droop, lift, bulge, segs)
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


# a clump's cross-section: six points round its middle line, at these angles from its side (0) through
# its front (90) to its other side (180) and its back (270); its u across the texture's column
CLUMP_ANGLES = (0, 60, 120, 180, 240, 300)
CLUMP_US = (0.5, 1 / 3, 1 / 6, 0.0, 1 / 6, 1 / 3)


def clump(bm, uv, x0, z0, length, width, column, depth=0.55, segs=8, **path):
    """A thick lock for the full beard: along lock_path(), a rounded six-sided section width wide and
    depth times as deep at its front, narrow at the root, swelling to its middle and drawn to a point. Its back
    lies flat on the face: it reaches back no further than four fifths of its lift off the skin, so no
    face of it goes into the chin."""
    pts = lock_path(x0, z0, length, segs=segs, **path)
    lift = path.get('lift', 0.002)
    axis = Vector((C.x, CHIN.y + RY * 0.6, 0))
    rings = []
    for k, p in enumerate(pts):
        t = k / segs
        if k == segs:
            v = bm.verts.new(p); rings.append([v] * len(CLUMP_ANGLES)); continue
        tan = (pts[k + 1] - pts[max(k - 1, 0)]).normalized()
        out = Vector((p.x - axis.x, p.y - axis.y, 0)).normalized()
        side = tan.cross(out).normalized()
        out = side.cross(tan).normalized() * (1 if side.cross(tan).dot(out) >= 0 else -1)
        w = width * (0.45 + 1.4 * t) * (1 - t) ** 0.8
        front, back = w * depth, min(w * depth * 0.25, lift * 0.8)
        ring = []
        for ang in CLUMP_ANGLES:
            a = math.radians(ang)
            reach = front if math.sin(a) > 0 else back
            q = p + side * (math.cos(a) * w / 2) + out * (math.sin(a) * reach)
            # a wide clump laid on a rounded jaw: its edges would sink into the face, which comes forward
            # towards the chin; each point stays half its lift in front of the skin
            f = front_of(q.x, q.z)
            if f is not None: q.y = min(q.y, f - lift * 0.5)
            ring.append(bm.verts.new(q))
        rings.append(ring)
    u0 = 0.5 * column
    n = len(CLUMP_ANGLES)
    for k in range(segs):
        for j in range(n):
            a, b = rings[k][j], rings[k][(j + 1) % n]
            c, d = rings[k + 1][(j + 1) % n], rings[k + 1][j]
            quad = [a, b, c, d] if c is not d else [a, b, c]
            try: f = bm.faces.new(quad)
            except ValueError: continue
            f.smooth = True  # shaded round, and its vertices not split face by face in the game's mesh
            uu = [CLUMP_US[j], CLUMP_US[(j + 1) % n], CLUMP_US[(j + 1) % n], CLUMP_US[j]]
            vs = [1 - k / segs, 1 - k / segs, 1 - (k + 1) / segs, 1 - (k + 1) / segs]
            for l in f.loops:
                i = quad.index(l.vert)
                l[uv].uv = (u0 + uu[i] * 0.999, vs[i])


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

# 8. the full (bushy) beard of the old: from ear to ear along the jaw down to the top of the chest, made of
# thick rounded clumps (clump()) in three layers, not of a row of thin ribbons, which read as a fringe. The
# clumps along the jaw draw in a little towards the middle, so the beard's bottom is rounded; every one is
# its own length (BUSHY_SEED), and its tip curls a little to one side and forward, so the bottom is a
# ragged run of points. A middle layer lies over the first, a short one under the lip fills the chin, and
# a moustache of thin flat locks sweeps out over it. Its strands are fewer and broader than the other
# beards', scored with finer grooves, of a narrow range of light (no white ovals of shine on dark hair,
# no glare on white), and each clump's tip ends in three clean points.
BUSHY_SEED = 11
rnd = __import__('random').Random(BUSHY_SEED)
jit = lambda lo, hi: lo + (hi - lo) * rnd.random()
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
L = RZ * 0.82
for i in range(9):  # the layer along the jaw, darker (column 0); narrower towards the ears, where a wide
    # clump hanging past the face's outline stood out beside the jaw like a flap
    a = -0.8 + 1.6 * i / 8
    x0, z0 = jaw(a)
    clump(bm, uv, x0, z0, L * (0.48 + 0.50 * (1 - a * a)) * jit(0.86, 1.12), RX * 0.40 * (1 - 0.45 * abs(a)), 0, depth=0.5,
          to_x=C.x + (x0 - C.x) * 0.62, bulge=RY * 0.04, curl=math.copysign(RX * jit(0.03, 0.08), -a if abs(a) > 0.2 else jit(-1, 1)),
          flick=RY * jit(0.0, 0.04))
for i in range(7):  # the middle layer over it, lighter (column 1), shorter and a little in front
    a = -0.62 + 1.24 * i / 6
    x0, z0 = jaw(a)
    clump(bm, uv, x0, z0 - RZ * 0.04, L * (0.38 + 0.40 * (1 - a * a)) * jit(0.82, 1.15), RX * 0.34, 1,
          depth=0.55, lift=0.008, to_x=C.x + (x0 - C.x) * 0.7, bulge=RY * 0.05,
          curl=RX * jit(-0.07, 0.07), flick=RY * jit(0.02, 0.06))
for dx in (-0.13, 0.0, 0.13):  # under the lower lip, over the chin
    clump(bm, uv, C.x + RX * dx, MOUTH_Z - RZ * 0.09, L * 0.48 * jit(0.85, 1.1), RX * 0.24, 1, depth=0.6,
          lift=0.012, to_x=C.x + RX * dx * 0.3, curl=RX * jit(-0.05, 0.05), flick=RY * 0.03, segs=6)
for side in (-1, 1):  # the moustache: four thin, flat locks a side from under the nose, sweeping out and
    # down over the beard, where their tips taper away (two thick round ones a side stood like claws)
    for i in range(4):
        clump(bm, uv, C.x + side * RX * (0.02 + 0.05 * i), MOUTH_Z + RZ * (0.08 - 0.008 * i), RZ * (0.27 + 0.015 * i),
              RX * (0.11 - 0.012 * i), 1, depth=0.34, lift=0.003 + 0.0008 * i,
              droop=side * RX * (0.12 + 0.025 * i), segs=7)  # wider, the outer one hung out past the beard
finish(bm)
o = round_normals(obj('beard_bushy', bm, [strands_material(
    'BeardBushy', strands=3, groove_floor=0.74, root_floor=0.78, inner=0.9, fine=5, fine_depth=0.14, shine=0.03,
    shine_width=0.12, cut_from=0.82, cut_spread=0.10, splits=3, point=0.10)]),
                  CENTRE, Vector((RX * 0.9, RY * 0.6, RZ * 0.7)))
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


# 10-11. hairstyles tied back into a bun, made here: the low bun at the nape of the old women (centre
# parting, the hair drawn back smoothly over the tops of the ears) and the men's topknot, the cultivator's
# bun on the crown that the topknot crown (3.) sits round. Each is a VRoid scalp cap of the library (the
# base every VRoid hairstyle has, HairBack; HAIR_LIB=<lib dir> reads another library), thinned as the pack
# thins harvested hair, with sweeps laid over it and a bun. A sweep is a broad flat lock lying on the cap,
# from a root at the hairline or the parting to the bun's foot, where the bun hides its end; each point
# of it is cast onto the cap along a line from the middle of the skull, kept off the skin (an ear) and
# never under the cap's edge (onto the forehead), so it never sinks into either. The bun is a rounded knot of locks coiling into its middle. Both take
# the strand texture of the beards (strands_material), tinted as the cap so dye_zones.py reads all of it
# as one hair, dyed in one colour; light runs over the sweeps as over a rounded head and over the bun as
# over a ball.
HAIR_BODY = {'hombredesnudo': 'hombre', 'mujerdesnuda': 'mujer', 'ninodesnudo': 'nino', 'ninadesnuda': 'nina'}.get(
    os.path.splitext(os.path.basename(BODY))[0])
HAIR_LIB = os.environ.get('HAIR_LIB') or os.path.normpath(os.path.join(
    os.path.dirname(os.path.abspath(sys.argv[sys.argv.index('--python') + 1])), '..', '..', '..', 'art_bases', 'generador', 'lib'))
# the share of the cap's triangles kept, as pack_library.RATIO thins a harvested hairstyle's
CAP_RATIO = 0.3
# the middle of the skull, which the sweeps are cast from: above and behind the head box's middle (the box
# holds the face down to the chin)
SKULL = Vector((C.x, C.y + RY * 0.1, C.z + RZ * 0.2))
skin_tree = BVHTree.FromPolygons(*face_surface())


def hair_dir(yaw, pitch):
    """A direction from the middle of the skull: yaw 0 to the front, 90 to the body's left (+x), 180 to
    the back; pitch up from the level, in degrees."""
    y, p = math.radians(yaw), math.radians(pitch)
    return Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))


def load_cap(piece):
    """The library's scalp cap for this body, alone, in world space, unbound and thinned: (object, its
    triangles' tree, its texture's mean colour)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(HAIR_LIB, HAIR_BODY, piece + '.glb'))
    new = [o for o in bpy.data.objects if o not in before]
    cap = next(o for o in new if o.type == 'MESH' and any('HairBack' in m.name for m in o.data.materials))
    mw = cap.matrix_world.copy()
    for m in list(cap.modifiers): cap.modifiers.remove(m)
    cap.parent = None
    cap.data.transform(mw); cap.matrix_world = Matrix.Identity(4)
    cap.vertex_groups.clear()
    for o in new:
        if o is not cap: bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = cap
    md = cap.modifiers.new('slim', 'DECIMATE'); md.ratio = CAP_RATIO; md.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier='slim')
    tree = BVHTree.FromPolygons([v.co.copy() for v in cap.data.vertices], [list(p.vertices) for p in cap.data.polygons])
    # the cap's texture made one flat colour, its own mean (its alpha kept): it is only the hair under the
    # sweeps, and its lighter nape showed between them as a pale band under the bun
    colour = (0.39, 0.27, 0.2)
    for node in cap.data.materials[0].node_tree.nodes:
        if node.type == 'TEX_IMAGE' and node.image is not None:
            img = node.image.copy(); node.image = img
            px = list(img.pixels[:])
            opaque = [i for i in range(0, len(px), 4) if px[i + 3] > 0.5]
            colour = tuple(sum(px[i + c] for i in opaque[::37]) / len(opaque[::37]) for c in range(3))
            for i in range(0, len(px), 4): px[i:i + 3] = colour
            img.pixels[:] = px; img.pack()
    return cap, tree, colour


def tinted(m, colour):
    """A strand material whose texture takes the cap's colour, its light kept: dye_zones.py then reads it
    as the same hair as the cap and dyes it (a grey texture over a brown cap was near the line it draws
    between hair and an ornament of its own colour)."""
    for node in m.node_tree.nodes:
        if node.type == 'TEX_IMAGE':
            img = node.image; px = list(img.pixels[:])
            k = 1.0 / max(colour)
            for i in range(0, len(px), 4):
                for c in range(3): px[i + c] *= colour[c] * k
            img.pixels[:] = px; img.pack()
    return m


def on_head(tree, d, last=None):
    """How far from the middle of the skull the hair lies along d: on the cap, and never less than a hair's
    thickness (HAIR_ON_SKIN) over the skin (an ear); where neither is, as far as the point before (last)."""
    far = SKULL + d * 0.6
    rs = []
    # each ray stops at the middle of the skull: past it, it met the far side of the head
    hit = tree.ray_cast(far, -d, 0.6)[0]
    if hit is not None: rs.append((hit - SKULL).length)
    # the skin from close by: from farther out a ray along a low direction met the shoulders or the arms
    skin = skin_tree.ray_cast(SKULL + d * RY * 2.2, -d, RY * 2.2)[0]
    if skin is not None: rs.append((skin - SKULL).length + HAIR_ON_SKIN)
    return max(rs) if rs else (last if last is not None else RY)


HAIR_ON_SKIN = 0.004


def depth_in_skull(q):
    """How far q is under the skin, along the line from the middle of the skull (0 or less: outside)."""
    r = q - SKULL
    hit = skin_tree.ray_cast(SKULL, r.normalized(), RY * 2.2)[0]
    return 0.0 if hit is None else (hit - SKULL).length - r.length


def hairline(tree, yaw, lo=-60.0, hi=89.0):
    """The lowest pitch at this yaw where the cap is: where its edge is."""
    p = lo
    while p < hi:
        if tree.ray_cast(SKULL + hair_dir(yaw, p) * 0.6, -hair_dir(yaw, p), 0.6)[0] is not None: return p
        p += 0.5
    return hi


def ear_top(tree, yaw, lo=-40.0, hi=40.0):
    """The highest pitch at this yaw where the skin stands out of the cap (an ear), or lo if it does
    nowhere: a sweep laid over it stood out from the head like a flap. Only at the sides (EAR_YAWS): on
    the forehead the thinned cap's edge sinks into the skin, which stood out of it there too."""
    if not EAR_YAWS[0] <= abs((yaw + 180) % 360 - 180) <= EAR_YAWS[1]: return lo
    top, p = lo, lo
    while p <= hi:
        d = hair_dir(yaw, p)
        cap = tree.ray_cast(SKULL + d * 0.6, -d, 0.6)[0]
        skin = skin_tree.ray_cast(SKULL + d * RY * 2.2, -d, RY * 2.2)[0]
        if cap is not None and skin is not None and (skin - SKULL).length - (cap - SKULL).length > EAR_OUT: top = p
        p += 1.0
    return top


EAR_OUT = 0.006
EAR_YAWS = (50.0, 140.0)


class Hairline:
    """The lowest the sweeps may lie all round (every 3 degrees of yaw): margin degrees over the cap's
    edge (hairline(); down to it, so the sweeps cover its ragged edge, which read as a short fringe) and ear_margin over the top
    of an ear (ear_top()). A direction under it (on the forehead, the face, an ear) is raised onto it."""

    def __init__(self, tree, margin=-0.5, ear_margin=4.0):
        self.margin = margin
        self.edge = [hairline(tree, y) for y in range(-180, 181, 3)]
        self.pitch = [max(e + margin, ear_top(tree, y) + ear_margin) for e, y in zip(self.edge, range(-180, 181, 3))]

    def _at(self, table, yaw):
        yaw = (yaw + 180.0) % 360.0 - 180.0
        k = (yaw + 180.0) / 3.0
        i = max(0, min(len(table) - 2, int(k))); f = k - i
        return table[i] * (1 - f) + table[i + 1] * f

    def at(self, yaw):
        """The cap's edge at this yaw."""
        return self._at(self.edge, yaw)

    def low(self, yaw):
        """The lowest a sweep lies at this yaw."""
        return self._at(self.pitch, yaw)

    def clamp(self, d):
        yaw = math.degrees(math.atan2(d.x, -d.y)); pitch = math.degrees(math.asin(max(-1.0, min(1.0, d.z))))
        low = self.low(yaw)
        return hair_dir(yaw, low) if pitch < low else d


def bezier_dirs(ds, segs):
    """Directions along a Bezier curve through the control directions ds (2 to 4 of them), normalised."""
    out = []
    n = len(ds) - 1
    for k in range(segs + 1):
        t = k / segs
        p = Vector((0, 0, 0))
        for i, d in enumerate(ds):
            p += d * (math.comb(n, i) * t ** i * (1 - t) ** (n - i))
        out.append(p.normalized())
    return out


def place(tree, edge, q, off, side=0):
    """A sweep's vertex q put on the head: its direction from the middle of the skull raised over the
    lowest line (edge.low: the cap's edge, the ears), on side's half of the head where the parting is (side
    -1 or 1: never within PARTING of the middle over PARTING_FROM degrees of pitch), and off over the
    head there."""
    d = edge.clamp((q - SKULL).normalized())
    if side and math.degrees(math.asin(max(-1.0, min(1.0, d.z)))) > PARTING_FROM:
        r = q - SKULL
        if (r.x * side) < PARTING * r.length:
            d = Vector((side * PARTING * r.length, r.y, r.z)).normalized()
            d = edge.clamp(d)
    return SKULL + d * (on_head(tree, d) + off)


# the parting: on the top of the head (higher than this pitch from the skull's middle) the sweeps of a side
# keep this share of their distance from the middle line off it, so a line of the cap shows between them
PARTING_FROM = 20.0
PARTING = 0.02


def sweep(bm, uv, tree, edge, ds, width, column, lift, end_width=0.5, puff=0.0, segs=18, dome=0.09, v_end=0.24,
          v_root=0.985, side=0, pinch=0.0):
    """A broad lock lying on the head along the directions of bezier_dirs(ds): width wide (a fifth less
    at its root), narrowing to end_width of it at its end, lift over the cap and domed across by dome of
    its width, puffed out by puff and narrowed by pinch of its width in its middle (where it bends round
    the temple: wide, its outer edge fanned out into stretched triangles). Its radius along the way is smoothed and never under the
    cap's. Each of its vertices is then put on the head itself (place()): over the cap's edge and the ears,
    and on its side of a parting (side). The strand texture runs from the root (v_root, short of the
    texture's edge: at 1 it took the light, transparent tips across it) to v_end, short of the ragged tips
    the alpha cuts out. Returns its points."""
    dirs = [edge.clamp(d) for d in bezier_dirs(ds, segs)]
    rs = []
    for d in dirs: rs.append(on_head(tree, d, rs[-1] if rs else None))
    sm = rs[:]
    for _ in range(3):
        sm = [sm[0]] + [(sm[k - 1] + 2 * sm[k] + sm[k + 1]) / 4 for k in range(1, segs)] + [sm[-1]]
    pts = [SKULL + d * (max(s, r) + lift + puff * math.sin(math.pi * k / segs)) for k, (d, s, r) in enumerate(zip(dirs, sm, rs))]
    rows = []
    for k, (p, d) in enumerate(zip(pts, dirs)):
        t = k / segs
        tan = (pts[min(k + 1, segs)] - pts[max(k - 1, 0)]).normalized()
        across = tan.cross(d).normalized()
        w = width * (0.8 + 0.2 * min(1.0, t / 0.15)) * (1 - (1 - end_width) * t ** 1.5) * (1 - pinch * math.sin(math.pi * t))
        off = lift + puff * math.sin(math.pi * t)
        rows.append([bm.verts.new(place(tree, edge, p + across * s_ * w / 2, off, side)) if s_ else
                     bm.verts.new(place(tree, edge, p, off + w * dome, side)) for s_ in (-1, 0, 1)])
    u0 = 0.5 * column
    for k in range(segs):
        for j in range(2):
            f = bm.faces.new((rows[k][j], rows[k][j + 1], rows[k + 1][j + 1], rows[k + 1][j]))
            f.material_index = 1; f.smooth = True
            vs = [v_root - (v_root - v_end) * k / segs] * 2 + [v_root - (v_root - v_end) * (k + 1) / segs] * 2
            us = [u0 + 0.25 * j, u0 + 0.25 * (j + 1), u0 + 0.25 * (j + 1), u0 + 0.25 * j]
            for l, uu, vv in zip(f.loops, us, vs): l[uv].uv = (uu * 0.999 + 0.0005, vv)
    return pts


def bun(bm, uv, centre, axis, up, rx, ry, rz, locks=7, twist=1.3, rings=10, per_lock=4, back=0.55,
        swell=0.07, psi_max=178.0, v_end=0.26, v_root=0.985):
    """A rounded knot: an ellipsoid round centre, its apex along axis (rz along it, rx across, ry along
    up), its back half (against the head) back times as deep. It is locks locks side by side, each coiling
    twist radians round the axis from its root at the back to the apex, rounded across (swell) and
    carrying the strand texture from its root (v_root) to v_end. It is shut round at the back (psi_max):
    where the head curves away under it, an open back showed its inside, lit white. Returns its
    vertices."""
    axis = axis.normalized(); up = (up - axis * up.dot(axis)).normalized(); side = axis.cross(up)
    made = []
    for L_ in range(locks):
        rows = []
        for i in range(rings + 1):
            psi = math.radians(psi_max) * (1 - i / rings)  # i = 0 at the root (the back), rings at the apex
            row = []
            for j in range(per_lock + 1):
                f = j / per_lock
                th = 2 * math.pi * (L_ + f) / locks + twist * (math.radians(psi_max) - psi) / math.radians(psi_max)
                k = 1 + swell * math.sin(math.pi * f) * math.sin(psi)
                depth = rz if psi < math.pi / 2 else rz * back
                q = centre + side * (rx * k * math.sin(psi) * math.cos(th)) + up * (ry * k * math.sin(psi) * math.sin(th)) \
                    + axis * (depth * math.cos(psi))
                row.append(bm.verts.new(q))
            rows.append(row)
        made += [v for r in rows for v in r]
        for i in range(rings):
            for j in range(per_lock):
                quad = (rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j])
                if i == rings - 1: quad = (rows[i][j], rows[i][j + 1], rows[i + 1][j])  # the apex: one point
                f = bm.faces.new(quad); f.material_index = 2; f.smooth = True
                vs = [v_root - (v_root - v_end) * i / rings] * 2 + [v_root - (v_root - v_end) * (i + 1) / rings] * 2
                us = [0.5 + 0.5 * j / per_lock, 0.5 + 0.5 * (j + 1) / per_lock, 0.5 + 0.5 * (j + 1) / per_lock,
                      0.5 + 0.5 * j / per_lock]
                for l, uu, vv in zip(f.loops, us, vs): l[uv].uv = (uu * 0.999 + 0.0005, vv)
    return made


def build_tied_hair(name, cap_piece, sex, layout):
    """The cap, the sweeps layout(tree) lays out and the bun it says, joined into one hair and exported as
    a__<name> (kind hair, bound whole to the head). layout returns (sweeps: [(directions, width, column,
    lift, end_width, puff, side of a parting or 0[, pinch])], bun: bun()'s arguments)."""
    cap, tree, colour = load_cap(cap_piece)
    edge = Hairline(tree)
    sweeps, knot = layout(tree, edge)
    bm = bmesh.new(); uv = bm.loops.layers.uv.new(cap.data.uv_layers[0].name)
    for ds, width, column, lift, end_w, puff, side, *pinch in sweeps:
        sweep(bm, uv, tree, edge, ds, width, column, lift, end_w, puff, side=side, pinch=(pinch or [0.0])[0])
    first_bun = len(bm.verts)
    made = bun(bm, uv, **knot)
    # the bun out of the skull: where the head bulges round its foot (the occiput over a low bun) its back
    # went 7 mm into it; it moves out along its axis until no vertex is under the skin
    for _ in range(4):
        deep = max(depth_in_skull(v.co) for v in made)
        if deep <= 0: break
        for v in made: v.co += knot['axis'].normalized() * (deep + 0.001)
        knot['centre'] = knot['centre'] + knot['axis'].normalized() * (deep + 0.001)
    n_made = len(bm.verts)
    # every face wound to look out from the head (a bun's from its own middle): the game draws both sides
    # and lights the back of a face as if its normal were turned round, so a sweep wound inwards (the
    # nape's) was lit from inside the head and came out white
    bm.normal_update()
    for f in bm.faces:
        out = f.calc_center_median() - (knot['centre'] if f.material_index == 2 else SKULL)
        if f.normal.dot(out) < 0: f.normal_flip()
    bm.normal_update()
    tag = name.title().replace('_', '')
    o = obj(name, bm, [cap.data.materials[0],
                       tinted(strands_material(tag + 'Sweep', strands=5, groove_floor=0.84, root_floor=0.86, shine=0.05,
                                               shine_width=0.06, fine=2, fine_depth=0.05), colour),
                       tinted(strands_material(tag + 'Bun', strands=4, groove_floor=0.76, root_floor=0.84, shine=0.05,
                                               shine_width=0.07, fine=2, fine_depth=0.06), colour)])
    # the cap's vertices first, then the sweeps', then the bun's (join puts the active object's first)
    n_cap = len(cap.data.vertices)
    bpy.ops.object.select_all(action='DESELECT')
    cap.select_set(True); o.select_set(True)
    bpy.context.view_layer.objects.active = cap
    bpy.ops.object.join()
    cap.name = name
    assert len(cap.data.vertices) == n_cap + n_made
    axis = knot['axis'].normalized(); up = (knot['up'] - axis * knot['up'].dot(axis)).normalized()
    # bun() lays rx along the side, ry along up and rz along the axis
    basis = Matrix((axis.cross(up), up, axis)).transposed()
    _hair_normals(cap, n_cap, range(n_cap + first_bun, n_cap + n_made), knot['centre'],
                  Vector((knot['rx'], knot['ry'], knot['rz'])), basis)
    export(name, cap, [], sex, extra={'kind': 'hair', 'tied': True})


def _hair_normals(o, n_cap, bun_verts, bun_centre, bun_radii, bun_basis):
    """Normals as of a rounded head round the middle of the skull for the cap and the sweeps, and of its
    own ball for the bun, blended a little with the faces' own turned outwards (as round_normals does). The
    cap's own normals, once thinned, pointed into the head under the bun and lit it white from above."""
    me = o.data
    bun_verts = set(bun_verts)
    head_r = Vector((RX * 1.1, RY * 1.0, RZ * 0.9))
    inv = bun_basis.inverted()
    ns = []
    for v in me.vertices:
        if v.index in bun_verts:
            local = inv @ (v.co - bun_centre)
            s = bun_basis @ Vector((local.x / bun_radii.x ** 2, local.y / bun_radii.y ** 2, local.z / bun_radii.z ** 2))
        else:
            q = v.co - SKULL
            s = Vector((q.x / head_r.x ** 2, q.y / head_r.y ** 2, q.z / head_r.z ** 2))
        s = s.normalized()
        own = v.normal if v.normal.dot(s) >= 0 else -v.normal
        ns.append((own * 0.3 + s * 0.7).normalized())
    me.normals_split_custom_set_from_vertices(ns)


def slerp_dir(a, b, t):
    """A direction t of the way from a to b (normalised linear blend: enough for the angles here)."""
    return (a * (1 - t) + b * t).normalized()


def foot_point(foot, axis, r, phi):
    """A point on the circle of radius r round foot, across axis, phi radians from its top towards the
    body's left (+x)."""
    up = Vector((0, 0, 1)); up = (up - axis * up.dot(axis))
    up = up.normalized() if up.length > 1e-6 else Vector((0, 1, 0))
    left = Vector((1, 0, 0)); left = (left - axis * left.dot(axis) - up * left.dot(up)).normalized()
    return foot + (up * math.cos(phi) + left * math.sin(phi)) * r


# 10. the low bun: the parting down the middle, the hair drawn from it over the temples and the tops of the
# ears back to a bun at the nape, and up into it from the nape's hairline
LOW_BUN_PITCH = -22.0          # where the bun's foot is on the back of the head, seen from the skull's middle
LOW_BUN = dict(rx=0.50, ry=0.40, rz=0.42)  # its half width, half height (shares of RX, RZ) and depth (of RY)
LOW_SWEEPS = 9                 # sweeps a side from the parting
LOW_NAPE = 7                   # sweeps from the nape's hairline
LOW_PUFF = 0.07                # how far the front ones stand off over the temples (a share of RX): a little volume


def low_bun_layout(tree, edge):
    sweeps = []
    axis = hair_dir(180, LOW_BUN_PITCH)
    foot = SKULL + axis * on_head(tree, axis)
    rx, ry, rz = RX * LOW_BUN['rx'], RZ * LOW_BUN['ry'], RY * LOW_BUN['rz']
    end = lambda phi, k=0.5: (foot_point(foot, axis, min(rx, ry) * k, phi) - SKULL).normalized()
    front = edge.at(0)
    for s in (-1, 1):
        for i in range(LOW_SWEEPS):
            t = i / (LOW_SWEEPS - 1)  # 0 the front-most, 1 at the crown
            a = math.radians(front + 1 + (122 - front - 1) * t)
            # the roots along the parting, the later ones (going back to the bun) a little off it
            root = Vector((s * (0.05 + 0.15 * t), -math.cos(a), math.sin(a))).normalized()
            e = end(s * math.radians(120 - 108 * t))
            # over the temple, along the hairline, then over the top of the ear
            c1 = slerp_dir(hair_dir(s * 70, edge.at(s * 70) + 10), slerp_dir(root, e, 1 / 3), t)
            c2 = slerp_dir(hair_dir(s * 120, max(edge.at(s * 120), 0) + 14), slerp_dir(root, e, 2 / 3), t)
            sweeps.append(([root, c1, c2, e], RX * (0.44 - 0.06 * t), i % 2, 0.0016 + 0.0005 * (LOW_SWEEPS - 1 - i), 0.45,
                           RX * LOW_PUFF * (1 - t), s, 0.3 * (1 - t)))
        # the hairline's own sweep, on top: from the parting along the edge of the cap over the temple and
        # the ear to the bun, so the cap's ragged edge (it read as a short fringe) is covered
        root = Vector((s * 0.05, -math.cos(math.radians(front)), math.sin(math.radians(front)))).normalized()
        # (over the ear, not down in front of it: dipping to the sideburn it stretched its triangles)
        sweeps.append(([root, hair_dir(s * 40, edge.at(s * 40) + 2), hair_dir(s * 95, max(edge.low(s * 95), 0) + 2),
                        end(s * math.radians(125))], RX * 0.36, 1, 0.0016 + 0.0005 * LOW_SWEEPS, 0.45,
                       RX * LOW_PUFF * 0.6, s, 0.3))
    for k in range(LOW_NAPE):  # the nape and behind the ears, up into the bun
        f = k / (LOW_NAPE - 1) * 2 - 1
        yaw = 180 + f * 72
        root = hair_dir(yaw, max(edge.low(yaw), edge.at(yaw) + 3))
        sweeps.append(([root, end(math.radians(180 + f * 100), 0.45)], RX * 0.42, k % 2, 0.0016 + 0.0006 * (k % 2), 0.55, 0.0, 0))
    knot = dict(centre=foot + axis * rz * 0.3, axis=axis, up=Vector((0, 0, 1)), rx=rx, ry=ry, rz=rz, locks=7, twist=1.3)
    return sweeps, knot


# 11. the topknot: the hair drawn up from the hairline all round into a bun on the crown, where the topknot
# crown (3.) stands: on its axis, narrower than it and no taller, so the crown sits round it and hides it
TOP_AXIS = Vector((C.x, C.y + RY * 0.25))  # the crown's axis (3.)
TOP_R = RX * 0.24                          # the bun's radius: the crown's is RX * 0.28
TOP_APEX = HI.z + RZ * 0.24                # its top: the crown's is HI.z + RZ * 0.26
TOP_SWEEPS = 18
TOP_ROOT_MIN = 6.0                         # the lowest root pitch at the front and the sides


def topknot_layout(tree, edge):
    foot = tree.ray_cast(Vector((TOP_AXIS.x, TOP_AXIS.y, HI.z + 0.3)), Vector((0, 0, -1)))[0]
    h = TOP_APEX - foot.z
    up = Vector((0, 0, 1))
    roots = []
    for k in range(TOP_SWEEPS):
        yaw = 360.0 * k / TOP_SWEEPS
        # the sideburns and round the ears stay the cap's short hair: the roots no lower than TOP_ROOT_MIN
        # there (a sweep from a sideburn crossed the temple like a flap), down to the nape's hairline behind
        back = max(0.0, min(1.0, (abs((yaw + 180) % 360 - 180) - 120) / 30))
        d = hair_dir(yaw, max(edge.low(yaw), edge.at(yaw) + 3, TOP_ROOT_MIN * (1 - back) + (edge.at(yaw) + 3) * back))
        roots.append((yaw, d, SKULL + d * on_head(tree, d)))
    sweeps = []
    for k, (yaw, d, p) in enumerate(roots):
        gap = ((p - roots[k - 1][2]).length + (p - roots[(k + 1) % TOP_SWEEPS][2]).length) / 2
        q = foot + Vector((math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), 0)) * TOP_R * 0.35
        e = (q - SKULL).normalized()
        sweeps.append(([d, slerp_dir(d, e, 0.5), e], gap * 1.35, k % 2, 0.0016 + 0.0008 * (k % 2), 0.3, 0.0, 0))
    knot = dict(centre=foot + up * h * 0.45, axis=up, up=Vector((0, -1, 0)), rx=TOP_R, ry=TOP_R, rz=h * 0.55,
                back=0.9, locks=6, twist=1.6)
    return sweeps, knot


if HAIR_BODY in ('mujer', 'nina'):
    build_tied_hair('hair_low_bun', 'u_mujer__hair', 'f', low_bun_layout)
if HAIR_BODY in ('hombre', 'nino'):
    build_tied_hair('hair_topknot', 'o10__hair', 'm', topknot_layout)
