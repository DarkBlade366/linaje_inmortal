"""The cultivation high ponytail build_ponytail.py makes (a__hair_ponytail), read from its .glb, card and dye
maps (no Blender): a scalp with one clean hairline, a long round tail tied high on the crown in a gold cuff,
two front locks framing the face, all of it one dyed hair, lying on the head and off the body, bound to its
swinging chains.

It is looked for in PONYTAIL_LIB=<dir> if given, else in the library (art_bases/generador/lib), else where
add_piece.py stages pieces made by code (art_bases/generador/candidatas/cosecha/a); a body it is not built
for is skipped, saying how to build it.
"""
import json, os, sys, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
from tests.test_ornament_meshes import read_glb, accessor, ART, UP, FRONT, merged, components
from tests.test_hair_buns import Head, by_material, edges_and_areas

PIECE = 'a__hair_ponytail'
LIB = os.path.join(ART, 'lib')
BUILD = ('blender --background --python build_ponytail.py -- <body.glb> <out>/<body>, then '
         'blender --background --python dye_zones.py -- <out>/<body>/dye <out>/<body>/a__hair_ponytail.glb')
# the most triangles it may have: the median of the hairstyles shipped in the pack, harvested and thinned
BUDGET = 4638
# a robe's thickness over the skin (build_ornaments.ROBE): the tail and the front locks keep it off the body
ROBE = 0.028
HEADS = {}


def find(body):
    for base in (os.environ.get('PONYTAIL_LIB'), LIB, os.path.join(ART, 'candidatas', 'cosecha', 'a')):
        if base and os.path.exists(os.path.join(base, body, PIECE + '.glb')): return base
    return None


def skinned(path):
    """Every vertex of a .glb with its material, its bones' names and weights: (positions, material per
    vertex, [{bone: weight}])."""
    doc, binary = read_glb(path)
    pos, mats, weights = [], [], []
    for node in doc['nodes']:
        if 'mesh' not in node: continue
        joints = [doc['nodes'][j]['name'] for j in doc['skins'][node['skin']]['joints']]
        for p in doc['meshes'][node['mesh']]['primitives']:
            ps = accessor(doc, binary, p['attributes']['POSITION']).astype(np.float64)
            j = accessor(doc, binary, p['attributes']['JOINTS_0']).astype(int)
            raw = accessor(doc, binary, p['attributes']['WEIGHTS_0'])
            w = raw.astype(np.float64)
            if np.issubdtype(raw.dtype, np.integer): w /= np.iinfo(raw.dtype).max
            pos.append(ps); mats += [doc['materials'][p['material']]['name']] * len(ps)
            for jj, ww in zip(j, w):
                d = {}
                for a, b in zip(jj, ww):
                    if b > 1e-4: d[joints[a]] = d.get(joints[a], 0.0) + float(b)
                weights.append(d)
    return np.concatenate(pos), mats, weights


def boundary_loops(pos, tri):
    """The open edges of a mesh (welded by position), chained into loops: lists of welded vertices."""
    p, t = merged(pos, tri)
    count = {}
    for a, b, c in t:
        for x, y in ((a, b), (b, c), (c, a)):
            k = (min(x, y), max(x, y)); count[k] = count.get(k, 0) + 1
    nxt = {}
    for (x, y), n in count.items():
        if n == 1: nxt.setdefault(x, []).append(y); nxt.setdefault(y, []).append(x)
    loops, seen = [], set()
    for start in nxt:
        if start in seen: continue
        loop, prev, cur = [start], None, start
        seen.add(start)
        while True:
            step = [v for v in nxt[cur] if v != prev]
            if not step or step[0] == start: break
            prev, cur = cur, step[0]
            if cur in seen: break
            loop.append(cur); seen.add(cur)
        loops.append(loop)
    return p, loops


def edge_counts(pos, tri):
    p, t = merged(pos, tri)
    count = {}
    for a, b, c in t:
        for x, y in ((a, b), (b, c), (c, a)):
            k = (min(x, y), max(x, y)); count[k] = count.get(k, 0) + 1
    return count


def ray_hits(tris, origins, d):
    """For each origin, the distance along d to the first of tris (inf if none): Moller-Trumbore."""
    v0, v1, v2 = tris[:, 0], tris[:, 1], tris[:, 2]
    e1, e2 = v1 - v0, v2 - v0
    h = np.cross(d, e2); det = np.einsum('ij,ij->i', e1, h)
    ok = np.abs(det) > 1e-12
    v0, e1, e2, h, det = v0[ok], e1[ok], e2[ok], h[ok], det[ok]
    out = np.full(len(origins), np.inf)
    for k, o in enumerate(origins):
        s = o - v0
        u = np.einsum('ij,ij->i', s, h) / det
        q = np.cross(s, e1)
        v = (q @ d) / det
        t = np.einsum('ij,ij->i', e2, q) / det
        hit = (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
        if hit.any(): out[k] = t[hit].min()
    return out


class Body:
    """The whole body's skin (not only round the head) and its joints, for what hangs below the head."""

    def __init__(self, body):
        from tests.test_ornament_meshes import BODY_FILES
        doc, binary = read_glb(os.path.join(ART, 'cuerpos', BODY_FILES[body] + '.glb'))
        tris = []
        self.joints = {}
        for node in doc['nodes']:
            if 'mesh' not in node: continue
            skin = doc['skins'][node['skin']]
            names = [doc['nodes'][j].get('name') for j in skin['joints']]
            ibm = accessor(doc, binary, skin['inverseBindMatrices']).reshape(-1, 4, 4)
            for i, n in enumerate(names): self.joints[n] = np.linalg.inv(ibm[i].T)[:3, 3]
            for prim in doc['meshes'][node['mesh']]['primitives']:
                pos = accessor(doc, binary, prim['attributes']['POSITION']).astype(np.float64)
                tri = accessor(doc, binary, prim['indices']).astype(np.int64).reshape(-1, 3)
                tris.append(pos[tri])
        self.tris = np.concatenate(tris)

    def behind(self, points):
        """How far behind the back skin each point is, along the front axis (nan where no skin is behind or
        in front of it at that x and height)."""
        o = points.copy(); o[:, FRONT] = -2.0
        d = np.zeros(3); d[FRONT] = 1.0
        t = ray_hits(self.tris, o, d)
        return np.where(np.isfinite(t), (-2.0 + t) - points[:, FRONT], np.nan)

    def in_front(self, points):
        """How far in front of the front skin each point is (nan where there is none)."""
        o = points.copy(); o[:, FRONT] = 2.0
        d = np.zeros(3); d[FRONT] = -1.0
        t = ray_hits(self.tris, o, d)
        return np.where(np.isfinite(t), points[:, FRONT] - (2.0 - t), np.nan)


BODIES = {}


class Ponytail:
    body = None
    sex = 'm'

    @classmethod
    def setUpClass(cls):
        if cls.body is None: raise unittest.SkipTest('base class')
        cls.base = find(cls.body)
        if cls.base is None: raise unittest.SkipTest('%s not built for %s: %s' % (PIECE, cls.body, BUILD))
        cls.path = os.path.join(cls.base, cls.body, PIECE + '.glb')
        cls.mats = by_material(cls.path)
        cls.card = json.load(open(os.path.join(cls.base, cls.body, PIECE + '.json')))
        cls.head = HEADS.setdefault(cls.body, Head(cls.body))
        cls.whole = BODIES.setdefault(cls.body, Body(cls.body))
        name = lambda w: next(m for m in cls.mats if w in m)
        cls.scalp = cls.mats[name('HairBack')]
        cls.locks = cls.mats[name('Lock')]
        cls.gold = cls.mats[name('_METAL')]
        cls.lpos, cls.lock_parts = components(*cls.locks)
        h = cls.head
        # the tail's locks are behind the head's middle; the front locks in front of it
        cls.tail = [v for v, _ in cls.lock_parts if cls.lpos[v, FRONT].mean() < h.c[FRONT]]
        cls.front = [v for v, _ in cls.lock_parts if cls.lpos[v, FRONT].mean() >= h.c[FRONT]]

    # ---- what it is made of
    def test_card(self):
        c = self.card
        self.assertEqual(c['piece'], PIECE)
        self.assertEqual(c['kind'], 'hair')
        self.assertEqual(c['sex'], self.sex)
        # pack_library.ratio_for keeps every triangle of a piece from this source
        self.assertEqual(c['source'], 'build_ornaments.py')
        self.assertEqual(c['builder'], 'build_ponytail.py')
        self.assertEqual(sorted(c['materials']), sorted(self.mats))
        self.assertEqual(len(self.mats), 3)

    def test_three_swinging_chains(self):
        """The tail on a chain of five bones, each front lock on three, all hung from the head, each listed
        as a spring in the card with its root bone."""
        doc, _ = read_glb(self.path)
        names = {n.get('name') for n in doc['nodes']}
        roots = [s['root'] for s in self.card['springs']]
        self.assertEqual(roots, ['J_Sec_hair_ponytail_%d_1' % i for i in range(3)])
        for i, n in enumerate((5, 3, 3)):
            have = sorted(x for x in names if x and x.startswith('J_Sec_hair_ponytail_%d_' % i))
            self.assertEqual(len(have), n, have)
        parent = {}
        for i, node in enumerate(doc['nodes']):
            for ch in node.get('children', []): parent[doc['nodes'][ch]['name']] = node.get('name')
        for r in roots: self.assertEqual(parent[r], 'J_Bip_C_Head')
        for s in self.card['springs']:
            self.assertGreater(s['radius'], 0.0); self.assertGreater(s['stiffness'], 0.0)

    def test_all_of_the_hair_takes_the_hair_colour_and_the_gold_keeps_its_own(self):
        dye = json.load(open(os.path.join(self.base, self.body, 'dye', PIECE + '__dye.json')))
        hair = [m for m in self.mats if '_METAL' not in m]
        self.assertEqual(len(hair), 2)
        for m in hair:
            img = dye['images'][dye['materials'][m]]
            self.assertFalse(img['keep'], '%s keeps its colour: it would not be dyed' % m)
            self.assertEqual(len(img['zones']), 1, m)
        gold = next(m for m in self.mats if '_METAL' in m)
        if gold in dye['materials']:
            self.assertTrue(dye['images'][dye['materials'][gold]]['keep'])

    def test_triangles_few_and_sound(self):
        n = sum(len(t) for _, t in self.mats.values())
        self.assertLessEqual(n, BUDGET)
        for name, (pos, tri) in self.mats.items():
            edges, areas = edges_and_areas(pos, tri)
            self.assertGreater(areas.min(), 1e-10, '%s: a triangle with no area' % name)
            # a long lock's rings are up to 6 cm apart near its end, the scalp's rows a few cm (the cuff's pin
            # is a long thin cylinder: its sides are long and sound)
            if '_METAL' in name: continue
            self.assertLess(edges.max(), 0.08 if 'Lock' in name else 0.045, '%s: an edge of %.3f m' % (name, edges.max()))

    # ---- closed where it should be
    def test_every_lock_is_closed(self):
        """Each lock is a closed tube: shut at its root, drawn to a point at its tip, every edge between
        two triangles. Eight locks round two inner ones in the tail, two locks on each side in front."""
        for verts, tri in self.lock_parts:
            open_ = [k for k, n in edge_counts(self.lpos, tri).items() if n != 2]
            self.assertEqual(open_, [], 'a lock with %d open edges' % len(open_))
        self.assertEqual(len(self.tail), 10)
        self.assertEqual(len(self.front), 4)

    def test_the_cuff_is_closed(self):
        pos, parts = components(*self.gold)
        for verts, tri in parts:
            self.assertEqual([k for k, n in edge_counts(pos, tri).items() if n != 2], [])

    def test_the_scalp_has_one_clean_hairline(self):
        """The scalp is one sheet with two edges: the hairline all round the head, and a small ring round
        the tie, hidden in the cuff. The hairline is a smooth curve: seen from the middle of the skull its
        height changes gently from one column to the next (the library's cap had a jagged edge, cut by its
        texture, that read as a short ragged fringe)."""
        p, loops = boundary_loops(*self.scalp)
        self.assertEqual(len(loops), 2, [len(l) for l in loops])
        hair, tie = sorted(loops, key=lambda l: np.ptp(p[l], axis=0).max(), reverse=True)
        q = p[hair] - self.head.skull
        yaw = np.degrees(np.arctan2(q[:, 0], q[:, FRONT]))
        pitch = np.degrees(np.arcsin(q[:, UP] / np.linalg.norm(q, axis=1)))
        order = np.argsort(yaw); pitch = pitch[order]
        # going round, it turns from rising to falling only where the shape asks it (over the forehead, at
        # the temples, over each ear, at the nape): a jagged edge turns at nearly every column
        d = np.diff(np.r_[pitch, pitch[0]])
        turns = int((np.sign(d) != np.sign(np.roll(d, 1))).sum())
        self.assertLessEqual(turns, 8, 'the hairline turns up and down %d times round the head' % turns)
        # and it has no spike: from one column to the next (6.7 degrees round) its slope changes by less
        # than 7 degrees
        bend = np.abs(np.roll(pitch, 1) - 2 * pitch + np.roll(pitch, -1))
        self.assertLess(bend.max(), 7.0, 'the hairline bends %.1f degrees from one column to the next' % bend.max())
        # all round the head, and down to the nape behind
        self.assertGreater(yaw.max() - yaw.min(), 340)
        back = np.abs(np.abs(yaw[order]) - 180) < 15
        self.assertLess(pitch[back].max(), -35.0, 'the hair stops high over the nape')
        # the tie's ring is inside the cuff
        g = self.gold[0]
        self.assertLess(np.linalg.norm(p[tie] - g.mean(0), axis=1).max(), np.ptp(g, axis=0).max())

    def test_the_hairline_leaves_the_forehead_bare(self):
        """Over the middle of the forehead the scalp stops above the brows: the forehead shows."""
        h = self.head
        p, loops = boundary_loops(*self.scalp)
        hair = p[max(loops, key=lambda l: np.ptp(p[l], axis=0).max())]
        mid = hair[(hair[:, FRONT] > h.c[FRONT]) & (np.abs(hair[:, 0] - h.c[0]) < h.r[0] * 0.3)]
        self.assertGreater(len(mid), 0)
        self.assertGreater(mid[:, UP].min(), h.c[UP] + h.r[UP] * 0.25)

    # ---- on the head, not in it
    def test_nothing_inside_the_head(self):
        """Every vertex of the scalp, the locks and the cuff is outside the skin, along the line from the
        middle of the skull (1 mm of leeway)."""
        for name, (pos, _) in (('scalp', self.scalp), ('locks', self.locks), ('cuff', self.gold)):
            r = np.linalg.norm(pos - self.head.skull, axis=1)
            skin = self.head.skin_along(pos)
            inside = np.isfinite(skin) & (r < skin - 0.001)
            self.assertFalse(inside.any(), '%s: %d vertices inside the head, %.1f mm deep at most' % (
                name, inside.sum(), 1000 * (skin[inside] - r[inside]).max() if inside.any() else 0))

    def test_the_scalp_lies_close_on_the_head(self):
        """No more than 1.2 cm over the skin anywhere (pulled tight to the tie, not a puffed helmet), and
        thin at the hairline (no brim)."""
        pos = self.scalp[0]
        gap = np.linalg.norm(pos - self.head.skull, axis=1) - self.head.skin_along(pos)
        on = np.isfinite(gap)
        self.assertGreater(on.mean(), 0.9)
        self.assertLess(gap[on].max(), 0.012)
        p, loops = boundary_loops(*self.scalp)
        edge = p[max(loops, key=lambda l: np.ptp(p[l], axis=0).max())]
        eg = np.linalg.norm(edge - self.head.skull, axis=1) - self.head.skin_along(edge)
        self.assertLess(np.nanmax(np.where(np.isfinite(eg), eg, np.nan)), 0.0025)

    # ---- the tie and the tail
    def test_tied_high_on_the_crown(self):
        """The cuff is on the middle line, high on the head (above the top of the ears, near the top),
        behind its middle: seen from the side the tail is tied over the ears, not at the nape."""
        h = self.head; c = self.gold[0].mean(0)
        self.assertLess(abs(c[0] - h.c[0]), 0.003)
        self.assertGreater(c[UP], h.hi[UP] - h.r[UP] * 0.35)
        self.assertLess(c[FRONT], h.c[FRONT] - h.r[FRONT] * 0.2)

    def test_the_tail_rises_over_the_tie_and_hangs_to_the_waist(self):
        h = self.head; j = self.whole.joints
        tail = self.lpos[np.concatenate(self.tail)]
        self.assertGreater(tail[:, UP].max(), self.gold[0][:, UP].max(), 'the tail does not rise from the cuff')
        hips, neck = j['J_Bip_C_Hips'][UP], j['J_Bip_C_Neck'][UP]
        self.assertLess(tail[:, UP].min(), hips + (neck - hips) * 0.35, 'the tail ends above the middle of the back')
        self.assertGreater(tail[:, UP].min(), hips, 'the tail hangs below the hips')

    def test_the_tail_is_round_not_a_board(self):
        """Cut across at several heights down the back, from the neck to where its first lock ends (under
        that it thins into its tips), the tail is about as deep (front to back) as it is wide: seen from the
        side it is not a flat board."""
        h = self.head; j = self.whole.joints
        tail = self.lpos[np.concatenate(self.tail)]
        top, low = j['J_Bip_C_Neck'][UP], max(self.lpos[v][:, UP].min() for v in self.tail)
        for f in (0.1, 0.3, 0.5, 0.7):
            z = top - (top - low) * f
            cut = tail[np.abs(tail[:, UP] - z) < 0.01]
            self.assertGreater(len(cut), 6)
            w, d = np.ptp(cut[:, 0]), np.ptp(cut[:, FRONT])
            self.assertGreater(min(w, d) / max(w, d), 0.6, 'at %.2f m the tail is %.1f cm wide and %.1f deep' % (
                z, 100 * w, 100 * d))

    def test_the_tail_ends_in_uneven_tips(self):
        """The tail's locks end at their own lengths (over 3 cm between the first and the last) and their
        ends part sideways (the ends spread wider than the tail is a little above them)."""
        ends = np.array([self.lpos[v][self.lpos[v][:, UP].argmin()] for v in self.tail])
        self.assertGreater(np.ptp(ends[:, UP]), 0.03)
        tail = self.lpos[np.concatenate(self.tail)]
        above = tail[np.abs(tail[:, UP] - (ends[:, UP].max() + 0.06)) < 0.01]
        self.assertGreater(np.ptp(ends[:, 0]), np.ptp(above[:, 0]) * 0.8)

    def test_the_tail_keeps_off_the_back(self):
        """From a little under the neck's base down (where the robe's collar is), every vertex of the tail is
        behind the back's skin by a robe's thickness: it hangs over the clothes, not into them."""
        j = self.whole.joints
        tail = self.lpos[np.concatenate(self.tail)]
        low = tail[tail[:, UP] < j['J_Bip_C_Neck'][UP] - self.head.r[UP] * 0.25]
        gap = self.whole.behind(low)
        ok = np.isfinite(gap)
        self.assertGreater(ok.mean(), 0.5)
        self.assertGreaterEqual(gap[ok].min(), ROBE, 'the tail %.1f mm off the back' % (1000 * gap[ok].min()))

    # ---- the front locks
    def test_two_front_locks_in_front_of_the_ears_down_to_the_chest(self):
        """A pair of locks on each side of the face, mirrored, in front of the head's middle (the ears) at
        the cheeks, reaching under the chin to the chest."""
        h = self.head; j = self.whole.joints
        sides = {}
        for v in self.front:
            p = self.lpos[v]; sides.setdefault(int(np.sign(p[:, 0].mean() - h.c[0])), []).append(p)
        self.assertEqual(sorted(sides), [-1, 1])
        lows = {}
        for s, parts in sides.items():
            self.assertEqual(len(parts), 2)
            p = np.concatenate(parts)
            lows[s] = p[:, UP].min()
            self.assertLess(lows[s], j['J_Bip_C_Neck'][UP], 'side %d: the lock does not reach the chest' % s)
            cheek = p[(p[:, UP] < h.c[UP]) & (p[:, UP] > h.c[UP] - h.r[UP] * 0.6)]
            self.assertGreater(len(cheek), 0)
            self.assertGreater(cheek[:, FRONT].min(), h.c[FRONT] - h.r[FRONT] * 0.3, 'side %d: behind the ear' % s)
        self.assertLess(abs(lows[1] - lows[-1]), 0.005)

    def test_the_front_locks_keep_off_the_chest(self):
        """Over the chest (from a little under the neck's base) the front locks are in front of the skin by
        a robe's thickness."""
        j = self.whole.joints; h = self.head
        p = self.lpos[np.concatenate(self.front)]
        low = p[p[:, UP] < j['J_Bip_C_Neck'][UP] - h.r[UP] * 0.3]
        self.assertGreater(len(low), 0)
        gap = self.whole.in_front(low)
        ok = np.isfinite(gap)
        self.assertGreater(ok.mean(), 0.8)
        self.assertGreaterEqual(gap[ok].min(), ROBE - 0.001, 'a front lock %.1f mm off the chest' % (1000 * gap[ok].min()))

    # ---- bound to swing
    def test_bound_to_the_head_and_its_chains(self):
        """The scalp and the cuff move with the head alone; every vertex's weights add up to one; the tail's
        end follows its last bone and its arc over the head stays on the head; somewhere between two bones
        a vertex is shared by both, so the tail bends smoothly."""
        pos, mats, weights = skinned(self.path)
        for p, m, w in zip(pos, mats, weights):
            self.assertAlmostEqual(sum(w.values()), 1.0, places=2)
            if 'HairBack' in m or '_METAL' in m: self.assertEqual(list(w), ['J_Bip_C_Head'], m)
        locks = [(p, w) for p, m, w in zip(pos, mats, weights) if 'Lock' in m]
        h = self.head
        tail = [(p, w) for p, w in locks if p[FRONT] < h.c[FRONT]]
        lowest = min(tail, key=lambda pw: pw[0][UP])
        self.assertEqual(max(lowest[1], key=lowest[1].get), 'J_Sec_hair_ponytail_0_5')
        highest = max(tail, key=lambda pw: pw[0][UP])
        self.assertEqual(list(highest[1]), ['J_Bip_C_Head'])
        self.assertTrue(any(len(w) == 2 and all(k.startswith('J_Sec_hair_ponytail_0_') for k in w) for _, w in tail))
        front = [(p, w) for p, w in locks if p[FRONT] >= h.c[FRONT]]
        for p, w in front:
            self.assertTrue(all(k == 'J_Bip_C_Head' or k.startswith('J_Sec_hair_ponytail_1_') or
                                k.startswith('J_Sec_hair_ponytail_2_') for k in w), w)


class Man(Ponytail, unittest.TestCase):
    body = 'hombre'


class Boy(Ponytail, unittest.TestCase):
    body = 'nino'


class Woman(Ponytail, unittest.TestCase):
    body, sex = 'mujer', 'f'


class Girl(Ponytail, unittest.TestCase):
    body, sex = 'nina', 'f'


if __name__ == '__main__':
    unittest.main()
