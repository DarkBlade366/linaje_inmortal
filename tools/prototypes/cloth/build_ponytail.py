"""build_ponytail.py: the cultivation high ponytail, made by code for one base body, in the shape of the
hairstyles build_ornaments.py makes (a__hair_ponytail, kind hair, bound to the head with its own swinging
chains).

Usage: blender --background --python build_ponytail.py -- <body.glb> <out dir>
       (then dye_zones.py on the piece, as for every hairstyle: blender ... dye_zones.py -- <out>/dye <piece.glb>)

The hairstyle the xianxia dramas made the heroes' own (revision/coleta-de-cultivo.md): all the hair drawn up
tight to a tie high on the crown, a long round tail from there to the waist, two long locks left loose in
front of the ears down to the chest, and a small gold cuff with a pin across round the tie. It is:

- the scalp: one smooth sheet from the hairline to the tie, laid a few millimetres over the skin of the
  body's own head. Its hairline is the line build_ornaments.Hairline finds on the library's scalp cap of
  the body (raised over the ears), smoothed round the head, so it is a clean curve and not the cap's jagged
  edge; the sheet is as thin as a hair at the hairline (no brim) and grooved in strands that run to the
  tie, with a parting down the middle of the forehead;
- the tail: a ring of eight locks round two inner ones (round seen from any side, not a flat board),
  swelling under the tie and thinning to the end, gently twisted, each lock pointed and ending at its own
  length, the ends parting in three tips. It rises from the tie, arcs over the back of the head and falls
  clear of it and of a robe's thickness over the back;
- the two front locks: each a main lock and a thinner one behind it, from the temple down in front of the
  ear, over the cheek and onto the chest, kept off the skin (and a robe's thickness off the chest);
- the cuff: a gold band with two rims round the tail's foot and a pin across it (gold: dye_zones.py keeps
  the colour of a *_METAL material).

Every hair part carries build_ornaments' strand texture tinted in one colour, so dye_zones.py reads it as
one hair dyed in the character's colour (grey and white too). The tail swings on a chain of five bones from
behind the head, each front lock on three from the jaw; the vertices are blended between neighbouring bones
along their chain, so the tail bends smoothly. The card says 'source': 'build_ornaments.py' (and 'builder':
'build_ponytail.py'): the piece is made with its tools and exported as it exports, and
pack_library.ratio_for() keeps every triangle of a piece from that source (thinned to 30 % like a harvested
hairstyle, a built one lost its shape).

The measures and tools come from build_ornaments.py, imported with an ONLY that matches no piece, so it
builds its own pieces in memory and exports none of them.
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault('HAIR_LIB', os.path.normpath(os.path.join(HERE, '..', '..', '..', 'art_bases', 'generador', 'lib')))
_argv = sys.argv
_args = _argv[_argv.index('--') + 1:]
BODY, OUT = _args[0], _args[1]
sys.argv = _argv[:_argv.index('--') + 1] + [BODY, OUT, '-no-piece-']
import build_ornaments as B  # noqa: E402  (its measures need the body loaded by its import)
sys.argv = _argv

C, RX, RY, RZ, SKULL = B.C, B.RX, B.RY, B.RZ, B.SKULL
BODY_NAME = B.HAIR_BODY
SEX = 'm' if BODY_NAME in ('hombre', 'nino') else 'f'
NAME = 'hair_ponytail'
CAP = {'m': 'o10__hair', 'f': 'u_mujer__hair'}[SEX]

# ---- the shape, in shares of the head (RX across, RY front to back, RZ up) unless said
TIE_PITCH = 60.0       # the tie's foot, seen from the skull's middle straight back: high, just behind the top
TIE_TILT = 12.0        # the cuff leans back from the head's own outward line there, the tail's first way
CUFF_R = 0.15          # the cuff's radius (of RX): 1.6 cm on the man
CUFF_LEN = 0.20        # its length (of RX)
SHELL_COLS = 54        # columns of the scalp round the head: grooved every third, 18 strands
SHELL_ROWS = 12
SHELL_THICK = 0.0055   # how far the scalp stands over the skin once past the hairline (m, scaled by the head)
GROOVE = 0.0012        # how deep its strands are grooved (m, scaled)
NAPE_PITCH = -64.0     # the hairline at the nape, seen from the skull's middle
PARTING_W = 9.0        # the parting's half width over the forehead (degrees of yaw)
PARTING_DEPTH = 0.0018
TAIL_RISE = 0.42       # how far the tail's arc reaches on from the cuff and up over its fall (of RZ)
TAIL_END = {'m': 0.20, 'f': 0.10}[SEX]   # the tail's end: this share of the way from the hips up to the neck
TAIL_R = 0.30          # its widest radius, under the tie (of RX)
OUTER, INNER = 8, 2    # locks in the ring and inside it
TAIL_RINGS = 15
TAIL_TWIST = 0.7       # radians the locks turn round the tail from the tie to the end
FRONT_YAW = 7.0        # the front locks' roots: by the parting, over the hairline
CORNER_YAW = 36.0      # they come down over the corner of the forehead, a little under the hairline
TEMPLE_YAW = 68.0      # where they leave the head: the temple, in front of the ear
FRONT_END = 0.80       # their end: this share of RZ under the neck's base (the chest)
FRONT_W = 0.34         # the main lock's width (of RX)
FRONT_RINGS = 11
CHAIN_TAIL, CHAIN_FRONT = 5, 3
K = RX / 0.1088        # the man's head is 10.9 cm half wide: millimetres above are scaled by it

HEX = (0, 60, 120, 180, 240, 300)  # a lock's section: side, front-out..., other side, back-in...


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def skin_r(d):
    """How far from the middle of the skull the skin is along d (the outermost skin there)."""
    hit = B.skin_tree.ray_cast(SKULL + d * RY * 2.2, -d, RY * 2.2)[0]
    return None if hit is None else (hit - SKULL).length


def skin_in(d):
    """How far from the middle of the skull the head's own skin is along d: the first skin a ray from the
    middle meets (not an ear standing out over it); skin_r where it meets none."""
    hit = B.skin_tree.ray_cast(SKULL, d, RY * 2.2)[0]
    return (hit - SKULL).length if hit is not None else skin_r(d)


def back_of(x, z):
    """The back of the body at a height: the y a ray from behind meets (None where nothing is)."""
    hit = B.skin_tree.ray_cast(Vector((x, C.y + 1.0, z)), Vector((0, -1, 0)))[0]
    return None if hit is None else hit.y


def push_out(p, margin):
    """p moved out of the skin until it is margin over it (along the nearest skin's normal)."""
    for _ in range(3):
        loc, nrm, _i, _d = B.skin_tree.find_nearest(p)
        if loc is None: return p
        h = (p - loc).dot(nrm)
        if h >= margin: return p
        p = p + nrm * (margin - h)
    return p


def robe_margin(z):
    """A robe's thickness over the skin from the neck's base down (none over the head and neck)."""
    return B.ROBE * max(0.0, min(1.0, (B.NECK_BASE - z) / (RZ * 0.25)))


# ---- the hairline: build_ornaments' line on the library's scalp cap, smoothed round the head
def smooth_ring(vals, sigma_steps):
    n = len(vals); k = int(3 * sigma_steps) + 1
    ws = [math.exp(-0.5 * (j / sigma_steps) ** 2) for j in range(-k, k + 1)]
    return [sum(w * vals[(i + j) % n] for w, j in zip(ws, range(-k, k + 1))) / sum(ws) for i in range(n)]


class SmoothHairline:
    """The lowest the scalp comes all round, every 3 degrees of yaw: the cap's edge and the line over
    the ears (build_ornaments.Hairline.low), down to NAPE_PITCH at the nape, smoothed (a Gaussian of 10 degrees), kept over the ears and
    smoothed again a little, so it is a clean curve."""

    def __init__(self, edge, tree):
        self.yaws = list(range(-180, 180, 3))
        # behind the ears the hair comes down to the nape (NAPE_PITCH), lower than Hairline.low keeps it
        # (the cap's edge there is under the lowest pitch hairline() looks at)
        low = [edge.low(y) + (NAPE_PITCH - edge.low(y)) * smoothstep(112.0, 178.0, abs(y))
               for y in self.yaws]
        # (ear_top is its lowest pitch, -40, where there is no ear: no floor there)
        ears = [B.ear_top(tree, y) + 4.5 if B.EAR_YAWS[0] <= abs(y) <= B.EAR_YAWS[1] else -90.0 for y in self.yaws]
        # over the ears a round arch: the line over them smoothed and raised until it clears them everywhere
        # (kept as it was, the ear's pointed top made a peak in the hairline)
        arch = smooth_ring(ears, 9 / 3)
        lift = max(e - a for e, a in zip(ears, arch) if e > -90.0)
        arch = [a + lift for a in arch]
        sm = smooth_ring(low, 10 / 3)
        self.pitch = smooth_ring([max(a, e) for a, e in zip(sm, arch)], 4 / 3)

    def at(self, yaw):
        yaw = (yaw + 180.0) % 360.0 - 180.0
        k = (yaw + 180.0) / 3.0
        i = int(math.floor(k)) % len(self.pitch); f = k - math.floor(k)
        return self.pitch[i] * (1 - f) + self.pitch[(i + 1) % len(self.pitch)] * f


def slerp(a, b, t):
    a = a.normalized(); b = b.normalized()
    w = math.acos(max(-1.0, min(1.0, a.dot(b))))
    if w < 1e-6: return a.copy()
    return (a * math.sin((1 - t) * w) + b * math.sin(t * w)) / math.sin(w)


# ---- what each vertex needs after the mesh is made: the normal it is lit with, its bones
class Book:
    def __init__(self):
        self.ideal = {}   # vertex -> the direction it is lit as facing (blended with its own)
        self.bind = {}    # vertex -> (chain, arc length along the chain's line); none: the head

    def add(self, v, ideal=None, bind=None):
        if ideal is not None: self.ideal[v] = ideal.normalized()
        if bind is not None: self.bind[v] = bind
        return v


def shell(bm, uv, book, line, foot, foot_dir, ring_r, parting_depth=PARTING_DEPTH):
    """The scalp: columns from the hairline to a ring of ring_r round the tie's foot, each along the
    great circle between them, over the skin by its thickness; its parting parting_depth deep."""
    head_r = Vector((RX * 1.1, RY * 1.0, RZ * 0.9))
    cols = []
    for j in range(SHELL_COLS):
        yaw = -180.0 + 360.0 * j / SHELL_COLS
        d0 = B.hair_dir(yaw, line.at(yaw))
        p0 = SKULL + d0 * (skin_r(d0) or RY)
        # the ring's point on the side this column comes from
        v = p0 - foot; v = v - foot_dir * v.dot(foot_dir)
        e = (foot + v.normalized() * ring_r - SKULL).normalized()
        dirs = [slerp(d0, e, (i / SHELL_ROWS)) for i in range(SHELL_ROWS + 1)]
        rs = []
        for d in dirs: rs.append(skin_in(d) or (rs[-1] if rs else RY))
        sm = rs[:]
        for _ in range(3):
            sm = [sm[0]] + [(sm[k - 1] + 2 * sm[k] + sm[k + 1]) / 4 for k in range(1, SHELL_ROWS)] + [sm[-1]]
        groove = (0.0, 1.0, 1.0)[j % 3]
        part = max(0.0, 1.0 - abs(yaw) / PARTING_W)
        col = []
        for i, (d, s, r) in enumerate(zip(dirs, sm, rs)):
            t = i / SHELL_ROWS
            thick = K * (0.0006 + (SHELL_THICK - 0.0006) * smoothstep(0.0, 0.22, t) + 0.0025 * smoothstep(0.75, 1.0, t))
            thick += K * GROOVE * groove * smoothstep(0.04, 0.3, t) * (1 - 0.6 * smoothstep(0.7, 1.0, t))
            thick -= K * parting_depth * part * smoothstep(0.02, 0.12, t) * (1 - smoothstep(0.25, 0.45, t))
            q = SKULL + d * (max(s, r) + max(thick, K * 0.0005))
            p = q - SKULL
            book_n = Vector((p.x / head_r.x ** 2, p.y / head_r.y ** 2, p.z / head_r.z ** 2))
            col.append(book.add(bm.verts.new(q), ideal=book_n))
        cols.append(col)
    for j in range(SHELL_COLS):
        a_, b_ = cols[j], cols[(j + 1) % SHELL_COLS]
        for i in range(SHELL_ROWS):
            f = bm.faces.new((a_[i], b_[i], b_[i + 1], a_[i + 1])); f.material_index = 0; f.smooth = True
            u0 = (j % 3) / 3 * 0.5 + 0.5 * ((j // 3) % 2)
            us = [u0, u0 + 0.5 / 3, u0 + 0.5 / 3, u0]
            vs = [0.985 - 0.7 * i / SHELL_ROWS] * 2 + [0.985 - 0.7 * (i + 1) / SHELL_ROWS] * 2
            for l, uu, vv in zip(f.loops, us, vs): l[uv].uv = (uu * 0.999 + 0.0005, vv)
    return cols


def polyline(ctrl, n=240):
    """A smooth line through the control points (Catmull-Rom), resampled to n points evenly along it."""
    pts = []
    P = [ctrl[0] * 2 - ctrl[1]] + list(ctrl) + [ctrl[-1] * 2 - ctrl[-2]]
    for k in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[k - 1], P[k], P[k + 1], P[k + 2]
        for s in range(20):
            t = s / 20
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    pts.append(ctrl[-1].copy())
    return resample(pts, n)


def resample(pts, n):
    acc = [0.0]
    for a, b in zip(pts, pts[1:]): acc.append(acc[-1] + (b - a).length)
    out = []
    for k in range(n):
        s = acc[-1] * k / (n - 1)
        i = max(0, min(len(pts) - 2, next((j for j in range(1, len(acc)) if acc[j] >= s), len(acc) - 1) - 1))
        f = (s - acc[i]) / max(acc[i + 1] - acc[i], 1e-9)
        out.append(pts[i].lerp(pts[i + 1], f))
    return out


class Line:
    """A polyline with its arc lengths: a point, its tangent and its frame at a share t of its length."""

    def __init__(self, pts):
        self.pts = pts
        self.acc = [0.0]
        for a, b in zip(pts, pts[1:]): self.acc.append(self.acc[-1] + (b - a).length)
        self.length = self.acc[-1]

    def at(self, t):
        s = max(0.0, min(1.0, t)) * self.length
        i = min(len(self.pts) - 2, next((j for j in range(1, len(self.acc)) if self.acc[j] >= s), len(self.acc) - 1) - 1)
        f = (s - self.acc[i]) / max(self.acc[i + 1] - self.acc[i], 1e-9)
        p = self.pts[i].lerp(self.pts[i + 1], f)
        tan = (self.pts[i + 1] - self.pts[i]).normalized()
        return p, tan

    def frame(self, t, side=Vector((1, 0, 0))):
        p, tan = self.at(t)
        e1 = (side - tan * side.dot(tan)).normalized()
        return p, tan, e1, tan.cross(e1).normalized()


def tail_radius(t):
    r0, rmax = CUFF_R * 0.82, TAIL_R
    if t < 0.10: return RX * (r0 + (rmax - r0) * smoothstep(0.0, 0.10, t))
    return RX * rmax * (1 - 0.5 * smoothstep(0.10, 1.0, t))


def tail_line(foot, axis):
    """The tail's middle line: out of the cuff along its axis, over the back of the head clear of it, down
    clear of the neck and a robe's thickness off the back, to the waist."""
    top = foot + axis * RX * CUFF_LEN * 0.4
    over = Vector((C.x, 0, SKULL.z - RZ * 0.05))
    # the back of the head's farthest point, and the tail's widest radius and a little over it
    back_head = max((back_of(C.x, SKULL.z + RZ * (0.6 - 0.1 * k)) or -1) for k in range(12))
    over.y = back_head + RX * TAIL_R * 1.05 + 0.008 * K
    end_z = B.HIPS.z + (B.NECK_BASE - B.HIPS.z) * TAIL_END
    # the fall: down the back, nearing it by the shoulder blades, then lying a robe's thickness off it
    contact_z = B.NECK_BASE - (B.NECK_BASE - end_z) * 0.30
    # the arc: out of the cuff along its axis and round over the back of the head, coming down plumb
    a_, b_ = top + axis * RZ * TAIL_RISE, over + Vector((0, 0, RZ * TAIL_RISE))
    ctrl = [top * (1 - u) ** 3 + a_ * 3 * u * (1 - u) ** 2 + b_ * 3 * u * u * (1 - u) + over * u ** 3
            for u in (k / 6 for k in range(7))]
    n = 8
    for k in range(1, n + 1):
        z = over.z + (end_z - over.z) * k / n
        b = back_of(C.x, z)
        t_guess = 0.25 + 0.75 * k / n
        lie = (b if b is not None else over.y) + B.ROBE + tail_radius(t_guess) + 0.004 * K
        w = smoothstep(over.z, contact_z, z) if z > contact_z else 1.0
        y = over.y * (1 - w) + lie * w
        ctrl.append(Vector((C.x, max(y, lie), z)))
    pts = polyline(ctrl)
    # never closer to the body than its radius and the margin: points pushed back (+y), then smoothed
    line = Line(pts)
    for _ in range(3):
        out = []
        for k, p in enumerate(line.pts):
            t = line.acc[k] / line.length
            # the back across the tail's width: beside the spine it stands further back
            bs = [b for b in (back_of(C.x + dx * tail_radius(t), p.z) for dx in (-1.0, -0.5, 0.0, 0.5, 1.0)) if b is not None]
            need = (max(bs) if bs else -1) + robe_margin(p.z) + tail_radius(t) * 1.15 + 0.004 * K
            if t > 0.05 and p.y < need: p = Vector((p.x, need, p.z))
            out.append(p)
        sm = out[:]
        for _ in range(4):
            sm = [sm[0]] + [(sm[k - 1] + sm[k] * 2 + sm[k + 1]) / 4 for k in range(1, len(sm) - 1)] + [sm[-1]]
        line = Line(resample(sm, len(sm)))
    return line


def lock_tube(bm, uv, book, rings, centres, column, mat, bind_fn, tip=True, v_root=0.985, v_tip=0.06):
    """A lock from its rings of six points (root first); closed at the root by a face and drawn to a
    point at the tip (the last ring a single point). The strand texture runs along it."""
    vs_rings = []
    n = len(rings)
    for k, (ring, c) in enumerate(zip(rings, centres)):
        if k == n - 1 and tip:
            v = book.add(bm.verts.new(ring[0]), ideal=(ring[0] - c[0]) if (ring[0] - c[0]).length > 1e-6 else c[1],
                         bind=bind_fn(k))
            vs_rings.append([v] * len(ring))
        else:
            vs_rings.append([book.add(bm.verts.new(q), ideal=(q - c[0]) * 0.6 + c[1] * 0.4 if c[1] is not None else q - c[0],
                                      bind=bind_fn(k)) for q in ring])
    m = len(HEX)
    us = [0.5, 1 / 3, 1 / 6, 0.0, 1 / 6, 1 / 3]
    u0 = 0.5 * column
    for k in range(n - 1):
        for j in range(m):
            a_, b_ = vs_rings[k][j], vs_rings[k][(j + 1) % m]
            c_, d_ = vs_rings[k + 1][(j + 1) % m], vs_rings[k + 1][j]
            quad = [a_, b_, c_, d_] if c_ is not d_ else [a_, b_, c_]
            f = bm.faces.new(quad); f.material_index = mat; f.smooth = True
            uu = [us[j], us[(j + 1) % m], us[(j + 1) % m], us[j]]
            vv = [v_root - (v_root - v_tip) * k / (n - 1)] * 2 + [v_root - (v_root - v_tip) * (k + 1) / (n - 1)] * 2
            for l in f.loops:
                i = quad.index(l.vert)
                l[uv].uv = (u0 + uu[i] * 0.499 + 0.0005, vv[i])
    f = bm.faces.new(vs_rings[0][::-1]); f.material_index = mat; f.smooth = True
    for l in f.loops: l[uv].uv = (u0 + 0.25, v_root)
    if not tip:
        f = bm.faces.new(vs_rings[-1]); f.material_index = mat; f.smooth = True
        for l in f.loops: l[uv].uv = (u0 + 0.25, v_tip)
    return vs_rings


def section(c, et, er, hw, h_out, h_in):
    return [c + et * (math.cos(math.radians(a)) * hw) + er * (math.sin(math.radians(a)) * (h_out if math.sin(math.radians(a)) > 0 else h_in))
            for a in HEX]


def tail(bm, uv, book, line, chain_from):
    """The tail's locks round its middle line. chain_from: the share of the line where its chain begins
    (the arc over the head before it stays on the head)."""
    import random
    rnd = random.Random(5)
    locks = []
    for i in range(OUTER):
        locks.append(dict(theta=2 * math.pi * i / OUTER + rnd.uniform(-0.12, 0.12), rho=0.68, hw=0.42, out=0.32, inn=0.30,
                          end=1.0 - 0.16 * rnd.random() - (0.06 if i % 2 else 0.0), group=(i * 3) // OUTER, col=i % 2))
    for i in range(INNER):
        locks.append(dict(theta=math.pi * i + 0.8, rho=0.2, hw=0.34, out=0.3, inn=0.3, end=0.93 + 0.05 * i, group=1 + i, col=0))
    # three tips: the locks of each third of the ring part at their ends, to the sides and back
    spread = [Vector((-1, 0.4, 0)), Vector((0, 1, 0)), Vector((1, 0.4, 0))]
    L = line.length
    for lk in locks:
        rings, centres, ss = [], [], []
        for k in range(TAIL_RINGS + 1):
            u = k / TAIL_RINGS
            t = lk['end'] * u ** 1.35
            c, tan, e1, e2 = line.frame(t)
            R = tail_radius(t)
            th = lk['theta'] + TAIL_TWIST * t
            er = (e1 * math.cos(th) + e2 * math.sin(th))
            et = tan.cross(er).normalized()
            # the end: the lock thins to a point over its last quarter and its tip parts from the others
            left = (lk['end'] - t) / 0.28
            taper = 1.0 if left >= 1 else max(0.0, left) ** 0.75
            g = spread[min(lk['group'], 2)]
            g = (e1 * g.x - e2 * g.y).normalized()  # (-e2: away from the body)
            part = RX * 0.35 * max(0.0, (t - 0.62) / 0.38) ** 2
            centre = c + er * (R * lk['rho']) + g * part
            if k == TAIL_RINGS:
                rings.append([centre] * 6)
            else:
                rings.append(section(centre, et, er, R * lk['hw'] * taper, R * lk['out'] * taper, R * lk['inn'] * taper))
            # lit as one round tail: from its middle line, a little from the lock's own middle
            centres.append((c, None))
            ss.append(t * L)
        bind = lambda k, ss=ss: (0, ss[k] - chain_from * L)
        lock_tube(bm, uv, book, rings, centres, lk['col'], 1, bind)


def front_lock_line(s, edge_line, front_yaw=FRONT_YAW, front_end=FRONT_END):
    """The middle line of the front lock on side s (+1 the body's left, +x): from its root at the
    hairline (front_yaw from the middle) over the corner of the forehead, over the temple lying on the
    scalp, then down in front of the ear, over the cheek and the jaw, and onto the chest (front_end under
    the neck's base, a share of RZ). Returns the line and the share of it lying on the head."""
    # from the parting, over the corner of the forehead a little under the hairline (a curtain), to the temple
    ds = [B.hair_dir(s * front_yaw, edge_line.at(s * front_yaw) + 16.0),
          B.hair_dir(s * CORNER_YAW, edge_line.at(s * CORNER_YAW) - 4.0),
          B.hair_dir(s * TEMPLE_YAW, edge_line.at(s * TEMPLE_YAW) - 4.0)]
    on_head = []
    for d in B.bezier_dirs(ds, 8):
        # over the scalp where it is, close over the skin of the forehead under the hairline
        yaw = math.degrees(math.atan2(d.x, -d.y)); pitch = math.degrees(math.asin(max(-1.0, min(1.0, d.z))))
        over = smoothstep(edge_line.at(yaw) - 1.0, edge_line.at(yaw) + 6.0, pitch)
        # its root comes out from under the scalp, so it has no end to show there
        under = 1.0 - smoothstep(0.0, 0.35, len(on_head) / 8)
        on_head.append(SKULL + d * ((skin_r(d) or RY) + K * (0.003 + (SHELL_THICK - 0.0005) * over - 0.004 * under)))
    top = on_head[-1]
    end_z = B.NECK_BASE - RZ * front_end
    pts, prev_y = list(on_head), top.y
    for k in range(1, 11):
        t = k / 10
        z = top.z + (end_z - top.z) * t
        # a little in over the cheek, and out again over the chest
        x = top.x + s * RX * (-0.04 * math.sin(math.pi * min(t / 0.6, 1.0)) + 0.12 * smoothstep(0.55, 1.0, t))
        # down from the temple in front of the ear as it is (kept off the skin after), from the jaw down
        # in front of the chest and a robe over it, never behind the point above
        f = B.front_of(x, z) if z < B.CHIN.z else None
        margin = 0.004 * K + robe_margin(z) + RX * FRONT_W * 0.3
        y = min(f - margin, prev_y) if f is not None else prev_y
        prev_y = y
        pts.append(Vector((x, y, z)))
    line = Line(polyline(pts, 140))
    head_share = line.acc[next(k for k in range(len(line.pts)) if line.pts[k].z <= top.z)] / line.length
    out = []
    for k, p in enumerate(line.pts):
        t = line.acc[k] / line.length
        out.append(push_out(p, 0.004 * K + robe_margin(p.z) + RX * FRONT_W * 0.25) if t > head_share else p)
    sm = out[:]
    for _ in range(3):
        sm = [sm[0]] + [(sm[k - 1] + sm[k] * 2 + sm[k + 1]) / 4 for k in range(1, len(sm) - 1)] + [sm[-1]]
    return Line(resample(sm, len(sm))), head_share


def front_locks(bm, uv, book, s, line, head_share, chain, chain_from):
    """The main lock and a thinner, shorter one beside it, along the line: lying flat on the scalp over
    the temple, then hanging with its flat side to the front (seen wide from the front), turned a little
    to the side by the cheek."""
    L = line.length
    for w, length, back, col in ((FRONT_W, 1.0, 0.0, 1), (FRONT_W * 0.6, 0.72, 0.45, 0)):
        rings, centres, ss = [], [], []
        for k in range(FRONT_RINGS + 1):
            t = length * (k / FRONT_RINGS) ** 1.15
            c, tan = line.at(t)
            n_head = (c - SKULL).normalized()
            n_hang = Vector((s * 0.4, -1.0, 0)).normalized()
            f = smoothstep(head_share * 0.5, head_share * 2.2, t)
            out = n_head.lerp(n_hang, f).normalized()
            er = (out - tan * out.dot(tan)).normalized()
            et = tan.cross(er).normalized()
            u = t / length
            ww = RX * w * (0.15 + 0.85 * smoothstep(0.0, 0.12, u) - 0.1 * smoothstep(0.12, 0.3, u)) * (1 - u) ** 0.6
            # flat while it lies on the head, rounder once it hangs
            deep = 0.07 + 0.33 * f
            cc = c + et * (RX * w * back * 0.55) + er * (-RX * w * back * 0.15)
            if k == FRONT_RINGS:
                ring = [cc] * 6
            else:
                ring = section(cc, et, er, ww / 2, ww * deep, ww * deep * 0.4)
                margin = 0.0015 * K + robe_margin(cc.z)
                ring = [push_out(q, margin) for q in ring]
            rings.append(ring); centres.append((cc, None)); ss.append(t * L)
        bind = lambda k, ss=ss: (chain, ss[k] - chain_from * L)
        lock_tube(bm, uv, book, rings, centres, col, 1, bind)


def cuff(bm, book, foot, axis):
    """The gold cuff round the tail's foot: a short band with a rim at each end, open through its middle,
    and a pin across it."""
    axis = axis.normalized()
    side = Vector((1, 0, 0)); side = (side - axis * side.dot(axis)).normalized(); up = axis.cross(side)
    r, ln = RX * CUFF_R, RX * CUFF_LEN
    prof = [(0.80, -0.05), (1.10, -0.05), (1.10, 0.18), (1.00, 0.24), (1.00, 0.76), (1.10, 0.82), (1.10, 1.0), (0.80, 1.0)]
    segs = 18
    rows = []
    for (pr, ph) in prof:
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            q = foot + axis * (ln * ph) + (side * math.cos(a) + up * math.sin(a)) * r * pr
            row.append(book.add(bm.verts.new(q)))
        rows.append(row)
    for i in range(len(rows)):
        a_, b_ = rows[i], rows[(i + 1) % len(rows)]
        for k in range(segs):
            f = bm.faces.new((a_[k], a_[(k + 1) % segs], b_[(k + 1) % segs], b_[k])); f.material_index = 2; f.smooth = True
    # the pin through the band, across the head, with a knob at each end
    mid = foot + axis * ln * 0.5
    a_, b_ = mid - side * r * 2.6, mid + side * r * 2.6
    first = len(bm.verts)
    B.cylinder(bm, a_, b_, r * 0.13, segs=8, mat=2)
    for end in (a_, b_):
        B.cylinder(bm, end - side * r * 0.05 * (1 if end is a_ else -1), end + side * r * 0.25 * (-1 if end is a_ else 1),
                   r * 0.24, segs=8, mat=2)
    bm.verts.ensure_lookup_table()
    for v in bm.verts[first:]: book.add(v)


def build():
    cap, tree, colour = B.load_cap(CAP)
    edge = B.Hairline(tree)
    line_hl = SmoothHairline(edge, tree)
    bpy.data.objects.remove(cap)
    foot_dir = B.hair_dir(180, TIE_PITCH)
    foot = SKULL + foot_dir * ((skin_r(foot_dir) or RY) + K * SHELL_THICK * 0.6)
    axis = (Matrix.Rotation(math.radians(-TIE_TILT), 3, 'X') @ foot_dir).normalized()
    # leaning back: turned round x towards +y
    if axis.y < foot_dir.y: axis = (Matrix.Rotation(math.radians(TIE_TILT), 3, 'X') @ foot_dir).normalized()
    bm = bmesh.new(); uv = bm.loops.layers.uv.new('UVMap'); book = Book()
    shell(bm, uv, book, line_hl, foot, foot_dir, RX * CUFF_R * 0.95)
    tl = tail_line(foot, axis)
    # the chain begins where the tail has bent over the back of the head
    over_t = next(tl.acc[k] / tl.length for k in range(len(tl.pts)) if tl.pts[k].z < SKULL.z)
    tail(bm, uv, book, tl, over_t)
    chains = [[tl.at(over_t + (1 - over_t) * k / CHAIN_TAIL)[0] for k in range(CHAIN_TAIL + 1)]]
    for s in (1, -1):
        fl, head_share = front_lock_line(s, line_hl)
        start = next(fl.acc[k] / fl.length for k in range(len(fl.pts)) if fl.pts[k].z < B.CHIN.z + RZ * 0.15)
        chains.append([fl.at(start + (1 - start) * k / CHAIN_FRONT)[0] for k in range(CHAIN_FRONT + 1)])
        front_locks(bm, uv, book, s, fl, head_share, len(chains) - 1, start)
    cuff(bm, book, foot, axis)
    # every face wound to look the way it is lit (the game draws both sides and lights the back of a face
    # as if its normal were turned round)
    bm.normal_update()
    for f in bm.faces:
        want = sum((book.ideal.get(v, f.normal) for v in f.verts), Vector())
        if f.material_index == 2:
            want = f.calc_center_median() - (foot + axis * RX * CUFF_LEN * 0.5)
        if f.normal.dot(want) < 0: f.normal_flip()
    bm.normal_update()
    bm.verts.index_update()
    ideal = {v.index: n for v, n in book.ideal.items()}
    bind = {v.index: b for v, b in book.bind.items()}
    tag = 'Ponytail'
    mats = [B.tinted(B.strands_material(tag + 'HairBack', strands=5, groove_floor=0.84, root_floor=0.86, shine=0.05,
                                        shine_width=0.06, fine=2, fine_depth=0.05), colour),
            B.tinted(B.strands_material(tag + 'Lock', strands=4, groove_floor=0.74, root_floor=0.84, shine=0.06,
                                        shine_width=0.06, fine=2, fine_depth=0.06, cut_from=0.84, cut_spread=0.1,
                                        point=0.05), colour),
            B.GOLD()]
    o = B.obj(NAME, bm, mats)
    me = o.data
    ns = []
    for v in me.vertices:
        n = ideal.get(v.index)
        if n is None: ns.append(v.normal.copy()); continue
        own = v.normal if v.normal.dot(n) >= 0 else -v.normal
        ns.append((own * 0.3 + n * 0.7).normalized())
    me.normals_split_custom_set_from_vertices(ns)
    springs = [dict(stiffness=0.45, gravity=0.35, drag=0.35, radius=round(RX * TAIL_R * 0.8, 4))] + \
              [dict(stiffness=0.5, gravity=0.3, drag=0.35, radius=round(RX * FRONT_W * 0.4, 4))] * 2
    export(o, chains, bind, springs, colour)


def weights_along(s, pts):
    """The bones' weights of a point s along a chain (arc length from its first point; negative: before
    it): blended between the middles of neighbouring bones, the head (-1) before the first."""
    acc = [0.0]
    for a, b in zip(pts, pts[1:]): acc.append(acc[-1] + (b - a).length)
    mids = [-0.35 * acc[1]] + [(acc[k] + acc[k + 1]) / 2 for k in range(len(pts) - 1)]
    bones = [-1] + list(range(len(pts) - 1))
    if s <= mids[0]: return {-1: 1.0}
    if s >= mids[-1]: return {bones[-1]: 1.0}
    k = next(i for i in range(len(mids) - 1) if mids[i] <= s <= mids[i + 1])
    f = (s - mids[k]) / (mids[k + 1] - mids[k])
    return {bones[k]: 1 - f, bones[k + 1]: f}


def export(o, chains, bind, springs, colour, name=NAME, builder='build_ponytail.py'):
    """As build_ornaments.export, but each vertex of a lock blended between the bones of its chain. name and
    builder: the piece's key and the script that made it (build_halfup.py exports its own with them)."""
    arm = B.arm
    rig_data = arm.data.copy(); rig = bpy.data.objects.new('Armature', rig_data)
    bpy.context.scene.collection.objects.link(rig); rig.matrix_world = arm.matrix_world
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    inv = rig.matrix_world.inverted()
    cards = []
    for ci, pts in enumerate(chains):
        prev = rig.data.edit_bones['J_Bip_C_Head']
        for k in range(len(pts) - 1):
            eb = rig.data.edit_bones.new('J_Sec_%s_%d_%d' % (name, ci, k + 1))
            eb.head = inv @ pts[k]; eb.tail = inv @ pts[k + 1]; eb.parent = prev; prev = eb
        cards.append(dict({'root': 'J_Sec_%s_%d_1' % (name, ci)}, **springs[ci]))
    bpy.ops.object.mode_set(mode='OBJECT')
    head = o.vertex_groups.new(name='J_Bip_C_Head')
    groups = {(ci, k): o.vertex_groups.new(name='J_Sec_%s_%d_%d' % (name, ci, k + 1))
              for ci, pts in enumerate(chains) for k in range(len(pts) - 1)}
    for v in o.data.vertices:
        b = bind.get(v.index)
        if b is None: head.add([v.index], 1.0, 'REPLACE'); continue
        ci, s = b
        for bone, w in weights_along(s, chains[ci]).items():
            if w <= 1e-4: continue
            (head if bone == -1 else groups[(ci, bone)]).add([v.index], w, 'REPLACE')
    o.parent = rig
    md = o.modifiers.new('rig', 'ARMATURE'); md.object = rig
    bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); o.select_set(True)
    piece = 'a__' + name
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, piece + '.glb'), export_format='GLB', use_selection=True,
                              export_animations=False, export_morph=False)
    json.dump({'piece': piece, 'source': 'build_ornaments.py', 'builder': builder, 'key': name,
               'kind': 'hair', 'sex': SEX, 'materials': [m.name for m in o.data.materials],
               'faces': len(o.data.polygons), 'springs': cards},
              open(os.path.join(OUT, piece + '.json'), 'w'), indent=1)
    print('PIECE', piece, len(o.data.polygons), len(cards))


# (build_halfup.py imports this file for its tools: it builds only when run)
if __name__ == '__main__':
    build()
