"""hair_fix.py on copies of the packed hair as it was before it ran (art_bases/generador/sin_rig, read only): the ponytail's normals rounded,
the crown's disc dropped, and nothing else changed (vertices, bones, weights, the other hair, a second run)."""
import os, shutil, sys, tempfile, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import hair_fix as H
from skirt_rig import Piece
from tests.test_skirt_rig import data, PACK

TAIL, DISC = 'h567757__hair', 'h218980__hair'
# a long hair the fix leaves alone
OTHER = 'h815870__hair'
BODIES = ('mujer', 'nina')


class Fixed(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        for body in BODIES:
            os.makedirs(os.path.join(cls.tmp, body))
            for p in (TAIL, DISC, OTHER):
                for e in ('.glb', '.json'):
                    shutil.copyfile(os.path.join(PACK, body, p + e), os.path.join(cls.tmp, body, p + e))
        H.main(cls.tmp, list(BODIES))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp)

    def pair(self, body, piece):
        return Piece(os.path.join(PACK, body, piece + '.glb')), Piece(os.path.join(self.tmp, body, piece + '.glb'))

    def tris(self, pc, k):
        return pc.read(pc.prims[k]['indices']).reshape(-1, 3)

    def test_nothing_moves_and_the_bones_and_weights_are_the_same(self):
        for body in BODIES:
            for piece in (TAIL, DISC):
                before, after = self.pair(body, piece)
                self.assertEqual(before.joint_names(), after.joint_names())
                for a, b in zip(before.pos, after.pos): self.assertTrue(np.array_equal(a, b))
                for a, b in zip(before.weights, after.weights): self.assertLess(np.abs(a - b).max(), 1e-6)
                for k in range(len(before.prims)):
                    uv = before.prims[k]['attributes']['TEXCOORD_0']
                    self.assertTrue(np.array_equal(before.read(uv), after.read(after.prims[k]['attributes']['TEXCOORD_0'])))
                self.assertEqual(before.doc['materials'], after.doc['materials'])

    def test_the_disc_on_the_crown_is_dropped_and_nothing_else(self):
        for body in BODIES:
            before, after = self.pair(body, DISC)
            found = H.find_disc(before, H.FIXES[DISC]['drop_disc'])
            # one lid, flat and across the crown, 40 % of the head's width
            self.assertEqual(len(found), 1)
            k, idx = found[0]
            p = before.pos[k][idx]; ext = np.ptp(p, axis=0)
            self.assertLess(ext[1], 0.3 * min(ext[0], ext[2]))
            self.assertAlmostEqual(min(ext[0], ext[2]) / H.head_width(before), 0.4, delta=0.05)
            self.assertGreater(p[:, 1].mean(), before.at('J_Bip_C_Head')[1] + 0.5 * H.head_width(before))
            # its triangles gone, every other kept as it was, in order
            gone = np.zeros(len(before.pos[k]), bool); gone[idx] = True
            t0 = self.tris(before, k); t1 = self.tris(after, k)
            self.assertTrue(np.array_equal(t1, t0[~gone[t0].any(axis=1)]))
            self.assertFalse(gone[t1].any())
            self.assertGreater((gone[t0].any(axis=1)).sum(), 50)
            for j in range(len(before.prims)):
                if j != k: self.assertTrue(np.array_equal(self.tris(before, j), self.tris(after, j)))
            # and none is found again
            self.assertEqual(H.find_disc(after, H.FIXES[DISC]['drop_disc']), [])

    def test_the_tail_points_out_of_its_chain_on_the_side_each_face_had(self):
        for body in BODIES:
            before, after = self.pair(body, TAIL)
            line = H.chain_points(before, H.FIXES[TAIL]['round']['chain'])
            bones = [before.joint('J_Sec_Hair%d_14' % k) for k in range(1, 8)]
            for k, prim in enumerate(before.prims):
                n0 = before.read(prim['attributes']['NORMAL']); n1 = after.read(after.prims[k]['attributes']['NORMAL'])
                self.assertTrue(np.allclose(np.linalg.norm(n1, axis=1), 1.0, atol=1e-4))
                on = before.weights[k][:, bones].sum(axis=1) > 0.5
                changed = np.abs(n1 - n0).max(axis=1) > 1e-5
                if not on.any():
                    self.assertFalse(changed.any(), 'only the tail')
                    continue
                out = H.out_of_line(before.pos[k][on], line)
                # straight out of the chain, one way or the other
                self.assertTrue(np.allclose(np.abs(np.sum(out * n1[on], axis=1)), 1.0, atol=1e-4))
                # on the side the face had: never turned past the edge it stood on
                self.assertTrue((np.sum(n0[on] * n1[on], axis=1) >= -1e-6).all())
                # it was flat before: the rounding changed most of the tail
                self.assertGreater(changed[on].mean(), 0.5)
                # the rest of the hair as it was
                far = ~on & (before.weights[k][:, bones].sum(axis=1) == 0)
                far &= np.linalg.norm(before.pos[k] - line[0], axis=1) > 0.15
                self.assertFalse(changed[far].any())

    def test_a_second_run_and_the_other_hair_change_nothing(self):
        files = {}
        for body in BODIES:
            for piece in (TAIL, DISC, OTHER):
                for e in ('.glb', '.json'):
                    files[(body, piece, e)] = data(os.path.join(self.tmp, body, piece + e))
        H.main(self.tmp, list(BODIES))
        for (body, piece, e), was in files.items():
            self.assertEqual(data(os.path.join(self.tmp, body, piece + e)), was, (body, piece, e))
            if piece == OTHER or e == '.json':
                self.assertEqual(data(os.path.join(PACK, body, piece + e)), was, 'untouched')

    def test_a_chain_the_piece_lacks_is_refused(self):
        with tempfile.TemporaryDirectory() as t:
            shutil.copyfile(os.path.join(PACK, 'mujer', OTHER + '.glb'), os.path.join(t, OTHER + '.glb'))
            with self.assertRaises(ValueError):
                H.fix(os.path.join(t, OTHER + '.glb'), {'round': {'chain': 'No_Such_{k}_Bone'}})
            self.assertEqual(data(os.path.join(t, OTHER + '.glb')), data(os.path.join(PACK, 'mujer', OTHER + '.glb')))


if __name__ == '__main__':
    unittest.main()
