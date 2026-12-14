"""belt_clear.py on a small garment made here: a flat cloth facing forward, a belt across it 2 mm behind it
(so the cloth shows through), a bow of the belt's material above it outside the band, a sleeve far in front
of the belt and a lining facing backwards under it."""
import os, sys, tempfile, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import belt_clear as B
from skirt_rig import Piece
from pack_library import read_glb, write_glb


def grid(x0, x1, y0, y1, z, n, v, facing=1.0):
    """A flat patch at depth z, n by n vertices, facing +z (or -z), its texture height v everywhere."""
    xs, ys = np.meshgrid(np.linspace(x0, x1, n), np.linspace(y0, y1, n))
    pos = np.stack([xs.ravel(), ys.ravel(), np.full(n * n, z)], 1).astype(np.float32)
    nor = np.tile([0.0, 0.0, facing], (n * n, 1)).astype(np.float32)
    uv = np.stack([np.zeros(n * n), np.full(n * n, v)], 1).astype(np.float32)
    tris = []
    for r in range(n - 1):
        for c in range(n - 1):
            a = r * n + c
            # the belt's winding is turned the wrong way on purpose for the facing that is +z: normals decide
            tris += [a, a + 1, a + n, a + 1, a + n + 1, a + n]
    return pos, nor, uv, np.array(tris, np.uint32)


def make(path, parts):
    """A glb of one bone and these parts: [(material name, (pos, nor, uv, tris))]."""
    doc = {'asset': {'version': '2.0'}, 'nodes': [{'name': 'J_Bip_C_Hips'}, {'name': 'piece', 'mesh': 0, 'skin': 0}],
           'skins': [{'joints': [0]}], 'meshes': [{'primitives': []}], 'materials': [], 'accessors': [],
           'bufferViews': [], 'buffers': []}
    out = bytearray()

    def add(arr, ct, typ, bounds=False):
        out.extend(b'\0' * (-len(out) % 4))
        data = np.ascontiguousarray(arr).tobytes()
        doc['bufferViews'].append({'buffer': 0, 'byteOffset': len(out), 'byteLength': len(data)})
        out.extend(data)
        a = {'bufferView': len(doc['bufferViews']) - 1, 'componentType': ct, 'count': len(arr), 'type': typ}
        if bounds: a['min'] = [float(v) for v in arr.min(0)]; a['max'] = [float(v) for v in arr.max(0)]
        doc['accessors'].append(a)
        return len(doc['accessors']) - 1

    doc['skins'][0]['inverseBindMatrices'] = add(np.eye(4, dtype=np.float32).reshape(1, 16), 5126, 'MAT4')
    for name, (pos, nor, uv, tris) in parts:
        doc['materials'].append({'name': name})
        n = len(pos)
        doc['meshes'][0]['primitives'].append({
            'material': len(doc['materials']) - 1,
            'attributes': {'POSITION': add(pos, 5126, 'VEC3', True), 'NORMAL': add(nor, 5126, 'VEC3'),
                           'TEXCOORD_0': add(uv, 5126, 'VEC2'),
                           'JOINTS_0': add(np.zeros((n, 4), np.uint8), 5121, 'VEC4'),
                           'WEIGHTS_0': add(np.tile([1.0, 0, 0, 0], (n, 1)).astype(np.float32), 5126, 'VEC4')},
            'indices': add(tris, 5125, 'SCALAR')})
    doc['buffers'] = [{'byteLength': len(out)}]
    write_glb(path, doc, bytes(out))


CLOTH, BELT, SLEEVE, LINING = 0, 1, 2, 3


class Cleared(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.glb = os.path.join(self.tmp, 'dress.glb')
        cloth = grid(-0.1, 0.1, -0.1, 0.1, 0.0, 21, 0.9)
        belt = grid(-0.05, 0.05, -0.02, 0.02, -0.002, 6, 0.5)
        bow = grid(-0.02, 0.02, 0.06, 0.08, -0.005, 3, 0.2)
        k = len(belt[0])
        belt = tuple(np.concatenate([x, y + (k if i == 3 else 0)]) for i, (x, y) in enumerate(zip(belt, bow)))
        sleeve = grid(-0.01, 0.01, -0.01, 0.01, 0.03, 3, 0.9)
        lining = grid(-0.03, 0.03, -0.01, 0.01, 0.001, 4, 0.9, facing=-1.0)
        make(self.glb, [('Tops_CLOTH_01', cloth), ('Tops_CLOTH_02', belt), ('Sleeve_CLOTH', sleeve), ('Lining_CLOTH', lining)])
        self.before = Piece(self.glb)

    def tearDown(self):
        for f in os.listdir(self.tmp): os.remove(os.path.join(self.tmp, f))
        os.rmdir(self.tmp)

    def under_belt(self, p, x=0.05, y=(-0.02, 0.02)):
        return (np.abs(p[:, 0]) <= x + 1e-6) & (p[:, 1] >= y[0] - 1e-6) & (p[:, 1] <= y[1] + 1e-6)

    def test_the_cloth_under_the_belt_goes_the_gap_behind_it_and_nothing_else_moves(self):
        moved, largest, left = B.clear(self.glb, '_CLOTH_02', (0.44, 0.53))
        after = Piece(self.glb)
        p0, p1 = self.before.pos[CLOTH], after.pos[CLOTH]
        under = self.under_belt(p0)
        self.assertEqual(moved, int(under.sum()))
        np.testing.assert_allclose(p1[under][:, 2], -0.002 - B.GAP, atol=1e-6)
        np.testing.assert_allclose(p1[under][:, :2], p0[under][:, :2], atol=1e-7)
        np.testing.assert_array_equal(p1[~under], p0[~under])
        self.assertAlmostEqual(largest, 0.002 + B.GAP, places=6)
        np.testing.assert_array_equal(after.pos[BELT], self.before.pos[BELT])

    def test_a_sleeve_far_in_front_and_a_lining_facing_back_are_left_alone(self):
        moved, largest, left = B.clear(self.glb, '_CLOTH_02', (0.44, 0.53))
        after = Piece(self.glb)
        np.testing.assert_array_equal(after.pos[SLEEVE], self.before.pos[SLEEVE])
        np.testing.assert_array_equal(after.pos[LINING], self.before.pos[LINING])
        self.assertEqual(left, len(self.before.pos[SLEEVE]))

    def test_the_bow_outside_the_band_is_no_belt_but_without_a_band_it_is(self):
        B.clear(self.glb, '_CLOTH_02', (0.44, 0.53))
        p = Piece(self.glb).pos[CLOTH]
        bow = self.under_belt(p, 0.02, (0.06, 0.08))
        np.testing.assert_array_equal(p[bow][:, 2], 0.0)
        B.clear(self.glb, '_CLOTH_02')
        p = Piece(self.glb).pos[CLOTH]
        np.testing.assert_allclose(p[bow][:, 2], -0.005 - B.GAP, atol=1e-6)

    def test_a_second_run_moves_nothing(self):
        B.clear(self.glb, '_CLOTH_02', (0.44, 0.53))
        once = open(self.glb, 'rb').read()
        self.assertEqual(B.clear(self.glb, '_CLOTH_02', (0.44, 0.53))[0], 0)
        self.assertEqual(open(self.glb, 'rb').read(), once)

    def test_bones_weights_normals_and_bounds(self):
        B.clear(self.glb, '_CLOTH_02', (0.44, 0.53))
        after = Piece(self.glb)
        self.assertEqual(after.joint_names(), self.before.joint_names())
        for w0, w1 in zip(self.before.weights, after.weights): np.testing.assert_allclose(w1, w0, atol=1e-7)
        doc, _ = read_glb(self.glb)
        for k, pr in enumerate(after.prims):
            n0 = self.before.read(self.before.prims[k]['attributes']['NORMAL'])
            np.testing.assert_array_equal(after.read(pr['attributes']['NORMAL']), n0)
            a = doc['accessors'][pr['attributes']['POSITION']]
            np.testing.assert_allclose(a['min'], after.pos[k].min(0), atol=1e-7)
            np.testing.assert_allclose(a['max'], after.pos[k].max(0), atol=1e-7)

    def test_a_cloth_already_behind_is_not_touched(self):
        B.clear(self.glb, '_CLOTH_02', (0.44, 0.53), gap=0.0)
        once = Piece(self.glb).pos[CLOTH]
        self.assertEqual(B.clear(self.glb, '_CLOTH_02', (0.44, 0.53), gap=0.0)[0], 0)
        np.testing.assert_allclose(once[self.under_belt(once)][:, 2], -0.002, atol=1e-6)

    def test_what_cannot_be_cleared_is_refused(self):
        with self.assertRaises(ValueError): B.clear(self.glb, 'NoSuchBelt', (0.44, 0.53))
        with self.assertRaises(ValueError): B.clear(self.glb, '_CLOTH', (0.44, 0.53))   # four parts match
        with self.assertRaises(ValueError): B.clear(self.glb, '_CLOTH_02', (0.6, 0.7))  # no belt there
        for bad in (['x.glb'], ['x.glb', 'm', '0.5'], ['x.glb', 'm', '0.6,0.4']):
            with self.assertRaises(SystemExit): B.main(bad)


if __name__ == '__main__':
    unittest.main()
