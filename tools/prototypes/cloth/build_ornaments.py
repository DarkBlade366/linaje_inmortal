"""build_ornaments.py: makes the cultivation ornaments the 2D sheets had (
a bamboo hat, a topknot crown, a hairpin with dangling beads, a face veil, a jade pendant at the waist)
as 3D pieces fitted to one base body's head and waist, in the same shape as harvested pieces.

Usage: blender --background --python build_ornaments.py -- <body.glb> <out dir>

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
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=BODY)
new = [o for o in bpy.data.objects if o not in before]
arm = next(o for o in new if o.type == 'ARMATURE')
meshes = [o for o in new if o.type == 'MESH']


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


# 7-9. beards for grown men (paint_age.py paints the short ones on the skin): sheets of strands laid
# on the chin and the jaw and hanging free under them, dyed in the hair's colour by the generator. Each
# is worn over a beard painted on the face ('paint' in its card), which covers the jaw it grows from
def strands_material(name):
    """A dyed strand texture: fine vertical streaks of lighter and darker hair, the ends ragged at the
    bottom (v = 0), so a sheet reads as a lock of hair and not as cloth."""
    m = material(name + '_HAIR', (1, 1, 1, 1), False)
    w, h = 64, 256
    img = bpy.data.images.new(name + '_tex', w, h, alpha=True)
    import random
    rnd = random.Random(7)
    shade = [0.72 + 0.28 * rnd.random() for _ in range(w)]
    tip = [0.05 + 0.3 * rnd.random() for _ in range(w)]
    px = []
    for y in range(h):
        v = y / (h - 1)
        for x in range(w):
            s = shade[x] * (0.85 + 0.15 * v)
            px += [s, s, s, 1.0 if v > tip[x] else 0.0]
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


def on_face(x, z, lift=0.003):
    hit = face_tree.ray_cast(Vector((x, C.y - RY * 3, z)), Vector((0, 1, 0)))[0]
    return None if hit is None else hit.y - lift


def sheet(bm, uv, cols, rows, top, width, length, bulge=0.0, mat=0, sway=0.0):
    """A sheet of hair: its top edge across the face at heights top(u) (u from 0 at the right to 1 at
    the left), each column hanging length(u) under it, the sheet narrowing by width(u, v); laid on the
    face where the face is and hanging straight under it, pushed forward by bulge along its middle."""
    grid = []
    for r in range(rows + 1):
        v = r / rows
        line = []
        for c in range(cols + 1):
            u = c / cols
            x = C.x + width(u, v)
            z = top(u) - length(u) * v
            y = on_face(x, z)
            if y is None or (grid and y > grid[r - 1][c].co.y):
                y = grid[r - 1][c].co.y if grid else CHIN.y
            y -= bulge * math.sin(math.pi * min(v * 1.6, 1.0)) * (1 - abs(2 * u - 1) ** 2)
            x += sway * v * v
            line.append(bm.verts.new(Vector((x, y, z))))
        grid.append(line)
    for r in range(rows):
        for c in range(cols):
            # wound so it looks out, away from the face: the other way it is lit from behind, dark
            f = bm.faces.new((grid[r][c], grid[r + 1][c], grid[r + 1][c + 1], grid[r][c + 1]))
            f.material_index = mat
            for l, (rr, cc) in zip(f.loops, ((r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1))):
                l[uv].uv = (cc / cols, 1 - rr / rows)
    return grid


def hang_chain(x, z, length, links=3):
    return [Vector((x, (on_face(x, z) or CHIN.y), z - length * k / links)) for k in range(links + 1)]


# 7. the immortal's beard: long, narrow and pointed, from the chin down to the chest
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
L = RZ * 1.9
for k, dy in enumerate((0.0, 0.010)):  # two layers, the back one a little behind: it has body
    sheet(bm, uv, 6, 10, lambda u: MOUTH_Z - RZ * 0.06 - RZ * 0.10 * abs(2 * u - 1),
          lambda u, v: RX * 0.32 * (2 * u - 1) * (1 - 0.9 * v ** 0.8), lambda u: L * (1 - 0.15 * abs(2 * u - 1)),
          bulge=RY * 0.10 + dy)
bm.normal_update()
export('beard_immortal', obj('beard_immortal', bm, [strands_material('BeardImmortal')]),
       [hang_chain(C.x, CHIN.z, L * 0.85)], 'm', extra={'beard': True, 'beard_paint': 'short'})

# 8. the bushy beard: wide, from the jaw on both sides, down to the top of the chest, its bottom round
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
L = RZ * 0.8
for dy in (0.0, 0.012):
    sheet(bm, uv, 12, 8, lambda u: MOUTH_Z - RZ * 0.04 - RZ * 0.12 * (1 - abs(2 * u - 1) ** 2),
          lambda u, v: RX * 0.60 * (2 * u - 1) * (1 - 0.45 * v), lambda u: L * (0.45 + 0.55 * (1 - abs(2 * u - 1) ** 2)),
          bulge=RY * 0.12 + dy)
bm.normal_update()
export('beard_bushy', obj('beard_bushy', bm, [strands_material('BeardBushy')]),
       [hang_chain(C.x, CHIN.z, L * 0.8)], 'm', extra={'beard': True, 'beard_paint': 'full'})

# 9. the long moustache and goatee: two thin locks from the corners of the mouth hanging down past the
# chin, and a thin pointed one from the chin
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
for side in (-1, 1):
    x0 = C.x + side * RX * 0.20
    sheet(bm, uv, 2, 8, lambda u: MOUTH_Z + RZ * 0.06,
          lambda u, v, s=side: s * RX * 0.06 + RX * 0.07 * (2 * u - 1) * (1 - 0.8 * v) + s * RX * 0.18 * min(v * 3, 1),
          lambda u: RZ * 1.05, bulge=RY * 0.03, sway=0.0)
sheet(bm, uv, 2, 8, lambda u: CHIN.z + RZ * 0.12,
      lambda u, v: RX * 0.10 * (2 * u - 1) * (1 - 0.9 * v), lambda u: RZ * 0.85, bulge=RY * 0.04)
bm.normal_update()
export('beard_moustache_goatee', obj('beard_moustache_goatee', bm, [strands_material('BeardThin')]),
       [hang_chain(C.x, CHIN.z, RZ * 0.7, 2)], 'm', extra={'beard': True, 'beard_paint': 'shadow'})
