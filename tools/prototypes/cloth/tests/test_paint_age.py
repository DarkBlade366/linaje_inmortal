"""Tests of paint_age.py's wrinkles: that they read when the face is seen small, the old above the grown.

Run from tools/prototypes/cloth: python3 -m unittest tests.test_paint_age -v
"""
import os, shutil, sys, tempfile, unittest
from PIL import Image, ImageChops

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import paint_age as pa

# the fold from the nose's wing round the mouth's corner (left side), on the 1024 texture
FOLD = (400, 680, 480, 810)
# the face seen whole, a character standing in front of the camera: some 60 pixels wide, the texture
# read at its 64-pixel mipmap
SMALL = 64


def fold_at(alpha, size):
    k = pa.S // size
    return alpha.resize((size, size), Image.BOX).crop(tuple(v // k for v in FOLD)).getextrema()[1]


class Wrinkles(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.a = {l: pa.wrinkles(l).getchannel('A') for l in (1, 2)}

    def test_the_grown_fold_reads_seen_small(self):
        # at least a quarter opaque at the size a standing character's face is drawn: before block 6 it
        # came to 34 of 255 there, and the grown showed no age
        self.assertGreaterEqual(fold_at(self.a[1], SMALL), 64)

    def test_the_old_more_marked_than_the_grown(self):
        self.assertGreater(fold_at(self.a[2], SMALL), fold_at(self.a[1], SMALL))
        self.assertGreater(self.a[2].getextrema()[1], self.a[1].getextrema()[1])
        # and with more of the face lined
        lined = lambda im: sum(1 for v in im.getdata() if v > 40)
        self.assertGreater(lined(self.a[2]), 2 * lined(self.a[1]))

    def test_the_old_keep_the_grown_lines(self):
        # wherever the grown have a line the old have one too, about as dark or darker
        weaker = ImageChops.subtract(self.a[1], self.a[2])
        self.assertLessEqual(weaker.getextrema()[1], 30)

    def test_nothing_off_the_face(self):
        for l, im in self.a.items():
            for corner in ((0, 0), (pa.S - 1, 0), (0, pa.S - 1), (pa.S - 1, pa.S - 1)):
                self.assertEqual(im.getpixel(corner), 0, (l, corner))
            # the mouth's middle stays clear: the lines frame it, never cross it
            self.assertLess(im.getpixel(pa.MOUTH), 10, l)

    def test_grades_and_shades_are_set(self):
        self.assertEqual(sorted(pa.GRADE), [1, 2])
        for k in ('alpha', 'width', 'shade'):
            self.assertGreater(pa.GRADE[2][k], pa.GRADE[1][k], k)


class WrinklesOnly(unittest.TestCase):
    def test_wrinkles_only_leaves_the_beards(self):
        tmp = tempfile.mkdtemp()
        try:
            beard = os.path.join(tmp, 'beard_full.png')
            Image.new('RGBA', (4, 4), (1, 2, 3, 4)).save(beard)
            before = open(beard, 'rb').read()
            pa.main('unused.png', tmp, beards=False)
            self.assertEqual(open(beard, 'rb').read(), before)
            self.assertTrue(all(os.path.exists(os.path.join(tmp, 'wrinkles_%d.png' % l)) for l in (1, 2)))
        finally:
            shutil.rmtree(tmp)


if __name__ == '__main__':
    unittest.main()
