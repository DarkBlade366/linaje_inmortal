"""Lists, for every garment of a packed library, the body skin it covers, so the game can skip it.

blender --background --python cover_skin.py -- <pack dir> <body>

A garment cut for another shape lets the skin under it poke through: at the tips of the chest, at
the toes inside a boot, at the heel over a sandal strap. Every skin vertex the garment lies over
(a ray out from the skin meets it close by) or that pokes out through it (a ray in meets it) is
listed; the head, the neck and the hands are never listed, since they show out of any garment, and
a sleeve hanging over a hand must not make the hand vanish. The positions go into the piece's card
as hide_skin; precompute_hide.gd turns them into triangle numbers.
"""
import bpy, json, math, os, sys
import numpy as np
from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree

PACK, BODY = sys.argv[sys.argv.index('--') + 1:][:2]
KINDS = ('tops', 'bottoms', 'onepiece', 'shoes')
# skin is covered when the cloth closes over it this close in every way out; farther in, the cloth
# hangs free and nothing pokes
COVER_REACH = 0.10
# skin this far out through the cloth pokes through it
POKE_REACH = 0.08
# skin this close to the cloth in any direction is under it, even where a ray slips through a slit
# or a hole in the garment's mesh, or where skin and cloth lie on each other; a shoe hugs the foot
# all round, so there it reaches farther
NEAR = 0.0015
NEAR_SHOES = 0.015
# open footwear (sandals: 'open' in curation.json) shows the foot between its straps: there only skin poking
# out through a strap or the sole, or lying this close under it, is hidden. Hiding the skin they close
# round (the toes between a strap and the sole) or within NEAR_SHOES took the toes off
NEAR_OPEN = 0.003
# no footwear hides the leg's skin higher than its own rim near it, less this: hiding the leg up to a boot's
# rim left it ragged, with the background showing between leg and boot (a triangle goes when two of its
# corners are hidden, and a long one reached over the rim; a child's leg triangles are long beside its boot).
# The foot below the ankle is left out of this (toes poking up through a boot's toe cap stand higher than the cap)
RIM = 0.045
RIM_REACH = 0.07
RIM_SIDE = 0.015
# the skin whose strongest bone is one of these always shows
OPEN_BONES = ('J_Bip_C_Head', 'J_Bip_C_Neck', 'Hand', 'Thumb', 'Index', 'Middle', 'Ring', 'Little')


def import_glb(path):
    before = set(bpy.data.objects)
    # as stored: guessing a bind pose moves the vertices bound to bones whose rest differs, such as
    # the chest's, and their positions would no longer match the game's
    bpy.ops.import_scene.gltf(filepath=path, guess_original_bind_pose=False)
    new = [o for o in bpy.data.objects if o not in before]
    # the importer draws the bones with a sphere mesh 1 m wide round the feet: it is no cloth. Taken for
    # one, it hid a child's forearms (its arm lies 1 m from the ground, and a ray met the sphere past it)
    shapes = {pb.custom_shape.name for o in new if o.type == 'ARMATURE' for pb in o.pose.bones if pb.custom_shape}
    kept = [o for o in new if o.name not in shapes]
    for name in shapes: bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
    return kept


def fan(n):
    """The skin's normal and eight ways leaning 45 degrees from it: the ways it could be seen from."""
    a = n.orthogonal().normalized(); b = n.cross(a)
    out = [n]
    for k in range(8):
        t = 2 * math.pi * k / 8
        out.append((n + a * math.cos(t) + b * math.sin(t)).normalized())
    return out


# a skin vertex this many ways out of which slip past the cloth is still covered. None: letting even
# two through hid skin at the bottom of a crossed collar's V and left a hole there; a leg seen edge-on
# through the slit of a robe stays visible instead
ESCAPES = 0
# the ways a camera looks at someone: level all round, and from above as on the map (Blender, Z up),
# as the ways back from the skin to that camera
VIEWS = [Vector((math.cos(2 * math.pi * k / 8) * c, math.sin(2 * math.pi * k / 8) * c, z))
         for k in range(8) for c, z in ((1.0, 0.0), (0.7071, 0.7071))] + [Vector((0, 0, 1))]


class Cloth:
    """A garment's triangles as drawn: a ray that meets a part its texture cuts away (alpha under
    the dye shader's 0.5) has not met cloth."""

    def __init__(self, objs, meta, pack):
        self.tris, self.uvs, self.tex = [], [], []
        images = {}
        pts, polys = [], []
        for o in objs:
            if o.type != 'MESH': continue
            me = o.data; me.calc_loop_triangles()
            uv = me.uv_layers.active.data if me.uv_layers.active else None
            for lt in me.loop_triangles:
                mat = me.materials[lt.material_index].name if me.materials else ''
                paint = next((v for k, v in meta.get('paints', {}).items()
                              if mat.split('.')[0].startswith(k.split(' (')[0])), None)
                img = None
                if paint and uv is not None:
                    path = os.path.join(pack, paint['texture'])
                    if path not in images:
                        im = bpy.data.images.load(path)
                        w, h = im.size
                        images[path] = (np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, 3], w, h)
                    img = images[path]
                base = len(pts)
                pts.extend(o.matrix_world @ me.vertices[i].co for i in lt.vertices)
                polys.append([base, base + 1, base + 2])
                self.uvs.append([Vector((*uv[l].uv, 0)) for l in lt.loops] if uv is not None else None)
                self.tex.append(img)
        self.pts = pts
        self.tree = BVHTree.FromPolygons(pts, polys)

    def drawn(self, index, at):
        img = self.tex[index]
        if img is None: return True
        a, b, c = self.pts[3 * index:3 * index + 3]
        uv = geometry.barycentric_transform(at, a, b, c, *self.uvs[index])
        alpha, w, h = img
        x = int(uv.x % 1.0 * w) % w; y = int(uv.y % 1.0 * h) % h  # Blender images start at the bottom
        return alpha[y, x] >= 0.5

    def ray(self, p, d, reach):
        """The first drawn cloth along a ray: (point, normal), or (None, None)."""
        start = p
        for _ in range(8):
            hit, normal, index, dist = self.tree.ray_cast(start, d, reach)
            if hit is None: return None, None
            if self.drawn(index, hit): return hit, normal
            reach -= dist + 0.0005; start = hit + d * 0.0005
            if reach <= 0: return None, None
        return None, None

    def near(self, p, reach):
        hit, normal, index, dist = self.tree.find_nearest(p, reach)
        return hit is not None and self.drawn(index, hit)


def enclosed(tree, p, n):
    """Skin the garment closes over: every way out from it, and every way back to a camera that could
    see it, meets the cloth. Skin that one way escapes shows through an opening, such as the V of a
    crossed collar, and stays."""
    ways = fan(n) + [v for v in VIEWS if v.dot(n) > 0.2]
    escapes = 0
    for d in ways:
        hit, normal = tree.ray(p + n * 0.001, d, COVER_REACH)
        # the cloth is met from its inside, so the camera sees its outside; met from its outside, the
        # camera would be looking at its back, which is not drawn, and would see the skin
        if hit is None or normal.dot(d) <= 0:
            escapes += 1
            if escapes > ESCAPES: return False
    return True


def is_open(bone):
    return any(b in bone for b in OPEN_BONES)


bpy.ops.wm.read_factory_settings(use_empty=True)
body = import_glb(os.path.join(PACK, 'bodies', BODY + '.glb'))
skin = next(o for o in body if o.type == 'MESH' and o.name.startswith('Body'))
names = [g.name for g in skin.vertex_groups]
mw = skin.matrix_world; nw = mw.to_3x3().inverted().transposed()
skin_mat = next(i for i, m in enumerate(skin.data.materials) if m and 'Body_00_SKIN' in m.name)
on_skin = set()
for f in skin.data.polygons:
    if f.material_index == skin_mat: on_skin.update(f.vertices)
# the body itself, so a ray going into the skin can tell the body's other side from the cloth: through a
# foot, the top of a sandal's sole faces up like the instep's skin, and is not cloth the skin pokes out of
_me = skin.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
BODY_TREE = BVHTree.FromPolygons([mw @ v.co for v in _me.vertices], [f.vertices for f in _me.polygons])
# the leg is the skin above the ankle joint, whatever its bone: the ankle's skin goes with the foot's bone,
# and a high boot's rim lies there. The toes are always below it
_arm = next(o for o in body if o.type == 'ARMATURE')
ANKLE_Z = (_arm.matrix_world @ _arm.data.bones['J_Bip_L_Foot'].head_local).z
# a robe marked 'closes_torso' in curation.json is shut from the obi up to the bust: the trunk's skin under the
# bust line goes whatever the rays say. A grown woman's kimono on a girl leaves a slit between its sewn-in bust
# and the obi, and her chest showed through it from the front; hidden, the slit shows the robe's inside
BUST_Z = (_arm.matrix_world @ _arm.data.bones['J_Bip_C_UpperChest'].head_local).z
TRUNK_BONES = ('J_Bip_C_Spine', 'J_Bip_C_Chest', 'J_Bip_C_UpperChest', 'Bust')
WHY = os.environ.get('COVER_WHY'); WHY_COUNT = {}
candidates = []
open_skin = []
for v in skin.data.vertices:
    if v.index not in on_skin or not v.groups: continue
    top = max(v.groups, key=lambda g: g.weight)
    if is_open(names[top.group]):
        q = mw @ v.co; open_skin.append([round(q.x, 6), round(q.z, 6), round(-q.y, 6)])
        continue
    p = mw @ v.co; n = (nw @ v.normal).normalized()
    candidates.append((p, n, p.z > ANKLE_Z, names[top.group]))
print('SKIN', BODY, len(candidates), 'vertices can be covered')
# the skin that always shows, for poke_check.py to tell it from skin poking through
card_path = os.path.join(PACK, 'bodies', BODY + '.json')
card = json.load(open(card_path)); card.pop('open_tris', None); card['open_skin'] = open_skin
json.dump(card, open(card_path, 'w'), indent=1)

CURATION = json.load(open(os.environ.get('CLOTH_CURATION') or
                          os.path.join(os.path.dirname(os.path.abspath(__file__)), 'curation.json')))['pieces']
# ONLY=<piece>,...: only these garments (add_piece.py trying one), the others' cards left as they are
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))


def rim_of(objs):
    """The footwear's points, to find its rim near any skin point: the highest of them close by."""
    from mathutils.kdtree import KDTree
    pts = [o.matrix_world @ v.co for o in objs if o.type == 'MESH' for v in o.data.vertices]
    kd = KDTree(len(pts))
    for i, q in enumerate(pts): kd.insert(q, i)
    kd.balance()
    return kd


def under_rim(kd, p, n):
    """Whether the skin point lies well under the footwear's rim right in front of it: only the footwear's
    points ahead of it, along its normal and within RIM_SIDE to either side, count. A boot's rim is higher
    at the back, and the highest point all round put the front of the leg, above a scalloped front rim,
    under it: hidden, it left gaps between the scallops with the boot's lining showing."""
    from mathutils import Vector
    ahead = Vector((n.x, n.y, 0))
    if ahead.length < 1e-6: return True
    ahead.normalize()
    tops = []
    for q, _, _ in kd.find_range(p, RIM_REACH):
        d = Vector((q.x - p.x, q.y - p.y, 0))
        if d.dot(ahead) > 0 and (d - ahead * d.dot(ahead)).length < RIM_SIDE: tops.append(q.z)
    return bool(tops) and p.z < max(tops) - RIM


dir_ = os.path.join(PACK, BODY)
for f in sorted(os.listdir(dir_)):
    if not f.endswith('.json') or (ONLY and f[:-5] not in ONLY): continue
    card_path = os.path.join(dir_, f)
    meta = json.load(open(card_path))
    if meta.get('kind') not in KINDS: continue
    new = import_glb(os.path.join(dir_, f[:-5] + '.glb'))
    tree = Cloth(new, meta, PACK)
    shoes = meta['kind'] == 'shoes'
    open_ = shoes and CURATION.get(f[:-5], {}).get('open', False)
    closes = CURATION.get(f[:-5], {}).get('closes_torso', False)
    near = NEAR_OPEN if open_ else NEAR_SHOES if shoes else NEAR
    rim = rim_of(new) if shoes else None
    out = []
    for p, n, leg, bone in candidates:
        # poking out means the cloth met going in faces the same way as the skin: its outside; the
        # inside of the cloth behind a thin neck is not that
        hit, normal = tree.ray(p - n * 0.001, -n, POKE_REACH)
        pokes = hit is not None and normal.dot(n) > 0
        if pokes and (open_ or not shoes):
            # the ray must meet the cloth before the body's other side: the instep is not poking out of a
            # sandal's sole under it, and a child's arm hanging by its side is not poking out of the shirt
            # the ray meets past the arm (it hid the forearms, ragged). Not so in closed footwear, where toes
            # standing wholly out of the toe cap are poking out of it
            back = BODY_TREE.ray_cast(p - n * 0.002, -n, POKE_REACH)[0]
            if back is not None and (back - p).length < (hit - p).length: pokes = False
        # the leg's skin by the footwear's rim stays, even where a ray from it meets the rim's inside as if
        # it poked out (a boot with a scalloped rim got teeth there; nothing showed through it before)
        if rim is not None and leg and not under_rim(rim, p, n): continue
        trunk = closes and p.z < BUST_Z and any(b in bone for b in TRUNK_BONES)
        if WHY and f.startswith(WHY):
            # COVER_WHY=<piece>: which rule hides the skin of each bone, to find one hiding too much
            for rule, hit in (('trunk', trunk), ('pokes', pokes), ('enclosed', not open_ and enclosed(tree, p, n)),
                              ('near', tree.near(p, near))):
                if hit: WHY_COUNT[(bone, rule)] = WHY_COUNT.get((bone, rule), 0) + 1
        if trunk or pokes or (not open_ and enclosed(tree, p, n)) or tree.near(p, near):
            # six decimals: four, rounded again to the millimetre in the game, split a vertex lying on a
            # half millimetre from its match
            out.append([round(p.x, 6), round(p.z, 6), round(-p.y, 6)])  # Blender Z up to glTF Y up
    meta.pop('hide_tris', None); meta.pop('skin_surface', None)
    meta['hide_skin'] = out
    json.dump(meta, open(card_path, 'w'), indent=1)
    print('COVER', BODY, f[:-5], len(out))
    for o in new: bpy.data.objects.remove(o, do_unlink=True)
if WHY:
    for (b, r), c in sorted(WHY_COUNT.items()): print('WHY', b, r, c)
