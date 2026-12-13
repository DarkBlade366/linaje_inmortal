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


if __name__ == '__main__':
    unittest.main()
