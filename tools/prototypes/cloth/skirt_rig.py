"""Rigs the skirts that sat badly, in the packed pieces: python3 skirt_rig.py <pack dir> [body ...]

Runs in the pack chain after pack_library.py (which writes <pack>/<body>/<piece>.glb and .json) and before
cover_skin.py (which poses the garments with these weights): it changes only the pieces named in RIGS, in
place, and only their bones and skin weights. Every vertex stays where it was at rest and every new bone
hangs straight down at rest, so a standing body looks the same; what changes is how the cloth follows a
body that sits or meditates. Running it again leaves a rigged piece alone.
The chain goes on with sleeve_rig.py (the wide sleeves) and hair_fix.py (two hair parts), which use this
module's Piece.

What it does to a piece (RIGS), in this order:
- lap: a skirt's front came hung from the thighs (VRoid's way) and turned with them whole: a sitting body
  held it up level with its thighs, as high over them as the skirt stood out in front of the legs, a board
  or a balloon. Below the waist the front now follows the thighs by a set share (the rest stays with the
  hips), so sitting it lies lower, over the thighs. Towards the knee the hips' part fades out again: left on
  the cloth at the knee and on the skirt hung below it, it pulled them back towards where the hips stay, the
  knee's front came out through the skirt (two round patches of skin, sitting, from the front).
- knee: the skirt below the knee no longer follows the thigh (it stood out past the knee) nor the shin (the
  hem turned up into a plate when the legs crossed to meditate). It hangs from the knee instead, on a new
  chain of swinging bones per leg (J_Sec_<side>_KneeSkirt<n>), hung from the thigh near the knee and
  straight down at rest: with gravity much stronger than its stiffness (the piece's card gets the chain's
  springs) it falls from the knee whichever way the leg goes. Being straight down already, standing it does
  not move.
- centre: the front of a skirt is two flaps, the left one on the left thigh and the right one on the right.
  Sitting with the knees apart they parted down the middle and the underwear showed from the front. The
  vertices near the middle take both sides' bones, half and half at the middle and less towards the sides,
  so the cloth stretches across the gap between the knees.
"""
import json, math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from pack_library import read_glb, write_glb

SIDES = {'L': 1.0, 'R': -1.0}   # a VRoid body's left is +x

# Lengths below are fractions of the body's thigh (hip joint to knee) so that a girl's skirt is rigged
# like a woman's; {s} in a bone's name is the side, L or R.
# lap: source, the bones of the front on each thigh; share, how much of the front (all its weight but the
#   other flaps') follows them, from none at `from` over the hip joint to all of share at `to` under it;
#   front, only vertices this far in front of the knee or more; full [from, to], over the knee: from `from`
#   down to `to` the share grows on to all (none left on the hips), smoothly; it reaches all where the knee's
#   band starts (knee's top), so the cloth over the knee and the skirt hung from it carry nothing of the hips.
# knee: source, the bones whose weight the skirt below the knee takes from; top, bottom: from top above the
#   knee (nothing moved) to bottom below it (all moved), smoothly; front, only vertices this far in front
#   of the knee (faded over FADE; None: all round the leg); head, where the chain starts at rest [up, forward]
#   from the knee: a sitting body's thigh turns it to just over the knee's front, and the cloth below hangs
#   from there, as far in front of the knee as it stood in front of the head (far enough that the knee
#   does not come through it, not so far that it sticks out); bones, how many, evenly down to the hem;
#   spring, the chain's springs for the card.
# centre: [left bone, right bone] pairs whose weights meet across the middle of the front, and the angle
#   (degrees, round the body's upright axis from straight ahead) over which they go from all one side to all
#   the other.
RIGS = {
    'h820373__F00_002_01_Tops_01': {
        'knee': {'source': ['J_Sec_{s}_SkirtFront1', 'J_Sec_{s}_SkirtFront2', 'J_Sec_{s}_SkirtSide1', 'J_Sec_{s}_SkirtSide2'],
                 'top': 0.15, 'bottom': 0.35, 'front': 0.0, 'head': [-0.1, 0.3], 'bones': 2,
                 'spring': {'stiffness': 0.2, 'gravity': 3.0, 'drag': 0.4, 'radius': 0.02}},
        'lap': {'source': ['J_Sec_{s}_SkirtFront1', 'J_Sec_{s}_SkirtFront2'], 'share': 0.8, 'from': 0.15, 'to': 0.25, 'full': [0.5, 0.15],
                'front': 0.0},
        'centre': {'pairs': [['J_Sec_L_SkirtFront1', 'J_Sec_R_SkirtFront1'], ['J_Sec_L_SkirtFront2', 'J_Sec_R_SkirtFront2'],
                             ['J_Sec_L_KneeSkirt1', 'J_Sec_R_KneeSkirt1'], ['J_Sec_L_KneeSkirt2', 'J_Sec_R_KneeSkirt2']],
                   'angle': 35.0},
    },
    'h815870__N00_001_03_Bottoms_01': {
        'knee': {'source': ['J_Sec_{s}_SkirtFront_01', 'J_Sec_{s}_SkirtSide_01', 'J_Bip_{s}_UpperLeg'],
                 'top': 0.15, 'bottom': 0.35, 'front': 0.0, 'head': [-0.1, 0.3], 'bones': 2,
                 'spring': {'stiffness': 0.2, 'gravity': 3.0, 'drag': 0.4, 'radius': 0.02}},
        'lap': {'source': ['J_Sec_{s}_SkirtFront_01', 'J_Bip_{s}_UpperLeg'], 'share': 0.8, 'from': 0.15, 'to': 0.25, 'full': [0.5, 0.15],
                'front': 0.0},
        'centre': {'pairs': [['J_Sec_L_SkirtFront_01', 'J_Sec_R_SkirtFront_01'],
                             ['J_Sec_L_KneeSkirt1', 'J_Sec_R_KneeSkirt1'], ['J_Sec_L_KneeSkirt2', 'J_Sec_R_KneeSkirt2']],
                   'angle': 35.0},
    },
    'h351327__F00_008_01_Tops_01': {
        'knee': {'source': ['J_Bip_{s}_UpperLeg', 'J_Bip_{s}_LowerLeg', 'J_Sec_{s}_CoatSkirtFront', 'J_Sec_{s}_CoatSkirtBack',
                            'J_Sec_{s}_CoatSkirtSide1', 'J_Sec_{s}_CoatSkirtSide2'],
                 'top': 0.15, 'bottom': 0.35, 'front': None, 'head': [-0.01, 0.13], 'bones': 2,
                 'spring': {'stiffness': 0.2, 'gravity': 3.0, 'drag': 0.4, 'radius': 0.02}},
        'lap': {'source': ['J_Bip_{s}_UpperLeg'], 'share': 0.8, 'from': 0.15, 'to': 0.25, 'full': [0.5, 0.15], 'front': 0.0},
        'centre': {'pairs': [['J_Bip_L_UpperLeg', 'J_Bip_R_UpperLeg'],
                             ['J_Sec_L_KneeSkirt1', 'J_Sec_R_KneeSkirt1'], ['J_Sec_L_KneeSkirt2', 'J_Sec_R_KneeSkirt2']],
                   'angle': 35.0},
    },
}


# ---- the glb ----

def trs(node):
    if 'matrix' in node: return np.array(node['matrix'], float).reshape(4, 4).T
    x, y, z, w = node.get('rotation', [0, 0, 0, 1])
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4); m[:3, :3] = r * np.array(node.get('scale', [1, 1, 1])); m[:3, 3] = node.get('translation', [0, 0, 0])
    return m


def quat(r):
    """A rotation matrix's quaternion (x, y, z, w)."""
    t = np.trace(r)
    if t > 0:
        s = math.sqrt(t + 1) * 2
        q = [(r[2, 1] - r[1, 2]) / s, (r[0, 2] - r[2, 0]) / s, (r[1, 0] - r[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(r))); j, k = (i + 1) % 3, (i + 2) % 3
        s = math.sqrt(1 + r[i, i] - r[j, j] - r[k, k]) * 2
        q = [0.0] * 4
        q[i] = s / 4; q[j] = (r[j, i] + r[i, j]) / s; q[k] = (r[k, i] + r[i, k]) / s; q[3] = (r[k, j] - r[j, k]) / s
    return [float(v) for v in q]


TYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


class Piece:
    """A packed piece's glb: its bones, its skin weights (a vertex by joint matrix) and its rest."""

    def __init__(self, path):
        self.doc, self.bin = read_glb(path)
        d = self.doc
        self.parent = {c: i for i, n in enumerate(d['nodes']) for c in n.get('children', [])}
        self.skin = d['skins'][0]
        self.prims = [p for m in d['meshes'] for p in m['primitives'] if 'JOINTS_0' in p['attributes']]
        self.pos = [self.read(p['attributes']['POSITION']) for p in self.prims]
        self.weights = []
        for p in self.prims:
            j = self.read(p['attributes']['JOINTS_0']).astype(int); w = self.read(p['attributes']['WEIGHTS_0'])
            dense = np.zeros((len(j), max(256, len(self.skin['joints']))))
            for k in range(4): np.add.at(dense, (np.arange(len(j)), j[:, k]), w[:, k])
            self.weights.append(dense)

    def read(self, i):
        a = self.doc['accessors'][i]; v = self.doc['bufferViews'][a['bufferView']]
        n = WIDTH[a['type']]; t = np.dtype(TYPES[a['componentType']])
        o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        stride = v.get('byteStride', 0) or t.itemsize * n
        raw = np.frombuffer(self.bin, np.uint8, (a['count'] - 1) * stride + t.itemsize * n, o)
        out = np.lib.stride_tricks.as_strided(raw, (a['count'], t.itemsize * n), (stride, 1)).copy()
        return out.view(t).reshape(a['count'], n)

    # bones
    def node(self, name):
        for i, n in enumerate(self.doc['nodes']):
            if n.get('name') == name: return i
        return -1

    def joint(self, name):
        i = self.node(name)
        return self.skin['joints'].index(i) if i in self.skin['joints'] else -1

    def joint_names(self):
        return [self.doc['nodes'][i].get('name', '') for i in self.skin['joints']]

    def world(self, i):
        m = trs(self.doc['nodes'][i])
        while i in self.parent:
            i = self.parent[i]; m = trs(self.doc['nodes'][i]) @ m
        return m

    def at(self, name):
        return self.world(self.node(name))[:3, 3]

    def add_bone(self, name, parent, where):
        """A new bone at where (rest, the piece's space), turned like its parent, under parent; its joint."""
        p = self.node(parent)
        local = np.linalg.inv(self.world(p)) @ np.vstack([np.hstack([self.world(p)[:3, :3], np.reshape(where, (3, 1))]), [0, 0, 0, 1]])
        n = {'name': name, 'translation': [float(v) for v in local[:3, 3]]}
        r = local[:3, :3]
        if not np.allclose(r, np.eye(3), atol=1e-7): n['rotation'] = quat(r)
        self.doc['nodes'].append(n)
        i = len(self.doc['nodes']) - 1
        self.doc['nodes'][p].setdefault('children', []).append(i)
        self.parent[i] = p
        self.skin['joints'].append(i)
        # past 256 joints the weights grow a column (save() writes the joints as 16-bit numbers then)
        n = len(self.skin['joints'])
        self.weights = [w if w.shape[1] >= n else np.hstack([w, np.zeros((len(w), n - w.shape[1]))]) for w in self.weights]
        return len(self.skin['joints']) - 1

    # writing
    def save(self, path, extra=None):
        """Writes the piece with its weights and binds; extra: {accessor: (array, component type, type)}, other
        accessors to write anew (a primitive's triangles, say)."""
        d = self.doc
        views = dict(extra or {})
        # new data for the weights and the inverse binds; every other view copied as it was
        for p, dense in zip(self.prims, self.weights):
            top = np.argsort(-dense, axis=1)[:, :4]
            w = np.take_along_axis(dense, top, axis=1)
            w = w / w.sum(axis=1, keepdims=True)
            top[w == 0] = 0
            jt = np.uint8 if len(self.skin['joints']) <= 256 else np.uint16
            views[p['attributes']['JOINTS_0']] = (top.astype(jt), 5121 if jt is np.uint8 else 5123, 'VEC4')
            views[p['attributes']['WEIGHTS_0']] = (w.astype(np.float32), 5126, 'VEC4')
        # the joints' binds kept as they came (the skin's rest), the new bones' worked out from where they are
        old = self.read(self.skin['inverseBindMatrices'])
        ibm = np.array([old[k] if k < len(old) else np.linalg.inv(self.world(i)).T.reshape(16)
                        for k, i in enumerate(self.skin['joints'])], np.float32)
        views[self.skin['inverseBindMatrices']] = (ibm, 5126, 'MAT4')
        used = {a['bufferView'] for k, a in enumerate(d['accessors']) if k not in views and 'bufferView' in a}
        used |= {im['bufferView'] for im in d.get('images', []) if 'bufferView' in im}
        out = bytearray(); new_views = []; remap = {}
        for k in sorted(used):
            v = d['bufferViews'][k]; o = v.get('byteOffset', 0)
            out += b'\0' * (-len(out) % 4)
            nv = dict(v); nv['byteOffset'] = len(out); remap[k] = len(new_views); new_views.append(nv)
            out += self.bin[o:o + v['byteLength']]
        for a in d['accessors']:
            if 'bufferView' in a and a['bufferView'] in remap: a['bufferView'] = remap[a['bufferView']]
        for im in d.get('images', []):
            if 'bufferView' in im: im['bufferView'] = remap[im['bufferView']]
        for k, (arr, ct, typ) in views.items():
            out += b'\0' * (-len(out) % 4)
            data = np.ascontiguousarray(arr).tobytes()
            new_views.append({'buffer': 0, 'byteOffset': len(out), 'byteLength': len(data)})
            out += data
            a = d['accessors'][k]
            a.update({'bufferView': len(new_views) - 1, 'componentType': ct, 'count': len(arr), 'type': typ})
            a.pop('byteOffset', None)
            if ct != 5126: a.pop('normalized', None)
            a.pop('min', None); a.pop('max', None)
        d['bufferViews'] = new_views
        d['buffers'] = [{'byteLength': len(out)}]
        write_glb(path, d, bytes(out))


# ---- the rigging ----

def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def chain_name(side, k):
    return 'J_Sec_%s_KneeSkirt%d' % (side, k)


# the band (a share of the thigh) over which the knee's chain fades from the front of the leg to its side
FADE = 0.25


def hang_from_knee(pc, spec):
    """The skirt below each knee onto a new chain hung from the thigh there (see the module's doc)."""
    added = []
    for side in SIDES:
        hip = pc.at('J_Bip_%s_UpperLeg' % side); knee = pc.at('J_Bip_%s_LowerLeg' % side)
        thigh = hip[1] - knee[1]
        src = [pc.joint(b.format(s=side)) for b in spec['source']]
        src = [j for j in src if j != -1]
        if not src: raise ValueError('%s: no source bone' % side)
        moving = []
        for pos, w in zip(pc.pos, pc.weights):
            t = smooth(knee[1] + spec['top'] * thigh, knee[1] - spec['bottom'] * thigh, pos[:, 1])
            if spec.get('front') is not None:
                # faded over a band, not cut: the front's side edge
                t = t * smooth((spec['front'] - FADE) * thigh, (spec['front'] + FADE) * thigh, pos[:, 2] - knee[2])
            moving.append(t[:, None] * w[:, src])
        sel = np.concatenate([(m.sum(axis=1) > 1e-4) for m in moving])
        allpos = np.concatenate(pc.pos)[sel]
        hem = allpos[:, 1].min()
        head = np.array([allpos[:, 0].mean(), knee[1] + spec['head'][0] * thigh, knee[2] + spec['head'][1] * thigh])
        # the chain straight down from its head, its end bone at the hem
        ys = np.linspace(head[1], hem, spec['bones'] + 1)
        joints = []; parent = 'J_Bip_%s_UpperLeg' % side
        for k in range(spec['bones']):
            joints.append(pc.add_bone(chain_name(side, k + 1), parent, [head[0], ys[k], head[2]]))
            parent = chain_name(side, k + 1)
        pc.add_bone(chain_name(side, spec['bones']) + '_end', parent, [head[0], hem, head[2]])
        # each moved vertex onto the bones by its height: all on a bone at its middle, shared halfway to
        # the next
        mids = (ys[:-1] + ys[1:]) / 2
        for pos, w, m in zip(pc.pos, pc.weights, moving):
            w[:, src] -= m
            total = m.sum(axis=1)
            y = np.clip(pos[:, 1], mids[-1], mids[0])
            for k, j in enumerate(joints):
                share = np.interp(-y, -mids, (np.arange(len(mids)) == k).astype(float))
                w[:, j] += total * share
        added.append((side, chain_name(side, 1)))
    return [dict(spec['spring'], root=r) for _, r in added]


TRUNK = ['J_Bip_C_Hips', 'J_Bip_C_Spine', 'J_Bip_C_Chest', 'J_Bip_C_UpperChest']


def lay_on_lap(pc, spec):
    """The front of the skirt follows the thighs by a share set by its height (see the module's doc)."""
    trunk = [j for j in (pc.joint(b) for b in TRUNK) if j != -1]
    fam = {side: [j for j in (pc.joint(b.format(s=side)) for b in spec['source']) if j != -1] for side in SIDES}
    hip = pc.at('J_Bip_L_UpperLeg'); knee = pc.at('J_Bip_L_LowerLeg'); thigh = hip[1] - knee[1]
    both = fam['L'] + fam['R']
    for pos, w in zip(pc.pos, pc.weights):
        front = pos[:, 2] - knee[2] >= spec['front'] * thigh
        share = spec['share'] * smooth(hip[1] + spec['from'] * thigh, hip[1] - spec['to'] * thigh, pos[:, 1])
        if 'full' in spec:
            # down to the knee the hips' part goes, so the knee's cloth follows the leg whole (see the module's doc)
            top = spec['full'][2] if len(spec['full']) > 2 else 1.0
            share = share + (top - share) * smooth(knee[1] + spec['full'][0] * thigh, knee[1] + spec['full'][1] * thigh, pos[:, 1])
        legs = w[:, both].sum(axis=1); body = w[:, trunk].sum(axis=1); total = legs + body
        sel = front & (total > 1e-6)
        want = share * total
        # the legs' share: scaled as it was, or onto the flap's first bone on the vertex's side if it had none
        none = sel & (legs < 1e-6)
        for side, sign in SIDES.items():
            on = none & (np.sign(pos[:, 0] + 1e-9) == sign)
            w[on, fam[side][0]] = 1e-6
        legs = w[:, both].sum(axis=1)
        k = np.where(sel, want / np.maximum(legs, 1e-12), 1.0)
        w[:, both] *= k[:, None]
        # the trunk's share likewise, onto the hips if it had none
        rest = total - w[:, both].sum(axis=1)
        nobody = sel & (body < 1e-6)
        w[nobody, trunk[0]] = 1e-6
        body = w[:, trunk].sum(axis=1)
        kb = np.where(sel, rest / np.maximum(body, 1e-12), 1.0)
        w[:, trunk] *= kb[:, None]


def meet_in_middle(pc, spec):
    """Each left/right pair's weight shared across the middle of the front (see the module's doc)."""
    half = math.radians(spec['angle'])
    for pos, w in zip(pc.pos, pc.weights):
        ang = np.arctan2(pos[:, 0], pos[:, 2])
        to_left = smooth(-half, half, ang)
        near = (np.abs(ang) < half) & (pos[:, 2] > 0)
        for lb, rb in spec['pairs']:
            l, r = pc.joint(lb), pc.joint(rb)
            if l == -1 or r == -1: continue
            both = w[:, l] + w[:, r]
            w[near, l] = both[near] * to_left[near]
            w[near, r] = both[near] * (1 - to_left[near])
        # a vertex keeps four bones: one shared over more pairs gives its least pair to its greatest, side by
        # side, rather than losing one side of a pair to the cut (it parted from the other side again)
        pairs = [(pc.joint(lb), pc.joint(rb)) for lb, rb in spec['pairs']]
        pairs = [(l, r) for l, r in pairs if l != -1 and r != -1]
        for i in np.nonzero(near & ((w > 0).sum(axis=1) > 4))[0]:
            while (w[i] > 0).sum() > 4:
                held = [(w[i, l] + w[i, r], l, r) for l, r in pairs if w[i, l] + w[i, r] > 0]
                if len(held) < 2: break
                _, l0, r0 = min(held); _, l1, r1 = max(held)
                w[i, l1] += w[i, l0]; w[i, r1] += w[i, r0]; w[i, l0] = w[i, r0] = 0.0


def rig(glb, card_path, spec):
    """Rigs one packed piece in place; False if it was rigged already."""
    pc = Piece(glb)
    if any(n.startswith('J_Sec_L_KneeSkirt') for n in pc.joint_names()): return False
    with open(card_path) as f: card = json.load(f)
    springs = []
    # the share on the thighs first, then the part of it below the knee onto the knee's chain
    if 'lap' in spec: lay_on_lap(pc, spec['lap'])
    if 'knee' in spec: springs += hang_from_knee(pc, spec['knee'])
    if 'centre' in spec: meet_in_middle(pc, spec['centre'])
    pc.save(glb)
    if springs:
        card['springs'] = card.get('springs', []) + springs
        with open(card_path, 'w') as f: json.dump(card, f, ensure_ascii=False, indent=1)
    return True


def main(pack, bodies):
    for body in bodies:
        for piece, spec in RIGS.items():
            glb = os.path.join(pack, body, piece + '.glb')
            if not os.path.exists(glb): continue
            print('RIGGED' if rig(glb, glb[:-4] + '.json', spec) else 'ALREADY', body, piece)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:] or ['hombre', 'mujer', 'nino', 'nina'])
