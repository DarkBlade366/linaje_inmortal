"""The cultivation half-up hairstyle build_halfup.py makes (a__hair_halfup), read from its .glb, card and dye
maps (no Blender): the ponytail's scalp with its clean hairline drawn to a small round knot at the back of
the crown on a gold ring with a pin through it, a mantle of loose locks from a line round the back of the
head down the back, two front locks framing the face; all of it one dyed hair, on the head and off the
body, bound to its swinging chains; and not the ponytail.

It is looked for in HALFUP_LIB=<dir> if given, else in the library (art_bases/generador/lib), else where
add_piece.py stages pieces made by code (art_bases/generador/candidatas/cosecha/a); a body it is not built
for is skipped, saying how to build it. The ponytail is looked for in the same places (PONYTAIL_LIB).
"""
import json, os, sys, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
from tests.test_ornament_meshes import read_glb, ART, UP, FRONT, components
from tests.test_hair_buns import Head, by_material, edges_and_areas
from tests import test_hair_ponytail as T
from tests.test_hair_ponytail import skinned, boundary_loops, edge_counts, Body, ROBE

PIECE = 'a__hair_halfup'
LIB = os.path.join(ART, 'lib')
BUILD = ('blender --background --python build_halfup.py -- <body.glb> <out>/<body>, then '
         'blender --background --python dye_zones.py -- <out>/<body>/dye <out>/<body>/a__hair_halfup.glb')
# the most triangles it may have: the median of the hairstyles shipped in the pack (harvested and thinned),
# as the ponytail; its long loose hair is paid for with fewer rings, not more triangles
BUDGET = 4638
CHAIN = 'J_Sec_hair_halfup_'
LOOSE_CHAINS, FRONT_CHAINS = (0, 1, 2), (3, 4)
HEADS, BODIES = T.HEADS, T.BODIES


def find(body, piece=PIECE, env='HALFUP_LIB'):
    for base in (os.environ.get(env), LIB, os.path.join(ART, 'candidatas', 'cosecha', 'a')):
        if base and os.path.exists(os.path.join(base, body, piece + '.glb')): return base
    return None


class Halfup:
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
        gpos = cls.gold[0]
        cls.ring_c = gpos.mean(0)
        reach = np.ptp(gpos, axis=0).max()
        # the knot: the lock part round the gold; the rest: the loose hair behind the head's middle, the
        # front locks in front of it
        near = lambda v: np.linalg.norm(cls.lpos[v].mean(0) - cls.ring_c) < reach
        cls.knot = [v for v, _ in cls.lock_parts if near(v)]
        rest = [(v, t) for v, t in cls.lock_parts if not near(v)]
        cls.loose = [v for v, _ in rest if cls.lpos[v, FRONT].mean() < h.c[FRONT]]
        cls.front = [v for v, _ in rest if cls.lpos[v, FRONT].mean() >= h.c[FRONT]]
        cls.tubes = [(v, t) for v, t in rest]
        cls.loose_all = cls.lpos[np.concatenate(cls.loose)]

    # ---- what it is made of
    def test_card(self):
        c = self.card
        self.assertEqual(c['piece'], PIECE)
        self.assertEqual(c['key'], 'hair_halfup')
        self.assertEqual(c['kind'], 'hair')
        self.assertEqual(c['sex'], self.sex)
        # pack_library.ratio_for keeps every triangle of a piece from this source
        self.assertEqual(c['source'], 'build_ornaments.py')
        self.assertEqual(c['builder'], 'build_halfup.py')
        self.assertEqual(sorted(c['materials']), sorted(self.mats))
        self.assertEqual(len(self.mats), 3)

    def test_five_swinging_chains(self):
        """The loose hair on three chains of four bones, each front lock on three, all hung from the head,
        each listed as a spring in the card with its root bone."""
        doc, _ = read_glb(self.path)
        names = {n.get('name') for n in doc['nodes']}
        roots = [s['root'] for s in self.card['springs']]
        self.assertEqual(roots, [CHAIN + '%d_1' % i for i in range(5)])
        for i, n in enumerate((4, 4, 4, 3, 3)):
            have = sorted(x for x in names if x and x.startswith(CHAIN + '%d_' % i))
            self.assertEqual(len(have), n, have)
        parent = {}
        for node in doc['nodes']:
            for ch in node.get('children', []): parent[doc['nodes'][ch]['name']] = node.get('name')
        for r in roots: self.assertEqual(parent[r], 'J_Bip_C_Head')
        for s in self.card['springs']:
            self.assertGreater(s['radius'], 0.0); self.assertGreater(s['stiffness'], 0.0)
            self.assertGreater(s['gravity'], 0.0)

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
            if '_METAL' in name: continue
            self.assertLess(edges.max(), 0.08 if 'Lock' in name else 0.045, '%s: an edge of %.3f m' % (name, edges.max()))

    # ---- closed where it should be
    def test_every_lock_is_closed(self):
        """Each loose and front lock is a closed tube; nine outer and four inner loose locks, two front
        locks a side; the knot is one round bun round the ring's axis."""
        for verts, tri in self.tubes:
            open_ = [k for k, n in edge_counts(self.lpos, tri).items() if n != 2]
            self.assertEqual(open_, [], 'a lock with %d open edges' % len(open_))
        self.assertEqual(len(self.loose), 13)
        self.assertEqual(len(self.front), 4)
        self.assertEqual(len(self.knot), 1)

    def test_the_gold_is_closed(self):
        pos, parts = components(*self.gold)
        for verts, tri in parts:
            self.assertEqual([k for k, n in edge_counts(pos, tri).items() if n != 2], [])

    # ---- the scalp (the ponytail's)
    def test_the_scalp_has_one_clean_hairline(self):
        """One sheet with two edges: the hairline, a smooth curve all round the head down to the nape, and a
        small ring round the knot's foot, inside the gold ring."""
        p, loops = boundary_loops(*self.scalp)
        self.assertEqual(len(loops), 2, [len(l) for l in loops])
        hair, tie = sorted(loops, key=lambda l: np.ptp(p[l], axis=0).max(), reverse=True)
        q = p[hair] - self.head.skull
        yaw = np.degrees(np.arctan2(q[:, 0], q[:, FRONT]))
        pitch = np.degrees(np.arcsin(q[:, UP] / np.linalg.norm(q, axis=1)))
        order = np.argsort(yaw); pitch = pitch[order]
        d = np.diff(np.r_[pitch, pitch[0]])
        turns = int((np.sign(d) != np.sign(np.roll(d, 1))).sum())
        self.assertLessEqual(turns, 8, 'the hairline turns up and down %d times round the head' % turns)
        bend = np.abs(np.roll(pitch, 1) - 2 * pitch + np.roll(pitch, -1))
        self.assertLess(bend.max(), 7.0)
        self.assertGreater(yaw.max() - yaw.min(), 340)
        g = self.gold[0]
        self.assertLess(np.linalg.norm(p[tie] - self.ring_c, axis=1).max(), np.ptp(g, axis=0).max())

    def test_the_hairline_leaves_the_forehead_bare(self):
        h = self.head
        p, loops = boundary_loops(*self.scalp)
        hair = p[max(loops, key=lambda l: np.ptp(p[l], axis=0).max())]
        mid = hair[(hair[:, FRONT] > h.c[FRONT]) & (np.abs(hair[:, 0] - h.c[0]) < h.r[0] * 0.3)]
        self.assertGreater(len(mid), 0)
        self.assertGreater(mid[:, UP].min(), h.c[UP] + h.r[UP] * 0.25)
        # and no lock crosses the middle of the forehead under the hairline
        lp = self.lpos
        over = lp[(lp[:, FRONT] > h.c[FRONT] + h.r[FRONT] * 0.5) & (np.abs(lp[:, 0] - h.c[0]) < h.r[0] * 0.25)]
        self.assertTrue(len(over) == 0 or over[:, UP].min() > h.c[UP] + h.r[UP] * 0.25)

    # ---- on the head, not in it
    def test_nothing_inside_the_head(self):
        for name, (pos, _) in (('scalp', self.scalp), ('locks', self.locks), ('gold', self.gold)):
            r = np.linalg.norm(pos - self.head.skull, axis=1)
            skin = self.head.skin_along(pos)
            inside = np.isfinite(skin) & (r < skin - 0.001)
            self.assertFalse(inside.any(), '%s: %d vertices inside the head, %.1f mm deep at most' % (
                name, inside.sum(), 1000 * (skin[inside] - r[inside]).max() if inside.any() else 0))

    def test_the_scalp_lies_close_on_the_head(self):
        pos = self.scalp[0]
        gap = np.linalg.norm(pos - self.head.skull, axis=1) - self.head.skin_along(pos)
        on = np.isfinite(gap)
        self.assertGreater(on.mean(), 0.9)
        self.assertLess(gap[on].max(), 0.012)

    def test_the_loose_hair_lies_on_the_back_of_the_head(self):
        """Over the back of the head (above the ears' bottom) the loose hair lies close: no more than 2.5 cm
        over the skin (a mantle of hair, not a helmet standing off it), and its roots come out from under
        the scalp, at most 6 mm over the skin."""
        h = self.head
        p = self.loose_all[self.loose_all[:, UP] > h.c[UP] - h.r[UP] * 0.2]
        gap = np.linalg.norm(p - h.skull, axis=1) - h.skin_along(p)
        ok = np.isfinite(gap)
        self.assertGreater(ok.mean(), 0.8)
        self.assertLess(gap[ok].max(), 0.025 * h.r[0] / 0.1088)
        for v in self.loose:
            top = self.lpos[v][self.lpos[v][:, UP].argmax()]
            g = np.linalg.norm(top - h.skull) - h.skin_along(top[None])[0]
            self.assertLess(g, 0.006, 'a loose lock rises %.1f mm off the head at its root' % (1000 * g))

    # ---- the knot
    def test_the_knot_is_at_the_back_of_the_crown(self):
        """The ring and the bun are on the middle line, behind the head's middle and high on it (over the
        ears' tops), and the bun stands out of the ring: its far side farther from the skull than the ring."""
        h = self.head; c = self.ring_c
        self.assertLess(abs(c[0] - h.c[0]), 0.003)
        self.assertLess(c[FRONT], h.c[FRONT] - h.r[FRONT] * 0.4)
        self.assertGreater(c[UP], h.c[UP] + h.r[UP] * 0.4)
        bun = self.lpos[self.knot[0]]
        self.assertGreater(np.linalg.norm(bun - h.skull, axis=1).max(), np.linalg.norm(self.gold[0] - h.skull, axis=1).max() * 0.98)
        # round: about as wide as it is high
        w, t = np.ptp(bun[:, 0]), np.ptp(bun[:, UP])
        self.assertGreater(min(w, t) / max(w, t), 0.6)

    def test_the_pin_goes_through_the_bun(self):
        """The gold reaches out of the bun on both sides (the pin's ends), level with it."""
        bun = self.lpos[self.knot[0]]; g = self.gold[0]
        self.assertLess(g[:, 0].min(), bun[:, 0].min() - 0.003)
        self.assertGreater(g[:, 0].max(), bun[:, 0].max() + 0.003)

    # ---- the loose hair
    def test_the_loose_hair_comes_from_under_the_knot(self):
        """Its roots are on the back of the head under the knot, above the ears' middle: the top half of
        the hair is the knot's, the rest falls."""
        h = self.head
        tops = np.array([self.lpos[v][self.lpos[v][:, UP].argmax()] for v in self.loose])
        self.assertLess(tops[:, UP].max(), self.ring_c[UP])
        self.assertGreater(tops[:, UP].min(), h.c[UP])
        self.assertTrue((tops[:, FRONT] < h.c[FRONT]).all(), 'a loose lock rooted in front of the ears')

    def test_the_loose_hair_keeps_behind_the_ears(self):
        """Every vertex of the loose hair is behind the head's middle, and at the ears' height it stands no
        wider than the skull behind the ears: it falls behind them and is not a flap beside them."""
        h = self.head
        self.assertLess(self.loose_all[:, FRONT].max(), h.c[FRONT])
        ears = self.loose_all[np.abs(self.loose_all[:, UP] - h.c[UP]) < h.r[UP] * 0.3]
        # (rooted over the ears, the side locks stood out beside them to 0.94 of the head box's half width)
        self.assertLess(np.abs(ears[:, 0] - h.c[0]).max(), h.r[0] * 0.85)

    def test_the_loose_hair_hangs_long_down_the_back(self):
        """To the middle of the back (a man, a boy) or the waist (a woman, a girl), never past the hips."""
        j = self.whole.joints
        hips, neck = j['J_Bip_C_Hips'][UP], j['J_Bip_C_Neck'][UP]
        low = self.loose_all[:, UP].min()
        self.assertLess(low, hips + (neck - hips) * (0.45 if self.sex == 'm' else 0.25))
        self.assertGreater(low, hips)

    def test_the_loose_hair_is_a_wide_mantle_with_volume(self):
        """Cut across under the shoulders' top, the loose hair is as wide as the upper back (not one tail)
        and over a centimetre and a half deep; each lock is round across (as deep as a third of its
        width at least), not a flat card."""
        h = self.head; j = self.whole.joints
        neck = j['J_Bip_C_Neck'][UP]
        z = neck - h.r[UP] * 0.6
        cut = self.loose_all[np.abs(self.loose_all[:, UP] - z) < 0.01]
        self.assertGreater(np.ptp(cut[:, 0]), h.r[0] * 1.7)
        self.assertGreater(np.ptp(cut[:, FRONT]), 0.015 * h.r[0] / 0.1088)
        for v in self.loose:
            p = self.lpos[v]
            c = p[np.abs(p[:, UP] - z) < 0.006]
            if len(c) < 6: continue
            w = np.ptp(c[:, 0]); d = np.ptp(c[:, FRONT])
            self.assertGreater(min(w, d) / max(w, d), 0.33, 'a lock %.1f cm wide and %.1f deep' % (100 * w, 100 * d))

    def test_the_loose_hair_ends_in_uneven_tips_longest_in_the_middle(self):
        ends = np.array([self.lpos[v][self.lpos[v][:, UP].argmin()] for v in self.loose])
        self.assertGreater(np.ptp(ends[:, UP]), 0.03)
        h = self.head
        mid = ends[np.abs(ends[:, 0] - h.c[0]) < h.r[0] * 0.3][:, UP].min()
        # the two outermost locks (one a side) end above every lock in the middle
        side = ends[np.argsort(np.abs(ends[:, 0] - h.c[0]))[-2:]][:, UP].min()
        self.assertLess(mid, side)

    def test_the_loose_hair_keeps_off_the_back(self):
        """From a little under the neck's base down every vertex of the loose hair is behind the back's skin
        by a robe's thickness."""
        j = self.whole.joints
        low = self.loose_all[self.loose_all[:, UP] < j['J_Bip_C_Neck'][UP] - self.head.r[UP] * 0.25]
        gap = self.whole.behind(low)
        ok = np.isfinite(gap)
        self.assertGreater(ok.mean(), 0.5)
        self.assertGreaterEqual(gap[ok].min(), ROBE - 0.001, 'the loose hair %.1f mm off the back' % (1000 * gap[ok].min()))

    # ---- the front locks (the ponytail's)
    def test_two_front_locks_in_front_of_the_ears_down_to_the_chest(self):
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
            self.assertLess(lows[s], j['J_Bip_C_Neck'][UP])
        self.assertLess(abs(lows[1] - lows[-1]), 0.005)

    def test_the_front_locks_keep_off_the_chest(self):
        j = self.whole.joints; h = self.head
        p = self.lpos[np.concatenate(self.front)]
        low = p[p[:, UP] < j['J_Bip_C_Neck'][UP] - h.r[UP] * 0.3]
        gap = self.whole.in_front(low)
        ok = np.isfinite(gap)
        self.assertGreater(ok.mean(), 0.8)
        self.assertGreaterEqual(gap[ok].min(), ROBE - 0.001)

    # ---- bound to swing
    def test_bound_to_the_head_and_its_chains(self):
        """The scalp, the knot and the gold move with the head alone; weights add up to one; the loose hair's
        roots stay on the head and its ends follow the last bone of a loose chain; somewhere a vertex is
        shared by two bones of a chain (it bends smoothly); the front locks only on their own chains."""
        pos, mats, weights = skinned(self.path)
        h = self.head
        bun = self.lpos[self.knot[0]]
        lo, hi = bun.min(0) - 1e-4, bun.max(0) + 1e-4
        loose_chain = lambda k: any(k.startswith(CHAIN + '%d_' % c) for c in LOOSE_CHAINS)
        loose = []
        for p, m, w in zip(pos, mats, weights):
            self.assertAlmostEqual(sum(w.values()), 1.0, places=2)
            if 'HairBack' in m or '_METAL' in m: self.assertEqual(list(w), ['J_Bip_C_Head'], m)
            if 'Lock' in m and (p >= lo).all() and (p <= hi).all(): self.assertEqual(list(w), ['J_Bip_C_Head'])
            if 'Lock' in m and p[FRONT] < h.c[FRONT] and p[UP] < self.ring_c[UP] - 0.01 and not ((p >= lo).all() and (p <= hi).all()):
                loose.append((p, w))
        lowest = min(loose, key=lambda pw: pw[0][UP])
        self.assertTrue(loose_chain(max(lowest[1], key=lowest[1].get)) and max(lowest[1], key=lowest[1].get).endswith('_4'))
        highest = max(loose, key=lambda pw: pw[0][UP])
        self.assertEqual(list(highest[1]), ['J_Bip_C_Head'])
        self.assertTrue(any(len(w) == 2 and all(loose_chain(k) for k in w) for _, w in loose))
        for p, m, w in zip(pos, mats, weights):
            if 'Lock' in m and p[FRONT] >= h.c[FRONT]:
                self.assertTrue(all(k == 'J_Bip_C_Head' or any(k.startswith(CHAIN + '%d_' % c) for c in FRONT_CHAINS)
                                    for k in w), w)


class Man(Halfup, unittest.TestCase):
    body = 'hombre'


class Boy(Halfup, unittest.TestCase):
    body = 'nino'


class Woman(Halfup, unittest.TestCase):
    body, sex = 'mujer', 'f'


class Girl(Halfup, unittest.TestCase):
    body, sex = 'nina', 'f'


class NotThePonytail:
    """Beside the ponytail on the same body: another hairstyle from every side, not the same one moved."""
    body = None

    @classmethod
    def setUpClass(cls):
        if cls.body is None: raise unittest.SkipTest('base class')
        a, b = find(cls.body), find(cls.body, T.PIECE, 'PONYTAIL_LIB')
        if a is None or b is None: raise unittest.SkipTest('the half-up or the ponytail not built for %s' % cls.body)
        cls.head = HEADS.setdefault(cls.body, Head(cls.body))
        cls.whole = BODIES.setdefault(cls.body, Body(cls.body))
        cls.h = by_material(os.path.join(a, cls.body, PIECE + '.glb'))
        cls.p = by_material(os.path.join(b, cls.body, T.PIECE + '.glb'))

    def part(self, mats, word):
        return next(v for k, v in mats.items() if word in k)[0]

    def test_tied_lower_and_further_back(self):
        """Seen from the side the knot is behind and below the ponytail's tie."""
        hg, pg = self.part(self.h, '_METAL').mean(0), self.part(self.p, '_METAL').mean(0)
        self.assertLess(hg[FRONT], pg[FRONT] - 0.01)
        self.assertLess(hg[UP], pg[UP])

    def test_the_hair_over_the_tie_is_only_a_knot(self):
        """The ponytail's highest lock is its tail, rising out of the cuff and hanging from it to below the
        neck; the half-up's is the bun, which stays on the head (all of it above the head's middle)."""
        j = self.whole.joints; h = self.head
        top_part = lambda mats: (lambda pos, parts: pos[max((v for v, _ in parts), key=lambda v: pos[v][:, UP].max())])(
            *components(*next(v for k, v in mats.items() if 'Lock' in k)))
        self.assertLess(top_part(self.p)[:, UP].min(), j['J_Bip_C_Neck'][UP])
        self.assertGreater(top_part(self.h)[:, UP].min(), h.c[UP])

    def test_wide_down_the_back_where_the_ponytail_is_one_tail(self):
        """Under the shoulders' top the hair behind is over half again as wide as the ponytail's tail."""
        j = self.whole.joints; h = self.head
        z = j['J_Bip_C_Neck'][UP] - h.r[UP] * 0.6
        width = lambda p: np.ptp(p[(np.abs(p[:, UP] - z) < 0.01) & (p[:, FRONT] < h.c[FRONT])][:, 0])
        self.assertGreater(width(self.part(self.h, 'Lock')), 1.5 * width(self.part(self.p, 'Lock')))

    def test_another_shape_from_above(self):
        """Seen from above (the map) the hair's footprint differs: the half-up's hair behind the head is
        spread wider across the back."""
        h = self.head
        foot = lambda p: np.ptp(p[p[:, FRONT] < h.c[FRONT] - h.r[FRONT]][:, 0])
        self.assertGreater(foot(self.part(self.h, 'Lock')), foot(self.part(self.p, 'Lock')) * 1.3)


class ManNotPonytail(NotThePonytail, unittest.TestCase):
    body = 'hombre'


class BoyNotPonytail(NotThePonytail, unittest.TestCase):
    body = 'nino'


class WomanNotPonytail(NotThePonytail, unittest.TestCase):
    body = 'mujer'


class GirlNotPonytail(NotThePonytail, unittest.TestCase):
    body = 'nina'


if __name__ == '__main__':
    unittest.main()
