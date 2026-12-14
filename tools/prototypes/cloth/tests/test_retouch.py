"""retouch_dye.py on made-up dye maps, and pack_library.repaint() on a real packed piece: what they change
and what they must leave alone."""
import json, os, shutil, sys, tempfile, unittest
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import retouch_dye as R
import pack_library as P

ART = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'art_bases', 'generador'))


def cloth(seed=1):
    """A 256 px dye map: cloth of grainy mid lightness on an opaque island, empty texture round it."""
    rng = np.random.default_rng(seed)
    r = (120 + rng.normal(0, 6, (256, 256))).clip(0, 255).astype(np.uint8)
    a = np.zeros((256, 256), np.uint8); a[20:236, 20:236] = 255
    r[a == 0] = 0
    return r, a


class Fill(unittest.TestCase):
    def test_a_white_patch_becomes_the_cloth_round_it(self):
        r, a = cloth()
        r[80:160, 90:150] = 255
        hole = R.white_patches(r, a)
        self.assertTrue(hole[80:160, 90:150].all())
        out = R.patch(r, a, hole)
        inside = out[90:150, 100:140]
        self.assertLess(abs(inside.mean() - 120), 6)
        # grainy like the cloth, not flat
        self.assertGreater(inside.std(), 2)
        # the cloth away from the patch untouched
        self.assertTrue((out[30:60, 30:60] == r[30:60, 30:60]).all())

    def test_thin_highlights_and_the_empty_texture_are_no_patch(self):
        r, a = cloth()
        r[100, 40:200] = 255          # a one-pixel highlight
        r[150:153, 40:200] = 255      # a stitch three pixels wide
        self.assertFalse(R.white_patches(r, a).any())

    def test_the_fill_takes_no_dark_from_the_empty_texture(self):
        r, a = cloth()
        r[20:80, 60:140] = 255        # a patch touching the island's edge, empty (0) beyond it
        hole = R.white_patches(r, a)
        out = R.patch(r, a, hole)
        self.assertGreater(out[25:70, 70:130].min(), 80)


class Plain(unittest.TestCase):
    def test_seams_go_the_mean_stays_and_the_alpha_is_left(self):
        r, a = cloth()
        r[20:236, 128] = 20           # a dark seam down the middle
        r[40:44, 30:220] = 250        # a bright sheen line
        out = R.plain(r, a)
        opaque = a > 0
        self.assertLess(abs(out[opaque].mean() - r[opaque].astype(float).mean()), 0.5)
        self.assertGreater(out[60:200, 128].min(), 95)
        self.assertLess(out[42, 60:200].max(), 150)


@unittest.skipUnless(os.path.isdir(os.path.join(ART, 'paquete_nuevo')), 'needs the real pack')
class Repaint(unittest.TestCase):
    def test_only_the_paints_change(self):
        name, body = 'o15__N00_001_01_Bottoms_01', 'hombre'
        with tempfile.TemporaryDirectory() as tmp:
            pack = os.path.join(tmp, 'pack'); os.makedirs(os.path.join(pack, body)); os.makedirs(os.path.join(pack, 'textures'))
            shutil.copyfile(os.path.join(ART, 'paquete_nuevo', body, name + '.json'), os.path.join(pack, body, name + '.json'))
            card = json.load(open(os.path.join(pack, body, name + '.json')))
            card['paints'] = {m: dict(p, texture='textures/old.webp') for m, p in card['paints'].items()}
            json.dump(card, open(os.path.join(pack, body, name + '.json'), 'w'))
            gone = P.repaint(os.path.join(ART, 'lib'), pack, body, name)
            new = json.load(open(os.path.join(pack, body, name + '.json')))
            self.assertEqual(gone, ['textures/old.webp'])
            for k in card:
                if k != 'paints': self.assertEqual(new[k], card[k], k)
            shipped = json.load(open(os.path.join(ART, 'paquete_nuevo', body, name + '.json')))
            self.assertEqual(new['paints'], shipped['paints'])
            for p in new['paints'].values(): self.assertTrue(os.path.exists(os.path.join(pack, p['texture'])))

    def test_a_belt_dyed_as_a_trim_says_so_in_the_pack(self):
        name = 'h299121__N00_007_01_Tops_01'
        for body in ('mujer', 'nina'):
            with tempfile.TemporaryDirectory() as tmp:
                here = os.path.join(tmp, body); os.makedirs(here)
                P.card_of(os.path.join(ART, 'lib'), body, name, here, P.Textures(tmp), 1.0)
                paints = json.load(open(os.path.join(here, name + '.json')))['paints']
                dye = json.load(open(os.path.join(ART, 'lib', body, 'dye', name + '__dye.json')))
                trims = {m: dye['images'][i]['trim'] for m, i in dye['materials'].items() if dye['images'][i].get('trim')}
                self.assertEqual(list(trims.values()), [1])
                self.assertEqual({m: p['trim'] for m, p in paints.items() if 'trim' in p}, trims)



def dye_dir(tmp, mains, trim_share=1.0):
    """A piece's dye folder: a main texture with these zone shares, and a belt texture of one zone."""
    imgs = {'_main': {'dye': 'main.png', 'zones': [{'colour': [0.5, 0.5, 0.5], 'share': s} for s in mains]},
            '_belt': {'dye': 'belt.png', 'zones': [{'colour': [0.9, 0.9, 0.9], 'share': trim_share}]}}
    for name in ('main.png', 'belt.png'):
        px = np.zeros((16, 16, 4), np.uint8); px[..., 0] = 140; px[..., 3] = 255; px[:4, :4, 3] = 0
        Image.fromarray(px).save(os.path.join(tmp, name))
    path = os.path.join(tmp, 'p__dye.json')
    json.dump({'images': imgs, 'materials': {'CLOTH_01': '_main', 'CLOTH_02': '_belt'}}, open(path, 'w'))
    return path


class Trim(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.tmp)

    def test_a_belt_on_a_one_colour_cloth_takes_the_second_zone(self):
        path = dye_dir(self.tmp, [1.0])
        self.assertEqual(R.trim(path, '_belt'), 1)
        px = np.array(Image.open(os.path.join(self.tmp, 'belt.png')))
        self.assertTrue((px[..., 1] == 255).all() and (px[..., 2] == 0).all())
        # its lightness and alpha kept
        self.assertTrue((px[..., 0] == 140).all() and (px[:4, :4, 3] == 0).all() and (px[4:, 4:, 3] == 255).all())
        self.assertEqual(json.load(open(path))['images']['_belt']['trim'], 1)
        # the main texture untouched
        self.assertTrue((np.array(Image.open(os.path.join(self.tmp, 'main.png')))[..., 1] == 0).all())

    def test_beside_a_trim_it_shares_it_and_beside_a_pattern_it_takes_the_third(self):
        self.assertEqual(R.trim(dye_dir(self.tmp, [0.9, 0.1]), '_belt'), 1)
        self.assertEqual(R.trim(dye_dir(self.tmp, [0.6, 0.4]), '_belt'), 2)
        px = np.array(Image.open(os.path.join(self.tmp, 'belt.png')))
        self.assertTrue((px[..., 2] == 255).all() and (px[..., 1] == 0).all())
        self.assertEqual(R.trim(dye_dir(self.tmp, [0.5, 0.4, 0.1]), '_belt'), 2)

    def test_a_box_paints_only_its_texels_as_trim_and_leaves_the_rest_cloth(self):
        path = dye_dir(self.tmp, [1.0])
        self.assertEqual(R.trim(path, '_belt', (0.0, 0.5, 1.0, 0.75)), 1)
        px = np.array(Image.open(os.path.join(self.tmp, 'belt.png')))
        self.assertTrue((px[8:12, :, 1] == 255).all())
        self.assertTrue((px[:8, :, 1] == 0).all() and (px[12:, :, 1] == 0).all())
        self.assertEqual(json.load(open(path))['images']['_belt']['trim_box'], [0.0, 0.5, 1.0, 0.75])
        # marked again without a box: all of it, and the box forgotten
        R.trim(path, '_belt')
        self.assertTrue((np.array(Image.open(os.path.join(self.tmp, 'belt.png')))[..., 1] == 255).all())
        self.assertNotIn('trim_box', json.load(open(path))['images']['_belt'])
        for bad in ((0.5, 0, 0.5, 1), (0, 0.8, 1, 0.2), (-0.1, 0, 1, 1), (0, 0, 1, 1.2)):
            with self.assertRaises(ValueError): R.trim(path, '_belt', bad)

    def test_marking_it_twice_gives_the_same(self):
        path = dye_dir(self.tmp, [0.6, 0.4])
        R.trim(path, '_belt')
        before = open(path).read()
        self.assertEqual(R.trim(path, '_belt'), 2)
        self.assertEqual(open(path).read(), before)

    def test_what_cannot_be_a_trim_is_refused(self):
        path = dye_dir(self.tmp, [0.5, 0.25, 0.25])
        with self.assertRaises(ValueError): R.trim(path, '_belt')
        with self.assertRaises(ValueError): R.trim(path, '_nothing')
        d = json.load(open(path)); d['images']['_belt']['keep'] = True; json.dump(d, open(path, 'w'))
        with self.assertRaises(ValueError): R.trim(path, '_belt')
        d['images'] = {'_belt': d['images']['_belt']}; d['images']['_belt'].pop('keep'); json.dump(d, open(path, 'w'))
        with self.assertRaises(ValueError): R.trim(path, '_belt')

    def test_the_draw_gives_the_belt_a_trim_colour_apart_from_the_cloth(self):
        import random
        import generate as g
        lib = self.tmp
        os.makedirs(os.path.join(lib, 'mujer', 'dye'))
        for f in os.listdir(self.tmp):
            if f.endswith('.png') or f.endswith('.json'): os.remove(os.path.join(self.tmp, f))
        path = dye_dir(os.path.join(lib, 'mujer', 'dye'), [1.0])
        os.rename(path, os.path.join(lib, 'mujer', 'dye', 'p__dye.json'))
        self.assertEqual(g.zones_of(lib, 'mujer', 'p'), [1.0])
        R.trim(os.path.join(lib, 'mujer', 'dye', 'p__dye.json'), '_belt')
        self.assertEqual(g.zones_of(lib, 'mujer', 'p'), [1.0, 0.0])
        pal = json.load(open(os.path.join(HERE, 'palette.json')))
        rng = random.Random(3)
        # on every cloth colour of every class, the belt drawn is a trim that shows against it
        for cls, group in pal['cloth'].items():
            for cloth_ in group.values():
                for _ in range(5):
                    belt = g.zone_colour(pal, group, list(cloth_), 1, 0.0, rng.choice)
                    self.assertIn(belt, [list(t) for t in pal['trim'].values()])
                    self.assertGreaterEqual(g.apart(belt, cloth_), g.TRIM_APART, (cls, cloth_, belt))


if __name__ == '__main__':
    unittest.main()
