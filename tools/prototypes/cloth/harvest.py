"""Harvest every garment, hairstyle and accessory of a VRoid character as pieces fitted to one of our
base bodies, each a .glb with its own skeleton (the body's bones plus the swinging bones the piece
needs) and a .json with what it is and how its swinging bones move.
  blender --background --python harvest.py -- <character.glb> <body.glb> <out dir> <prefix>

How a piece is fitted to the body:
  1. the character is turned to face the way the body faces;
  2. each of the character's main bones is moved onto the same bone of the body (its head to the
     body's head, its length pointing at the body's tail), carrying the piece with it;
  3. whatever of the piece ends up inside the body's skin is pushed just outside it;
  4. the piece is bound to the body's own skeleton, with the swinging bones (sleeves, skirt flaps,
     sash ends, hair) added where they ended up.
"""
import bpy, bmesh, sys, os, json, struct
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
SRC, BODY, OUT, PREFIX = a[0], a[1], a[2], a[3]
# how far outside the skin a pushed piece rests
SKIN_GAP = 0.003
# how many smoothing steps undo the folds the push makes
UNFOLD_STEPS = 12
# the push follows the skin with the chest's tips rounded off, this many smoothing steps over the bust: pushed
# over the tips themselves, a dress kept two small bumps there that read as nipples through the cloth (h299121).
# The tips left under the cloth are hidden by cover_skin.py, as any skin poking through a garment
ROUND_BUST_STEPS = 30
os.makedirs(OUT, exist_ok=True)


def read_gltf_json(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    return json.loads(b[20:20 + n])


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == 'ARMATURE')
    return arm, [o for o in new if o.type == 'MESH']


def bone_world(arm, name, pose=False):
    b = (arm.pose.bones if pose else arm.data.bones)[name]
    m = arm.matrix_world @ (b.matrix if pose else b.matrix_local)
    return m


def forward(arm):
    """The way the character faces, flat on the ground: from the heel to the toes."""
    if 'J_Bip_L_ToeBase' not in arm.data.bones:  # a few characters have no toes: VRoid's own facing
        return Vector((0, -1, 0))
    f = bone_world(arm, 'J_Bip_L_ToeBase').translation - bone_world(arm, 'J_Bip_L_Foot').translation
    f.z = 0
    return f.normalized()


bpy.ops.wm.read_factory_settings(use_empty=True)
gj = read_gltf_json(SRC)
body_arm, body_meshes = import_glb(BODY)
skin = next(o for o in body_meshes if o.name.startswith('Body'))
body_face = next((o for o in body_meshes if o.name.startswith('Face')), None)
for o in body_meshes:
    if o is not skin and o is not body_face: bpy.data.objects.remove(o)


def rounded_skin():
    """A copy of the skin with its bust smoothed round (ROUND_BUST_STEPS), what the garments are pushed out of."""
    me = bpy.data.meshes.new_from_object(skin.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    wrap = bpy.data.objects.new('RoundedSkin', me); wrap.matrix_world = skin.matrix_world
    bpy.context.scene.collection.objects.link(wrap)
    bust = [g.index for g in skin.vertex_groups if 'Bust' in g.name]
    if bust:
        vg = wrap.vertex_groups.new(name='round')
        for v in me.vertices:
            w = max((g.weight for g in v.groups if g.group in bust), default=0.0)
            if w > 0: vg.add([v.index], w, 'REPLACE')
        md = wrap.modifiers.new('round', 'SMOOTH'); md.vertex_group = 'round'
        md.factor = 1.0; md.iterations = ROUND_BUST_STEPS
        bpy.context.view_layer.objects.active = wrap
        bpy.ops.object.modifier_apply(modifier='round')
    wrap.hide_render = True
    return wrap


wrap_skin = rounded_skin()
src_arm, src_meshes = import_glb(SRC)

# 1. face the same way
fb, fs = forward(body_arm), forward(src_arm)
ang = fs.to_2d().angle_signed(fb.to_2d())
if abs(ang) > 0.1:
    rot = Matrix.Rotation(-ang, 4, 'Z')
    for o in [src_arm] + src_meshes:
        if o.parent is None: o.matrix_world = rot @ o.matrix_world
    bpy.context.view_layer.update()

# 2a. the whole character scaled to the body's height, its hips over the body's hips: a skirt keeps
# its shape instead of following legs set further apart or closer together
def head_z(arm): return bone_world(arm, 'J_Bip_C_Head').translation.z
k = head_z(body_arm) / head_z(src_arm)
hb, hs = bone_world(body_arm, 'J_Bip_C_Hips').translation, bone_world(src_arm, 'J_Bip_C_Hips').translation
fit = Matrix.Translation(Vector((hb.x, hb.y, 0))) @ Matrix.Scale(k, 4) @ Matrix.Translation(Vector((-hs.x, -hs.y, 0)))
for o in [src_arm] + src_meshes:
    if o.parent is None: o.matrix_world = fit @ o.matrix_world
bpy.context.view_layer.update()
# 2b. then the arms, the head and the feet onto the body's own: sleeves follow the arms, hair the
# head, shoes the feet
FOLLOW = ('Shoulder', 'UpperArm', 'LowerArm', 'Hand', 'Thumb', 'Index', 'Middle', 'Ring', 'Little',
          'Neck', 'Head', 'Foot', 'ToeBase')
shared = [b.name for b in src_arm.data.bones if b.name.startswith('J_Bip') and b.name in body_arm.data.bones
          and any(f in b.name for f in FOLLOW)]
for name in shared:
    pb = src_arm.pose.bones[name]
    c = pb.constraints.new('COPY_LOCATION'); c.target = body_arm; c.subtarget = name
    if body_arm.data.bones[name].length > 1e-4 and body_arm.data.bones[name].children:
        t = pb.constraints.new('DAMPED_TRACK'); t.target = body_arm; t.subtarget = name; t.head_tail = 1.0
bpy.context.view_layer.update()

# the pieces: Body's materials grouped by asset (everything but its skin), and every other mesh
def asset_key(mat_name):
    n = mat_name.replace(' (Instance)', '')
    for tag in ('_CLOTH', '_HAIR', '_MAT'):
        if tag in n: return n.split(tag)[0]
    return n


pieces = {}  # key -> list of (mesh object, material indexes)
for o in src_meshes:
    if o.name.startswith('Face') or o.name.startswith('Icosphere') or not o.data.polygons: continue
    if o.name.startswith('Body'):
        for i, m in enumerate(o.data.materials):
            if m is None or 'SKIN' in m.name: continue
            key = 'hair' if 'HAIR' in m.name else asset_key(m.name)
            pieces.setdefault(key, []).append((o, i))
    elif o.name.startswith('Hair'):
        pieces.setdefault('hair', []).append((o, None))
    else:
        pieces.setdefault(o.name.split('.')[0], []).append((o, None))


# HARVEST_JOIN="A=B[,C=D]": the asset B is harvested as part of A, one piece (VRoid splits some robes in two
# layers, each with one sleeve: h299121's outer robe has the left, its inner one the right)
for pair in filter(None, os.environ.get('HARVEST_JOIN', '').split(',')):
    into, part = pair.split('=')
    if into not in pieces or part not in pieces:
        raise SystemExit('HARVEST_JOIN %s: no such asset (%s)' % (pair, ', '.join(sorted(pieces))))
    pieces[into] += pieces.pop(part)


def kind_of(key):
    for k in ('Tops', 'Bottoms', 'Onepiece', 'Onepice', 'Shoes', 'Accessory', 'hair'):
        if k.lower() in key.lower(): return {'Onepice': 'Onepiece'}.get(k, k).lower()
    return 'other'


# the swinging bones and how they move, from the character's VRM data
node_names = [n.get('name', '') for n in gj['nodes']]
springs = []
ext = gj.get('extensions', {})
if 'VRM' in ext:
    for g in ext['VRM'].get('secondaryAnimation', {}).get('boneGroups', []):
        for r in g.get('bones', []):
            springs.append({'root': node_names[r], 'stiffness': g.get('stiffiness', 1.0),
                            'gravity': g.get('gravityPower', 0.0), 'drag': g.get('dragForce', 0.4),
                            'radius': g.get('hitRadius', 0.02)})
elif 'VRMC_springBone' in ext:
    for s in ext['VRMC_springBone'].get('springs', []):
        j0 = s['joints'][0]
        springs.append({'root': node_names[j0['node']], 'stiffness': j0.get('stiffness', 1.0),
                        'gravity': j0.get('gravityPower', 0.0), 'drag': j0.get('dragForce', 0.4),
                        'radius': j0.get('hitRadius', 0.02)})


def descendants(arm, name):
    out, todo = [], [arm.data.bones[name]]
    while todo:
        b = todo.pop(); out.append(b.name); todo.extend(b.children)
    return out


def skin_image(mesh_obj):
    for m in mesh_obj.data.materials:
        if m and 'Body_00_SKIN' in m.name:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image: return n.image
    return None


PAINT_ALPHA = None  # how much of each skin texel the character painted (a bodice): that skin stays


def painted_vertices():
    """The body's vertices whose skin texel carries the character's paint."""
    if PAINT_ALPHA is None: return set()
    h, w = PAINT_ALPHA.shape
    uv = skin.data.uv_layers.active.data
    out = set()
    for loop in skin.data.loops:
        u, v = uv[loop.index].uv
        x = min(w - 1, max(0, int(u * w))); y = min(h - 1, max(0, int(v * h)))
        if PAINT_ALPHA[y, x] > 0.5: out.add(loop.vertex_index)
    return out


def paint_overlay():
    """What the character has painted on its skin instead of modelled (a bodice, a necklace,
    stockings): the texels where its skin texture differs from the body's. Every VRoid body shares
    the same texture layout, so this lays straight over our body's skin."""
    import numpy as np
    src_body = next((o for o in src_meshes if o.name.startswith('Body')), None)
    si, bi = skin_image(src_body), skin_image(skin)
    if si is None or bi is None: return None
    w, h = bi.size
    if tuple(si.size) != (w, h):
        si = si.copy(); si.scale(w, h)
    sp = np.array(si.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bp = np.array(bi.pixels[:], dtype=np.float32).reshape(h, w, 4)
    diff = np.abs(sp[..., :3] - bp[..., :3]).max(axis=2)
    alpha = np.clip((diff - 0.12) / 0.08, 0.0, 1.0)
    global PAINT_ALPHA
    # where our body itself is painted dark (the woman's band over the chest) the character's plain skin
    # differs too, but that is not something the character painted
    own_dark = bp[..., :3].mean(axis=2) < 0.3
    PAINT_ALPHA = np.where(own_dark, 0.0, alpha)
    if (alpha > 0.5).sum() < 500: return None
    out = sp.copy(); out[..., 3] = alpha
    img = bpy.data.images.new('paint', w, h, alpha=True)
    img.pixels[:] = out.ravel()
    path = os.path.join(OUT, PREFIX + '__paint.png')
    img.filepath_raw = path; img.file_format = 'PNG'; img.save()
    print('PAINT', path, int((alpha > 0.5).sum()))
    return os.path.basename(path)


# skin bones whose skin a garment may hide: the trunk only (an arm hidden in a wide sleeve would leave
# the sleeve hollow when seen into)
# and of it only the bust, the one shape a garment cut for another body cannot cover: hiding the chest
# around it would open holes in a low neckline
TRUNK = ('J_Sec_L_Bust1', 'J_Sec_L_Bust2', 'J_Sec_R_Bust1', 'J_Sec_R_Bust2')
COVER_REACH = 0.06   # skin this close under the cloth is covered
POKE_REACH = 0.08    # skin this far out through the cloth pokes through it


def covered_skin(piece):
    """The body's trunk skin under this garment, which would otherwise poke through it where the
    garment was cut for another shape: as glTF positions (Y up), to hide in the game."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = piece.evaluated_get(dg); pm = ev.to_mesh()
    tree = BVHTree.FromPolygons([piece.matrix_world @ v.co for v in pm.vertices], [list(f.vertices) for f in pm.polygons])
    ev.to_mesh_clear()
    names = [g.name for g in skin.vertex_groups]
    out = []
    painted = set()
    mw = skin.matrix_world; nw = mw.to_3x3().inverted().transposed()
    for v in skin.data.vertices:
        if not v.groups: continue
        top = max(v.groups, key=lambda g: g.weight)
        if names[top.group] not in TRUNK: continue
        p = mw @ v.co; n = (nw @ v.normal).normalized()
        hit_out = tree.ray_cast(p + n * 0.001, n, COVER_REACH)[0]
        hit_in = tree.ray_cast(p - n * 0.001, -n, POKE_REACH)[0]
        if hit_out is not None or hit_in is not None:
            out.append([round(p.x, 4), round(p.z, 4), round(-p.y, 4)])
    return out


def bbox(o):
    """Centre and size of a mesh as it stands now (posed), in the world."""
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    pts = [o.matrix_world @ v.co for v in ev.data.vertices] if ev.data.vertices else [Vector()]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return (lo + hi) / 2, hi - lo


def on_head(obj, groups):
    """A piece most of whose weight is on the head and the hair bones."""
    tot = head = 0.0
    for v in obj.data.vertices:
        for g in v.groups:
            tot += g.weight
            n = groups[g.group]
            if n == 'J_Bip_C_Head' or n.startswith('J_Sec_Hair') or n.startswith('J_Adj'): head += g.weight
    return tot > 0 and head / tot > 0.6


src_face = next((o for o in src_meshes if o.name.startswith('Face')), None)
paint = paint_overlay()
paint_given = False
depsgraph = bpy.context.evaluated_depsgraph_get()
made = []
for key, parts in pieces.items():
    # one new mesh with the piece's faces, in the shape the posed character gives them
    bm = bmesh.new()
    mats, groups = [], []
    for o, mi in parts:
        ev = o.evaluated_get(depsgraph)
        me = ev.to_mesh()
        part = bmesh.new(); part.from_mesh(me)
        if mi is not None:
            bmesh.ops.delete(part, geom=[f for f in part.faces if f.material_index != mi], context='FACES')
            bmesh.ops.delete(part, geom=[v for v in part.verts if not v.link_faces], context='VERTS')
        part.transform(o.matrix_world)
        # keep material and vertex group indexes apart per source mesh
        offset_mat = len(mats)
        src_mats = list(o.data.materials)
        for f in part.faces:
            m = src_mats[f.material_index]
            if m not in mats: mats.append(m)
            f.material_index = mats.index(m)
        dl = part.verts.layers.deform.verify()
        gmap = {}
        for vg in o.vertex_groups:
            if vg.name not in groups: groups.append(vg.name)
            gmap[vg.index] = groups.index(vg.name)
        for v in part.verts:
            d = v[dl]; w = {gmap[k]: x for k, x in d.items() if k in gmap}
            d.clear()
            for k, x in w.items(): d[k] = x
        tmp = bpy.data.meshes.new('tmp'); part.to_mesh(tmp); part.free()
        bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
        ev.to_mesh_clear()
    if not bm.faces:
        bm.free(); continue
    me = bpy.data.meshes.new(PREFIX + '_' + key)
    bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    piece = bpy.data.objects.new('Garment', me)
    bpy.context.scene.collection.objects.link(piece)
    for g in groups: piece.vertex_groups.new(name=g)
    # 2c. what sits on the head (hair, a hat, a hairpin) is sized to the head: a child's head is bigger
    # for its height than a grown-up's, so scaling by height alone leaves the hair too small
    if on_head(piece, groups) and src_face is not None and body_face is not None:
        sb, ss = bbox(body_face), bbox(src_face)
        ratio = Vector([sb[1][i] / max(ss[1][i], 1e-6) for i in range(3)])
        c_s, c_b = ss[0], sb[0]
        for v in piece.data.vertices:
            d = v.co - c_s
            v.co = c_b + Vector((d.x * ratio.x, d.y * ratio.y, d.z * ratio.z))
    # 3. pushed just outside the body's skin (not hair: it sits on the head, not on the skin)
    if key != 'hair':
        # a push straight out folds the cloth over a curve it was not made for (a bust under a robe
        # cut flat): the folds are smoothed back toward the cloth's own shape, then pushed out again
        bpy.context.view_layer.objects.active = piece
        for name, kind in (('fit', 'SHRINKWRAP'), ('unfold', 'CORRECTIVE_SMOOTH'), ('fit2', 'SHRINKWRAP')):
            md = piece.modifiers.new(name, kind)
            if kind == 'SHRINKWRAP':
                md.target = wrap_skin; md.wrap_method = 'NEAREST_SURFACEPOINT'; md.wrap_mode = 'OUTSIDE'
                md.offset = SKIN_GAP * (1 if name == 'fit' else 2)
            else:
                md.rest_source = 'ORCO'; md.iterations = UNFOLD_STEPS; md.factor = 0.5
                md.smooth_type = 'LENGTH_WEIGHTED'; md.use_only_smooth = False
        for name in ('fit', 'unfold', 'fit2'): bpy.ops.object.modifier_apply(modifier=name)
    # 4. the body's skeleton, plus the character's other bones where the pose left them
    dl = None
    used = set()
    for v in me.vertices:
        for g in v.groups:
            if g.weight > 0.01: used.add(groups[g.group])
    rig_data = body_arm.data.copy(); rig = bpy.data.objects.new('Armature', rig_data)
    bpy.context.scene.collection.objects.link(rig); rig.matrix_world = body_arm.matrix_world
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    inv = rig.matrix_world.inverted()
    extra = [b for b in src_arm.data.bones if b.name not in rig.data.edit_bones]
    for b in extra:  # parents come before children in the bone list
        m = inv @ bone_world(src_arm, b.name, pose=True)
        eb = rig.data.edit_bones.new(b.name)
        eb.head = m.translation
        eb.tail = m.translation + m.to_3x3() @ Vector((0, max(b.length, 0.01), 0))
        eb.align_roll(m.to_3x3() @ Vector((0, 0, 1)))
        if b.parent and b.parent.name in rig.data.edit_bones: eb.parent = rig.data.edit_bones[b.parent.name]
    bpy.ops.object.mode_set(mode='OBJECT')
    piece.parent = rig
    mod = piece.modifiers.new('rig', 'ARMATURE'); mod.object = rig
    # the swinging chains this piece moves with
    mine = [s for s in springs if s['root'] in src_arm.data.bones and used & set(descendants(src_arm, s['root']))]
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True); piece.select_set(True)
    name = '%s__%s' % (PREFIX, key)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', use_selection=True,
                              export_animations=False, export_morph=False)
    meta = {'piece': name, 'source': os.path.basename(SRC), 'key': key, 'kind': kind_of(key),
            'materials': [m.name for m in mats], 'faces': len(me.polygons), 'springs': mine}
    if meta['kind'] in ('tops', 'onepiece', 'bottoms'):
        meta['hide_skin'] = covered_skin(piece)
    # the skin paint goes with the garment worn on the body: the top or the whole-body garment
    if paint and not paint_given and meta['kind'] in ('tops', 'onepiece'):
        meta['paint'] = paint; paint_given = True
    json.dump(meta, open(os.path.join(OUT, name + '.json'), 'w'), ensure_ascii=False, indent=1)
    made.append((name, meta['kind'], len(me.polygons), len(mine)))
    bpy.data.objects.remove(piece); bpy.data.objects.remove(rig)
for m in made: print('PIECE', *m)
