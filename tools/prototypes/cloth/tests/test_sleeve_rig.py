"""sleeve_rig.py on copies of the packed wide sleeves as they were before it ran (art_bases/generador/sin_rig, read only), rigged after
skirt_rig.py as the pack chain does: what it changes in their bones and weights, and what it must leave
alone (the rest pose, the tube round the arm, the skirt's chains, the other pieces, a second run)."""
import json, os, shutil, sys, tempfile, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import skirt_rig as K
import sleeve_rig as S
from tests.test_skirt_rig import skinned, data, PACK

# body: its wide sleeves (h351327 is also a skirt skirt_rig.py rigs)
WIDE = {'hombre': ['h851100__N00_007_01_Tops_01', 'h303920__N00_007_01_Tops_01'],
        'mujer': ['h435323__N00_007_03_Tops_01', 'h351327__F00_008_01_Tops_01'],
        'nina': ['h435323__N00_007_03_Tops_01']}
# a long-sleeved tunic whose sleeve is a tube round the arm: not rigged
OTHER = 'h452488__N00_007_01_Tops_01'
SKIRTED = 'h351327__F00_008_01_Tops_01'


def every():
    return [(b, p) for b, ps in WIDE.items() for p in ps]


class Rigged(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        # the pack as skirt_rig.py leaves it: the "before" of this step
        cls.before = tempfile.mkdtemp()
        for d in (cls.tmp, cls.before):
            for body, pieces in WIDE.items():
                os.makedirs(os.path.join(d, body), exist_ok=True)
                for p in pieces + ([OTHER] if body == 'hombre' else []):
                    for e in ('.glb', '.json'):
                        shutil.copyfile(os.path.join(PACK, body, p + e), os.path.join(d, body, p + e))
            K.main(d, list(WIDE))
        S.main(cls.tmp, list(WIDE))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp); shutil.rmtree(cls.before)

    def pair(self, body, piece):
        return K.Piece(os.path.join(self.before, body, piece + '.glb')), K.Piece(os.path.join(self.tmp, body, piece + '.glb'))

    def arm(self, pc, side):
        elbow = pc.at('J_Bip_%s_LowerArm' % side); wrist = pc.at('J_Bip_%s_Hand' % side)
        fl = np.linalg.norm(wrist - elbow)
        return elbow, (wrist - elbow) / fl, fl

    def test_the_wide_sleeves_are_the_measured_ones(self):
        # every piece of the list in the pack, and its bag deeper than the forearm is long
        for body, piece in every():
            pc = K.Piece(os.path.join(PACK, body, piece + '.glb'))
            for side in K.SIDES:
                elbow, axis, fl = self.arm(pc, side)
                src = S.source(pc, side)
                pos = np.concatenate(pc.pos); w = np.concatenate(pc.weights)
                o = pos - elbow; o = o - (o @ axis)[:, None] * axis
                held = w[:, src].sum(axis=1) > 0.5
                self.assertGreater(np.linalg.norm(o[held], axis=1).max(), fl, (body, piece, side))
        self.assertNotIn(OTHER, S.SLEEVES)

    def test_the_rest_pose_is_the_same(self):
        for body, piece in every():
            before, after = self.pair(body, piece)
            for a, b in zip(before.pos, after.pos):
                self.assertTrue(np.array_equal(a, b), '%s %s: vertices moved' % (body, piece))
            for a, b in zip(skinned(before), skinned(after)):
                self.assertLess(np.abs(a - b).max(), 1e-4, '%s %s: rest skin moved' % (body, piece))
            for name in before.joint_names():
                self.assertTrue(np.allclose(before.at(name), after.at(name), atol=1e-6), name)
            n = len(before.skin['joints'])
            self.assertTrue(np.array_equal(before.read(before.skin['inverseBindMatrices']),
                                           after.read(after.skin['inverseBindMatrices'])[:n]))

    def test_weights_sum_to_one_on_four_bones_at_most(self):
        for body, piece in every():
            _, after = self.pair(body, piece)
            for w in after.weights:
                self.assertTrue(np.allclose(w.sum(axis=1), 1.0, atol=1e-5), '%s %s' % (body, piece))
                self.assertLessEqual((w > 0).sum(axis=1).max(), 4)
                self.assertGreaterEqual(w.min(), 0.0)

    def test_past_256_joints_the_joints_are_16_bit(self):
        # the skirted tunic had 230 joints; with its sleeves' it has more than 256
        for body in ('mujer',):
            before, after = self.pair(body, SKIRTED)
            self.assertLessEqual(len(before.skin['joints']), 256)
            self.assertGreater(len(after.skin['joints']), 256)
            for p in after.prims:
                self.assertEqual(after.doc['accessors'][p['attributes']['JOINTS_0']]['componentType'], 5123)
            # and a strand's joint past 256 carries cloth, read back as written
            far = [after.joint(S.chain_name(s, k, 1, way)) for s in K.SIDES for k in (1, 2, 3) for way in ('', 'Front')]
            self.assertTrue(any(j >= 256 for j in far))
            self.assertGreater(sum(w[:, [j for j in far if j >= 256]].sum() for w in after.weights), 1.0)

    def test_strands_hang_from_the_forearm_out_of_the_tube(self):
        for body, piece in every():
            _, pc = self.pair(body, piece)
            for side in K.SIDES:
                elbow, axis, fl = self.arm(pc, side)
                for way, sign in S.WAYS:
                    for k in range(1, S.SPEC['chains'] + 1):
                        names = [S.chain_name(side, k, n, way) for n in range(1, S.SPEC['bones'] + 1)]
                        names.append(names[-1] + '_end')
                        parents = ['J_Bip_%s_LowerArm' % side] + names[:-1]
                        for nm, par in zip(names, parents):
                            self.assertNotEqual(pc.node(nm), -1, nm)
                            self.assertEqual(pc.doc['nodes'][pc.parent[pc.node(nm)]]['name'], par, nm)
                        pts = np.array([pc.at(n) for n in names])
                        o = pts - elbow; along = o @ axis; across = o - along[:, None] * axis
                        # a straight strand across the forearm: one place along it, going further out
                        self.assertLess(np.ptp(along), 1e-5, names[0])
                        r = np.linalg.norm(across, axis=1)
                        self.assertAlmostEqual(r[0], S.SPEC['inner'] * fl, delta=1e-5)
                        self.assertTrue((np.diff(r) > 0).all(), names[0])
                        # the bag behind the forearm at rest (VRoid's sleeves, harvested in the T pose), the
                        # cuff's other half in front of it
                        d = across[-1] / r[-1]
                        self.assertGreater(-sign * d[2], 0.8, '%s %s: %s' % (piece, names[0], d))

    def test_the_bag_leaves_the_arm_and_the_tube_stays(self):
        for body, piece in every():
            before, pc = self.pair(body, piece)
            for side in K.SIDES:
                elbow, axis, fl = self.arm(pc, side)
                src = S.source(pc, side)
                strands = [pc.joint(S.chain_name(side, k, n, way)) for way, _ in S.WAYS
                           for k in range(1, S.SPEC['chains'] + 1) for n in range(1, S.SPEC['bones'] + 1)]
                moved = 0.0
                for pos, w, w0 in zip(pc.pos, pc.weights, before.weights):
                    o = pos - elbow; o = o - (o @ axis)[:, None] * axis; r = np.linalg.norm(o, axis=1)
                    held = w0[:, src].sum(axis=1)
                    # out of the tube: nothing on the forearm, the hand or the fingers, all on the strands
                    out = (r > S.SPEC['outer'] * fl) & (held > 0.99)
                    self.assertLess(w[np.ix_(out, src)].max(initial=0), 1e-6, '%s %s %s' % (body, piece, side))
                    # inside it (whichever way): as it was, nothing on the strands
                    # (this arm's: the other arm's tube lies on nearly the same line at rest)
                    tube = (r < S.SPEC["inner"] * fl) & (held > 0)
                    self.assertLess(w[np.ix_(tube, strands)].max(initial=0), 1e-6)
                    self.assertLess(np.abs(w[tube, :w0.shape[1]] - w0[tube]).max(initial=0), 1e-6, "%s %s %s: the tube as it was" % (body, piece, side))
                    moved += w[:, strands].sum()
                self.assertGreater(moved, 10.0, '%s %s %s: the strands carry the bag' % (body, piece, side))

    def test_the_skirt_chains_stay_as_skirt_rig_left_them(self):
        before, pc = self.pair('mujer', SKIRTED)
        knees = [pc.joint(K.chain_name(s, k)) for s in K.SIDES for k in (1, 2)]
        self.assertNotIn(-1, knees)
        for w, w0 in zip(pc.weights, before.weights):
            self.assertTrue(np.allclose(w[:, knees], w0[:, knees], atol=1e-6))

    def test_the_card_gets_the_strands_springs(self):
        for body, piece in every():
            with open(os.path.join(self.before, body, piece + '.json')) as f: old = json.load(f)
            with open(os.path.join(self.tmp, body, piece + '.json')) as f: new = json.load(f)
            self.assertEqual(new['springs'][:len(old['springs'])], old['springs'])
            added = new['springs'][len(old['springs']):]
            want = sorted(S.chain_name(s, k, 1, way) for s in K.SIDES for k in range(1, S.SPEC['chains'] + 1)
                          for way, _ in S.WAYS)
            self.assertEqual(sorted(s['root'] for s in added), want)
            for s in added:
                # it falls from the forearm: gravity well over its stiffness
                self.assertGreater(s['gravity'], 5 * s['stiffness'])
            self.assertEqual({k: v for k, v in new.items() if k != 'springs'}, {k: v for k, v in old.items() if k != 'springs'})

    def test_a_second_run_and_the_other_pieces_change_nothing(self):
        files = {}
        for body, pieces in WIDE.items():
            for piece in pieces + ([OTHER] if body == 'hombre' else []):
                for e in ('.glb', '.json'):
                    files[(body, piece, e)] = data(os.path.join(self.tmp, body, piece + e))
        S.main(self.tmp, list(WIDE))
        for (body, piece, e), was in files.items():
            self.assertEqual(data(os.path.join(self.tmp, body, piece + e)), was, (body, piece, e))
            if piece == OTHER:
                self.assertEqual(data(os.path.join(PACK, body, piece + e)), was, 'untouched')

    def test_a_sleeve_without_a_bag_is_refused(self):
        with tempfile.TemporaryDirectory() as t:
            for e in ('.glb', '.json'): shutil.copyfile(os.path.join(PACK, 'hombre', OTHER + e), os.path.join(t, OTHER + e))
            # a tube a forearm's width round the arm: with the bag set further out than it, no bag
            spec = dict(S.SPEC, inner=1.5, outer=3.0)
            with self.assertRaises(ValueError):
                S.rig(os.path.join(t, OTHER + '.glb'), os.path.join(t, OTHER + '.json'), spec)
            self.assertEqual(data(os.path.join(t, OTHER + '.glb')), data(os.path.join(PACK, 'hombre', OTHER + '.glb')))


if __name__ == '__main__':
    unittest.main()
