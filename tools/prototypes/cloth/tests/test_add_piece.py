"""add_piece.py: the card checks, the trial library, the curation copies, the people it photographs, and
that packing one piece alone gives the card the whole pack gave it."""
import json, os, random, shutil, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import add_piece as A
import generate as g
import pack_library as P

LIB = A.LIB
PACK = A.PACK
REAL = os.path.isdir(LIB) and os.path.isdir(PACK)


def touch(path, text='{}'):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f: f.write(text)


class Prefix(unittest.TestCase):
    def test_hub_option_and_other_names(self):
        self.assertEqual(A.prefix_for('/x/4524884826303509421.vrm'), 'h452488')
        self.assertEqual(A.prefix_for('opcion10.vrm'), 'o10')
        self.assertEqual(A.prefix_for('Mi Personaje-2.vrm'), 'u_mi_personaje_2')


class Card(unittest.TestCase):
    def test_a_full_card(self):
        c = A.make_card('robe', 'f', ' Túnica larga ', 'fine', closes_torso=True, not_on=['nina', 'nina'])
        self.assertEqual(c, {'sex': 'f', 'slot': 'robe', 'name': 'Túnica larga', 'class': 'fine',
                             'closes_torso': True, 'not_on': ['nina']})

    def test_what_the_generator_would_not_understand(self):
        bad = [dict(slot='cape', sex='m', name='x'), dict(slot='hair', sex='x', name='x'),
               dict(slot='hair', sex='m', name='  '), dict(slot='top', sex='m', name='x'),
               dict(slot='top', sex='m', name='x', cls='royal'), dict(slot='accessory', sex='m', name='x'),
               dict(slot='hair', sex='m', name='x', place='head'), dict(slot='robe', sex='m', name='x', cls='work', open_=True),
               dict(slot='top', sex='m', name='x', cls='work', closes_torso=True),
               dict(slot='shoes', sex='m', name='x', young_only=True), dict(slot='beard', sex='f', name='x'),
               dict(slot='hair', sex='f', name='x', not_on=['abuela']),
               dict(slot='hair', sex='f', name='x', sleeves='short'), dict(slot='top', sex='m', name='x', cls='work', sleeves='half'),
               dict(slot='robe', sex='m', name='x', cls='work', bun=True), dict(slot='hair', sex='m', name='x', needs='bun'),
               dict(slot='accessory', sex='m', name='x', place='head', needs='hat'),
               dict(slot='robe', sex='f', name='x', cls='work', sober=True),
               dict(slot='hair', sex='f', name='x', sober=True, young_only=True)]
        for kw in bad:
            with self.subTest(**kw), self.assertRaises(ValueError):
                A.make_card(**kw)

    def test_sleeves_bun_and_needs(self):
        self.assertEqual(A.make_card('top', 'm', 'x', 'work', sleeves='short')['sleeves'], 'short')
        self.assertNotIn('sleeves', A.make_card('robe', 'm', 'x', 'work', sleeves='long'))
        self.assertTrue(A.make_card('hair', 'm', 'x', bun=True)['bun'])
        self.assertEqual(A.make_card('accessory', 'm', 'x', place='head', needs='bun')['needs'], 'bun')

    def test_sober_hair(self):
        # a hairstyle for the old women (generate.hair_choices); left out unless asked
        self.assertTrue(A.make_card('hair', 'f', 'Moño bajo', sober=True, bun=True)['sober'])
        self.assertNotIn('sober', A.make_card('hair', 'f', 'x'))

    def test_ornamented_hair(self):
        # a hairstyle wearing its own pin takes no head ornament (generate.draw); only hair carries them
        c = A.make_card('hair', 'f', 'Moño alto con horquilla', sober=True, bun=True, ornamented=True)
        self.assertEqual((c['ornamented'], c['sober'], c['bun']), (True, True, True))
        self.assertNotIn('ornamented', A.make_card('hair', 'f', 'x'))
        with self.assertRaises(ValueError): A.make_card('accessory', 'f', 'x', place='head', ornamented=True)

    def test_accessory_and_open_shoes(self):
        self.assertEqual(A.make_card('accessory', 'both', 'x', place='waist')['place'], 'waist')
        self.assertTrue(A.make_card('shoes', 'm', 'x', open_=True)['open'])


class Ratio(unittest.TestCase):
    def test_a_piece_made_by_code_keeps_every_triangle(self):
        # hair is thinned for the phone; a hairstyle build_ornaments.py makes is not (thinned, it lost its
        # parting and its strands blotched)
        self.assertEqual(P.ratio_for('hair', {'source': 'build_ornaments.py'}), 1.0)
        self.assertEqual(P.ratio_for('hair', {'source': '4353238926149796085.glb'}), P.RATIO['hair'])
        self.assertLess(P.RATIO['hair'], 1.0)
        self.assertEqual(P.ratio_for('robe', {}), P.RATIO_DEFAULT)
        self.assertEqual(P.ratio_for('accessory', {'source': 'build_ornaments.py'}), 1.0)


class Bodies(unittest.TestCase):
    def test_bodies_and_ages(self):
        self.assertEqual(A.bodies_for({'sex': 'f', 'not_on': ['nina']}), ['mujer'])
        self.assertEqual(A.bodies_for({'sex': 'both'}), ['hombre', 'mujer', 'nino', 'nina'])
        self.assertEqual(A.ages_for('nino', {}), [0])
        self.assertEqual(A.ages_for('mujer', {'young_only': True}), [0])
        self.assertEqual(A.ages_for('hombre', {}), [0, 1, 2])


class Curation(unittest.TestCase):
    def test_with_card_copies_and_refuses_a_curated_piece(self):
        cur = {'pieces': {'a': {}}, 'dropped': {}}
        new = A.with_card(cur, 'b', {'slot': 'hair'})
        self.assertEqual(set(new['pieces']), {'a', 'b'}); self.assertEqual(set(cur['pieces']), {'a'})
        with self.assertRaises(ValueError): A.with_card(cur, 'a', {})

    def test_the_reason_of_a_no_is_kept(self):
        cur = {'pieces': {}, 'dropped': {'modern': ['x']}}
        new = A.without_trial(cur, 'h1__hair', 'Moño', 'parece moderno')
        self.assertEqual(new['dropped']['rejected by the author'], ['h1__hair Moño: parece moderno'])
        self.assertNotIn('rejected by the author', cur['dropped'])

    def test_generate_reads_the_trial_curation(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = os.path.join(tmp, 'c.json'); json.dump({'pieces': {'only': {}}}, open(p, 'w'))
            os.environ['CLOTH_CURATION'] = p
            try:
                self.assertEqual(g.load('x')[0]['pieces'], {'only': {}})
            finally:
                del os.environ['CLOTH_CURATION']
            self.assertGreater(len(g.load('x')[0]['pieces']), 10)


class TrialLib(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(); t = self.tmp
        for b in A.SEX_BODIES['both']:
            touch(os.path.join(t, 'lib', b, 'old.glb')); touch(os.path.join(t, 'lib', b, 'dye', 'old__dye.json'))
        touch(os.path.join(t, 'cand', 'mujer', 'p__x.glb'))
        touch(os.path.join(t, 'cand', 'mujer', 'p__x.json'), json.dumps({'paint': 'p__paint.png'}))
        touch(os.path.join(t, 'cand', 'mujer', 'p__paint.png'))
        touch(os.path.join(t, 'cand', 'mujer', 'dye', 'p__x__dye.json'))
        touch(os.path.join(t, 'cand', 'mujer', 'dye', 'p__x__T__dye.png'))
        touch(os.path.join(t, 'cand', 'mujer', 'dye', 'p__y__dye.json'))

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_piece_files_take_its_paint_and_dye_only(self):
        self.assertEqual(A.piece_files(os.path.join(self.tmp, 'cand', 'mujer'), 'p__x'),
                         ['p__x.glb', 'p__x.json', 'p__paint.png', 'dye/p__x__T__dye.png', 'dye/p__x__dye.json'])

    def test_links_the_library_and_adds_the_candidate(self):
        out = os.path.join(self.tmp, 'trial')
        A.trial_lib(os.path.join(self.tmp, 'lib'), os.path.join(self.tmp, 'cand'), out, ['mujer'], 'p__x')
        self.assertTrue(os.path.islink(os.path.join(out, 'hombre')))
        self.assertEqual(sorted(os.listdir(os.path.join(out, 'mujer'))), ['dye', 'old.glb', 'p__paint.png', 'p__x.glb', 'p__x.json'])
        self.assertEqual(sorted(os.listdir(os.path.join(out, 'mujer', 'dye'))), ['old__dye.json', 'p__x__T__dye.png', 'p__x__dye.json'])
        self.assertNotIn('p__y__dye.json', os.listdir(os.path.join(out, 'mujer', 'dye')))
        # nothing written into the real library
        self.assertEqual(sorted(os.listdir(os.path.join(self.tmp, 'lib', 'mujer'))), ['dye', 'old.glb'])

    def test_a_candidate_clashing_with_the_library_is_refused(self):
        touch(os.path.join(self.tmp, 'lib', 'mujer', 'p__x.glb'))
        with self.assertRaises(ValueError):
            A.trial_lib(os.path.join(self.tmp, 'lib'), os.path.join(self.tmp, 'cand'), os.path.join(self.tmp, 't'), ['mujer'], 'p__x')

    def test_new_textures_and_bytes(self):
        real, trial = os.path.join(self.tmp, 'pack'), os.path.join(self.tmp, 'tpack')
        touch(os.path.join(real, 'textures', 'a.webp'), 'aaaa')
        touch(os.path.join(trial, 'textures', 'a.webp'), 'aaaa'); touch(os.path.join(trial, 'textures', 'b.webp'), 'bb')
        touch(os.path.join(trial, 'mujer', 'p.glb'), '12345'); touch(os.path.join(trial, 'mujer', 'p.json'), '123')
        self.assertEqual(A.new_textures(trial, real), ['b.webp'])
        self.assertEqual(A.added_bytes(trial, real, ['mujer'], 'p'), 2 + 5 + 3)


class Partners(unittest.TestCase):
    """partners() pairs tops and bottoms as draw() does, on a made-up curation."""
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.cur = {'pieces': {
            't_work': {'sex': 'm', 'slot': 'top', 'class': 'work'},
            't_fine': {'sex': 'm', 'slot': 'top', 'class': 'fine'},
            'b_rags': {'sex': 'm', 'slot': 'bottom', 'class': 'rags'},
            'b_martial': {'sex': 'm', 'slot': 'bottom', 'class': 'martial'},
            'b_f': {'sex': 'f', 'slot': 'bottom', 'class': 'work'}}}
        for n in self.cur['pieces']: touch(os.path.join(self.tmp, 'hombre', n + '.glb'))
        self.d = A.Dresser(self.cur, {}, self.tmp, self.tmp)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_near_classes_or_every_bottom_when_none_is_near(self):
        self.assertEqual(self.d.partners('hombre', 't_work'), ['b_rags'])
        # nothing near a fine top: draw() takes any bottom
        self.assertEqual(self.d.partners('hombre', 't_fine'), ['b_martial', 'b_rags'])
        self.assertEqual(self.d.partners('hombre', 'b_rags'), ['t_fine', 't_work'])
        self.assertEqual(self.d.partners('hombre', 'b_martial'), ['t_fine'])

    def test_a_piece_kept_off_the_body_is_no_partner(self):
        self.cur['pieces']['b_rags']['not_on'] = ['hombre']
        self.assertEqual(self.d.partners('hombre', 't_work'), ['b_martial'])


class Workers(unittest.TestCase):
    def test_two_runs_only_with_memory_to_spare(self):
        self.assertEqual(A.workers(0.40), 2)
        self.assertEqual(A.workers(0.55), 1)
        self.assertEqual(A.workers(0.65), 1)
        self.assertTrue(0 < A.memory_used() < 1)

    def test_spanish_numbers(self):
        self.assertEqual(A.num(9074969344980), '9 074 969 344 980')
        self.assertEqual(A.num(7), '7')


class KeepDrop(unittest.TestCase):
    """keep and drop on a made-up library, pack and trial: what they write and what they refuse."""
    def setUp(self):
        self.tmp = t = tempfile.mkdtemp()
        self.saved = (A.LIB, A.PACK, A.STAGE, A.CURATION)
        A.LIB, A.PACK, A.STAGE, A.CURATION = (os.path.join(t, 'lib'), os.path.join(t, 'pack'),
                                              os.path.join(t, 'stage'), os.path.join(t, 'curation.json'))
        touch(A.CURATION, json.dumps({'pieces': {'old': {}}, 'dropped': {}}))
        for b in ('mujer', 'nina'): os.makedirs(os.path.join(A.LIB, b, 'dye'))
        # the real pack always has a folder per body
        for b in A.SEX_BODIES['both']: os.makedirs(os.path.join(A.PACK, b))
        touch(os.path.join(A.PACK, 'textures', 'old.webp'), 'o')
        self.harvest = h = os.path.join(A.STAGE, 'cosecha', 'p')
        for b in ('mujer', 'nina'):
            touch(os.path.join(h, b, 'p__x.glb'), 'glb'); touch(os.path.join(h, b, 'p__x.json'), '{}')
            touch(os.path.join(h, b, 'dye', 'p__x__dye.json'), 'dye')
        self.trial = tr = os.path.join(A.STAGE, 'prueba', 'p__x')
        touch(os.path.join(tr, 'prueba.json'), json.dumps({'piece': 'p__x', 'card': {'sex': 'f', 'slot': 'hair', 'name': 'Moño'},
                                                           'bodies': ['mujer', 'nina'], 'harvest': h}))
        touch(os.path.join(tr, 'informe.md'), '# informe')
        for b in ('mujer', 'nina'):
            touch(os.path.join(tr, 'paquete', b, 'p__x.glb'), 'packed'); touch(os.path.join(tr, 'paquete', b, 'p__x.json'), '{"hide_tris": []}')
        touch(os.path.join(tr, 'paquete', 'textures', 'old.webp'), 'o'); touch(os.path.join(tr, 'paquete', 'textures', 'new.webp'), 'n')
        os.makedirs(os.path.join(tr, 'lib'))

    def tearDown(self):
        A.LIB, A.PACK, A.STAGE, A.CURATION = self.saved
        shutil.rmtree(self.tmp)

    def test_keep_puts_the_piece_in_the_library_the_pack_and_the_curation(self):
        A.keep('p__x')
        for b in ('mujer', 'nina'):
            self.assertEqual(open(os.path.join(A.LIB, b, 'p__x.glb')).read(), 'glb')
            self.assertEqual(open(os.path.join(A.LIB, b, 'dye', 'p__x__dye.json')).read(), 'dye')
            self.assertEqual(open(os.path.join(A.PACK, b, 'p__x.glb')).read(), 'packed')
            self.assertEqual(json.load(open(os.path.join(A.PACK, b, 'p__x.json'))), {'hide_tris': []})
        self.assertEqual(sorted(os.listdir(os.path.join(A.PACK, 'textures'))), ['new.webp', 'old.webp'])
        cur = json.load(open(A.CURATION))
        self.assertEqual(cur['pieces']['p__x'], {'sex': 'f', 'slot': 'hair', 'name': 'Moño'})
        self.assertIn('old', cur['pieces'])
        self.assertFalse(os.path.exists(self.trial))
        done = os.path.join(A.STAGE, 'aprobadas', 'p__x')
        self.assertEqual(sorted(os.listdir(done)), ['informe.md', 'prueba.json'])

    def test_keep_refuses_an_unfinished_trial_or_a_piece_already_there(self):
        os.remove(os.path.join(self.trial, 'informe.md'))
        with self.assertRaises(SystemExit): A.keep('p__x')
        touch(os.path.join(self.trial, 'informe.md'))
        touch(os.path.join(A.PACK, 'nina', 'p__x.glb'), 'other')
        with self.assertRaises(SystemExit): A.keep('p__x')
        # refused before writing anything
        self.assertFalse(os.path.exists(os.path.join(A.LIB, 'mujer', 'p__x.glb')))
        self.assertNotIn('p__x', json.load(open(A.CURATION))['pieces'])

    def test_drop_removes_the_trial_and_keeps_the_reason(self):
        A.drop('p__x', 'parece moderno')
        self.assertFalse(os.path.exists(self.trial))
        self.assertEqual(json.load(open(A.CURATION))['dropped']['rejected by the author'], ['p__x Moño: parece moderno'])
        self.assertTrue(os.path.exists(os.path.join(self.harvest, 'mujer', 'p__x.glb')))
        with self.assertRaises(SystemExit): A.drop('p__x')

    def test_drop_without_a_reason_leaves_the_curation_alone(self):
        before = open(A.CURATION).read()
        A.drop('p__x')
        self.assertEqual(open(A.CURATION).read(), before)


@unittest.skipUnless(REAL, 'needs the real library and pack')
class RealSheets(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cur, cls.pal = g.load(LIB)
        cls.d = A.Dresser(cls.cur, cls.pal, LIB, PACK)
        cls.p = cls.cur['pieces']

    def first(self, **kw):
        return next(n for n, m in sorted(self.p.items()) if all(m.get(k) == v for k, v in kw.items()))

    def test_partners_match_what_draw_pairs(self):
        seen = {}
        for seed in range(6000):
            c = g.draw(LIB, self.cur, self.pal, random.Random(seed))
            slots = {self.p[x]['slot']: x for x in c['pieces']}
            if 'top' in slots: seen.setdefault((c['body'], slots['top']), set()).add(slots['bottom'])
        self.assertTrue(seen)
        for (body, top), bottoms in seen.items():
            self.assertEqual(bottoms, set(self.d.partners(body, top)), (body, top))
            for b in bottoms: self.assertIn(top, self.d.partners(body, b))

    def test_a_top_is_shown_at_every_age_with_its_bottoms_and_colours(self):
        top = self.first(slot='top', sex='m')
        s = self.d.sheets('hombre', top)
        self.assertEqual([p['age'] for p in s['puesta'][0]], [0, 1, 2])
        self.assertEqual(s['puesta'][2], '0,90,180')
        for person in s['puesta'][0]: self.assertIn(top, person['pieces'])
        self.assertEqual(len(s['combina'][0]), len(self.d.partners('hombre', top)))
        self.assertEqual(len(s['colores'][0]), len(self.pal['cloth'][self.p[top]['class']]))
        self.assertNotIn('cerca', s)

    def test_a_girls_hairstyle_close_up_in_every_hair_colour(self):
        hair = self.first(slot='hair', sex='f', young_only=True)
        s = self.d.sheets('nina', hair)
        self.assertEqual([p['age'] for p in s['puesta'][0]], [0])
        self.assertEqual(s['cerca'][1], 'head')
        self.assertEqual(len(s['colores'][0]), len(self.pal['hair']))
        self.assertEqual(s['colores'][0][0]['colours'][hair], [list(next(iter(self.pal['hair'].values())))])

    def test_an_undyed_ornament_has_no_colour_sheet(self):
        hat = next(n for n, m in self.p.items() if m['slot'] == 'accessory' and not g.dyed(LIB, 'hombre', n)
                   and os.path.exists(os.path.join(PACK, 'hombre', n + '.glb')))
        s = self.d.sheets('hombre', hat)
        self.assertNotIn('colores', s)
        self.assertIn(hat, s['puesta'][0][0]['pieces'])

    def test_no_sheet_puts_a_piece_on_a_body_it_is_kept_off(self):
        for body in A.SEX_BODIES['both']:
            for n, m in self.p.items():
                if not self.d.has(body, n) or m['sex'] not in (g.BODIES[body], 'both'): continue
                for people, *_ in self.d.sheets(body, n).values():
                    for person in people:
                        for q in person['pieces']:
                            self.assertTrue(self.d.has(body, q), (body, n, q))
                            self.assertIn(self.p[q]['sex'], (g.BODIES[body], 'both'), (body, n, q))

    def test_the_pieces_shipped_keep_their_share_of_triangles(self):
        # pack_library.ratio_for only spares the pieces build_ornaments.py makes: every piece of the pack
        # keeps the share its slot always gave it (no hairstyle in it is made by code yet)
        for body in ('hombre', 'mujer', 'nino', 'nina'):
            for n, m in self.p.items():
                path = os.path.join(LIB, body, n + '.json')
                if not os.path.exists(path): continue
                meta = json.load(open(path))
                want = 1.0 if meta.get('source') == 'build_ornaments.py' else P.RATIO.get(m['slot'], P.RATIO_DEFAULT)
                self.assertEqual(P.ratio_for(m['slot'], meta), want, (body, n))
                if m['slot'] != 'hair': self.assertEqual(want, P.RATIO.get(m['slot'], P.RATIO_DEFAULT), (body, n))

    def test_packing_one_piece_writes_the_card_the_whole_pack_wrote(self):
        hair = self.first(slot='hair', sex='m')
        painted = next(n for n in sorted(self.p) if os.path.exists(os.path.join(LIB, 'mujer', n + '.json'))
                       and 'paint' in json.load(open(os.path.join(LIB, 'mujer', n + '.json'))))
        with tempfile.TemporaryDirectory() as tmp:
            for body, n in (('hombre', hair), ('mujer', painted)):
                here = os.path.join(tmp, body); os.makedirs(here, exist_ok=True)
                P.card_of(LIB, body, n, here, P.Textures(tmp), 1.0)
                mine = json.load(open(os.path.join(here, n + '.json')))
                shipped = json.load(open(os.path.join(PACK, body, n + '.json')))
                for k in ('hide_tris', 'skin_surface', 'hide_skin'): shipped.pop(k, None); mine.pop(k, None)
                self.assertEqual(mine, shipped, (body, n))


if __name__ == '__main__':
    unittest.main()
