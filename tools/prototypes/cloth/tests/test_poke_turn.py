"""poke_check's guard against a sheet whose side views were not drawn turned."""
import os, sys, unittest
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(HERE, 'poke_check.py')


def load():
    # poke_check is a script: run its definitions only, not the check itself
    src = open(PATH).read()
    head = src[:src.index('os.makedirs(OUT, exist_ok=True)')]
    argv, sys.argv = sys.argv, ['poke_check.py', '/tmp', '/tmp']
    try:
        g = {'__file__': PATH}; exec(head, g)
    finally:
        sys.argv = argv
    return g


def sheet(g, views):
    """One row per person, one column per view; each view a filled shape on the background."""
    im = Image.new('RGB', (g['CW'] * 3, g['CH'] * len(views)), g['BACKGROUND'])
    d = ImageDraw.Draw(im)
    for k, row in enumerate(views):
        for j, (w, h) in enumerate(row):
            x0, y0 = j * g['CW'] + 250 - w // 2, k * g['CH'] + 450 - h // 2
            d.rectangle((x0, y0, x0 + w, y0 + h), fill=(255, 0, 0))
    return im


class Unturned(unittest.TestCase):
    def setUp(self): self.g = load()

    def test_turned_rows_pass(self):
        im = sheet(self.g, [[(160, 600), (70, 600), (160, 600)]] * 3)
        self.assertEqual(self.g['unturned'](im, 3), [])

    def test_a_side_view_like_the_front_is_found(self):
        im = sheet(self.g, [[(160, 600), (70, 600), (160, 600)], [(160, 600), (160, 600), (160, 600)],
                            [(160, 600), (70, 600), (160, 600)]])
        self.assertEqual(self.g['unturned'](im, 3), [1])

    def test_a_slightly_different_side_still_counts_as_not_turned(self):
        # a frame of swinging cloth more or less is not a turn
        im = sheet(self.g, [[(160, 600), (158, 600), (160, 600)]])  # 99 % the same
        self.assertEqual(self.g['unturned'](im, 1), [0])

    def test_an_empty_row_is_not_flagged(self):
        im = sheet(self.g, [[(0, 0), (0, 0), (0, 0)]])
        im.paste(self.g['BACKGROUND'], (0, 0, im.size[0], im.size[1]))
        self.assertEqual(self.g['unturned'](im, 1), [])


class FakeGodot:
    """Stands in for subprocess: each run writes the next sheet of a list (None: writes nothing)."""
    PIPE = DEVNULL = None

    def __init__(self, sheets, path):
        self.sheets, self.path, self.runs = list(sheets), path, 0

    def run(self, *a, **k):
        self.runs += 1
        im = self.sheets.pop(0)
        if im is not None: im.save(self.path)
        return type('R', (), {'returncode': 0 if im is not None else 1, 'stderr': 'crashed' if im is None else ''})()


class Shoot(unittest.TestCase):
    def setUp(self):
        import tempfile
        self.g = load(); self.dir = tempfile.mkdtemp()
        self.path = os.path.join(self.dir, 'x_sheet.png')
        self.good = sheet(self.g, [[(160, 600), (70, 600), (160, 600)]])
        self.unturned = sheet(self.g, [[(160, 600), (160, 600), (160, 600)]])

    def run_with(self, sheets):
        fake = FakeGodot(sheets, self.path); self.g['subprocess'] = fake
        return fake

    def test_a_missing_sheet_is_shot_again(self):
        fake = self.run_with([None, self.good])
        im = self.g['shoot']([{}], self.path)
        self.assertEqual(fake.runs, 2)
        self.assertEqual(self.g['unturned'](im, 1), [])

    def test_an_old_sheet_is_not_read_as_a_new_one(self):
        # a good sheet from an earlier run is on disk; this run writes nothing: it must not pass
        self.good.save(self.path)
        self.run_with([None, None, None])
        with self.assertRaises(SystemExit) as e:
            self.g['shoot']([{}], self.path)
        self.assertIn('no sheet written', str(e.exception))

    def test_gives_up_after_the_tries(self):
        fake = self.run_with([self.unturned] * self.g['SHOOT_TRIES'])
        with self.assertRaises(SystemExit) as e:
            self.g['shoot']([{}], self.path)
        self.assertEqual(fake.runs, self.g['SHOOT_TRIES'])
        self.assertIn('not turned', str(e.exception))


if __name__ == '__main__':
    unittest.main()
