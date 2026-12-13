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
# the skin whose strongest bone is one of these always shows
OPEN_BONES = ('J_Bip_C_Head', 'J_Bip_C_Neck', 'Hand', 'Thumb', 'Index', 'Middle', 'Ring', 'Little')


def import_glb(path):
    before = set(bpy.data.objects)
    # as stored: guessing a bind pose moves the vertices bound to bones whose rest differs, such as
    # the chest's, and their positions would no longer match the game's
    bpy.ops.import_scene.gltf(filepath=path, guess_original_bind_pose=False)
    return [o for o in bpy.data.objects if o not in before]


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
candidates = []
open_skin = []
for v in skin.data.vertices:
    if v.index not in on_skin or not v.groups: continue
    top = max(v.groups, key=lambda g: g.weight)
    if is_open(names[top.group]):
        q = mw @ v.co; open_skin.append([round(q.x, 6), round(q.z, 6), round(-q.y, 6)])
        continue
    p = mw @ v.co; n = (nw @ v.normal).normalized()
    candidates.append((p, n))
print('SKIN', BODY, len(candidates), 'vertices can be covered')
# the skin that always shows, for poke_check.py to tell it from skin poking through
card_path = os.path.join(PACK, 'bodies', BODY + '.json')
card = json.load(open(card_path)); card.pop('open_tris', None); card['open_skin'] = open_skin
json.dump(card, open(card_path, 'w'), indent=1)

dir_ = os.path.join(PACK, BODY)
for f in sorted(os.listdir(dir_)):
    if not f.endswith('.json'): continue
    card_path = os.path.join(dir_, f)
    meta = json.load(open(card_path))
    if meta.get('kind') not in KINDS: continue
    new = import_glb(os.path.join(dir_, f[:-5] + '.glb'))
    tree = Cloth(new, meta, PACK)
    near = NEAR_SHOES if meta['kind'] == 'shoes' else NEAR
    out = []
    for p, n in candidates:
        # poking out means the cloth met going in faces the same way as the skin: its outside; the
        # inside of the cloth behind a thin neck is not that
        hit, normal = tree.ray(p - n * 0.001, -n, POKE_REACH)
        pokes = hit is not None and normal.dot(n) > 0
        if pokes or enclosed(tree, p, n) or tree.near(p, near):
            # six decimals: four, rounded again to the millimetre in the game, split a vertex lying on a
            # half millimetre from its match
            out.append([round(p.x, 6), round(p.z, 6), round(-p.y, 6)])  # Blender Z up to glTF Y up
    meta.pop('hide_tris', None); meta.pop('skin_surface', None)
    meta['hide_skin'] = out
    json.dump(meta, open(card_path, 'w'), indent=1)
    print('COVER', BODY, f[:-5], len(out))
    for o in new: bpy.data.objects.remove(o, do_unlink=True)
