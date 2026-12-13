"""The full 3D beard and the jade pendant build_ornaments.py makes, read from their .glb in the library (no
Blender): the beard is clumps with volume whose tips end at uneven lengths and never go into the face;
the pendant is a stone with a thickness, a hole and rounded edges, small, hanging from its cord.

ORNAMENT_LIB=<lib dir> tests another library than art_bases/generador/lib (a copy being built)."""
import json, os, struct, unittest
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'art_bases', 'generador'))
LIB = os.environ.get('ORNAMENT_LIB') or os.path.join(ART, 'lib')
BODY_FILES = {'hombre': 'hombredesnudo', 'mujer': 'mujerdesnuda', 'nino': 'ninodesnudo', 'nina': 'ninadesnuda'}
# glTF: y up; VRoid bodies face +z
UP, FRONT = 1, 2
TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def read_glb(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    doc = json.loads(b[20:20 + n])
    start = 20 + n
    return doc, b[start + 8:start + 8 + struct.unpack('<I', b[start:start + 4])[0]]


def accessor(doc, binary, i):
    a = doc['accessors'][i]
    bv = doc['bufferViews'][a['bufferView']]
    dt = np.dtype(TYPES[a['componentType']]); w = WIDTH[a['type']]
    off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride', dt.itemsize * w)
    raw = np.frombuffer(binary, np.uint8, count=stride * (a['count'] - 1) + dt.itemsize * w, offset=off)
    rows = np.lib.stride_tricks.as_strided(raw, (a['count'], dt.itemsize * w), (stride, 1))
    return np.ascontiguousarray(rows).view(dt).reshape(a['count'], w).squeeze()


def primitives(path):
    """Every triangle primitive of a .glb, in its rest pose: (positions, triangles, material name)."""
    doc, binary = read_glb(path)
    out = []
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            if p.get('mode', 4) != 4: continue
            pos = accessor(doc, binary, p['attributes']['POSITION']).astype(np.float64)
            tri = accessor(doc, binary, p['indices']).astype(np.int64).reshape(-1, 3)
            mat = doc['materials'][p['material']]['name'] if 'material' in p else ''
            out.append((pos, tri, mat))
    return out


def merged(pos, tri):
    """The vertices welded by position (a seam of the texture splits one point into several)."""
    keys = np.round(pos / 1e-5).astype(np.int64)
    _, first, inv = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    return pos[first], inv.reshape(-1)[tri]


def components(pos, tri):
    """The separate pieces of a mesh (each lock of a beard): lists of welded vertex indices, and the
    triangles of each."""
    pos, tri = merged(pos, tri)
    parent = np.arange(len(pos))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]; i = parent[i]
        return i
    for a, b, c in tri:
        for x, y in ((a, b), (b, c)):
            rx, ry = find(x), find(y)
            if rx != ry: parent[rx] = ry
    roots = np.array([find(i) for i in range(len(pos))])
    out = []
    for r in np.unique(roots):
        verts = np.nonzero(roots == r)[0]
        out.append((verts, tri[np.isin(tri[:, 0], verts)]))
    return pos, out


def front_of_skin(tris, points):
    """For each point (x, y), the z of the first skin a ray from the front meets there (nan if none):
    Moller-Trumbore against every triangle, the ray along -z."""
    v0, v1, v2 = tris[:, 0], tris[:, 1], tris[:, 2]
    e1, e2 = v1 - v0, v2 - v0
    d = np.array([0.0, 0.0, -1.0])
    h = np.cross(d, e2)
    det = np.einsum('ij,ij->i', e1, h)
    ok = np.abs(det) > 1e-12
    v0, e1, e2, h, det = v0[ok], e1[ok], e2[ok], h[ok], det[ok]
    out = np.full(len(points), np.nan)
    for k, p in enumerate(points):
        o = np.array([p[0], p[1], 2.0])
        s = o - v0
        u = np.einsum('ij,ij->i', s, h) / det
        q = np.cross(s, e1)
        v = (q @ d) / det
        t = np.einsum('ij,ij->i', e2, q) / det
        hit = (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
        if hit.any(): out[k] = 2.0 - t[hit].min()
    return out


def lib_piece(body, piece):
    return os.path.join(LIB, body, piece + '.glb')


class BushyBeard(unittest.TestCase):
    """a__beard_bushy on the man: the full beard of the old."""

    @classmethod
    def setUpClass(cls):
        prims = primitives(lib_piece('hombre', 'a__beard_bushy'))
        cls.pos = np.concatenate([p[0] for p in prims])
        base = np.cumsum([0] + [len(p[0]) for p in prims])[:-1]
        cls.tri = np.concatenate([p[1] + o for p, o in zip(prims, base)])
        cls.wpos, cls.locks = components(cls.pos, cls.tri)

    def test_it_is_many_locks(self):
        self.assertGreaterEqual(len(self.locks), 20)

    def test_triangles_stay_modest(self):
        self.assertLessEqual(len(self.tri), 2500)

    def test_each_lock_is_a_closed_tube_but_at_its_root(self):
        """A ribbon has edges all along its sides; a lock with volume is shut round, open only at the
        root, where it grows out of the face."""
        for verts, tri in self.locks:
            edges = {}
            for a, b, c in tri:
                for x, y in ((a, b), (b, c), (c, a)):
                    k = (min(x, y), max(x, y)); edges[k] = edges.get(k, 0) + 1
            open_ = {v for k, n in edges.items() if n == 1 for v in k}
            # the root ring is the one farthest along the lock from its tip
            p = self.wpos[verts]
            tip = p[np.argmin(p[:, UP])]
            far = np.linalg.norm(p - tip, axis=1).max()
            for v in open_:
                self.assertGreater(np.linalg.norm(self.wpos[v] - tip), far * 0.75,
                                   'an open edge away from the root of a lock')

    def test_each_lock_has_depth(self):
        """Half way down a lock, its section is at least 3 mm deep (front to back)."""
        for verts, _ in self.locks:
            p = self.wpos[verts]
            lo, hi = p[:, UP].min(), p[:, UP].max()
            mid = p[np.abs(p[:, UP] - (lo + hi) / 2) < (hi - lo) * 0.15]
            if len(mid) < 3: continue
            self.assertGreaterEqual(np.ptp(mid[:, FRONT]), 0.003)

    def test_tips_are_points(self):
        """Near its lowest point (2 mm up), a lock is under 3 mm wide."""
        for verts, _ in self.locks:
            p = self.wpos[verts]
            low = p[p[:, UP] < p[:, UP].min() + 0.002]
            self.assertLess(np.ptp(low[:, 0]), 0.003)

    def test_tips_do_not_end_in_a_row(self):
        """The tips of the locks that hang under the chin, taken from side to side: past the beard's
        rounded outline (a parabola through them) they still stray at least 3 mm on average, and no
        three side by side end within 2 mm of the same height."""
        tips = []
        for verts, _ in self.locks:
            p = self.wpos[verts]
            if np.ptp(p[:, UP]) > 0.03: tips.append(p[np.argmin(p[:, UP])])
        tips = np.array(sorted(tips, key=lambda t: t[0]))
        self.assertGreaterEqual(len(tips), 10)
        fit = np.polyval(np.polyfit(tips[:, 0], tips[:, UP], 2), tips[:, 0])
        self.assertGreaterEqual(np.sqrt(np.mean((tips[:, UP] - fit) ** 2)), 0.003)
        for k in range(len(tips) - 2):
            self.assertGreater(np.ptp(tips[k:k + 3, UP]), 0.002, 'three tips side by side at one height')

    def test_no_part_goes_into_the_face(self):
        """Every vertex and every triangle's middle is in front of the skin a ray from the front meets
        (1.5 mm of leeway: the face is drawn flat between its vertices)."""
        body = primitives(os.path.join(ART, 'cuerpos', BODY_FILES['hombre'] + '.glb'))
        lo, hi = self.wpos.min(0) - 0.02, self.wpos.max(0) + 0.02
        tris = []
        for pos, tri, _ in body:
            t = pos[tri]
            near = ((t.max(1) > lo) & (t.min(1) < hi))[:, :2].all(1)
            tris.append(t[near])
        tris = np.concatenate(tris)
        pts = np.concatenate([self.pos, self.pos[self.tri].mean(1)])
        skin = front_of_skin(tris, pts)
        hit = ~np.isnan(skin)
        # the rays work: they meet skin behind most of it (not behind the outer locks, which hang beside
        # the jaw past the face's outline, with nothing behind them but air)
        self.assertGreater(hit.mean(), 0.8)
        behind = skin[hit] - pts[hit][:, FRONT]
        self.assertLessEqual(behind.max(), 0.0015, '%d points under the skin' % (behind > 0.0015).sum())


class JadePendant(unittest.TestCase):
    """a__jade_pendant on every body the library has it for."""

    def bodies(self):
        out = [b for b in BODY_FILES if os.path.exists(lib_piece(b, 'a__jade_pendant'))]
        self.assertIn('hombre', out)
        return out

    def parts(self, body):
        prims = primitives(lib_piece(body, 'a__jade_pendant'))
        jade = [(p, t) for p, t, m in prims if 'Jade' in m]
        cloth = [(p, t) for p, t, m in prims if 'Tassel' in m]
        self.assertTrue(jade and cloth)
        pos, comps = components(*jade[0])
        # the disc is the biggest piece of jade (the other is the bead under it)
        disc = pos[max(comps, key=lambda c: len(c[0]))[0]]
        cord = np.concatenate([p for p, _ in cloth])
        return disc, cord, sum(len(t) for _, t, _ in prims)

    def frame(self, disc):
        """The disc's centre, its face's normal and its extents along its own axes, biggest first."""
        c = disc.mean(0)
        _, s, vt = np.linalg.svd(disc - c, full_matrices=False)
        ext = np.ptp((disc - c) @ vt.T, axis=0)
        return c, vt[2], ext, (disc - c) @ vt.T

    def test_the_stone_is_thick_and_small(self):
        for body in self.bodies():
            disc, _, tris = self.parts(body)
            _, _, ext, _ = self.frame(disc)
            self.assertGreaterEqual(ext[2], 0.006, body)          # at least 6 mm thick
            self.assertTrue(0.03 <= ext[0] <= 0.07, (body, ext))   # 3 to 7 cm across
            self.assertLessEqual(tris, 800, body)

    def test_it_has_a_hole_and_rounded_edges(self):
        for body in self.bodies():
            disc, _, _ = self.parts(body)
            _, _, ext, local = self.frame(disc)
            r = np.hypot(local[:, 0], local[:, 1]); depth = np.abs(local[:, 2])
            self.assertGreater(r.min(), 0.25 * r.max(), body)
            # the outermost ring of the rim lies round the middle of the thickness, not at a flat face
            rim = depth[r > 0.99 * r.max()]
            self.assertLess(rim.max(), 0.3 * ext[2], body)
            hole = depth[r < 1.01 * r.min()]
            self.assertLess(hole.max(), 0.3 * ext[2], body)

    def test_it_leans_so_its_face_shows_from_above(self):
        for body in self.bodies():
            disc, _, _ = self.parts(body)
            _, n, _, _ = self.frame(disc)
            tilt = np.degrees(np.arcsin(abs(n[UP])))
            self.assertTrue(5 <= tilt <= 30, (body, tilt))
            self.assertGreater(abs(n[FRONT]), 0.85, body)  # it faces the front

    def test_it_hangs_from_its_cord_with_the_tassel_under_it(self):
        for body in self.bodies():
            disc, cord, _ = self.parts(body)
            gap = np.linalg.norm(cord[:, None, :] - disc[None, ::4, :], axis=2).min()
            self.assertLess(gap, 0.004, body)  # the cord touches the stone
            top, bottom = disc[:, UP].max(), disc[:, UP].min()
            self.assertGreater(cord[:, UP].max(), top + 0.02, body)     # it rises to the belt
            self.assertLess(cord[:, UP].min(), bottom - 0.04, body)     # the tassel hangs under it
            # the cord passes through the hole: some of it lies inside the ring's inner circle
            c, _, _, _ = self.frame(disc)
            local = cord - c
            _, _, vt = np.linalg.svd(disc - c, full_matrices=False)
            inplane = np.hypot(local @ vt[0], local @ vt[1])
            r_in = np.hypot((disc - c) @ vt[0], (disc - c) @ vt[1]).min()
            self.assertTrue((inplane < r_in).any(), body)


if __name__ == '__main__':
    unittest.main()
