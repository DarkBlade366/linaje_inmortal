"""Fixes two hair parts that read flat from above, in the packed pieces: python3 hair_fix.py <pack dir> [body ...]

Runs in the pack chain after sleeve_rig.py (any place after pack_library.py does: hair is not in
cover_skin.py's work). It changes only the pieces named in FIXES, in place: no vertex moves, no bone or
weight changes. Running it again leaves a fixed piece alone.

- round: the long ponytail of "Media melena con mechones largos" (h567757) is a tube of two layers, a
  rhombus four vertices round, with a normal of its own on each face and a seam at each edge: lit, each
  face came out one flat shade, and from above (the game's camera) the ponytail read as a board. Its
  normals are set to point straight out of the chain it hangs on (the line through its bones), as a round
  tail's would: the light then turns round it like round hair. Each face keeps the side it faced (a normal
  is only turned within the half it pointed to), so no face goes dark.
- drop_disc: "Media melena con coleta larga" (h218980) wore a flat round lid on the crown, 13 cm across, its
  texture a whorl of rings: from above it was a flat disc on the head. Its triangles are dropped (its
  vertices stay, unused): under it the hair's cap and the strands that meet at the crown cover the head.
"""
import collections, json, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from skirt_rig import Piece

# round: the chain's bones ({k} 1, 2, ...): every face of the cloth it carries (its vertices on it, and the rest
#   of their pieces of mesh) is rounded.
# drop_disc: the disc is a piece of mesh (triangles joined by their vertices) lying flat (its height under
#   `flat` of its width), at least `wide` across (a share of the head's width) and within `top` of the
#   piece's top (a share of the head's width): the crown.
FIXES = {
    'h567757__hair': {'round': {'chain': 'J_Sec_Hair{k}_14'}},
    'h218980__hair': {'drop_disc': {'flat': 0.3, 'wide': 0.3, 'top': 0.3}},
}


def pieces(pc, prim):
    """The pieces of mesh of a primitive (lists of vertex indices joined by its triangles)."""
    pos = pc.pos[prim]
    tris = pc.read(pc.prims[prim]['indices']).reshape(-1, 3)
    par = np.arange(len(pos))

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]; a = par[a]
        return a
    for t in tris:
        for a, b in ((t[0], t[1]), (t[1], t[2])):
            ra, rb = find(a), find(b)
            if ra != rb: par[ra] = rb
    used = np.unique(tris)
    out = collections.defaultdict(list)
    for i in used: out[find(i)].append(i)
    return list(out.values()), tris


def head_width(pc):
    """How wide the hair is (its x span): the head's size, for a girl's like a woman's."""
    allpos = np.concatenate(pc.pos)
    return float(np.ptp(allpos[:, 0]))


def find_disc(pc, spec):
    """[(primitive, its vertices)] of the flat lid on the crown, or [] if there is none (dropped already)."""
    w = head_width(pc); top = max(p[:, 1].max() for p in pc.pos)
    found = []
    for k, pos in enumerate(pc.pos):
        if 'indices' not in pc.prims[k]: continue
        parts, _ = pieces(pc, k)
        for idx in parts:
            p = pos[idx]; ext = np.ptp(p, axis=0)
            across = min(ext[0], ext[2])
            if (across >= spec['wide'] * w and ext[1] <= spec['flat'] * across and top - p[:, 1].mean() <= spec['top'] * w):
                found.append((k, np.array(idx)))
    return found


def drop_disc(pc, spec, extra):
    found = find_disc(pc, spec)
    for k, idx in found:
        prim = pc.prims[k]
        tris = pc.read(prim['indices']).reshape(-1, 3)
        gone = np.zeros(len(pc.pos[k]), bool); gone[idx] = True
        keep = tris[~gone[tris].any(axis=1)]
        a = pc.doc['accessors'][prim['indices']]
        ct = a['componentType']
        extra[prim['indices']] = (keep.reshape(-1).astype({5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[ct]), ct, 'SCALAR')
    return bool(found)


def chain_points(pc, fmt):
    pts = []; k = 1
    while pc.node(fmt.format(k=k)) != -1:
        pts.append(pc.at(fmt.format(k=k))); k += 1
    if len(pts) < 2: raise ValueError('%s: no chain' % fmt)
    return np.array(pts)


def out_of_line(p, line):
    """For each point, the way straight out of the polyline (from its nearest point on it), unit length."""
    best = None; bd = None
    for a, b in zip(line[:-1], line[1:]):
        ab = b - a; t = np.clip(((p - a) @ ab) / (ab @ ab), 0.0, 1.0)
        q = a + t[:, None] * ab; d = p - q; dist = np.linalg.norm(d, axis=1)
        if best is None: best, bd = d, dist
        else:
            closer = dist < bd; best[closer] = d[closer]; bd = np.where(closer, dist, bd)
    # past either end, the way out across the line, not along it
    return best / np.maximum(bd, 1e-9)[:, None]


def round_normals(pc, spec, extra):
    """New normals for the cloth on the chain (see the module's doc); True if any changed."""
    line = chain_points(pc, spec['chain'])
    bones = []; k = 1
    while pc.joint(spec['chain'].format(k=k)) != -1:
        bones.append(pc.joint(spec['chain'].format(k=k))); k += 1
    changed = False
    for k, (pos, w) in enumerate(zip(pc.pos, pc.weights)):
        prim = pc.prims[k]
        if 'NORMAL' not in prim['attributes'] or 'indices' not in prim: continue
        on = w[:, bones].sum(axis=1) > 1e-4
        if not on.any(): continue
        # the whole of each piece of mesh the chain carries some of (the top of the tail, near the tie, is on
        # the head)
        parts, _ = pieces(pc, k)
        sel = np.zeros(len(pos), bool)
        for idx in parts:
            if on[idx].any(): sel[idx] = True
        n = pc.read(prim['attributes']['NORMAL']).astype(float)
        out = out_of_line(pos[sel], line)
        # each face keeps the side it faced
        side = np.sign(np.sum(out * n[sel], axis=1)); side[side == 0] = 1.0
        new = n.copy(); new[sel] = out * side[:, None]
        if not np.allclose(new, n, atol=1e-5):
            extra[prim['attributes']['NORMAL']] = (new.astype(np.float32), 5126, 'VEC3'); changed = True
    return changed


def fix(glb, spec):
    """Fixes one packed piece in place; False if there was nothing (left) to fix."""
    pc = Piece(glb)
    extra = {}
    done = False
    if 'round' in spec: done |= round_normals(pc, spec['round'], extra)
    if 'drop_disc' in spec: done |= drop_disc(pc, spec['drop_disc'], extra)
    if done: pc.save(glb, extra)
    return done


def main(pack, bodies):
    for body in bodies:
        for piece, spec in FIXES.items():
            glb = os.path.join(pack, body, piece + '.glb')
            if not os.path.exists(glb): continue
            print('FIXED' if fix(glb, spec) else 'ALREADY', body, piece)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:] or ['hombre', 'mujer', 'nino', 'nina'])
