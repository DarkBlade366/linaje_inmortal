"""skirt_rig.py on copies of the packed skirts as they were before it ran (art_bases/generador/sin_rig, read only): what it changes in their
bones and weights, and what it must leave alone (the rest pose, the other pieces, a second run)."""
import json, math, os, shutil, sys, tempfile, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import skirt_rig as S

ART = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'art_bases', 'generador'))
# the pieces as packed before skirt_rig.py, sleeve_rig.py and hair_fix.py: the real pack has them rigged
# already, so these tests (and test_sleeve_rig, test_hair_fix) rig copies of this fixed set (sin_rig/LEEME.txt)
PACK = os.environ.get('RIG_SOURCE') or os.path.join(ART, 'sin_rig')
REAL_PACK = os.path.join(ART, 'paquete_nuevo')
BLOUSE, LONG, TUNIC = 'h820373__F00_002_01_Tops_01', 'h815870__N00_001_03_Bottoms_01', 'h351327__F00_008_01_Tops_01'
# a skirt the rig does not touch
OTHER = 'h139493__F00_002_01_Onepice_01'
BODIES = ('mujer', 'nina')


def data(path):
    with open(path, 'rb') as f: return f.read()


def skinned(pc):
    """Every vertex skinned with the piece's binds and its bones at rest (should be where it is)."""
    binds = pc.read(pc.skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
    mats = np.array([pc.world(i) @ binds[k] for k, i in enumerate(pc.skin['joints'])])
    out = []
    for pos, w in zip(pc.pos, pc.weights):
        h = np.hstack([pos, np.ones((len(pos), 1))])
        used = np.nonzero(w.any(axis=0))[0]
        acc = np.zeros((len(pos), 4))
        for j in used: acc += w[:, j:j + 1] * (h @ mats[j].T)
        out.append(acc[:, :3])
    return out


class Rigged(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        for body in BODIES:
            os.makedirs(os.path.join(cls.tmp, body))
            for p in (BLOUSE, LONG, TUNIC, OTHER):
                for e in ('.glb', '.json'):
                    shutil.copyfile(os.path.join(PACK, body, p + e), os.path.join(cls.tmp, body, p + e))
        S.main(cls.tmp, list(BODIES))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp)

    def pair(self, body, piece):
        return S.Piece(os.path.join(PACK, body, piece + '.glb')), S.Piece(os.path.join(self.tmp, body, piece + '.glb'))

    def test_the_rest_pose_is_the_same(self):
        for body in BODIES:
            for piece in (BLOUSE, LONG, TUNIC):
                before, after = self.pair(body, piece)
                for a, b in zip(before.pos, after.pos):
                    self.assertTrue(np.array_equal(a, b), '%s %s: vertices moved' % (body, piece))
                # skinned at rest by the new bones and weights, every vertex where it was
                for a, b in zip(skinned(before), skinned(after)):
                    self.assertLess(np.abs(a - b).max(), 1e-4, '%s %s: rest skin moved' % (body, piece))
                # the old bones where they were, their binds as they came
                for name in before.joint_names():
                    self.assertTrue(np.allclose(before.at(name), after.at(name), atol=1e-6), name)
                n = len(before.skin['joints'])
                self.assertTrue(np.array_equal(before.read(before.skin['inverseBindMatrices']),
                                               after.read(after.skin['inverseBindMatrices'])[:n]))

    def test_weights_sum_to_one_on_four_bones_at_most(self):
        for body in BODIES:
            for piece in (BLOUSE, LONG, TUNIC):
                _, after = self.pair(body, piece)
                for w in after.weights:
                    self.assertTrue(np.allclose(w.sum(axis=1), 1.0, atol=1e-5), '%s %s' % (body, piece))
                    self.assertLessEqual((w > 0).sum(axis=1).max(), 4)
                    self.assertGreaterEqual(w.min(), 0.0)

    def test_a_chain_per_knee_straight_down_under_the_thigh(self):
        for body in BODIES:
            for piece in (BLOUSE, LONG, TUNIC):
                _, pc = self.pair(body, piece)
                for side in S.SIDES:
                    one, two, end = (S.chain_name(side, 1), S.chain_name(side, 2), S.chain_name(side, 2) + '_end')
                    self.assertEqual(pc.doc['nodes'][pc.parent[pc.node(one)]]['name'], 'J_Bip_%s_UpperLeg' % side)
                    self.assertEqual(pc.doc['nodes'][pc.parent[pc.node(two)]]['name'], one)
                    self.assertEqual(pc.doc['nodes'][pc.parent[pc.node(end)]]['name'], two)
                    a, b, c = pc.at(one), pc.at(two), pc.at(end)
                    # straight down: the same x and z, going lower
                    self.assertTrue(np.allclose(a[[0, 2]], b[[0, 2]], atol=1e-6) and np.allclose(a[[0, 2]], c[[0, 2]], atol=1e-6))
                    self.assertGreater(a[1], b[1]); self.assertGreater(b[1], c[1])
                    # on its own side, near the knee, and down to the hem
                    self.assertGreater(a[0] * S.SIDES[side], 0)
                    knee = pc.at('J_Bip_%s_LowerLeg' % side)
                    self.assertLess(abs(a[1] - knee[1]), 0.1)
                    hem = min(p[:, 1].min() for p in pc.pos)
                    self.assertAlmostEqual(c[1], hem, delta=0.05)
                    # and it carries the skirt
                    self.assertGreater(sum(w[:, pc.joint(one)].sum() + w[:, pc.joint(two)].sum() for w in pc.weights), 1.0)

    def test_the_skirt_below_the_knee_leaves_the_thigh_and_the_shin(self):
        for body in BODIES:
            _, pc = self.pair(body, TUNIC)
            for side in S.SIDES:
                knee = pc.at('J_Bip_%s_LowerLeg' % side); thigh = pc.at('J_Bip_%s_UpperLeg' % side)[1] - knee[1]
                spec = S.RIGS[TUNIC]['knee']
                legs = [pc.joint(b.format(s=side)) for b in spec['source']]
                for pos, w in zip(pc.pos, pc.weights):
                    low = pos[:, 1] < knee[1] - spec['bottom'] * thigh
                    # the tunic's whole skirt below the band: nothing left on the legs nor on the old flaps
                    self.assertLess(w[np.ix_(low, [j for j in legs if j != -1])].max(initial=0), 1e-6)
                    high = pos[:, 1] > knee[1] + spec['top'] * thigh
                    chain = [pc.joint(S.chain_name(side, k)) for k in (1, 2)]
                    self.assertLess(w[np.ix_(high, chain)].max(initial=0), 1e-6, 'above the knee nothing on the chain')

    def test_the_middle_of_the_front_takes_both_sides(self):
        for body in BODIES:
            for piece in (BLOUSE, LONG):
                before, pc = self.pair(body, piece)
                spec = S.RIGS[piece]['centre']
                for pos, w, w0 in zip(pc.pos, pc.weights, before.weights):
                    ang = np.degrees(np.arctan2(pos[:, 0], pos[:, 2]))
                    for lb, rb in spec['pairs']:
                        l, r = pc.joint(lb), pc.joint(rb)
                        both = w[:, l] + w[:, r]
                        mid = (np.abs(ang) < 3) & (pos[:, 2] > 0) & (both > 0.05)
                        # half and half at the middle
                        if mid.any(): self.assertLess(np.abs(w[mid, l] - w[mid, r]).max() / both[mid].min(), 0.25, lb)
                        # some way out, both sides still, the near side more
                        near = (ang > 8) & (ang < 25) & (pos[:, 2] > 0) & (both > 0.05)
                        if near.any():
                            self.assertTrue((w[near, r] > 0).all() and (w[near, l] > w[near, r]).all(), lb)
                    # beyond the angle the sides share the pair as they did (the other steps scale both alike)
                    l, r = pc.joint(spec['pairs'][0][0]), pc.joint(spec['pairs'][0][1])
                    far = (np.abs(ang) > spec['angle'] + 1) & (w[:, l] + w[:, r] > 0.01) & (w0[:, l] + w0[:, r] > 0.01)
                    self.assertTrue(far.any())
                    self.assertTrue(np.allclose(w[far, r] / (w[far, l] + w[far, r]), w0[far, r] / (w0[far, l] + w0[far, r]), atol=1e-4))

    def test_the_front_follows_the_thighs_by_its_share(self):
        for body in BODIES:
            _, pc = self.pair(body, LONG)
            spec = S.RIGS[LONG]['lap']
            hip = pc.at('J_Bip_L_UpperLeg'); knee = pc.at('J_Bip_L_LowerLeg'); thigh = hip[1] - knee[1]
            fam = [pc.joint(b.format(s=s)) for s in S.SIDES for b in spec['source']]
            chain = [pc.joint(S.chain_name(s, k)) for s in S.SIDES for k in (1, 2)]
            trunk = [pc.joint(b) for b in S.TRUNK if pc.joint(b) != -1]
            for pos, w in zip(pc.pos, pc.weights):
                # between the share's full depth and the knee's band, in front
                sel = (pos[:, 1] < hip[1] - spec['to'] * thigh) & (pos[:, 1] > knee[1] + 0.2 * thigh) & (pos[:, 2] > knee[2] + 0.02)
                legs = w[:, fam + chain].sum(axis=1); body_ = w[:, trunk].sum(axis=1)
                ok = sel & (legs + body_ > 0.5)
                self.assertTrue(ok.any())
                share = legs[ok] / (legs[ok] + body_[ok])
                self.assertTrue(np.allclose(share, spec['share'], atol=0.02), share)

    def test_the_card_gets_the_chains_springs(self):
        for body in BODIES:
            for piece in (BLOUSE, LONG, TUNIC):
                with open(os.path.join(PACK, body, piece + '.json')) as f: old = json.load(f)
                with open(os.path.join(self.tmp, body, piece + '.json')) as f: new = json.load(f)
                self.assertEqual(new['springs'][:len(old['springs'])], old['springs'])
                added = new['springs'][len(old['springs']):]
                self.assertEqual(sorted(s['root'] for s in added), ['J_Sec_L_KneeSkirt1', 'J_Sec_R_KneeSkirt1'])
                for s in added:
                    # it falls from the knee: gravity well over its stiffness
                    self.assertGreater(s['gravity'], 5 * s['stiffness'])
                # the rest of the card as it was
                self.assertEqual({k: v for k, v in new.items() if k != 'springs'}, {k: v for k, v in old.items() if k != 'springs'})

    def test_a_second_run_and_the_other_pieces_change_nothing(self):
        files = {}
        for body in BODIES:
            for piece in (BLOUSE, LONG, TUNIC, OTHER):
                for e in ('.glb', '.json'):
                    files[(body, piece, e)] = data(os.path.join(self.tmp, body, piece + e))
        S.main(self.tmp, list(BODIES))
        for (body, piece, e), was in files.items():
            self.assertEqual(data(os.path.join(self.tmp, body, piece + e)), was, (body, piece, e))
            if piece == OTHER:
                self.assertEqual(data(os.path.join(PACK, body, piece + e)), was, 'untouched')

    def test_a_piece_without_a_bone_it_names_is_refused(self):
        with tempfile.TemporaryDirectory() as t:
            for e in ('.glb', '.json'): shutil.copyfile(os.path.join(PACK, 'mujer', OTHER + e), os.path.join(t, OTHER + e))
            spec = {'knee': dict(S.RIGS[LONG]['knee'], source=['No_Such_{s}_Bone'])}
            with self.assertRaises(ValueError):
                S.rig(os.path.join(t, OTHER + '.glb'), os.path.join(t, OTHER + '.json'), spec)
            # and left as it was
            self.assertEqual(data(os.path.join(t, OTHER + '.glb')), data(os.path.join(PACK, 'mujer', OTHER + '.glb')))


@unittest.skipUnless(os.path.isdir(REAL_PACK), 'needs art_bases/generador/paquete_nuevo')
class RealPack(unittest.TestCase):
    """The pack the game reads went through the chain: its skirts and wide sleeves carry their new chains."""

    def roots(self, body, piece):
        card = json.load(open(os.path.join(REAL_PACK, body, piece + '.json')))
        return {s['root'] for s in card.get('springs', [])}

    def test_the_skirts_are_rigged(self):
        for body in BODIES:
            for piece in (BLOUSE, LONG, TUNIC):
                self.assertTrue({'J_Sec_L_KneeSkirt1', 'J_Sec_R_KneeSkirt1'} <= self.roots(body, piece), (body, piece))

    def test_the_wide_sleeves_are_rigged(self):
        import sleeve_rig
        for body in ('hombre', 'mujer', 'nino', 'nina'):
            for piece in sleeve_rig.SLEEVES:
                if not os.path.exists(os.path.join(REAL_PACK, body, piece + '.json')): continue
                self.assertTrue(any('SleeveBag' in r for r in self.roots(body, piece)), (body, piece))


if __name__ == '__main__':
    unittest.main()
