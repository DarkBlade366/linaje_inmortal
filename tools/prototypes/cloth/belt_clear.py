"""Keeps a garment's cloth behind its belt: python3 belt_clear.py <piece.glb> <belt material> [v0,v1] [--gap MM]

A belt VRoid makes as its own part of a garment (its own material, often sharing a texture with a bow) sits
on the cloth, and the harvest fits both to the body by the same few millimetres: where they meet, the
cloth came out a hair in front of the belt and showed through it in notches of the dress's colour (and,
with the belt dyed as a trim, a strip of another colour crossed by the dress's). A real belt cinches the
cloth under it: every vertex of the garment's other parts that lies under the belt (its projection falls
on one of the belt's triangles) and is not at least `gap` behind it is pulled back, along the belt's
normal there, to `gap` behind. The belt itself does not move, nor any vertex that is not under it.

- band: the belt's triangles are those of the belt material with all three corners' texture height (v)
  in [v0, v1]; the rest of the material (a neck bow sharing the texture) is not a belt. Without it, all.
- Only cloth facing the same way as the belt (normals within 70 degrees) is taken as under it: the back
  of a sleeve hanging by the waist, or the inside of the garment, is not.
- A vertex more than `most` in front of the belt is not under it (a fold, a sleeve): it is left alone and
  counted.

Runs on a harvested piece (candidatas/cosecha/<prefix>/<body>/ or lib/<body>/) before it is packed; the
pack thins the garment but keeps the gap. Running it again moves nothing. Vertices, nothing else: the
bones, the weights and the normals are kept.
"""
import os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from skirt_rig import Piece
from pack_library import read_glb, write_glb

GAP = 0.003      # cloth this far behind the belt at least
MOST = 0.02      # cloth further in front than this is not under the belt
FACING = 0.34    # cos 70 degrees: cloth turned further away is not under the belt
EDGE = 0.001     # a triangle's footprint, a millimetre wider all round (its neighbour's edge)
PASSES = 8       # pulls in a row at most
STILL = 5e-5     # a pull shorter than this (a twentieth of a millimetre) is no pull: a second run moves nothing


def materials(pc):
    return [pc.doc['materials'][p['material']].get('name', '') for p in pc.prims]


def belt_triangles(pc, k, band):
    """The belt's triangles (corner indices into its primitive), as said in the docstring."""
    tris = pc.read(pc.prims[k]['indices']).reshape(-1, 3)
    if band is None: return tris
    v = pc.read(pc.prims[k]['attributes']['TEXCOORD_0'])[:, 1]
    inside = (v >= band[0]) & (v <= band[1])
    return tris[inside[tris].all(axis=1)]


def pulls(cloth, cloth_n, a, b, c, n, gap=GAP, most=MOST):
    """For each cloth vertex: how far to pull it back along which belt normal (0 when it is not under the
    belt or already behind it), and whether it was too far in front to be under it."""
    need = np.zeros(len(cloth)); along = np.zeros((len(cloth), 3)); far = np.zeros(len(cloth), bool)
    e0, e1 = b - a, c - a
    d00, d01, d11 = (e0 * e0).sum(1), (e0 * e1).sum(1), (e1 * e1).sum(1)
    den = d00 * d11 - d01 * d01
    ok = den > 1e-14
    a, e0, e1, n, d00, d01, d11, den = a[ok], e0[ok], e1[ok], n[ok], d00[ok], d01[ok], d11[ok], den[ok]
    # the margin in barycentric terms: EDGE over the triangle's size
    size = np.sqrt(np.maximum(d00, d11))
    m = EDGE / np.maximum(size, 1e-6)
    for i, (p, pn) in enumerate(zip(cloth, cloth_n)):
        w = p - a
        h = (w * n).sum(1)
        q = w - h[:, None] * n
        d20, d21 = (q * e0).sum(1), (q * e1).sum(1)
        s = (d11 * d20 - d01 * d21) / den
        t = (d00 * d21 - d01 * d20) / den
        under = (s >= -m) & (t >= -m) & (s + t <= 1 + m) & ((n @ pn) > FACING)
        if not under.any(): continue
        hu = h[under]
        if hu.min() > most:
            far[i] = True; continue
        hu = np.where(hu > most, -np.inf, hu)
        j = int(np.argmax(hu))
        if hu[j] + gap > 0:
            need[i] = hu[j] + gap; along[i] = n[under][j]
    return need, along, far


def clear(glb, material, band=None, gap=GAP, most=MOST):
    """Pulls the cloth under the belt back, in place. Returns (vertices moved, largest pull, left alone)."""
    pc = Piece(glb)
    names = materials(pc)
    belts = [k for k, nm in enumerate(names) if material in nm]
    if len(belts) != 1: raise ValueError('%s: %d parts named like %r (%s)' % (glb, len(belts), material, names))
    k = belts[0]
    tris = belt_triangles(pc, k, band)
    if not len(tris): raise ValueError('%s: no belt triangles in the band %s' % (glb, band))
    bp = pc.pos[k]
    bn = pc.read(pc.prims[k]['attributes']['NORMAL'])
    a, b, c = bp[tris[:, 0]], bp[tris[:, 1]], bp[tris[:, 2]]
    fn = np.cross(b - a, c - a)
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    # faces point out the way their corners' normals do (VRoid's winding is not to be trusted)
    flip = (fn * bn[tris].sum(1)).sum(1) < 0
    fn[flip] *= -1
    moved, largest, left = 0, 0.0, 0
    extra = {}
    for o in range(len(pc.prims)):
        if o == k: continue
        p0 = pc.pos[o]; pn = pc.read(pc.prims[o]['attributes']['NORMAL'])
        p = p0.astype(np.float64)
        # a vertex under two triangles that meet at an angle, pulled behind one, may still be in front
        # of the other: again, until none is
        for _ in range(PASSES):
            need, along, far = pulls(p, pn, a, b, c, fn, gap, most)
            if not (need > STILL).any(): break
            p = p - need[:, None] * along
        left += int(far.sum())
        shift = np.linalg.norm(p - p0, axis=1)
        if not (shift > STILL).any(): continue
        moved += int((shift > STILL).sum()); largest = max(largest, float(shift.max()))
        pc.pos[o] = p
        extra[pc.prims[o]['attributes']['POSITION']] = (p.astype(np.float32), 5126, 'VEC3')
    if extra:
        pc.save(glb, extra)
        # Piece.save drops the bounds of what it rewrites: a position needs them (glTF)
        doc, bin_ = read_glb(glb)
        for acc in extra:
            pos = pc.pos[[o for o in range(len(pc.prims)) if pc.prims[o]['attributes']['POSITION'] == acc][0]]
            doc['accessors'][acc]['min'] = [float(v) for v in pos.min(0)]
            doc['accessors'][acc]['max'] = [float(v) for v in pos.max(0)]
        write_glb(glb, doc, bin_)
    return moved, largest, left


def main(argv):
    gap = GAP
    if '--gap' in argv:
        i = argv.index('--gap'); gap = float(argv[i + 1]) / 1000; argv = argv[:i] + argv[i + 2:]
    if len(argv) not in (2, 3): raise SystemExit(__doc__)
    band = tuple(float(x) for x in argv[2].split(',')) if len(argv) == 3 else None
    if band is not None and (len(band) != 2 or not 0 <= band[0] < band[1] <= 1):
        raise SystemExit('band: v0,v1 with 0 <= v0 < v1 <= 1')
    moved, largest, left = clear(argv[0], argv[1], band, gap)
    print('CLEARED %s: %d vertices pulled back, the most %.1f mm; %d too far in front, left alone'
          % (argv[0], moved, largest * 1000, left))


if __name__ == '__main__':
    main(sys.argv[1:])
