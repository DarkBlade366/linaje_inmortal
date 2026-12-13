"""The hairstyles tied into a bun (block 6), read from their .glb and dye maps (no Blender):

- a__hair_low_bun (build_ornaments.py 10): the women's low bun, behind the head at the nape;
- a__hair_topknot (build_ornaments.py 11): the men's topknot, on the crown, where the topknot crown sits
  round it;
- h435323__hair_noflower and h435323__hair_plain (hair_variant.py): the high bun without its flower (and
  without its pin too), the rest of it untouched.

Each is looked for in BUN_LIB=<dir> if given, else in the library (art_bases/generador/lib), else where
add_piece.py stages it (art_bases/generador/candidatas/cosecha/<prefix>); a piece in none of them is
skipped, saying how to build it.
"""
import json, os, shutil, sys, tempfile, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
from tests.test_ornament_meshes import read_glb, accessor, primitives, ART, BODY_FILES, UP, FRONT
import hair_variant as HV

LIB = os.path.join(ART, 'lib')
BUILD = {'a': 'blender --background --python build_ornaments.py -- <body.glb> <out> hair (then dye_zones.py)',
         'h435323': 'python3 hair_variant.py <lib>/<body> h435323__hair <new> HAIR_03 HAIR_04 [HAIR_02]'}


def find(body, piece):
    """The folder holding body/piece.glb, or None."""
    prefix = piece.split('__')[0]
    for base in (os.environ.get('BUN_LIB'), LIB, os.path.join(ART, 'candidatas', 'cosecha', prefix)):
        if base and os.path.exists(os.path.join(base, body, piece + '.glb')): return base
    return None


def need(test, body, piece):
    base = find(body, piece)
    if base is None:
        test.skipTest('%s not built for %s: %s' % (piece, body, BUILD[piece.split('__')[0]]))
    return base


def by_material(path):
    """{material name: (positions, triangles)} of a .glb, its primitives of one material together."""
    out = {}
    for pos, tri, mat in primitives(path):
        if mat in out:
            p, t = out[mat]; out[mat] = (np.concatenate([p, pos]), np.concatenate([t, tri + len(p)]))
        else: out[mat] = (pos, tri)
    return out


def one(mats, word):
    names = [m for m in mats if word in m]
    assert len(names) == 1, (word, list(mats))
    return mats[names[0]]


class Head:
    """A body's bare head as build_ornaments.py measures it (every skin vertex mostly bound to the head
    bone): its box and middle, the middle of the skull the sweeps are cast from, the neck joint, and the
    skin's triangles round the head. glTF axes: y up, z to the front."""

    def __init__(self, body):
        doc, binary = read_glb(os.path.join(ART, 'cuerpos', BODY_FILES[body] + '.glb'))
        pts, tris = [], []
        for node in doc['nodes']:
            if 'mesh' not in node: continue
            skin = doc['skins'][node['skin']]
            names = [doc['nodes'][j].get('name') for j in skin['joints']]
            for prim in doc['meshes'][node['mesh']]['primitives']:
                pos = accessor(doc, binary, prim['attributes']['POSITION']).astype(np.float64)
                joints = accessor(doc, binary, prim['attributes']['JOINTS_0']).astype(int)
                raw = accessor(doc, binary, prim['attributes']['WEIGHTS_0'])
                weights = raw.astype(np.float64)
                if np.issubdtype(raw.dtype, np.integer): weights /= np.iinfo(raw.dtype).max
                k = weights.argmax(1)
                main = joints[np.arange(len(pos)), k]; w = weights[np.arange(len(pos)), k]
                head = np.array([names[j] == 'J_Bip_C_Head' for j in main]) & (w > 0.5)
                pts.append(pos[head])
                tri = accessor(doc, binary, prim['indices']).astype(np.int64).reshape(-1, 3)
                tris.append(pos[tri])
            if 'J_Bip_C_Neck' in names:
                ibm = accessor(doc, binary, skin['inverseBindMatrices']).reshape(-1, 4, 4)
                m = np.linalg.inv(ibm[names.index('J_Bip_C_Neck')].T)
                self.neck = m[:3, 3]
        pts = np.concatenate(pts)
        self.lo, self.hi = pts.min(0), pts.max(0)
        self.c = (self.lo + self.hi) / 2
        self.r = (self.hi - self.lo) / 2          # RX, RZ (up), RY (front-back) of the builder
        # build_ornaments' SKULL: up RZ * 0.2 and back RY * 0.1 (Blender +y is glTF -z)
        self.skull = self.c + np.array([0.0, self.r[UP] * 0.2, -self.r[FRONT] * 0.1])
        tris = np.concatenate(tris)
        near = (np.abs(tris.mean(1) - self.c) < self.r * 2.2).all(1)
        self.tris = tris[near]

    def skin_along(self, points):
        """How far from the middle of the skull the skin is towards each point (inf if no skin there)."""
        return self.along(self.tris, points)

    def along(self, tris, points):
        """How far from the middle of the skull the first of tris is towards each point (inf if none):
        rays from the skull's middle, Moller-Trumbore."""
        v0, v1, v2 = tris[:, 0], tris[:, 1], tris[:, 2]
        e1, e2 = v1 - v0, v2 - v0
        s = self.skull - v0
        out = np.full(len(points), np.inf)
        for k, p in enumerate(points):
            d = p - self.skull; d = d / np.linalg.norm(d)
            h = np.cross(d, e2); det = np.einsum('ij,ij->i', e1, h)
            ok = np.abs(det) > 1e-12
            u = np.einsum('ij,ij->i', s, h) / np.where(ok, det, 1)
            q = np.cross(s, e1)
            v = (q @ d) / np.where(ok, det, 1)
            t = np.einsum('ij,ij->i', e2, q) / np.where(ok, det, 1)
            hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
            if hit.any(): out[k] = t[hit].min()
        return out


def edges_and_areas(pos, tri):
    t = pos[tri]
    edges = np.linalg.norm(t - np.roll(t, 1, axis=1), axis=2)
    areas = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) / 2
    return edges, areas


class TiedHair:
    """What both built hairstyles share: a cap, sweeps and a bun, all dyed in the hair's one colour,
    lying on the head, never in it, and light."""
    piece = body = None

    @classmethod
    def setUpClass(cls):
        if cls.piece is None: raise unittest.SkipTest('base class')

    def setUp(self):
        self.base = need(self, self.body, self.piece)
        self.path = os.path.join(self.base, self.body, self.piece + '.glb')
        self.mats = by_material(self.path)
        self.head = HEADS.setdefault(self.body, Head(self.body))
        self.sweeps = one(self.mats, 'Sweep')
        self.bun = one(self.mats, 'Bun_HAIR')
        self.cap = one(self.mats, 'HairBack')

    def test_a_cap_sweeps_and_a_bun(self):
        self.assertEqual(len(self.mats), 3, list(self.mats))
        card = json.load(open(os.path.join(self.base, self.body, self.piece + '.json')))
        self.assertEqual(card['kind'], 'hair')
        self.assertEqual(card['source'], 'build_ornaments.py')
        self.assertEqual(sorted(card['materials']), sorted(self.mats))

    def test_all_of_it_takes_the_hair_colour(self):
        dye = json.load(open(os.path.join(self.base, self.body, 'dye', self.piece + '__dye.json')))
        self.assertEqual(sorted(dye['materials']), sorted(self.mats))
        for name, img in dye['images'].items():
            self.assertFalse(img['keep'], '%s keeps its own colour: it would not be dyed' % name)
            self.assertEqual(len(img['zones']), 1, name)

    def test_triangles_few_and_sound(self):
        """Fewer triangles than a shipped hairstyle has after thinning (BUDGET; the median of the pack's
        is 4 638), none without area, and none of the sweeps' or the bun's stretched (the cap is the
        library's, thinned as the pack thins hair: its long triangles are its own)."""
        n = sum(len(t) for _, t in self.mats.values())
        self.assertLessEqual(n, BUDGET)
        for name, (pos, tri) in self.mats.items():
            edges, areas = edges_and_areas(pos, tri)
            self.assertGreater(areas.min(), 1e-9, '%s: a triangle with no area' % name)
            if 'HairBack' in name: continue
            self.assertLess(edges.max(), 0.04, '%s: a triangle stretched %.3f m' % (name, edges.max()))

    def test_nothing_inside_the_skull(self):
        """Every vertex of the sweeps and the bun is outside the skin, along the line from the middle of
        the skull (1 mm of leeway)."""
        for name, (pos, _) in (('sweeps', self.sweeps), ('bun', self.bun)):
            r = np.linalg.norm(pos - self.head.skull, axis=1)
            skin = self.head.skin_along(pos)
            inside = r < skin - 0.001
            self.assertFalse(inside.any(), '%s: %d vertices inside the head, %.1f mm deep at most' % (
                name, inside.sum(), 1000 * (skin[inside] - r[inside]).max() if inside.any() else 0))

    def test_the_sweeps_lie_on_the_head(self):
        """No sweep stands off the head (a flap over an ear stood 2 cm out): along the line from the skull's
        middle every vertex is outside the cap and within 2 cm of it (its lift, the domes and the puff over
        the temples are at most about 1.8 cm; the cap itself stands about 1 cm off the skull), and the sweeps
        cover the cap's top."""
        pos, (cp, ct) = self.sweeps[0], self.cap
        gap = np.linalg.norm(pos - self.head.skull, axis=1) - self.head.along(cp[ct], pos)
        on = np.isfinite(gap)
        self.assertGreater(on.mean(), 0.8)
        self.assertGreaterEqual(gap[on].min(), -0.001, 'a sweep under the cap')
        self.assertLess(gap[on].max(), 0.02, 'a sweep %.1f mm off the cap' % (1000 * gap[on].max()))
        self.assertGreaterEqual(pos[:, UP].max(), self.cap[0][:, UP].max())


HEADS = {}
# the most triangles a built hairstyle may have: a shipped (harvested and thinned) one has 4 638 at the median
BUDGET = 3000


class LowBun(TiedHair, unittest.TestCase):
    piece, body = 'a__hair_low_bun', 'mujer'

    def test_the_bun_is_behind_the_head_at_the_nape(self):
        h = self.head; c = self.bun[0].mean(0)
        self.assertLess(c[FRONT], h.c[FRONT] - h.r[FRONT] * 0.7, 'the bun is not at the back of the head')
        self.assertLess(c[UP], h.c[UP] + h.r[UP] * 0.1, 'the bun is above the nape')
        self.assertGreater(c[UP], h.neck[UP], 'the bun hangs below the neck joint')
        self.assertLess(abs(c[0] - h.c[0]), 0.004, 'the bun is off the middle')

    def test_the_forehead_stays_bare(self):
        """Over the middle of the forehead no sweep comes lower than the cap's edge (the first sweeps hung
        over the eyes)."""
        h = self.head
        front = lambda p: (p[:, FRONT] > h.c[FRONT]) & (np.abs(p[:, 0] - h.c[0]) < h.r[0] * 0.35)
        cap, sw = self.cap[0], self.sweeps[0]
        self.assertGreaterEqual(sw[front(sw), UP].min(), cap[front(cap), UP].min() - 0.001)

    def test_a_parting_down_the_middle(self):
        """On the top of the head, from the hairline back, the sweeps of the two sides do not cross the
        middle: a line of the cap shows between them."""
        h = self.head; sw = self.sweeps[0]
        top = sw[(sw[:, UP] > h.hi[UP] - h.r[UP] * 0.25) & (sw[:, FRONT] > h.c[FRONT])]
        self.assertGreater(len(top), 0)
        self.assertFalse(((np.abs(top[:, 0] - h.c[0]) < 0.0015)).any(), 'a sweep over the parting')


class Topknot(TiedHair, unittest.TestCase):
    piece, body = 'a__hair_topknot', 'hombre'

    def crown(self):
        base = find(self.body, 'a__topknot_crown')
        pos = np.concatenate([p for p, _, _ in primitives(os.path.join(base or LIB, self.body, 'a__topknot_crown.glb'))])
        bottom = pos[:, UP].min()
        ring = pos[pos[:, UP] < bottom + 1e-4]
        axis = ring.mean(0)
        r = np.linalg.norm((ring - axis)[:, [0, FRONT]], axis=1).mean()
        return axis, r, bottom, pos[:, UP].max()

    def test_the_bun_is_on_top(self):
        h = self.head; b = self.bun[0]
        self.assertGreater(b[:, UP].max(), h.hi[UP] + 0.01, 'the bun does not rise over the head')
        self.assertGreater(b.mean(0)[UP], h.hi[UP] - 0.005)
        self.assertLess(abs(b.mean(0)[0] - h.c[0]), 0.003)

    def test_the_crown_sits_round_it(self):
        """The crown's cylinder holds the bun: on its axis, every bun vertex at the crown's heights inside
        its radius, the bun no taller than the crown, and the crown's base down in the hair."""
        axis, r, bottom, top = self.crown()
        b = self.bun[0]
        centre = b[b[:, UP] > np.percentile(b[:, UP], 50)].mean(0)
        self.assertLess(np.linalg.norm((centre - axis)[[0, FRONT]]), 0.003, 'the bun is off the crown\'s axis')
        inside = b[(b[:, UP] >= bottom) & (b[:, UP] <= top)]
        d = np.linalg.norm((inside - axis)[:, [0, FRONT]], axis=1)
        self.assertLessEqual(d.max(), r - 0.0005, 'the bun comes out of the crown\'s side by %.1f mm' % (1000 * (d.max() - r)))
        self.assertLessEqual(b[:, UP].max(), top - 0.0005, 'the bun comes out of the crown\'s top')
        cap = self.cap[0]
        under = cap[np.linalg.norm((cap - axis)[:, [0, FRONT]], axis=1) < r]
        self.assertLessEqual(bottom, under[:, UP].max(), 'the crown floats over the hair')
        self.assertLessEqual(b[:, UP].min(), under[:, UP].max() + 0.002, 'the bun floats over the hair')

    def test_the_sides_stay_short(self):
        """Round the ears nothing stands out from the head more than a hair's thickness or so: the roots
        there begin above the ears."""
        h = self.head; sw = self.sweeps[0]
        side = np.abs(sw[:, 0] - h.c[0]) > h.r[0] * 0.8
        self.assertLessEqual(np.abs(sw[side, 0] - h.c[0]).max(), h.r[0] + 0.012)


class TopknotBoy(Topknot):
    body = 'nino'


class Variant:
    """A high bun without some of its parts, beside the harvested one."""
    new = dropped = kept = None
    body = 'mujer'

    @classmethod
    def setUpClass(cls):
        if cls.new is None: raise unittest.SkipTest('base class')

    def setUp(self):
        self.base = need(self, self.body, self.new)
        self.mine = by_material(os.path.join(self.base, self.body, self.new + '.glb'))
        self.orig = by_material(os.path.join(LIB, self.body, 'h435323__hair.glb'))

    def test_the_parts_are_gone(self):
        for m in self.mine: self.assertFalse(any(d in m for d in self.dropped), m)
        doc, _ = read_glb(os.path.join(self.base, self.body, self.new + '.glb'))
        self.assertEqual(len(doc['images']), len(self.mine))
        self.assertEqual(len(doc['materials']), len(self.mine))

    def test_the_rest_is_untouched(self):
        """The bun, the back hair and (with the pin) the pin keep every vertex and triangle of the harvested
        hairstyle."""
        self.assertEqual(sorted(self.mine), sorted(m for m in self.orig if not any(d in m for d in self.dropped)))
        for m in self.mine:
            np.testing.assert_array_equal(self.mine[m][0], self.orig[m][0], err_msg=m)
            np.testing.assert_array_equal(self.mine[m][1], self.orig[m][1], err_msg=m)
        self.assertEqual(any('HAIR_02' in m for m in self.mine), self.kept)

    def test_its_card_and_dye(self):
        card = json.load(open(os.path.join(self.base, self.body, self.new + '.json')))
        orig = json.load(open(os.path.join(LIB, self.body, 'h435323__hair.json')))
        self.assertEqual(card['kind'], 'hair'); self.assertEqual(card['variant_of'], 'h435323__hair')
        self.assertEqual(card['springs'], orig['springs'])
        self.assertEqual(sorted(card['materials']), sorted(self.mine))
        self.assertEqual(card['faces'], sum(len(t) for _, t in self.mine.values()))
        dye = json.load(open(os.path.join(self.base, self.body, 'dye', self.new + '__dye.json')))
        odye = json.load(open(os.path.join(LIB, self.body, 'dye', 'h435323__hair__dye.json')))
        self.assertEqual(sorted(dye['materials']), sorted(self.mine))
        for m, img in dye['materials'].items():
            # the hair dyed, the gold pin in its own colour, as in the harvested hairstyle
            self.assertEqual(dye['images'][img]['keep'], odye['images'][odye['materials'][m]]['keep'], m)
        self.assertEqual(dye['images'][dye['materials'][next(m for m in self.mine if 'HAIR_01' in m)]]['keep'], False)


class NoFlower(Variant, unittest.TestCase):
    new, dropped, kept = 'h435323__hair_noflower', ('HAIR_03', 'HAIR_04'), True


class NoFlowerGirl(NoFlower):
    body = 'nina'


class Plain(Variant, unittest.TestCase):
    new, dropped, kept = 'h435323__hair_plain', ('HAIR_02', 'HAIR_03', 'HAIR_04'), False


class VariantTool(unittest.TestCase):
    """hair_variant.py on the harvested hairstyle, into a temporary folder."""

    def test_refuses_what_matches_nothing_and_an_empty_mesh(self):
        src = os.path.join(LIB, 'mujer')
        if not os.path.exists(os.path.join(src, 'h435323__hair.glb')): self.skipTest('no h435323__hair in the library')
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ValueError): HV.make_variant(src, 'h435323__hair', 'x__hair', ['NO_SUCH'], tmp)
            with self.assertRaises(ValueError): HV.make_variant(src, 'h435323__hair', 'x__hair', ['HAIR'], tmp)
            self.assertEqual(os.listdir(tmp), [])

    def test_the_binary_holds_only_what_is_used(self):
        src = os.path.join(LIB, 'mujer')
        if not os.path.exists(os.path.join(src, 'h435323__hair.glb')): self.skipTest('no h435323__hair in the library')
        with tempfile.TemporaryDirectory() as tmp:
            removed = HV.make_variant(src, 'h435323__hair', 'x__hair', ['HAIR_03', 'HAIR_04'], tmp)
            self.assertEqual(len(removed), 2)
            doc, binary = read_glb(os.path.join(tmp, 'x__hair.glb'))
            used = sum(bv['byteLength'] for bv in doc['bufferViews'])
            self.assertLessEqual(len(binary) - used, 4 * len(doc['bufferViews']))
            self.assertLess(os.path.getsize(os.path.join(tmp, 'x__hair.glb')),
                            os.path.getsize(os.path.join(src, 'h435323__hair.glb')))


if __name__ == '__main__':
    unittest.main()
