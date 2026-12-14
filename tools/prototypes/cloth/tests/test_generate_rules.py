"""Tests of generate.py's rules, one by one, on the real library: thousands of characters are drawn and
none may break a rule the author approved.

Run from tools/prototypes/cloth: python3 -m unittest tests.test_generate_rules -v
"""
import copy, json, os, random, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import generate as g
import count_looks as cl

LIB = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'art_bases', 'generador', 'lib'))
DRAWS = 20000


def setUpModule():
    global CUR, PAL, PEOPLE
    CUR, PAL = g.load(LIB)
    rng = random.Random(7)
    PEOPLE = [g.draw(LIB, CUR, PAL, rng) for _ in range(DRAWS)]


def slot(p):
    return CUR['pieces'][p]['slot']


class Rules(unittest.TestCase):
    def test_pieces_of_the_body_sex(self):
        for c in PEOPLE:
            for p in c['pieces']:
                self.assertIn(CUR['pieces'][p]['sex'], (g.BODIES[c['body']], 'both'), (c['body'], p))

    def test_no_piece_on_a_body_it_is_kept_off(self):
        kept_off = {n for n, m in CUR['pieces'].items() if m.get('not_on')}
        self.assertTrue(kept_off)  # the girl's misfitting hair is listed
        for c in PEOPLE:
            for p in c['pieces']:
                self.assertNotIn(c['body'], CUR['pieces'][p].get('not_on', []), (c['body'], p))
        # and it is still drawn on the bodies it fits
        self.assertTrue([c for c in PEOPLE if c['body'] == 'mujer' and 'h154076__hair' in c['pieces']])

    def test_children_are_young_and_beardless(self):
        kids = [c for c in PEOPLE if c['body'] in ('nino', 'nina')]
        self.assertTrue(kids)
        for c in kids:
            self.assertEqual(c['age'], 0)
            self.assertNotIn('beard', c)
            self.assertFalse([p for p in c['pieces'] if slot(p) == 'beard'])

    def test_women_never_have_beards(self):
        for c in PEOPLE:
            if g.BODIES[c['body']] == 'f':
                self.assertNotIn('beard', c)

    def test_no_girlish_hair_when_grown(self):
        grown = [c for c in PEOPLE if c['age'] > 0]
        self.assertTrue(grown)
        for c in grown:
            self.assertFalse(CUR['pieces'][c['pieces'][0]].get('young_only'), c['pieces'][0])

    def test_old_women_wear_only_sober_hair(self):
        sober = {n for n, m in CUR['pieces'].items() if m['slot'] == 'hair' and m['sex'] == 'f' and m.get('sober')}
        self.assertTrue(sober, 'the women have sober hairstyles')
        old = [c for c in PEOPLE if c['body'] == 'mujer' and c['age'] == 2]
        self.assertTrue(old)
        self.assertEqual({c['pieces'][0] for c in old} - sober, set())
        # every sober one comes out, not a single favourite
        self.assertEqual({c['pieces'][0] for c in old}, sober)

    def test_sober_hair_weighs_more_for_the_grown_women(self):
        # its share among the grown women is the share hair_choices gives it, above an even one
        grown = [c for c in PEOPLE if c['body'] == 'mujer' and c['age'] == 1]
        names = sorted(n for n, m in CUR['pieces'].items() if m['slot'] == 'hair' and m['sex'] in ('f', 'both')
                       and os.path.exists(os.path.join(LIB, 'mujer', n + '.glb')))
        choices = g.hair_choices(CUR['pieces'], names, 1)
        want = sum(w for n, w in choices if CUR['pieces'][n].get('sober')) / sum(w for _, w in choices)
        even = sum(1 for n, _ in choices if CUR['pieces'][n].get('sober')) / len(choices)
        self.assertGreater(want, even)
        got = sum(1 for c in grown if CUR['pieces'][c['pieces'][0]].get('sober')) / len(grown)
        self.assertAlmostEqual(got, want, delta=0.04)
        # and every hairstyle a grown woman could draw before still comes out
        self.assertEqual({c['pieces'][0] for c in grown}, {n for n, _ in choices})

    def test_old_men_keep_their_hairstyles(self):
        # no man's hairstyle is sober: the old men draw every one that is not young_only, as before, those
        # made for both sexes (the cultivation ponytails) too
        old = {c['pieces'][0] for c in PEOPLE if c['body'] == 'hombre' and c['age'] == 2}
        names = {n for n, m in CUR['pieces'].items() if m['slot'] == 'hair' and m['sex'] in ('m', 'both')
                 and not m.get('young_only') and os.path.exists(os.path.join(LIB, 'hombre', n + '.glb'))}
        self.assertEqual(old, names)

    def test_every_age_drawn_for_grown_ups(self):
        self.assertEqual({c['age'] for c in PEOPLE if c['body'] in ('hombre', 'mujer')}, {0, 1, 2})

    def test_clothes_a_robe_alone_or_a_top_with_a_near_bottom(self):
        for c in PEOPLE:
            body = [p for p in c['pieces'] if slot(p) in ('robe', 'top', 'bottom')]
            kinds = [slot(p) for p in body]
            self.assertIn(kinds, (['robe'], ['top', 'bottom']), c['pieces'])
            if kinds == ['top', 'bottom']:
                top, bottom = (CUR['pieces'][p]['class'] for p in body)
                self.assertIn(bottom, g.NEAR[top], body)

    def test_one_pair_of_shoes(self):
        for c in PEOPLE:
            self.assertEqual(len([p for p in c['pieces'] if slot(p) == 'shoes']), 1)

    def test_accessories_one_per_place_and_near_the_clothes(self):
        for c in PEOPLE:
            places = [CUR['pieces'][p].get('place', 'head') for p in c['pieces'] if slot(p) == 'accessory']
            self.assertEqual(len(places), len(set(places)), c['pieces'])
            if CUR['pieces'][c['pieces'][0]].get('ornamented'):
                self.assertNotIn('head', places, c['pieces'])
            for p in c['pieces']:
                m = CUR['pieces'][p]
                if slot(p) == 'accessory' and 'class' in m:
                    self.assertIn(m['class'], g.NEAR[c['class']], (p, c['class']))

    def test_an_accessory_comes_as_often_as_its_chance(self):
        cur = copy.deepcopy(CUR)
        hats = [n for n, m in cur['pieces'].items() if m['slot'] == 'accessory' and m.get('place', 'head') == 'head' and m['sex'] in ('m', 'both') and not m.get('needs')]
        self.assertTrue(hats)
        for n, m in cur['pieces'].items():
            if m['slot'] == 'accessory': m['chance'] = 1.0 if n == hats[0] else 1e-9
        # a hair with its own ornaments takes no head accessory: the rest always wear the hat
        rng = random.Random(3)
        people = [g.draw(LIB, cur, PAL, rng, body='hombre') for _ in range(150)]
        free = [c for c in people if not cur['pieces'][c['pieces'][0]].get('ornamented')]
        self.assertTrue(free)
        for c in free: self.assertIn(hats[0], c['pieces'])
        for c in people:
            self.assertEqual([p for p in c['pieces'] if slot(p) == 'accessory' and p != hats[0]], [])
        # and a small chance, rarely
        cur['pieces'][hats[0]]['chance'] = 0.05
        rng = random.Random(4)
        n = sum(hats[0] in g.draw(LIB, cur, PAL, rng, body='hombre')['pieces'] for _ in range(600))
        self.assertLess(n, 60)

    def test_an_accessory_without_a_chance_takes_the_usual_one_and_a_bad_chance_is_refused(self):
        self.assertEqual(g.accessory_chance({}), g.ACCESSORY_CHANCE)
        self.assertEqual(g.accessory_chance({'chance': 1}), 1)
        for bad in (0, -0.1, 1.5, '0.1', None, True):
            with self.assertRaises(ValueError): g.accessory_chance({'chance': bad})

    def test_every_chance_in_the_curation_is_good(self):
        for n, m in CUR['pieces'].items():
            if m['slot'] == 'accessory': g.accessory_chance(m)

    def test_a_hat_never_on_a_hairstyle_it_does_not_go_over(self):
        self.assertFalse(g.accessory_fits({'hat': True}, 'common', {'no_hat': True}, []))
        self.assertTrue(g.accessory_fits({'hat': True}, 'common', {}, []))
        self.assertTrue(g.accessory_fits({}, 'common', {'no_hat': True}, []))
        hats = {n for n, m in CUR['pieces'].items() if m.get('hat')}
        for c in PEOPLE:
            if CUR['pieces'][c['pieces'][0]].get('no_hat'): self.assertFalse(hats & set(c['pieces']), c['pieces'])

    def test_the_officials_hat_on_about_one_man_in_twenty_six(self):
        # the author's choice: about one man in 26 (many men cannot wear it: a hairstyle with its own ornaments
        # or one it does not go over, another head accessory drawn first)
        rng = random.Random(5)
        n = sum('h505443__Accessory_Hat' in g.draw(LIB, CUR, PAL, rng, body='hombre')['pieces'] for _ in range(6000))
        self.assertGreater(n / 6000, 1 / 32)
        self.assertLess(n / 6000, 1 / 21)

    def test_arm_wraps_never_under_long_sleeves(self):
        wraps = 0
        for c in PEOPLE:
            if not any(CUR['pieces'][p].get('place') == 'arms' for p in c['pieces']): continue
            wraps += 1
            for p in c['pieces']:
                if slot(p) in ('robe', 'top'): self.assertIn(CUR['pieces'][p].get('sleeves'), ('short', 'none'), c['pieces'])
        # the short-sleeved work shirt is drawn, so the wraps must show up with it
        self.assertGreater(wraps, 0)

    def test_crown_only_on_a_bun(self):
        for c in PEOPLE:
            for p in c['pieces']:
                if CUR['pieces'][p].get('needs') == 'bun':
                    self.assertTrue(CUR['pieces'][c['pieces'][0]].get('bun'), c['pieces'])

    def test_dropped_pieces_are_not_curated(self):
        for p in ('h170849__N00_003_01_Shoes_01', 'h154076__F00_008_01_Tops_01'):
            self.assertNotIn(p, CUR['pieces'])

    def test_beards_by_age(self):
        for c in PEOPLE:
            if 'beard' not in c: continue
            self.assertEqual(c['body'], 'hombre')
            three_d = [p for p in c['pieces'] if slot(p) == 'beard']
            allowed = {k for k, w in g.BEARDS[c['age']].items() if w > 0 and k}
            if three_d:
                self.assertIn(three_d[0], allowed)
                self.assertEqual(c['beard'], CUR['pieces'][three_d[0]]['paint'])
                # the 3D beard has the very colour of the hair
                self.assertEqual(c['colours'][three_d[0]], c['colours'][c['pieces'][0]])
            else:
                self.assertIn(c['beard'], allowed)
        # the young wear at most a shadow; the old get long 3D beards
        self.assertTrue(all(c['beard'] == 'shadow' for c in PEOPLE if c.get('beard') and c['age'] == 0))
        self.assertTrue(any('a__beard_immortal' in c['pieces'] for c in PEOPLE if c['age'] == 2))

    def test_grey_hair_only_with_age(self):
        for c in PEOPLE:
            if c['age'] == 0: self.assertNotEqual(c['names']['hair'], 'canoso')
        self.assertTrue(any(c['names']['hair'] == 'canoso' for c in PEOPLE if c['age'] == 1))

    def test_grey_shares_by_age(self):
        # greying by its chance; the rest draw any colour but canoso, silver and white among them
        greys = {1: {'canoso'}, 2: {'canoso', 'plateado', 'blanco'}}
        others = [k for k in PAL['hair'] if k != 'canoso']
        for age in (1, 2):
            ppl = [c for c in PEOPLE if c['age'] == age]
            p = g.GREY_CHANCE[age]
            want = p + (1 - p) * sum(1 for k in others if k in greys[age]) / len(others)
            got = sum(1 for c in ppl if c['names']['hair'] in greys[age]) / len(ppl)
            self.assertAlmostEqual(got, want, delta=0.03, msg='age %d' % age)
        self.assertGreaterEqual(g.GREY_CHANCE[2], 0.9)


class WithTheBuns(unittest.TestCase):
    """The bun hairstyles of block 6, with the cards add_piece.py tries them with, in a copy of the curation
    over a library linking the real one (an empty mesh stands for each, as only its being there counts):
    the topknot crown comes out on the topknot and on no other hair; the old women draw only sober hair,
    the low bun and the high bun without its flower among it; the old men keep every hairstyle (the
    topknot is not sober); the girl never draws the low bun; the high bun's pin takes the place of a head
    ornament; and the count still holds every draw."""
    import add_piece as A
    CARDS = {'a__hair_topknot': A.make_card('hair', 'm', 'Moño alto', bun=True),
             'a__hair_low_bun': A.make_card('hair', 'f', 'Moño bajo', sober=True, not_on=['nina']),
             'h435323__hair_noflower': A.make_card('hair', 'f', 'Moño alto con horquilla', sober=True, bun=True,
                                                   ornamented=True)}
    WHERE = {'a__hair_topknot': ('hombre', 'nino'), 'a__hair_low_bun': ('mujer', 'nina'),
             'h435323__hair_noflower': ('mujer', 'nina')}
    N = 6000

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.lib = os.path.join(cls.tmp, 'lib')
        for body in g.BODIES:
            here = os.path.join(cls.lib, body); os.makedirs(here)
            for f in os.listdir(os.path.join(LIB, body)): os.symlink(os.path.join(LIB, body, f), os.path.join(here, f))
        for piece, bodies in cls.WHERE.items():
            for body in bodies:
                # once a bun is in the real library its link is here: writing through it emptied the real file
                place = os.path.join(cls.lib, body, piece + '.glb')
                if os.path.lexists(place): os.remove(place)
                open(place, 'w').close()
        cur = json.loads(json.dumps(CUR))
        cur['pieces'].update(cls.CARDS)
        cls.curation = os.path.join(cls.tmp, 'curation.json')
        with open(cls.curation, 'w') as f: json.dump(cur, f)
        old = os.environ.get('CLOTH_CURATION'); os.environ['CLOTH_CURATION'] = cls.curation
        try: cls.cur, cls.pal = g.load(cls.lib)
        finally:
            if old is None: os.environ.pop('CLOTH_CURATION')
            else: os.environ['CLOTH_CURATION'] = old
        rng = random.Random(11)
        cls.drawn = {(b, a): [g.draw(cls.lib, cls.cur, cls.pal, rng, age=a, body=b) for _ in range(cls.N)]
                     for b, a in (('hombre', 0), ('hombre', 2), ('nino', 0), ('mujer', 2), ('mujer', 1), ('nina', 0))}

    @classmethod
    def tearDownClass(cls):
        import shutil; shutil.rmtree(cls.tmp)

    def hairs(self, body, age):
        return {c['pieces'][0] for c in self.drawn[(body, age)]}

    def test_the_crown_on_the_topknot_and_only_there(self):
        crowned = 0
        for key, people in self.drawn.items():
            for c in people:
                if 'a__topknot_crown' in c['pieces']:
                    self.assertTrue(self.cur['pieces'][c['pieces'][0]].get('bun'), c['pieces'])
                    self.assertEqual(c['pieces'][0], 'a__hair_topknot')
                    crowned += 1
        # the crown is drawn at last: it never was, with no hairstyle to sit on
        self.assertGreater(crowned, 0)

    def test_old_women_draw_the_sober_buns(self):
        sober = {n for n, m in self.cur['pieces'].items() if m['slot'] == 'hair' and m['sex'] == 'f' and m.get('sober')}
        got = self.hairs('mujer', 2)
        self.assertEqual(got - sober, set())
        self.assertIn('a__hair_low_bun', got); self.assertIn('h435323__hair_noflower', got)
        # the grown women draw them too, weighed as hair_choices says (SOBER_WEIGHT), above an even share
        grown = [c['pieces'][0] for c in self.drawn[('mujer', 1)]]
        names = sorted(n for n, m in self.cur['pieces'].items() if m['slot'] == 'hair' and m['sex'] == 'f'
                       and os.path.exists(os.path.join(self.lib, 'mujer', n + '.glb')))
        choices = dict(g.hair_choices(self.cur['pieces'], names, 1))
        want = choices['a__hair_low_bun'] / sum(choices.values())
        self.assertGreater(want, 1 / len(choices))
        self.assertAlmostEqual(grown.count('a__hair_low_bun') / self.N, want, delta=0.012)

    def test_old_men_keep_every_hairstyle_with_the_topknot(self):
        men = {n for n, m in self.cur['pieces'].items() if m['slot'] == 'hair' and m['sex'] in ('m', 'both')
               and not m.get('young_only')}
        self.assertEqual(self.hairs('hombre', 2), men)
        self.assertIn('a__hair_topknot', self.hairs('nino', 0))

    def test_the_girl_never_draws_the_low_bun(self):
        got = self.hairs('nina', 0)
        self.assertNotIn('a__hair_low_bun', got)
        self.assertIn('h435323__hair_noflower', got)

    def test_the_pin_fills_the_head(self):
        for people in self.drawn.values():
            for c in people:
                if c['pieces'][0] != 'h435323__hair_noflower': continue
                heads = [p for p in c['pieces'][1:] if self.cur['pieces'][p].get('place') == 'head']
                self.assertEqual(heads, [], c['pieces'])

    def test_the_count_holds_every_draw(self):
        spaces = cl.spaces_of(self.lib, self.cur, self.pal)
        for people in self.drawn.values():
            for c in people: self.assertEqual(cl.is_valid(c, spaces), [], c['pieces'])
        before = cl.count_all(LIB, CUR, PAL)['total']
        self.assertGreater(cl.count_all(self.lib, self.cur, self.pal)['total'], before)


class HairChoices(unittest.TestCase):
    """generate.hair_choices on made-up curation entries."""
    P = {'plain': {}, 'girl': {'young_only': True}, 'neat': {'sober': True}, 'bun': {'sober': True}}

    def test_young_draw_every_hair_evenly(self):
        self.assertEqual(g.hair_choices(self.P, ['bun', 'girl', 'neat', 'plain'], 0),
                         [('bun', 1.0), ('girl', 1.0), ('neat', 1.0), ('plain', 1.0)])

    def test_grown_lose_the_girlish_and_weigh_the_sober(self):
        w = g.SOBER_WEIGHT[1]
        self.assertGreater(w, 1.0)
        self.assertEqual(g.hair_choices(self.P, ['bun', 'girl', 'neat', 'plain'], 1),
                         [('bun', w), ('neat', w), ('plain', 1.0)])

    def test_old_only_the_sober(self):
        self.assertEqual(g.hair_choices(self.P, ['bun', 'girl', 'neat', 'plain'], 2), [('bun', 1.0), ('neat', 1.0)])

    def test_old_without_sober_hair_keep_the_rest(self):
        # a sex with no sober hairstyle (the men's) is left as it was: only the girlish ones go
        self.assertEqual(g.hair_choices(self.P, ['girl', 'plain'], 2), [('plain', 1.0)])

    def test_no_hair_left(self):
        self.assertEqual(g.hair_choices(self.P, ['girl'], 2), [])

    def test_everyday_expressions_only(self):
        special = set(CUR['expressions']['special_moments_only'])
        for c in PEOPLE:
            self.assertNotIn(c['expression'], special)
            self.assertIn(c['expression'], CUR['expressions']['everyday'])

    def test_colours_from_their_palettes(self):
        shoes_m = [list(v) for v in PAL['shoes_m'].values()]
        for c in PEOPLE:
            self.assertIn(c['skin'], [list(v) for v in PAL['skin'].values()])
            self.assertIn(c['eyes'], [list(v) for v in PAL['eyes'].values()])
            for p in c['pieces']:
                if slot(p) == 'shoes' and g.BODIES[c['body']] == 'm':
                    self.assertIn(c['colours'][p][0], shoes_m, p)
            # the hair drifts at most DRIFT off its palette colour, by the same step on every channel
            # (its hue stays: grey hair stays grey), unless a channel is clamped at 0 or 255
            base = PAL['hair'][c['names']['hair']]
            hair = c['colours'][c['pieces'][0]][0]
            steps = {a - b for a, b in zip(hair, base) if 0 < a < 255}
            self.assertLessEqual(len(steps), 1, (hair, base))
            for a, b in zip(hair, base):
                self.assertLessEqual(abs(a - b), g.DRIFT)

    def test_trims_stand_apart_from_their_cloth(self):
        seen = 0
        for c in PEOPLE:
            for p in c['pieces'][1:]:
                cols = c['colours'][p]
                if slot(p) == 'beard' or not cols: continue
                for share, col in zip(g.zones_of(LIB, c['body'], p)[1:3], cols[1:]):
                    if share > g.TRIM_SHARE: continue
                    seen += 1
                    self.assertGreaterEqual(g.apart(col, cols[0]), g.TRIM_APART, (p, cols))
        self.assertGreater(seen, 1000)

    def test_pattern_zones_take_a_second_colour_of_the_group(self):
        seen = 0
        for c in PEOPLE:
            for p in c['pieces'][1:]:
                cols = c['colours'][p]
                if slot(p) == 'beard' or not cols: continue
                group = g.cloth_group(PAL, CUR['pieces'][p], p, c['class'], c['sex'])
                self.assertIn(cols[0], [list(v) for v in group.values()], p)
                for share, col in zip(g.zones_of(LIB, c['body'], p)[1:3], cols[1:]):
                    if share <= g.TRIM_SHARE: continue
                    seen += 1
                    self.assertIn(col, g.accents_for(group, cols[0]), (p, cols))
                    self.assertGreaterEqual(g.apart(col, cols[0]), g.TRIM_APART)
        self.assertGreater(seen, 1000)

    def test_look_ignores_the_order_of_accessories(self):
        c = next(c for c in PEOPLE if len([p for p in c['pieces'] if slot(p) == 'accessory']) >= 2)
        swapped = json.loads(json.dumps(c))
        acc = [i for i, p in enumerate(swapped['pieces']) if slot(p) == 'accessory']
        swapped['pieces'][acc[0]], swapped['pieces'][acc[1]] = swapped['pieces'][acc[1]], swapped['pieces'][acc[0]]
        self.assertEqual(g.look(c), g.look(swapped))
        other = json.loads(json.dumps(c)); other['expression'] = 'Fcl_ALL_Sorrow' if c['expression'] != 'Fcl_ALL_Sorrow' else 'Fcl_ALL_Fun'
        self.assertNotEqual(g.look(c), g.look(other))


class BodyAndAge(unittest.TestCase):
    """The body and the age asked for are kept; left out, they follow BODY_CHANCE and AGE_CHANCE."""

    def test_default_chances(self):
        # 20 000 draws: a share off by more than 1.5 points would be off by over 5 standard deviations
        n = len(PEOPLE)
        for body, want in g.BODY_CHANCE.items():
            got = sum(c['body'] == body for c in PEOPLE) / n
            self.assertAlmostEqual(got, want, delta=0.015, msg=body)
        grown = [c for c in PEOPLE if c['body'] not in g.CHILDREN]
        for age, want in enumerate(g.AGE_CHANCE):
            got = sum(c['age'] == age for c in grown) / len(grown)
            self.assertAlmostEqual(got, want, delta=0.02, msg=age)

    def test_group_shares_in_their_ranges(self):
        rng = random.Random(21)
        groups = [g.group_chances(rng) for _ in range(5000)]
        for bodies, ages in groups:
            self.assertAlmostEqual(sum(bodies.values()), 1.0)
            self.assertAlmostEqual(sum(ages), 1.0)
            for b, (lo, hi) in g.BODY_RANGE.items():
                self.assertTrue(lo <= bodies[b] <= hi, (b, bodies[b]))
            for a, (lo, hi) in g.AGE_RANGE.items():
                self.assertTrue(lo <= ages[a] <= hi, (a, ages[a]))
            self.assertTrue(0.35 - 1e-9 <= bodies['mujer'] <= 0.51 + 1e-9, bodies)
            self.assertTrue(0.50 - 1e-9 <= ages[0] <= 0.70 + 1e-9, ages)
        # with the author's table, more women than men is possible (few men, few children)
        more_women = sum(b['mujer'] > b['hombre'] for b, _ in groups) / len(groups)
        self.assertTrue(0.1 < more_women < 0.4, more_women)
        # the ranges are really used, near both ends, not one fixed share
        men = [b['hombre'] for b, _ in groups]
        self.assertLess(min(men), 0.46); self.assertGreater(max(men), 0.56)
        kids = [b['nino'] for b, _ in groups]
        self.assertLess(min(kids), 0.021); self.assertGreater(max(kids), 0.039)

    def test_alone_takes_the_middle(self):
        self.assertAlmostEqual(g.BODY_CHANCE['hombre'], 0.51)
        self.assertAlmostEqual(g.BODY_CHANCE['mujer'], 0.43)
        self.assertAlmostEqual(g.BODY_CHANCE['nino'], 0.03)
        self.assertEqual([round(w, 6) for w in g.AGE_CHANCE], [0.6, 0.25, 0.15])

    def test_a_group_draws_with_its_own_shares(self):
        few_kids_many_old = ({'hombre': 0.57, 'mujer': 0.39, 'nino': 0.02, 'nina': 0.02}, [0.5, 0.3, 0.2])
        rng = random.Random(22)
        drawn = [g.draw(LIB, CUR, PAL, rng, chances=few_kids_many_old) for _ in range(8000)]
        share = lambda f, xs: sum(map(f, xs)) / len(xs)
        self.assertAlmostEqual(share(lambda c: c['body'] == 'hombre', drawn), 0.57, delta=0.02)
        self.assertAlmostEqual(share(lambda c: c['body'] in g.CHILDREN, drawn), 0.04, delta=0.01)
        grown = [c for c in drawn if c['body'] not in g.CHILDREN]
        self.assertAlmostEqual(share(lambda c: c['age'] == 2, grown), 0.2, delta=0.02)
        # a body or age asked for still wins over the group's shares
        self.assertEqual({g.draw(LIB, CUR, PAL, rng, body='nina', chances=few_kids_many_old)['body'] for _ in range(20)}, {'nina'})

    def test_chances_add_up_and_cover_every_body(self):
        self.assertEqual(set(g.BODY_CHANCE), set(g.BODIES))
        self.assertAlmostEqual(sum(g.BODY_CHANCE.values()), 1.0)
        self.assertTrue(all(w > 0 for w in g.BODY_CHANCE.values()))
        self.assertEqual(set(g.CHILDREN), {b for b in g.BODIES if b.startswith('nin')})

    def test_body_and_age_kept_and_valid(self):
        spaces = cl.spaces_of(LIB, CUR, PAL)
        rng = random.Random(11)
        for body in g.BODIES:
            for age in ([0] if body in g.CHILDREN else [0, 1, 2]):
                for _ in range(150):
                    c = g.draw(LIB, CUR, PAL, rng, age=age, body=body)
                    self.assertEqual((c['body'], c['age']), (body, age))
                    self.assertEqual(cl.is_valid(c, spaces), [], (body, age))

    def test_body_alone_keeps_the_body_and_draws_the_age(self):
        rng = random.Random(12)
        drawn = [g.draw(LIB, CUR, PAL, rng, body='mujer') for _ in range(600)]
        self.assertEqual({c['body'] for c in drawn}, {'mujer'})
        self.assertEqual({c['age'] for c in drawn}, {0, 1, 2})
        kid = [g.draw(LIB, CUR, PAL, rng, body='nino') for _ in range(50)]
        self.assertEqual({(c['body'], c['age']) for c in kid}, {('nino', 0)})

    def test_age_alone_old_draws_only_grown_ups(self):
        rng = random.Random(13)
        drawn = [g.draw(LIB, CUR, PAL, rng, age=2) for _ in range(800)]
        self.assertEqual({c['age'] for c in drawn}, {2})
        self.assertEqual({c['body'] for c in drawn}, {'hombre', 'mujer'})
        young = [g.draw(LIB, CUR, PAL, rng, age=0) for _ in range(800)]
        self.assertEqual({c['body'] for c in young}, set(g.BODIES))
        self.assertEqual({c['age'] for c in young}, {0})

    def test_impossible_asks_refused(self):
        rng = random.Random(14)
        for body, age in [('nina', 1), ('nino', 2), ('anciano', None), ('Hombre', 0), (None, 3), (None, -1),
                          ('mujer', '1'), ('mujer', True), ('hombre', 1.0)]:
            with self.assertRaises(ValueError, msg=(body, age)):
                g.draw(LIB, CUR, PAL, rng, age=age, body=body)

    def test_same_seed_same_people(self):
        a = [g.draw(LIB, CUR, PAL, random.Random(5), body='hombre', age=1) for _ in range(3)]
        b = [g.draw(LIB, CUR, PAL, random.Random(5), body='hombre', age=1) for _ in range(3)]
        self.assertEqual(a, b)


class Main(unittest.TestCase):
    def test_no_two_alike_nor_the_reserved_one(self):
        with tempfile.TemporaryDirectory() as tmp:
            reserved = os.path.join(tmp, 'hero.json')
            with open(reserved, 'w') as f: json.dump(PEOPLE[0], f)
            out = os.path.join(tmp, 'people.json')
            r = subprocess.run([sys.executable, os.path.join(HERE, 'generate.py'), LIB, '400', '3', out, reserved],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            with open(out) as f: people = json.load(f)
        self.assertEqual(len(people), 400)
        looks = [g.look(c) for c in people]
        self.assertEqual(len(set(looks)), 400)
        self.assertNotIn(g.look(PEOPLE[0]), looks)

    def run_gen(self, *extra):
        tmp = tempfile.mkdtemp(); out = os.path.join(tmp, 'people.json')
        r = subprocess.run([sys.executable, os.path.join(HERE, 'generate.py'), LIB, '60', '4', out, *extra],
                           capture_output=True, text=True)
        people = None
        if os.path.exists(out):
            with open(out) as f: people = json.load(f)
        return r, people

    def test_command_line_body_and_age(self):
        r, people = self.run_gen('--body', 'mujer', '--age', '2')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(people), 60)
        self.assertEqual({(c['body'], c['age']) for c in people}, {('mujer', 2)})
        r, people = self.run_gen('--age', '1')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual({c['age'] for c in people}, {1})

    def test_each_run_is_a_group_of_its_own(self):
        shares = []
        for seed in ('4', '5'):
            r = subprocess.run([sys.executable, os.path.join(HERE, 'generate.py'), LIB, '5', seed,
                                os.path.join(tempfile.mkdtemp(), 'p.json')], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn('this group:', r.stdout)
            shares.append(r.stdout.split('this group:')[1])
        self.assertNotEqual(shares[0], shares[1])

    def test_command_line_refuses_the_impossible(self):
        for extra in [('--body', 'nina', '--age', '2'), ('--body', 'gato'), ('--age', 'viejo'), ('--age', '5'),
                      ('--body',), ('--age', '-1')]:
            r, people = self.run_gen(*extra)
            self.assertNotEqual(r.returncode, 0, extra)
            self.assertIn('generate.py:', r.stderr, extra)
            self.assertIsNone(people, extra)


if __name__ == '__main__':
    unittest.main()
