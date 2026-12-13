"""count_looks.py: counts exactly how many different characters generate.py can draw, without drawing
them: the choices of draw() are multiplied and added, never listed one by one.

Usage: python3 count_looks.py <library dir> [--json]

Two characters are different when anything generate.look() compares differs (body, age, painted beard,
pieces worn in any order, the colours of every piece, skin, eyes, everyday expression). The small random
drift of the hair colour (generate.DRIFT) is left out of the count: a hair colour is its palette colour
(a 3D beard always has the hair's very colour). What the drift would add is printed apart, as a
multiplier. Colours are told apart by their RGB, so two palette names with the same RGB are one colour.
Only what draw() can really give (a chance above 0) is counted.

Everything is read from generate.py (its constants and functions), curation.json and palette.json, so
the count follows the rules when they change; is_valid() checks a drawn character against the same
sets the count is made of, so a test can catch the count and draw() drifting apart.
"""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import generate as g


def rgb_set(d):
    """The distinct colours of a palette section: two names with the same RGB are the same colour."""
    return {tuple(v) for v in d.values()}


def ages_of(body):
    # children are always young; grown-ups get every age the age chances can give
    if body in ('nino', 'nina'): return [0]
    return [a for a, w in enumerate(g.AGE_CHANCE) if w > 0]


class Space:
    """Everything draw() can choose for one body at one age, as sets, and how to count it."""

    def __init__(self, lib, cur, pal, body, age):
        self.lib, self.cur, self.pal, self.body, self.age = lib, cur, pal, body, age
        sex = self.sex = g.BODIES[body]
        # the same filter as draw(): of the body's sex (or both), drawn, harvested for this body and not
        # kept off it ('not_on')
        have = lambda p: os.path.exists(os.path.join(lib, body, p + '.glb'))
        self.pieces = pieces = {n: m for n, m in cur['pieces'].items()
                                if m['sex'] in (sex, 'both') and m.get('generate', True) and have(n)
                                and body not in m.get('not_on', [])}
        by = lambda slot, cls=None: sorted(n for n, m in pieces.items()
                                           if m['slot'] == slot and (cls is None or m.get('class') in cls))
        self.by = by
        # the very hairs draw() chooses among (young_only and sober, whatever the sex); their weights only
        # change how often each comes out, not which can
        self.hairs = [n for n, w in g.hair_choices(pieces, by('hair'), age) if w > 0]
        robes, tops = by('robe'), by('top')
        # the outfits: (pieces, class). The top branch is taken when there are tops and (no robes or
        # random < 0.3); the robe branch when there are robes and (no tops or random >= 0.3): with both
        # kinds each branch has a chance
        self.outfits = []
        if tops:
            for t in tops:
                cls = pieces[t]['class']
                for b in by('bottom', g.NEAR[cls]) or by('bottom'):
                    self.outfits.append(((t, b), cls))
        if robes:
            for r in robes:
                self.outfits.append(((r,), pieces[r]['class']))
        self.shoes = by('shoes')
        self.accessories = by('accessory')
        # hair colours: the greying branch when its chance is above 0, the rest when it is below 1
        hair = set()
        if g.GREY_CHANCE[age] > 0: hair |= {tuple(pal['hair'][n]) for n in g.GREYS[age]}
        if g.GREY_CHANCE[age] < 1: hair |= rgb_set({k: v for k, v in pal['hair'].items() if k != 'canoso'})
        self.hair_rgbs = hair
        # beards as look() sees them: (painted beard, 3D beard piece or None). A 3D beard whose piece
        # this body lacks is drawn as its painted beard alone
        self.beards = {(None, None)}
        self.beard_kinds = {(None, None): False}
        if sex == 'm' and body not in ('nino', 'nina'):
            self.beards = set()
            for k, w in g.BEARDS[age].items():
                if w <= 0: continue
                if k and k.startswith('a__'):
                    opt = (cur['pieces'].get(k, {}).get('paint'), k if k in pieces else None)
                else: opt = (k, None)
                self.beards.add(opt)
        self.skins, self.eyes = rgb_set(pal['skin']), rgb_set(pal['eyes'])
        self.expressions = {k for k, w in g.everyday_expressions(cur, body).items() if w > 0}
        self.trims = rgb_set(pal['trim'])
        self._zones = {}

    def zones(self, p):
        """For zones 2 and 3 of a piece: 'accent' (a second colour of the main colour's group, or a fixed
        shade of it when the group has none apart) or 'trim' (a trim that shows on it), by their share."""
        if p not in self._zones:
            shares = g.zones_of(self.lib, self.body, p)
            self._zones[p] = ['accent' if s > g.TRIM_SHARE else 'trim' for s in shares[1:3]]
        return self._zones[p]

    def mains(self, p, cls):
        """The main colours a piece can take under clothes of class cls."""
        return rgb_set(self.group(p, cls))

    def group(self, p, cls):
        """The palette group draw() takes the piece's main colour (and its accents) from."""
        return g.cloth_group(self.pal, self.pieces[p], p, cls, self.sex)

    def colourings(self, p, cls):
        """How many different colour lists a (non hair, non beard) piece can get: for each main colour,
        every trim that shows on it (generate.trims_for) for each trim zone times every accent
        (generate.accents_for) for each accent zone; an accent zone falling back on a shade adds nothing."""
        if not self.dyed(p): return 1  # keeps its own colours: draw() gives it none
        zones, group, total = self.zones(p), self.group(p, cls), 0
        for m in self.mains(p, cls):
            ways = 1
            for kind in zones:
                ways *= len(g.trims_for(self.pal, list(m))) if kind == 'trim' else max(1, len(g.accents_for(group, list(m))))
            total += ways
        return total

    def dyed(self, p):
        return g.dyed(self.lib, self.body, p)

    def eligible(self, cls, hair, outfit):
        """The accessories that can be worn with this hair and outfit, by place: a place the hair already
        fills (an ornamented hairstyle fills the head) and one that does not fit (generate.accessory_fits:
        a far class, arm wraps under long sleeves, a crown without a bun) are left out."""
        h = self.pieces[hair]
        taken = {'head'} if h.get('ornamented') else set()
        clothes = [self.pieces[p] for p in outfit if self.pieces[p]['slot'] in ('robe', 'top')]
        places = {}
        for a in self.accessories:
            m = self.pieces[a]; place = m.get('place', 'head')
            if place in taken or not g.accessory_fits(m, cls, h, clothes): continue
            places.setdefault(place, []).append(a)
        return places

    def accessory_poly(self, cls, hair, outfit, colours=True):
        """The accessories as a polynomial: coefficient k = the looks with k accessories worn. In draw()
        the accessories come in a random order and each is worn with ACCESSORY_CHANCE unless its place is
        taken, so each place ends with none of its candidates or any single one, whatever the others."""
        poly = [1]
        for place, cands in self.eligible(cls, hair, outfit).items():
            none = 1 if g.ACCESSORY_CHANCE < 1 else 0
            one = sum(self.colourings(a, cls) if colours else 1 for a in cands) if g.ACCESSORY_CHANCE > 0 else 0
            new = [0] * (len(poly) + 1)
            for i, c in enumerate(poly):
                new[i] += c * none; new[i + 1] += c * one
            poly = new
        return poly

    def count(self, colours=True):
        """The characters of this body and age. colours=False counts only which pieces are worn (with
        hair, beard, skin, eyes and expression left out too)."""
        cnt = lambda p, cls: self.colourings(p, cls) if colours else 1
        total = 0
        for outfit, cls in self.outfits:
            out = math.prod(cnt(p, cls) for p in outfit)
            shoes = sum(cnt(s, cls) for s in self.shoes)
            acc = 0
            for h in self.hairs:
                poly = self.accessory_poly(cls, h, outfit, colours)
                acc += sum(poly)
            total += out * shoes * acc
        if not colours: return total * len(self.beards)
        return total * len(self.hair_rgbs) * len(self.beards) * len(self.skins) * len(self.eyes) * len(self.expressions)

    def factors(self):
        return {'hairstyles': len(self.hairs), 'outfits': len(self.outfits), 'shoes': len(self.shoes),
                'accessories': len(self.accessories), 'hair_colours': len(self.hair_rgbs),
                'beards': len(self.beards), 'skins': len(self.skins), 'eyes': len(self.eyes),
                'expressions': len(self.expressions), 'piece_combos': self.count(colours=False)}


# --- the drift: what the random hair drift would add ---------------------------------------------

def drifted(rgb, d):
    """The colours drift() can turn rgb into: the same step from -d to d on every channel, clamped to
    0..255 (past the edge the clamped steps fall together)."""
    return {tuple(max(0, min(255, c + k)) for c in rgb) for k in range(-d, d + 1)}


def drift_union(rgbs, d=None):
    """How many distinct drifted colours the hair colours rgbs give (two hair colours a step apart on
    every channel share drifted values): few enough to list them all."""
    d = g.DRIFT if d is None else d
    return len(set().union(*(drifted(c, d) for c in rgbs))) if rgbs else 0


# --- checking a drawn character against the counted space ----------------------------------------

def in_drift(rgb, base, d=None):
    return tuple(rgb) in drifted(base, g.DRIFT if d is None else d)


def is_valid(c, spaces, d=None):
    """The reasons a character drawn by draw() falls outside the counted space (empty if it is in).
    spaces: {(body, age): Space}."""
    errs = []
    sp = spaces.get((c['body'], c['age']))
    if sp is None: return ['body/age %s/%s not counted' % (c['body'], c['age'])]
    worn = c['pieces']; cols = c['colours']
    hair = worn[0]
    if hair not in sp.hairs: errs.append('hair %s' % hair)
    outfit = next(((o, cls) for o, cls in sp.outfits if tuple(worn[1:1 + len(o)]) == o), None)
    if outfit is None: return errs + ['outfit %s' % worn[1:3]]
    o, cls = outfit
    if cls != c['class']: errs.append('class %s != %s' % (cls, c['class']))
    i = 1 + len(o)
    if worn[i] not in sp.shoes: errs.append('shoes %s' % worn[i])
    rest = worn[i + 1:]
    beard_piece = rest[-1] if rest and sp.pieces.get(rest[-1], {}).get('slot') == 'beard' else None
    accs = rest[:-1] if beard_piece else rest
    if hair not in sp.pieces: return errs
    places = sp.eligible(cls, hair, o)
    used = []
    for a in accs:
        place = next((p for p, cands in places.items() if a in cands), None)
        if place is None: errs.append('accessory %s not eligible' % a)
        used.append(place)
    if len(set(used)) != len(used): errs.append('two accessories in one place %s' % accs)
    if (c.get('beard'), beard_piece) not in sp.beards: errs.append('beard %s' % ((c.get('beard'), beard_piece),))
    base = tuple(sp.pal['hair'][c['names']['hair']])
    if base not in sp.hair_rgbs: errs.append('hair colour %s' % c['names']['hair'])
    if not in_drift(cols[hair][0], base, d): errs.append('hair colour off its drift')
    if beard_piece and cols[beard_piece][0] != cols[hair][0]: errs.append('3D beard not the hair colour')
    for p in worn[1:]:
        if p == beard_piece: continue
        if not sp.dyed(p):
            if cols[p]: errs.append('a colour for undyed %s' % p)
            continue
        main = tuple(cols[p][0])
        if main not in sp.mains(p, cls): errs.append('main colour of %s' % p)
        zones = sp.zones(p)
        if len(cols[p]) != 1 + len(zones): errs.append('zones of %s' % p); continue
        for j, (kind, col) in enumerate(zip(zones, cols[p][1:]), 1):
            if kind == 'accent':
                accents = g.accents_for(sp.group(p, cls), list(main))
                if (list(col) not in accents) if accents else (col != g.shade(list(main), 0.55 if j == 1 else 1.35)):
                    errs.append('accent %s' % p)
            if kind == 'trim' and list(col) not in g.trims_for(sp.pal, list(main)): errs.append('trim %s' % p)
    if tuple(c['skin']) not in sp.skins: errs.append('skin')
    if tuple(c['eyes']) not in sp.eyes: errs.append('eyes')
    if c['expression'] not in sp.expressions: errs.append('expression %s' % c['expression'])
    return errs


# --- the whole count ------------------------------------------------------------------------------

def spaces_of(lib, cur, pal):
    return {(b, a): Space(lib, cur, pal, b, a) for b in sorted(g.BODIES) for a in ages_of(b)}


def count_all(lib, cur, pal):
    """The count per body and age, the total, and the drift multipliers."""
    rows, total, with_drift = [], 0, 0
    for (body, age), sp in spaces_of(lib, cur, pal).items():
        n = sp.count(); total += n
        u = drift_union(sp.hair_rgbs)
        # every choice but the hair colour is the same for every hair colour, so the drift only swaps
        # the count of hair colours for the count of drifted ones (beards take the hair's very colour)
        h = len(sp.hair_rgbs)
        nd = n // h * u
        with_drift += nd
        rows.append({'body': body, 'age': age, 'count': n, **sp.factors(), 'hair_drift': u / h,
                     'count_with_drift': nd})
    # each hair colour on its own: clamping folds the steps past 0 or 255 together
    per_hair = {n: len(drifted(rgb, g.DRIFT)) for n, rgb in pal['hair'].items()}
    return {'rows': rows, 'drift_per_hair': per_hair, 'total': total, 'total_with_drift': with_drift,
            'drift': g.DRIFT, 'drift_unclamped': 2 * g.DRIFT + 1}


def main():
    args = [a for a in sys.argv[1:] if a != '--json']
    if len(args) != 1: sys.exit(__doc__)
    lib = args[0]
    cur, pal = g.load(lib)
    r = count_all(lib, cur, pal)
    if '--json' in sys.argv:
        print(json.dumps(r, indent=1)); return
    cols = ['hairstyles', 'outfits', 'shoes', 'accessories', 'hair_colours', 'beards', 'skins', 'eyes',
            'expressions', 'piece_combos']
    print('%-7s %3s ' % ('body', 'age') + ' '.join('%6s' % c[:6] for c in cols) + ' %24s' % 'characters')
    for row in r['rows']:
        print('%-7s %3d ' % (row['body'], row['age']) + ' '.join('%6d' % row[c] for c in cols)
              + ' %24d' % row['count'])
    print('total %d (%.3e)' % (r['total'], r['total']))
    print('drift %d: each hair colour has up to %d drifted variations' % (r['drift'], r['drift_unclamped']))
    print('clamped at 0/255, per hair colour: ' + ', '.join('%s %d' % kv for kv in r['drift_per_hair'].items()))
    print('clamped at 0/255 and with close hair colours sharing values, per body and age:')
    for row in r['rows']:
        print('  %-7s %d  x%.1f  -> %d (%.3e)' % (row['body'], row['age'], row['hair_drift'],
                                                  row['count_with_drift'], row['count_with_drift']))
    print('total with drift %d (%.3e)' % (r['total_with_drift'], r['total_with_drift']))


if __name__ == '__main__':
    main()
