"""No expression the generator draws opens the mouth: measured on the real packed bodies.

How far an expression opens the mouth is read off its blend shape: the face skin's vertices that
Fcl_MTH_A (mouth wide open) moves most, and how far the expression moves them the same way, as a share
of Fcl_MTH_A (1.0 = as open as 'A'). The woman's and the girl's Fcl_ALL_Sorrow opened it to 0.74, which
an old woman drawn sad showed; the rule keeps it off them (curation expressions.not_on)."""
import json, os, random, struct, sys, unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import count_looks as cl  # noqa: E402
import generate as g  # noqa: E402

ART = os.path.normpath(os.path.join(HERE, '..', '..', '..', '..', 'art_bases', 'generador'))
LIB = os.path.join(ART, 'lib')
BODIES = os.path.join(ART, 'paquete_nuevo', 'bodies')
REAL = os.path.isdir(LIB) and os.path.isdir(BODIES)
# the most an expression the generator draws may open the mouth, as a share of Fcl_MTH_A
MOUTH_OPEN_MAX = 0.25


def mouth_opening(glb):
    """{blend shape name: how far it opens the mouth, as a share of Fcl_MTH_A} of a body's face skin."""
    with open(glb, 'rb') as f:
        data = f.read()
    n = struct.unpack('<I', data[12:16])[0]
    j = json.loads(data[20:20 + n])
    blob = data[20 + n + 8:]

    def acc(i):
        a = j['accessors'][i]
        v = j['bufferViews'][a['bufferView']]
        assert a['type'] == 'VEC3' and a['componentType'] == 5126
        off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        return np.frombuffer(blob, np.float32, a['count'] * 3, off).reshape(-1, 3).astype(float)

    face = [m for m in j['meshes'] if m['name'].startswith('Face')][0]
    names = face['extras']['targetNames']
    skin = [p for p in face['primitives'] if 'Face_00_SKIN' in j['materials'][p['material']]['name']][0]
    moves = {nm: acc(skin['targets'][t]['POSITION']) for t, nm in enumerate(names)}
    a = moves['Fcl_MTH_A']
    mag = np.linalg.norm(a, axis=1)
    lips = mag > mag.max() * 0.5
    a = a[lips]
    return {nm: float((d[lips] * a).sum() / (a * a).sum()) for nm, d in moves.items()}


@unittest.skipUnless(REAL, 'needs the library and the packed bodies in art_bases/generador')
class RealBodies(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cur, cls.pal = g.load(LIB)
        cls.open = {b: mouth_opening(os.path.join(BODIES, b + '.glb')) for b in ('hombre', 'mujer', 'nino', 'nina')}

    def test_measure_tells_open_from_shut(self):
        # the measure itself: 'A' is 1, the shut neutral face about 0, surprise (mouth open) well over the line
        for b, o in self.open.items():
            self.assertAlmostEqual(o['Fcl_MTH_A'], 1.0, places=6, msg=b)
            self.assertLess(abs(o['Fcl_ALL_Neutral']), 0.1, b)
            self.assertGreater(o['Fcl_ALL_Surprised'], MOUTH_OPEN_MAX * 2, b)

    def test_no_drawn_expression_opens_the_mouth(self):
        for b, o in self.open.items():
            for ex in g.everyday_expressions(self.cur, b):
                self.assertLess(o[ex], MOUTH_OPEN_MAX, '%s opens the mouth of %s to %.2f' % (ex, b, o[ex]))

    def test_sorrow_kept_only_where_it_opens_the_mouth(self):
        # the rule is no wider than the fault: sorrow stays on the bodies it does not open the mouth of
        for b, o in self.open.items():
            drawn = 'Fcl_ALL_Sorrow' in g.everyday_expressions(self.cur, b)
            self.assertEqual(drawn, o['Fcl_ALL_Sorrow'] < MOUTH_OPEN_MAX, b)

    def test_draws_follow_the_rule(self):
        rng = random.Random(7)
        seen = {b: set() for b in self.open}
        for b in self.open:
            for _ in range(400):
                seen[b].add(g.draw(LIB, self.cur, self.pal, rng, body=b)['expression'])
        self.assertNotIn('Fcl_ALL_Sorrow', seen['mujer'])
        self.assertNotIn('Fcl_ALL_Sorrow', seen['nina'])
        self.assertIn('Fcl_ALL_Sorrow', seen['hombre'])
        for b in self.open:
            self.assertEqual(seen[b], set(g.everyday_expressions(self.cur, b)), b)

    def test_count_uses_the_rule(self):
        for b, n in (('hombre', 5), ('mujer', 4), ('nino', 5), ('nina', 4)):
            sp = cl.Space(LIB, self.cur, self.pal, b, 0)
            self.assertEqual(len(sp.expressions), n, b)


class Rule(unittest.TestCase):
    CUR = {'expressions': {'everyday': {'A': 5, 'B': 2, 'C': 0}, 'not_on': {'B': ['mujer']}}}

    def test_kept_off_its_bodies_only(self):
        self.assertEqual(g.everyday_expressions(self.CUR, 'mujer'), {'A': 5})
        self.assertEqual(g.everyday_expressions(self.CUR, 'hombre'), {'A': 5, 'B': 2})

    def test_without_rule_all_everyday(self):
        cur = {'expressions': {'everyday': {'A': 1, 'B': 1}}}
        self.assertEqual(g.everyday_expressions(cur, 'nina'), {'A': 1, 'B': 1})

    def test_no_expression_left_is_an_error(self):
        cur = {'expressions': {'everyday': {'A': 1}, 'not_on': {'A': ['nina']}}}
        with self.assertRaises(ValueError):
            g.everyday_expressions(cur, 'nina')


if __name__ == '__main__':
    unittest.main()
