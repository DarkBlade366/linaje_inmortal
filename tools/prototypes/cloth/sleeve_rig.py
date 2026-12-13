"""Rigs the wide sleeves, in the packed pieces: python3 sleeve_rig.py <pack dir> [body ...]

Runs in the pack chain after skirt_rig.py (and so after pack_library.py) and before cover_skin.py: it
changes only the pieces named in SLEEVES, in place, and only their bones and skin weights. Every vertex
stays where it was at rest. Running it again leaves a rigged piece alone.

Why: a wide sleeve's bag (the cloth that hangs from the forearm, VRoid's furisode sleeve) came bound
whole to the forearm and the hand, with no swinging bone. Harvested in the T pose it stands out behind
the forearm, as deep as the forearm is long or more, and it turned with the forearm as if it were a
board: in the salute (forearms level before the chest) the bags stood up along the forearms, past the
hands and up to the mouth; meditating they lay flat out to the sides like plates.

What it does to a piece: the part of each sleeve's bag that stands out of the tube round the arm goes onto
CHAINS new chains of swinging bones (J_Sec_<side>_SleeveBag<k>_<n>), hung from the forearm one beside the
other along it, each running at rest from the tube's edge out to the bag's edge, the way the bag stands
out. The viewer (wardrobe.gd build_springs) gives them gravity well over their stiffness and the body's
capsules and the floor to meet, so the bag falls from the forearm whichever way the arm goes, as a real
sleeve does. Each chain is a strand: the bag folds along the forearm between strands instead of
turning round one point.

Lengths are fractions of the body's forearm (elbow to wrist), so that a child's sleeve is rigged like a
grown-up's.
"""
import json, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from skirt_rig import Piece, smooth, SIDES

# The wide sleeves (the bag stands out of the arm as far as the forearm is long, or more): measured on the
# pack, the deepest bag behind the forearm over the forearm's length (hombre/mujer; children alike):
#   h851100 Túnica de inmortal en capas (hombre, nino) 1.78; h435323 Hanfu bordado (mujer, nina) 1.61;
#   h351327 Túnica con falda-pantalón (mujer, nina) 1.54; h303920 Túnica con sobretodo (hombre, nino) 1.10.
# The next ones (h463238 0.92, h758855 0.86, h419159 0.79) are a forearm's width or two of cloth round the
# arm, which turns with it as a tube does.
SLEEVES = ['h851100__N00_007_01_Tops_01', 'h435323__N00_007_03_Tops_01', 'h351327__F00_008_01_Tops_01',
           'h303920__N00_007_01_Tops_01']

# inner, outer: how far out of the forearm's line the cloth starts to leave the forearm and has left it all,
#   smoothly: the tube round the arm stays on the arm.
# side: over how far either side of the arm (out of the bag's way) the cloth goes from one way's strands to
#   the other's.
# chains: how many strands along the forearm; bones: how many bones on each.
# spring: the chains' springs for the card.
SPEC = {'inner': 0.3, 'outer': 0.6, 'side': 0.2, 'chains': 3, 'bones': 2,
        'spring': {'stiffness': 0.3, 'gravity': 3.0, 'drag': 0.5, 'radius': 0.02}}

# The two ways out of the forearm the cloth hangs on strands: the bag's (behind the forearm at rest) and the
# other side's (in front of it), where the cuff opens round the hand, the other half of the bag's
# opening: on the hand, that half stood up round the hands to the chin in the salute. Name, sign.
WAYS = (('', 1.0), ('Front', -1.0))

# the bones whose weight the bag takes from: the forearm, the hand and its fingers ({s}: L or R)
ARM = ('J_Bip_{s}_LowerArm', 'J_Bip_{s}_Hand')
FINGERS = ('Thumb', 'Index', 'Middle', 'Ring', 'Little')


def chain_name(side, k, n, way=''):
    return 'J_Sec_%s_SleeveBag%s%d_%d' % (side, way, k, n)


def source(pc, side):
    """The arm's joints below the elbow on that side: forearm, hand, fingers."""
    out = [pc.joint(b.format(s=side)) for b in ARM]
    pre = 'J_Bip_%s_' % side
    out += [k for k, n in enumerate(pc.joint_names()) if n.startswith(pre) and any(f in n for f in FINGERS)]
    return [j for j in out if j != -1]


def strands(pc, side, spec, elbow, axis, way, sel_along, reach, name):
    """spec['chains'] strands of spec['bones'] bones on the forearm, evenly over sel_along (the moving
    cloth's span along the forearm from the elbow), each from the tube's edge (inner) out to reach along
    way; their places along the forearm, their depths and their joints."""
    fl = np.linalg.norm(pc.at('J_Bip_%s_Hand' % side) - elbow)
    lo, hi = sel_along.min(), sel_along.max()
    at = lo + (hi - lo) * (np.arange(spec['chains']) + 0.5) / spec['chains']
    ds = np.linspace(spec['inner'] * fl, reach, spec['bones'] + 1)
    joints = []
    for k in range(spec['chains']):
        row = []; parent = 'J_Bip_%s_LowerArm' % side
        base = elbow + at[k] * axis
        for n in range(spec['bones']):
            row.append(pc.add_bone(chain_name(side, k + 1, n + 1, name), parent, base + ds[n] * way))
            parent = chain_name(side, k + 1, n + 1, name)
        pc.add_bone(chain_name(side, k + 1, spec['bones'], name) + '_end', parent, base + reach * way)
        joints.append(row)
    return at, ds, joints


def side_share(spec, fl, d):
    """How much of a vertex goes to the strands of one way, by how far it is that way out of the forearm's
    line (d): all of it well that way, none well the other, half and half at the sides of the arm; with
    the other way's share it makes one."""
    return smooth(-spec['side'] * fl, spec['side'] * fl, d)


def hang_from_forearm(pc, spec):
    """Each sleeve's bag onto its chains (see the module's doc); the springs for the card."""
    springs = []
    for side in SIDES:
        if pc.joint('J_Bip_%s_LowerArm' % side) == -1 or pc.joint('J_Bip_%s_Hand' % side) == -1:
            raise ValueError('%s: no forearm or hand' % side)
        elbow = pc.at('J_Bip_%s_LowerArm' % side); wrist = pc.at('J_Bip_%s_Hand' % side)
        axis = wrist - elbow; fl = np.linalg.norm(axis); axis = axis / fl
        src = source(pc, side)
        allpos = np.concatenate(pc.pos); allw = np.concatenate(pc.weights)
        held = allw[:, src].sum(axis=1)
        off = allpos - elbow; along = off @ axis; across = off - along[:, None] * axis
        # the bag's way: where the cloth held by the forearm stands out furthest from it
        far = (held > 0.5) & (np.linalg.norm(across, axis=1) > spec['outer'] * fl)
        if not far.any(): raise ValueError('%s: no bag' % side)
        bag = across[far].mean(axis=0); bag /= np.linalg.norm(bag)
        rigs = []
        r_all = np.linalg.norm(across, axis=1)
        for name, sign in WAYS:
            way = sign * bag
            sel = (held * smooth(spec['inner'] * fl, spec['outer'] * fl, r_all) * side_share(spec, fl, across @ way)) > 1e-4
            # no cloth out of the tube on that side: nothing to hang
            if not sel.any(): continue
            at, ds, joints = strands(pc, side, spec, elbow, axis, way, along[sel], r_all[sel].max(), name)
            springs += [dict(spec['spring'], root=chain_name(side, k + 1, 1, name)) for k in range(spec['chains'])]
            rigs.append((way, at, ds, joints))
        # each vertex's moving share (by how far out of the forearm's line it is, whichever way) onto the
        # strands of its side (shared across the sides of the arm), by where it is along the forearm (all on a
        # strand at it, shared between two between them) and down each strand by how far out it is (likewise)
        for pos, w in zip(pc.pos, pc.weights):
            o = pos - elbow; a = o @ axis; o = o - a[:, None] * axis; r = np.linalg.norm(o, axis=1)
            held_w = w[:, src].copy()
            out = smooth(spec['inner'] * fl, spec['outer'] * fl, r)
            for way, at, ds, joints in rigs:
                moving = held_w * (out * side_share(spec, fl, o @ way))[:, None]
                w[:, src] -= moving
                total = moving.sum(axis=1)
                mids = (ds[:-1] + ds[1:]) / 2
                ac = np.clip(a, at[0], at[-1]); dc = np.clip(r, mids[0], mids[-1])
                for k in range(len(joints)):
                    sa = np.interp(ac, at, (np.arange(len(joints)) == k).astype(float))
                    for n in range(len(joints[k])):
                        sd = np.interp(dc, mids, (np.arange(len(joints[k])) == n).astype(float))
                        w[:, joints[k][n]] += total * sa * sd
    return springs


def rig(glb, card_path, spec=SPEC):
    """Rigs one packed piece in place; False if it was rigged already."""
    pc = Piece(glb)
    if any('SleeveBag' in n for n in pc.joint_names()): return False
    with open(card_path) as f: card = json.load(f)
    springs = hang_from_forearm(pc, spec)
    pc.save(glb)
    card['springs'] = card.get('springs', []) + springs
    with open(card_path, 'w') as f: json.dump(card, f, ensure_ascii=False, indent=1)
    return True


def main(pack, bodies):
    for body in bodies:
        for piece in SLEEVES:
            glb = os.path.join(pack, body, piece + '.glb')
            if not os.path.exists(glb): continue
            print('RIGGED' if rig(glb, glb[:-4] + '.json') else 'ALREADY', body, piece)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:] or ['hombre', 'mujer', 'nino', 'nina'])
