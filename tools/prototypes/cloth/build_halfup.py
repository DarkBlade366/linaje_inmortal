"""build_halfup.py: the cultivation half-up hairstyle (半扎发), made by code for one base body, in the shape of
the hairstyles build_ornaments.py makes and with build_ponytail.py's tools (a__hair_halfup, kind hair, bound
to the head with its own swinging chains).

Usage: blender --background --python build_halfup.py -- <body.glb> <out dir>
       (then dye_zones.py on the piece, as for every hairstyle: blender ... dye_zones.py -- <out>/dye <piece.glb>)

The other hairstyle of the xianxia dramas' young cultivators: the top half of the hair drawn back from the
forehead and the temples into a small knot at the back of the crown, held by a gold ring with a pin through
it, and the rest falling loose and long down the back; two long locks in front of the ears. It is:

- the scalp: build_ponytail.shell, the same smooth sheet with a clean hairline, its strands drawn to the
  knot's foot (lower and further back than the ponytail's tie), the parting not grooved (PARTING_DEPTH);
- the knot: a small round bun of coiled locks (build_ornaments.bun) on a short gold ring, a gold pin
  across through it;
- the loose hair: a mantle of locks rooted on a line round the back of the head from over one ear to over
  the other, under the knot; each lies down the back of the head, the side ones turning back behind the
  ears, and hangs from the occiput down the back, a robe's thickness off it, to the middle of the back
  (the man, the boy) or the waist (the woman, the girl). An outer row of locks with an inner row between
  and under them, each lock a lens-shaped tube (not a flat card) widening a little as it falls, waving
  gently, ending at its own length (the middle longest) in a point;
- the two front locks: build_ponytail's, rooted further out from the parting and a little longer, down in
  front of the ears to the chest.

All the hair carries build_ornaments' strand texture tinted in one colour, as the ponytail, so
dye_zones.py dyes it as one hair; the ring and the pin are gold (*_METAL keeps its colour). The loose hair
swings on three chains of four bones from the nape (left, middle, right: each lock on the nearest), the
front locks on three bones each, as the ponytail's; the knot moves with the head. The card says 'source':
'build_ornaments.py' and 'builder': 'build_halfup.py' (see build_ponytail.py: pack_library.ratio_for keeps
every triangle of a piece from that source).
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_ponytail as P  # noqa: E402  (reads the body and out dir after '--', loads build_ornaments)

B = P.B
C, RX, RY, RZ, SKULL, K = P.C, P.RX, P.RY, P.RZ, P.SKULL, P.K
smoothstep = P.smoothstep
SEX = P.SEX
NAME = 'hair_halfup'

# ---- the shape, in shares of the head (RX across, RY front to back, RZ up) unless said
KNOT_PITCH = 34.0      # the knot's foot, seen from the skull's middle straight back: the back of the crown
KNOT_TILT = 8.0        # the knot leans up from the head's own outward line there, on the crown
RING_R = 0.15          # the gold ring's radius (of RX): 1.6 cm on the man
RING_LEN = 0.13        # its length along the knot's axis (of RX)
KNOT_R = 0.25          # the bun's half width (of RX)
KNOT_H = 0.21          # how far its apex stands out over its middle (of RX)
ROOT_PITCH = (10.0, 8.0)   # the loose hair's roots: their pitch at the back's middle and over the ears
SPAN = 60.0            # the loose hair spans this many degrees of yaw to each side of the back's middle
LEAVE_PITCH = -38.0    # where it leaves the head, falling
OUT_LOCKS, IN_LOCKS = 9, 4
LOCK_W = 0.17          # an outer lock's half width (of RX) where it hangs
LOCK_DEEP = 0.42       # its depth, a share of its width (an inner lock's is LOCK_DEEP * 1.1)
SPREAD = 1.45          # the loose hair's outer locks hang this far to each side (of RX)
LOOSE_END = {'m': 0.34, 'f': 0.13}[SEX]   # the middle lock's end: this share of the way from the hips up to the neck
END_U = 0.32           # the sides end this share of RZ above the middle (a rounded cut)
LOOSE_RINGS = 14
WAVE = 0.0035          # how far the locks wave from side to side (m, scaled by the head)
CHAIN_LOOSE, CHAIN_FRONT = 4, 3
LOOSE_CHAINS = (-0.62, 0.0, 0.62)   # the loose hair's chains: the locks at these shares of SPAN
CHAIN_END = 0.95       # they reach this share of their lock (its point swings with the last bone)
PARTING_DEPTH = 0.0    # no groove at the parting, which the front locks' roots mark: at the ponytail's depth,
                       # and at half of it, the forehead's skin showed through the scalp at its top in a light speck
FRONT_YAW = 22.0       # the front locks' roots: further out than the ponytail's (7), the forehead's middle clear
# and longer: their ends this share of RZ under the neck's base (the ponytail's 0.80). A child's chest is
# narrow: further down, the girl's hung beside it, not over it
FRONT_END = {'hombre': 1.0, 'mujer': 1.0}.get(B.HAIR_BODY, 0.85)


def back_at(x, z):
    """The back of the body at a height, at x or, where nothing is there (beside the waist), nearer the
    middle."""
    for f in (1.0, 0.85, 0.7, 0.55, 0.4, 0.25, 0.0):
        b = P.back_of(C.x + (x - C.x) * f, z)
        if b is not None: return b
    return None


def root_pitch(a):
    """The pitch of the loose hair's root at a degrees from the back's middle."""
    f = (a / SPAN) ** 2
    return ROOT_PITCH[0] * (1 - f) + ROOT_PITCH[1] * f


def loose_line(a, inner, end_z, rnd):
    """The middle line of the loose lock a degrees from the back's middle (+: the body's left): down the
    back of the head from its root (the side ones turning back behind the ear), off it at LEAVE_PITCH,
    down the back a robe's thickness off it, to end_z. Returns the Line, the share of it on the head and
    the lock's depth off the skin."""
    yaw = 180.0 - a
    hw = RX * LOCK_W * (0.85 if inner else 1.0)
    deep = hw * LOCK_DEEP * (1.1 if inner else 1.0)
    # the inner row lies on the scalp, the outer one on the inner (half over it)
    lift = K * P.SHELL_THICK + deep * (0.9 if inner else 1.3)
    ds = [B.hair_dir(yaw, root_pitch(a)), B.hair_dir(180.0 - a * 0.75, -14.0), B.hair_dir(180.0 - a * 0.55, LEAVE_PITCH)]
    head = []
    for i, d in enumerate(B.bezier_dirs(ds, 6)):
        # the root comes out from under the scalp drawn up to the knot: it rises onto it over the first half
        # (lying on it at once, the row of roots stood out round the head in a ledge)
        h = K * P.SHELL_THICK * 0.4 + (lift - K * P.SHELL_THICK * 0.4) * smoothstep(0.0, 0.55, i / 6)
        p = SKULL + d * ((P.skin_r(d) or RY) + h)
        head.append(P.push_out(p, h))
    leave = head[-1]
    x_end = C.x + RX * SPREAD * math.sin(math.radians(a)) * (0.82 if inner else 1.0)
    pts = list(head)
    n = 9
    prev_y = leave.y
    phase = rnd.uniform(0, 2 * math.pi)
    for k in range(1, n + 1):
        t = k / n
        z = leave.z + (end_z - leave.z) * t
        x = leave.x + (x_end - leave.x) * smoothstep(0.0, 0.45, t)
        x += K * WAVE * math.sin(phase + 2 * math.pi * (leave.z - z) / (RZ * 1.1)) * smoothstep(0.1, 0.4, t)
        b = back_at(x, z)
        need = (b if b is not None else prev_y) + P.robe_margin(z) + deep * (1.0 if inner else 1.8) + 0.003 * K
        # it hangs plumb from the back of the head and the shoulder blades: down the back it drifts in only a
        # little where the back curves in
        y = max(need, prev_y - 0.12 * (RZ / n))
        prev_y = y
        pts.append(Vector((x, y, z)))
    line = P.Line(P.polyline(pts, 120))
    head_share = line.acc[min(range(len(line.pts)), key=lambda k: (line.pts[k] - leave).length)] / line.length
    # never into the back: pushed back where the smoothing drew it in, then smoothed again
    for _ in range(2):
        out = []
        for k, p in enumerate(line.pts):
            t = line.acc[k] / line.length
            if t > head_share:
                b = back_at(p.x, p.z)
                if b is not None:
                    need = b + P.robe_margin(p.z) + deep * (1.0 if inner else 1.8) + 0.003 * K
                    if p.y < need: p = Vector((p.x, need, p.z))
            out.append(p)
        sm = out[:]
        for _ in range(3):
            sm = [sm[0]] + [(sm[k - 1] + sm[k] * 2 + sm[k + 1]) / 4 for k in range(1, len(sm) - 1)] + [sm[-1]]
        line = P.Line(P.resample(sm, len(sm)))
    return line, head_share, hw, deep


def loose_lock(bm, uv, book, a, line, head_share, hw, deep, column, bind_fn):
    """One loose lock along its line: thin where it comes out from under the scalp, lens-shaped across,
    its flat side to the back, a little wider as it falls and drawn to a point over its last quarter."""
    rings, centres = [], []
    sa = math.sin(math.radians(a))
    for k in range(LOOSE_RINGS + 1):
        u = k / LOOSE_RINGS
        t = u ** 1.2
        c, tan = line.at(t)
        n_head = (c - SKULL).normalized()
        n_hang = Vector((sa * 0.7, 1.0, 0.0)).normalized()
        f = smoothstep(head_share * 0.6, head_share * 1.6, t)
        out = n_head.lerp(n_hang, f).normalized()
        er = (out - tan * out.dot(tan)).normalized()
        et = tan.cross(er).normalized()
        grow = 0.3 + 0.7 * smoothstep(0.0, head_share * 0.6, t) + 0.15 * smoothstep(head_share, 0.7, t)
        taper = 1.0 if t < 0.72 else max(0.0, (1.0 - t) / 0.28) ** 0.8
        w = hw * grow * taper
        d = deep * (0.25 + 0.75 * smoothstep(0.0, head_share * 0.8, t)) * taper
        if k == LOOSE_RINGS:
            ring = [c] * 6
        else:
            ring = P.section(c, et, er, w, d, d)
            if t <= head_share:
                ring = [P.push_out(q, 0.0015 * K) for q in ring]
            else:
                ring = [P.push_out(q, 0.0015 * K + P.robe_margin(q.z)) for q in ring]
        rings.append(ring); centres.append((c, out))
    P.lock_tube(bm, uv, book, rings, centres, column, 1, bind_fn)


def chain_s(pts):
    """For a point at height z, how far along the chain pts it is (from its first point; above it, how
    far above, negative): the loose hair falls nearly plumb, so a lock is bound to its chain by height."""
    acc = [0.0]
    for p, q in zip(pts, pts[1:]): acc.append(acc[-1] + (q - p).length)

    def s(z):
        if z >= pts[0].z: return -(z - pts[0].z)
        for k in range(len(pts) - 1):
            if pts[k + 1].z <= z <= pts[k].z:
                f = (pts[k].z - z) / max(pts[k].z - pts[k + 1].z, 1e-9)
                return acc[k] + (acc[k + 1] - acc[k]) * f
        return acc[-1] + (pts[-1].z - z)
    return s


def loose_hair(bm, uv, book, chain0):
    """The loose hair's locks, the outer row and the inner one, and its chains (from chain0 on): returns
    the chains' points."""
    rnd = random.Random(23)
    neck = B.NECK_BASE
    mid_end = B.HIPS.z + (neck - B.HIPS.z) * LOOSE_END
    locks = []
    for i in range(OUT_LOCKS):
        a = SPAN * (2 * i / (OUT_LOCKS - 1) - 1) + rnd.uniform(-2.5, 2.5)
        locks.append((a, False, i % 2))
    for i in range(IN_LOCKS):
        a = SPAN * 0.78 * (2 * (i + 0.5) / IN_LOCKS - 1)
        locks.append((a, True, 0))
    made = []
    for a, inner, col in locks:
        f = (a / SPAN) ** 2
        end_z = mid_end + RZ * END_U * f + RZ * rnd.uniform(-0.09, 0.09) + (RZ * 0.06 if inner else 0.0)
        line, head_share, hw, deep = loose_line(a, inner, end_z, rnd)
        made.append((a, inner, col, line, head_share, hw, deep))
    # the chains: along the outer locks nearest to LOOSE_CHAINS, from where they leave the head
    chains = []
    outer = [m for m in made if not m[1]]
    for share in LOOSE_CHAINS:
        a, _i, _c, line, head_share, _w, _d = min(outer, key=lambda m: abs(m[0] - share * SPAN))
        start = head_share * 1.05
        chains.append([line.at(start + (CHAIN_END - start) * k / CHAIN_LOOSE)[0] for k in range(CHAIN_LOOSE + 1)])
    sfun = [chain_s(c) for c in chains]
    for a, inner, col, line, head_share, hw, deep in made:
        ci = min(range(len(LOOSE_CHAINS)), key=lambda c: abs(LOOSE_CHAINS[c] * SPAN - a))
        # each vertex is bound by its own height: lock_tube asks by ring, so the rings' heights are kept
        zs = [line.at((k / LOOSE_RINGS) ** 1.2)[0].z for k in range(LOOSE_RINGS + 1)]
        bind = lambda k, zs=zs, ci=ci: (chain0 + ci, sfun[ci](zs[k]))
        loose_lock(bm, uv, book, a, line, head_share, hw, deep, col, bind)
    return chains


def knot(bm, uv, book, foot, axis):
    """The gold ring on the knot's foot, the bun on it and a gold pin across through the bun. Returns the
    bun's middle and the pin's faces."""
    axis = axis.normalized()
    side = Vector((1, 0, 0)); side = (side - axis * side.dot(axis)).normalized(); up = axis.cross(side)
    r, ln = RX * RING_R, RX * RING_LEN
    prof = [(0.80, -0.05), (1.12, -0.05), (1.12, 0.22), (1.02, 0.30), (1.02, 0.70), (1.12, 0.78), (1.12, 1.0), (0.80, 1.0)]
    segs = 18
    rows = []
    for (pr, ph) in prof:
        row = []
        for k in range(segs):
            th = 2 * math.pi * k / segs
            q = foot + axis * (ln * ph) + (side * math.cos(th) + up * math.sin(th)) * r * pr
            row.append(book.add(bm.verts.new(q)))
        rows.append(row)
    for i in range(len(rows)):
        a_, b_ = rows[i], rows[(i + 1) % len(rows)]
        for k in range(segs):
            f = bm.faces.new((a_[k], a_[(k + 1) % segs], b_[(k + 1) % segs], b_[k])); f.material_index = 2; f.smooth = True
    # the bun on the ring: its back half sunk into the ring's mouth
    kr, kh = RX * KNOT_R, RX * KNOT_H
    centre = foot + axis * (ln * 0.7 + kh * 0.5)
    first_face = len(bm.faces)
    made = B.bun(bm, uv, centre, axis, up, kr, kr * 0.92, kh, locks=6, twist=1.4, rings=8, per_lock=3,
                 back=0.75, swell=0.09)
    bm.faces.ensure_lookup_table()
    for f in bm.faces[first_face:]: f.material_index = 1
    for v in made: book.add(v, ideal=v.co - centre)
    # the pin across through the bun, a knob at each end
    a_, b_ = centre - side * kr * 1.5, centre + side * kr * 1.5
    first, first_face = len(bm.verts), len(bm.faces)
    pr = r * 0.12
    B.cylinder(bm, a_, b_, pr, segs=8, mat=2)
    for end, s in ((a_, -1), (b_, 1)):
        B.cylinder(bm, end - side * s * pr * 0.4, end + side * s * pr * 2.2, pr * 2.0, segs=8, mat=2)
    bm.verts.ensure_lookup_table()
    for v in bm.verts[first:]: book.add(v)
    bm.faces.ensure_lookup_table()
    return centre, set(bm.faces[first_face:])


def build():
    cap, tree, colour = B.load_cap(P.CAP)
    edge = B.Hairline(tree)
    line_hl = P.SmoothHairline(edge, tree)
    bpy.data.objects.remove(cap)
    foot_dir = B.hair_dir(180, KNOT_PITCH)
    foot = SKULL + foot_dir * ((P.skin_r(foot_dir) or RY) + K * P.SHELL_THICK * 0.6)
    # leaning up: turned round x towards +z
    axis = (Matrix.Rotation(math.radians(KNOT_TILT), 3, 'X') @ foot_dir).normalized()
    if axis.z < foot_dir.z: axis = (Matrix.Rotation(math.radians(-KNOT_TILT), 3, 'X') @ foot_dir).normalized()
    bm = bmesh.new(); uv = bm.loops.layers.uv.new('UVMap'); book = P.Book()
    P.shell(bm, uv, book, line_hl, foot, foot_dir, RX * RING_R * 0.95, parting_depth=PARTING_DEPTH)
    chains = loose_hair(bm, uv, book, 0)
    for s in (1, -1):
        fl, head_share = P.front_lock_line(s, line_hl, front_yaw=FRONT_YAW, front_end=FRONT_END)
        start = next(fl.acc[k] / fl.length for k in range(len(fl.pts)) if fl.pts[k].z < B.CHIN.z + RZ * 0.15)
        chains.append([fl.at(start + (1 - start) * k / CHAIN_FRONT)[0] for k in range(CHAIN_FRONT + 1)])
        P.front_locks(bm, uv, book, s, fl, head_share, len(chains) - 1, start)
    centre, pin = knot(bm, uv, book, foot, axis)
    ring_mid = foot + axis * RX * RING_LEN * 0.5
    side = Vector((1, 0, 0)); side = (side - axis * side.dot(axis)).normalized()
    # every face wound to look the way it is lit (see build_ponytail.build): the ring's out from its middle,
    # the pin's out from its own line (its end caps along it)
    bm.normal_update()
    for f in bm.faces:
        want = sum((book.ideal.get(v, f.normal) for v in f.verts), Vector())
        if f in pin:
            rel = f.calc_center_median() - centre
            want = rel - side * rel.dot(side)
            if abs(f.normal.dot(side)) > 0.9: want = side * rel.dot(side)
        elif f.material_index == 2:
            want = f.calc_center_median() - ring_mid
        if f.normal.dot(want) < 0: f.normal_flip()
    bm.normal_update()
    bm.verts.index_update()
    ideal = {v.index: n for v, n in book.ideal.items()}
    bind = {v.index: b for v, b in book.bind.items()}
    tag = 'Halfup'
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
    springs = [dict(stiffness=0.5, gravity=0.35, drag=0.4, radius=round(RX * LOCK_W * 0.9, 4))] * len(LOOSE_CHAINS) + \
              [dict(stiffness=0.5, gravity=0.3, drag=0.35, radius=round(RX * P.FRONT_W * 0.4, 4))] * 2
    P.export(o, chains, bind, springs, colour, name=NAME, builder='build_halfup.py')


build()
