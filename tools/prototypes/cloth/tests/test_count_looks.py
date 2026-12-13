"""Tests of count_looks.py: the count must agree with what generate.draw() really does.

Run from tools/prototypes/cloth: python3 -m unittest tests.test_count_looks -v

- every character draw() gives from the real library falls inside the counted space;
- on a tiny made-up library every path draw() can take is walked (a fake random that tries each
  answer in turn), and the distinct characters found are exactly as many as counted;
- edge cases: children, a body with no tops, ornamented hair, trim and shade zones, equal colours.
"""
import itertools, json, os, random, shutil, sys, tempfile, unittest

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import generate as g
import count_looks as cl

LIB = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'art_bases', 'generador', 'lib'))


class EnumRng:
    """A stand-in for random.Random that answers each call with one of its possible outcomes, chosen by
    a list of indices (the path). Run draw() once, then next_path() gives the following path, like an
    odometer, until every path has been taken. The drift (randint) is always 0: it is not counted."""

    def __init__(self, path):
        self.path, self.trace = path, []

    def _branch(self, n):
        if n <= 0: raise IndexError('no choice')
        i = self.path[len(self.trace)] if len(self.trace) < len(self.path) else 0
        self.trace.append((i, n))
        return i

    def choice(self, seq):
        return seq[self._branch(len(seq))]

    def choices(self, population, weights=None, k=1):
        idx = [i for i in range(len(population)) if weights is None or weights[i] > 0]
        return [population[idx[self._branch(len(idx))]]]

    def random(self):
        # 0.0 is below every chance above 0, 0.99999 above every chance below it: the two ways an
        # 'rng.random() < chance' can go, each only when its chance is above 0
        return (0.0, 0.99999)[self._branch(2)]

    def sample(self, population, k):
        perms = list(itertools.permutations(population, k))
        return list(perms[self._branch(len(perms))])

    def randint(self, a, b):
        return 0

    def next_path(self):
        t = list(self.trace)
        while t and t[-1][0] + 1 == t[-1][1]: t.pop()
        if not t: return None
        return [i for i, _ in t[:-1]] + [t[-1][0] + 1]


def all_draws(lib, cur, pal):
    path = []
    while path is not None:
        rng = EnumRng(path)
        yield g.draw(lib, cur, pal, rng)
        path = rng.next_path()


def key(c):
    """A character as the count tells them apart (the drift is 0 here, so colours are exact)."""
    pieces = tuple(sorted(c['pieces']))
    return (c['body'], c['age'], c.get('beard'), pieces, json.dumps(c['colours'], sort_keys=True),
            tuple(c['skin']), tuple(c['eyes']), c['expression'])


def make_lib(root, files):
    """files: {body: {piece: zone shares or None}}: an empty .glb for each piece, and a dye json with
    one image of those zones when shares are given."""
    for body, pieces in files.items():
        os.makedirs(os.path.join(root, body, 'dye'), exist_ok=True)
        for p, shares in pieces.items():
            open(os.path.join(root, body, p + '.glb'), 'w').close()
            if shares:
                dye = {'images': {'main.png': {'zones': [{'share': s} for s in shares]}}}
                with open(os.path.join(root, body, 'dye', p + '__dye.json'), 'w') as f: json.dump(dye, f)


# a tiny world, kept small because every path of draw() is walked. Men: two hairs (one young_only, to
# see it holds for men too), a work top with a work bottom (the fine bottom is far from work: never
# under it), a fine robe, an accessory on the head and a work one on the waist (far from the fine
# robe); a 3D beard (bushy) and a second one whose piece
# is missing (goatee: drawn as its painted beard alone). Women: no tops, one common robe, an ornamented hair and a
# young_only one, a plain one (hf3), two head accessories and one on the face. hf1 is the women's only
# sober hairstyle: the old draw it alone, the grown twice as often as hf3 (the men have none: theirs stay).
CUR = {'pieces': {
    'hm1': {'sex': 'm', 'slot': 'hair'},
    'hm2': {'sex': 'm', 'slot': 'hair', 'young_only': True},
    'hf1': {'sex': 'f', 'slot': 'hair', 'ornamented': True, 'sober': True},
    'hf2': {'sex': 'f', 'slot': 'hair', 'young_only': True},
    'hf3': {'sex': 'f', 'slot': 'hair'},
    'tm': {'sex': 'm', 'slot': 'top', 'class': 'work'},
    'bw': {'sex': 'm', 'slot': 'bottom', 'class': 'work'},
    'bf': {'sex': 'm', 'slot': 'bottom', 'class': 'fine'},
    'rm': {'sex': 'm', 'slot': 'robe', 'class': 'fine'},
    'rf': {'sex': 'f', 'slot': 'robe', 'class': 'common'},
    'sm': {'sex': 'm', 'slot': 'shoes'},
    'sf': {'sex': 'f', 'slot': 'shoes'},
    'ah': {'sex': 'both', 'slot': 'accessory', 'place': 'head'},
    'ah2': {'sex': 'f', 'slot': 'accessory'},
    'af': {'sex': 'f', 'slot': 'accessory', 'place': 'face'},
    'aw2': {'sex': 'm', 'slot': 'accessory', 'place': 'waist', 'class': 'work'},
    'a__beard_bushy': {'sex': 'm', 'slot': 'beard', 'paint': 'full'},
    'a__beard_moustache_goatee': {'sex': 'm', 'slot': 'beard', 'paint': 'shadow'},
    'xoff': {'sex': 'f', 'slot': 'accessory', 'place': 'arms', 'generate': False}},
    'expressions': {'everyday': {'A': 3, 'B': 0}}}
PAL = {'skin': {'s1': [200, 150, 100], 's2': [200, 150, 100]},   # one colour under two names
       'eyes': {'e': [1, 2, 3]},
       'hair': {'negro': [10, 10, 10], 'canoso': [120, 118, 116], 'plateado': [150, 158, 172],
                'blanco': [206, 206, 212]},
       'cloth': {'work': {'w1': [100, 0, 0], 'w2': [0, 100, 0]},
                 'common': {'c1': [0, 0, 100], 'c2': [50, 50, 50]},
                 'fine': {'f1': [9, 9, 9], 'f2': [9, 9, 9]},          # one colour under two names
                 'martial': {'m1': [7, 7, 7]}, 'rags': {'r1': [5, 5, 5]}},
       'shoes_m': {'k': [20, 20, 20]},
       # t1 does not show on the darkest cloths, t3 is w1 itself: each main colour has its own trims
       'trim': {'t1': [1, 1, 1], 't2': [250, 250, 250], 't3': [100, 0, 0]}}
MEN = {'hm1': None, 'hm2': None, 'tm': [0.6, 0.3, 0.1], 'bw': None, 'bf': None, 'rm': [0.7, 0.15, 0.15],
       'sm': None, 'ah': None, 'aw2': None}
WOMEN = {'hf1': None, 'hf2': None, 'hf3': None, 'rf': None, 'sf': None, 'ah': None, 'ah2': None, 'af': None,
         'xoff': None}
FILES = {'hombre': dict(MEN, a__beard_bushy=None), 'nino': dict(MEN, a__beard_bushy=None),
         'mujer': WOMEN, 'nina': WOMEN}


class Synthetic(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lib = tempfile.mkdtemp()
        make_lib(cls.lib, FILES)
        cls.spaces = cl.spaces_of(cls.lib, CUR, PAL)
        # every path is walked once here; the tests below look at what was gathered. A character
        # outside the counted space is kept with its reasons
        cls.found, cls.found_look, cls.invalid = {}, {}, []
        cls.child_beards, cls.ornamented_heads = [], []
        cls.sample = {}
        cls.trims_seen, cls.trims_close = 0, []
        for c in all_draws(cls.lib, CUR, PAL):
            sp = cls.spaces[(c['body'], c['age'])]
            for p in c['pieces'][1:]:
                cols = c['colours'].get(p) or []
                if p not in sp.pieces or sp.pieces[p]['slot'] in ('hair', 'beard') or not cols: continue
                for kind, col in zip(sp.zones(p), cols[1:]):
                    if kind != 'trim': continue
                    cls.trims_seen += 1
                    if g.apart(col, cols[0]) < g.TRIM_APART: cls.trims_close.append((p, cols))
            cls.found.setdefault((c['body'], c['age']), set()).add(key(c))
            cls.found_look.setdefault((c['body'], c['age']), set()).add(g.look(c))
            errs = cl.is_valid(c, cls.spaces)
            if errs: cls.invalid.append((c, errs))
            if c['body'] in ('nino', 'nina') and (c['age'] != 0 or 'beard' in c
                                                  or any(p.startswith('a__beard') for p in c['pieces'])):
                cls.child_beards.append(c)
            if c['pieces'][0] == 'hf1' and {'ah', 'ah2'} & set(c['pieces']): cls.ornamented_heads.append(c)
            cls.sample.setdefault((c['body'], c['age']), c)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.lib)

    def test_brute_force_equals_count(self):
        self.assertEqual(set(self.found), set(self.spaces))
        for k, sp in self.spaces.items():
            self.assertEqual(len(self.found[k]), sp.count(), k)
            # generate.look(), which keeps two characters from looking the same, tells apart exactly
            # the characters counted: no more (it once told the accessories' order) and no fewer
            self.assertEqual(len(self.found_look[k]), sp.count(), k)

    def test_every_enumerated_draw_is_valid(self):
        self.assertEqual(self.invalid[:3], [])

    def test_hand_count_of_the_woman(self):
        # mujer, age 0: one robe rf (common, 2 colours), shoes sf (no class: common, 2 colours).
        # hair hf1 is ornamented: the head is taken, only the face is left: none or af in 2 colours (its
        # class, common) = 3.
        # hairs hf2 and hf3: head none, ah (2) or ah2 (2) = 5, times the face 3 = 15 each. xoff is not drawn.
        # pieces and their colours: 2 * 2 * (3 + 15 + 15) = 132; hair colours without canoso: 3; beard 1;
        # skin 1 (two names, one colour); eyes 1; expression A only (B weighs 0) -> 132 * 3 = 396.
        self.assertEqual(self.spaces[('mujer', 0)].count(), 396)
        # age 1: hf2 is young_only: hf1 and hf3 (hf1 weighs more, which does not count):
        # 2 * 2 * (3 + 15) = 72; hair colours 3 + canoso = 4 -> 72 * 4 = 288
        self.assertEqual(self.spaces[('mujer', 1)].count(), 288)
        # age 2: only the sober hf1: 2 * 2 * 3 = 12; the greys (canoso, plateado, blanco) add only canoso
        # to the same 4 colours -> 48
        self.assertEqual(self.spaces[('mujer', 2)].count(), 48)

    def test_children_are_young_and_beardless(self):
        self.assertEqual(cl.ages_of('nino'), [0])
        self.assertEqual(self.spaces[('nino', 0)].beards, {(None, None)})
        self.assertIn(('nino', 0), self.found)
        self.assertEqual(self.child_beards[:3], [])

    def test_men_beards(self):
        # age 1: none, shadow, short, full, bushy (full + piece); goatee's piece is missing: its painted
        # shadow alone, the same as the shadow
        self.assertEqual(self.spaces[('hombre', 1)].beards,
                         {(None, None), ('shadow', None), ('short', None), ('full', None), ('full', 'a__beard_bushy')})
        self.assertEqual(self.spaces[('hombre', 0)].beards, {(None, None), ('shadow', None)})

    def test_3d_beard_has_the_hair_colour(self):
        c = next(c for c in all_draws(self.lib, CUR, PAL) if 'a__beard_bushy' in c['pieces'])
        self.assertEqual(c['colours']['a__beard_bushy'], c['colours'][c['pieces'][0]])
        bad = json.loads(json.dumps(c)); bad['colours']['a__beard_bushy'] = [[1, 2, 3]]
        self.assertIn('3D beard not the hair colour', cl.is_valid(bad, self.spaces))

    def test_missing_3d_beard_keeps_its_paint(self):
        # the goatee's piece is not in this library: draw() still paints its beard (shadow)
        seen = [c for c in all_draws(self.lib, CUR, PAL) if c['body'] == 'hombre' and c['age'] == 2]
        self.assertTrue(any(c.get('beard') == 'shadow' for c in seen))
        self.assertFalse(any('a__beard_moustache_goatee' in c['pieces'] for c in seen))

    def test_young_only_holds_for_men(self):
        self.assertEqual(self.spaces[('hombre', 0)].hairs, ['hm1', 'hm2'])
        self.assertEqual(self.spaces[('hombre', 1)].hairs, ['hm1'])

    def test_old_women_only_sober_hair_men_unchanged(self):
        self.assertEqual(self.spaces[('mujer', 0)].hairs, ['hf1', 'hf2', 'hf3'])
        self.assertEqual(self.spaces[('mujer', 1)].hairs, ['hf1', 'hf3'])
        self.assertEqual(self.spaces[('mujer', 2)].hairs, ['hf1'])
        # the girl is only young: every hair of hers stays
        self.assertEqual(self.spaces[('nina', 0)].hairs, ['hf1', 'hf2', 'hf3'])
        # the men have no sober hairstyle: the old keep every one that is not young_only
        self.assertEqual(self.spaces[('hombre', 2)].hairs, ['hm1'])
        # and the walk of every path agrees: no old woman drawn with hf3
        hairs = {p for k in self.found[('mujer', 2)] for p in k[3] if CUR['pieces'][p]['slot'] == 'hair'}
        self.assertEqual(hairs, {'hf1'})

    def test_body_without_tops(self):
        self.assertEqual(self.spaces[('mujer', 0)].outfits, [(('rf',), 'common')])

    def test_far_bottom_and_far_accessory_left_out(self):
        sp = self.spaces[('hombre', 0)]
        self.assertEqual(sp.outfits, [(('tm', 'bw'), 'work'), (('rm',), 'fine')])
        self.assertEqual(sp.eligible('work', 'hm1', ('tm', 'bw')), {'head': ['ah'], 'waist': ['aw2']})
        self.assertEqual(sp.eligible('fine', 'hm1', ('rm',)), {'head': ['ah']})

    def test_ornamented_hair_takes_the_head(self):
        sp = self.spaces[('mujer', 0)]
        self.assertEqual(sp.eligible('common', 'hf1', ('rf',)), {'face': ['af']})
        self.assertEqual(sp.eligible('common', 'hf2', ('rf',)), {'head': ['ah', 'ah2'], 'face': ['af']})
        self.assertEqual(self.ornamented_heads[:3], [])

    def test_trim_and_accent_zones(self):
        sp = self.spaces[('hombre', 0)]
        # tm: zone 2 at 0.3 takes a second colour of the class, zone 3 at 0.1 a trim. On w1 the accent can
        # only be w2 and the trims t1 and t2 (t3 is w1's very colour); on w2, w1 and all three: 1*2 + 1*3
        self.assertEqual(sp.zones('tm'), ['accent', 'trim'])
        self.assertEqual(sp.colourings('tm', 'work'), 5)
        # a group with no colour apart from the main (martial: m1 alone) gives no accent: the zone falls
        # back on a shade of the main colour
        self.assertEqual(g.accents_for(PAL['cloth']['martial'], [7, 7, 7]), [])
        self.assertEqual(g.zone_colour(PAL, PAL['cloth']['martial'], [7, 7, 7], 1, 0.3, None), [3, 3, 3])
        self.assertEqual(g.accents_for(PAL['cloth']['work'], [100, 0, 0]), [[0, 100, 0]])
        # rm: two zones of 0.15, both trims; its fine colours are one colour under two names, on which
        # t1 (nearly as dark) does not show: 1 * 2 * 2
        self.assertEqual(sp.zones('rm'), ['trim', 'trim'])
        self.assertEqual(sp.colourings('rm', 'fine'), 4)
        # men's shoes always from shoes_m (one colour), whatever the clothes
        self.assertEqual(sp.colourings('sm', 'work'), 1)

    def test_a_trim_never_the_cloth_colour(self):
        self.assertEqual(g.trims_for(PAL, [100, 0, 0]), [[1, 1, 1], [250, 250, 250]])
        self.assertEqual(g.trims_for(PAL, [9, 9, 9]), [[250, 250, 250], [100, 0, 0]])
        # a palette where nothing shows still gives the trim that shows most
        dim = {'trim': {'a': [10, 10, 10], 'b': [30, 30, 30]}}
        self.assertEqual(g.trims_for(dim, [12, 12, 12]), [[30, 30, 30]])
        # and no path of draw() gave one: every trim drawn stands apart from its cloth
        self.assertGreater(self.trims_seen, 0)
        self.assertEqual(self.trims_close, [])

    def test_equal_colours_fall_together(self):
        sp = self.spaces[('mujer', 0)]
        self.assertEqual(len(sp.skins), 1)
        self.assertEqual(sp.mains('rf', 'common'), {(0, 0, 100), (50, 50, 50)})

    def test_invalid_characters_are_caught(self):
        c = self.sample[('hombre', 1)]
        self.assertEqual(cl.is_valid(c, self.spaces), [])
        bad = json.loads(json.dumps(c)); bad['pieces'][0] = 'hm2'
        bad['colours']['hm2'] = bad['colours'].pop('hm1')
        self.assertTrue(cl.is_valid(bad, self.spaces))          # young_only hair on a grown man
        bad = json.loads(json.dumps(c)); bad['expression'] = 'B'
        self.assertTrue(cl.is_valid(bad, self.spaces))          # an expression that weighs 0
        bad = json.loads(json.dumps(c)); bad['skin'] = [0, 0, 0]
        self.assertTrue(cl.is_valid(bad, self.spaces))


# arm wraps only without long sleeves and a crown only on a bun: a second tiny world, men only dressed
# up to the rule (a short-sleeved top and a long-sleeved robe, a hair with a bun and one without)
CUR2 = {'pieces': {
    'hbun': {'sex': 'm', 'slot': 'hair', 'bun': True},
    'hplain': {'sex': 'm', 'slot': 'hair'},
    'hf': {'sex': 'f', 'slot': 'hair'},
    'tshort': {'sex': 'm', 'slot': 'top', 'class': 'work', 'sleeves': 'short'},
    'bw': {'sex': 'm', 'slot': 'bottom', 'class': 'work'},
    'rlong': {'sex': 'm', 'slot': 'robe', 'class': 'work'},
    'rnone': {'sex': 'f', 'slot': 'robe', 'class': 'common', 'sleeves': 'none'},
    'sm': {'sex': 'm', 'slot': 'shoes'}, 'sf': {'sex': 'f', 'slot': 'shoes'},
    'wraps': {'sex': 'm', 'slot': 'accessory', 'place': 'arms'},
    'crown': {'sex': 'm', 'slot': 'accessory', 'place': 'head', 'needs': 'bun'}},
    'expressions': {'everyday': {'A': 1}}}
FILES2 = {b: {p: None for p, m in CUR2['pieces'].items() if m['sex'] == g.BODIES[b]} for b in g.BODIES}


class SleevesAndBun(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lib = tempfile.mkdtemp()
        make_lib(cls.lib, FILES2)
        cls.spaces = cl.spaces_of(cls.lib, CUR2, PAL)
        cls.found, cls.drawn, cls.invalid = {}, [], []
        for c in all_draws(cls.lib, CUR2, PAL):
            cls.found.setdefault((c['body'], c['age']), set()).add(key(c))
            cls.drawn.append(c)
            errs = cl.is_valid(c, cls.spaces)
            if errs: cls.invalid.append((c, errs))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.lib)

    def test_brute_force_equals_count(self):
        for k, found in self.found.items():
            self.assertEqual(len(found), self.spaces[k].count(), k)
        self.assertEqual(self.invalid[:3], [])

    def test_wraps_never_under_long_sleeves_and_crown_only_on_a_bun(self):
        wraps = crowns = 0
        for c in self.drawn:
            if 'wraps' in c['pieces']:
                wraps += 1; self.assertIn('tshort', c['pieces'])
            if 'crown' in c['pieces']:
                crowns += 1; self.assertEqual(c['pieces'][0], 'hbun')
        self.assertGreater(wraps, 0); self.assertGreater(crowns, 0)

    def test_eligible(self):
        sp = self.spaces[('hombre', 0)]
        self.assertEqual(sp.eligible('work', 'hbun', ('tshort', 'bw')), {'arms': ['wraps'], 'head': ['crown']})
        self.assertEqual(sp.eligible('work', 'hplain', ('rlong',)), {})
        self.assertEqual(sp.eligible('work', 'hplain', ('tshort', 'bw')), {'arms': ['wraps']})

    def test_by_hand(self):
        # hombre 0: hairs hbun, hplain; outfits (tshort, bw) and (rlong,), both work: 2 colours a piece;
        # men's shoes sm in the one shoes_m colour. Each place: none, or one of its accessories in 2
        # colours. Pieces only: (tshort, bw) with hbun 2 x 2 (wraps, crown) + hplain 2 (wraps) = 6,
        # (rlong,) with hbun 2 (crown) + hplain 1 = 3: 9. With colours: (tshort, bw) 4 x [hbun 3 x 3 +
        # hplain 3] = 48, (rlong,) 2 x [hbun 3 + hplain 1] = 8: 56, times the hair colours and beards
        sp = self.spaces[('hombre', 0)]
        self.assertEqual(sp.count(colours=False) // len(sp.beards), 9)
        self.assertEqual(sp.count(), 56 * len(sp.hair_rgbs) * len(sp.beards))


class Drift(unittest.TestCase):
    def brute(self, rgbs, d):
        """Every colour generate.drift() gives, asked for each step it can draw."""
        class Step:
            def __init__(self, k): self.k = k
            def randint(self, lo, hi): return self.k
        saved = g.DRIFT; g.DRIFT = d
        try:
            return len({tuple(g.drift(list(c), Step(k))) for c in rgbs for k in range(-d, d + 1)})
        finally:
            g.DRIFT = saved

    def test_union_against_brute_force(self):
        # one step apart on every channel (shared values), clamped at 0 and at 255, one far away
        rgbs = {(0, 1, 2), (1, 2, 3), (3, 0, 0), (255, 254, 100), (100, 100, 100)}
        self.assertEqual(cl.drift_union(rgbs, 2), self.brute(rgbs, 2))
        self.assertEqual(cl.drift_union(rgbs, 18), self.brute(rgbs, 18))

    def test_single_colour_clamps(self):
        # far from the edges: 2*18+1 steps; (250, 250, 250): the steps from +5 up all give white
        self.assertEqual(len(cl.drifted((100, 100, 100), 18)), 37)
        self.assertEqual(len(cl.drifted((250, 250, 250), 18)), 24)

    def test_drift_keeps_the_hue(self):
        # every drifted colour of a grey is grey: the step is the same on every channel
        for c in cl.drifted((217, 217, 217), 18):
            self.assertEqual(len(set(c)), 1, c)



class RealLibrary(unittest.TestCase):
    def test_drawn_characters_are_in_the_counted_space(self):
        cur, pal = g.load(LIB)
        spaces = cl.spaces_of(LIB, cur, pal)
        rng = random.Random(1234)
        seen = set()
        for _ in range(20000):
            c = g.draw(LIB, cur, pal, rng)
            self.assertEqual(cl.is_valid(c, spaces), [], c)
            seen.add((c['body'], c['age']))
        self.assertEqual(seen, set(spaces))
        for sp in spaces.values():
            self.assertGreater(sp.count(), 0)

    def test_undyed_pieces_get_no_colour_and_do_not_multiply(self):
        cur, pal = g.load(LIB)
        spaces = cl.spaces_of(LIB, cur, pal)
        sp = spaces[('hombre', 0)]
        self.assertFalse(sp.dyed('a__bamboo_hat'))
        self.assertTrue(sp.dyed('a__jade_pendant'))  # its tassel is dyed
        self.assertEqual(sp.colourings('a__bamboo_hat', 'common'), 1)
        rng = random.Random(5)
        hats = [c for c in (g.draw(LIB, cur, pal, rng) for _ in range(3000)) if 'a__bamboo_hat' in c['pieces']]
        self.assertTrue(hats)
        for c in hats:
            self.assertEqual(c['colours']['a__bamboo_hat'], [])
        bad = json.loads(json.dumps(hats[0])); bad['colours']['a__bamboo_hat'] = [[1, 2, 3]]
        self.assertIn('a colour for undyed a__bamboo_hat', cl.is_valid(bad, spaces))

    def test_a_piece_kept_off_a_body_is_not_counted_there(self):
        cur, pal = g.load(LIB)
        spaces = cl.spaces_of(LIB, cur, pal)
        self.assertNotIn('h154076__hair', spaces[('nina', 0)].hairs)
        self.assertIn('h154076__hair', spaces[('mujer', 0)].hairs)


if __name__ == '__main__':
    unittest.main()
