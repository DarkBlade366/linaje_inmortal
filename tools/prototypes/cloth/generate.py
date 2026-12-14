"""generate.py: draws random characters from the curated pieces (curation.json) and the palette
(palette.json), and writes them as a list the viewer can dress and photograph.

Usage: python3 generate.py <library dir> <count> <seed> <out.json> [<reserved.json>] [--body B] [--age A]
  --body hombre|mujer|nino|nina and --age 0|1|2 (0 young, 1 grown, 2 old; children are only 0) fix the
  body or the age of everyone drawn; left out, they are drawn with chances of their own for this group
  (group_chances(): every run is one group, a village or a fair, so no two groups come out alike).

Every character gets a body (man, woman, boy, girl), a hairstyle of its sex, either a robe or a top with
a bottom of a nearby class, shoes of its sex, maybe an accessory, colours for its hair, skin, eyes and
every colour zone of its clothes, an everyday expression (never one with the mouth open), and an age:
grown-ups and the old get wrinkles, more grey hair, soberer hairstyles and, the men, beards (painted on
the face or 3D). No two
characters drawn share the same look, nor the one reserved for the protagonist.
"""
import json, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
BODIES = {'hombre': 'm', 'mujer': 'f', 'nino': 'm', 'nina': 'f'}
CHILDREN = ('nino', 'nina')
# how often each body is drawn when the caller does not say (the author's choice). Each group drawn
# together (a village, a fair, one run of this script) takes its own share in these ranges, the women the
# rest (35 to 51 %): drawn per character, a range would only ever give its middle. With the four alike,
# half were children; in the game a family's children are set by the family, passing the body
BODY_RANGE = {'hombre': (0.45, 0.57), 'nino': (0.02, 0.04), 'nina': (0.02, 0.04)}
CLASSES = ['rags', 'work', 'common', 'martial', 'fine']
NEAR = {'rags': ['rags', 'work'], 'work': ['rags', 'work', 'common'], 'common': ['work', 'common', 'martial', 'fine'],
        'martial': ['common', 'martial'], 'fine': ['common', 'fine']}
ACCESSORY_CHANCE = 0.25
# an accessory that would stand out if a quarter of the men wore it (the official's round hat) says its own,
# smaller chance in curation.json ('chance')


def accessory_chance(m):
    """How often an accessory (its curation entry m) is put on when it fits and its place is free."""
    c = m.get('chance', ACCESSORY_CHANCE)
    if isinstance(c, bool) or not isinstance(c, (int, float)) or not 0 < c <= 1:
        raise ValueError('an accessory chance is a number over 0 and at most 1: %r' % (c,))
    return c
# a share of everyone's hair is drawn off its colour a little, so two black-haired people are not the
# same black
DRIFT = 18


def curation_path():
    """curation.json, or the copy CLOTH_CURATION names: add_piece.py tries a new piece on a copy of it."""
    return os.environ.get('CLOTH_CURATION') or os.path.join(HERE, 'curation.json')


def load(lib):
    with open(curation_path()) as f: cur = json.load(f)
    with open(os.path.join(HERE, 'palette.json')) as f: pal = json.load(f)
    return cur, pal


def zones_of(lib, body, piece):
    """The colour zones of a piece's main texture (from dye_zones.py): the share of the cloth each
    covers, biggest first; a trim texture's zone (a belt apart) is one more, of share 0."""
    p = os.path.join(lib, body, 'dye', piece + '__dye.json')
    if not os.path.exists(p): return [1.0]
    with open(p) as f: imgs = [v for v in json.load(f)['images'].values() if not v.get('keep')]
    if not imgs: return [1.0]
    main = max([v for v in imgs if not v.get('trim')] or imgs, key=lambda v: len(v['zones']))
    shares = [z['share'] for z in main['zones']] or [1.0]
    # a texture that is all trim (a belt made as its own material, retouch_dye.py trim) paints in the zone it
    # names: past the main texture's zones it adds one, a trim of no share of the cloth
    for t in {v['trim'] for v in imgs if v.get('trim')}:
        if t == len(shares): shares.append(0.0)
    return shares


def dyed(lib, body, piece):
    """Whether the piece has a texture the game dyes: the bamboo hat, the crown and the hairpin keep
    their own colours, and a colour drawn for them would show nowhere."""
    p = os.path.join(lib, body, 'dye', piece + '__dye.json')
    if not os.path.exists(p): return True  # harvested and never mapped: dyed whole, as zones_of says
    with open(p) as f: return any(not v.get('keep') for v in json.load(f)['images'].values())


# a second or third zone bigger than this is a pattern (flowers, ink, an overcoat's lapels), not a trim:
# it is painted in a second colour of the cloth's group (accents_for)
TRIM_SHARE = 0.2
# a trim at least this far from the cloth it edges (CIELAB distance): a gold trim on a gold robe, a white
# one on a white robe, did not show
TRIM_APART = 25


def lab(rgb):
    """CIELAB of an sRGB colour (D65), to tell how far apart two colours look."""
    def lin(u):
        u /= 255; return u / 12.92 if u <= 0.04045 else ((u + 0.055) / 1.055) ** 2.4
    r, g, b = map(lin, rgb)
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089
    f = lambda t: t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))


def apart(a, b):
    """How far apart two colours look (CIELAB distance; about 2 is the least an eye tells)."""
    la, lb = lab(a), lab(b)
    return sum((u - v) ** 2 for u, v in zip(la, lb)) ** 0.5


def cloth_group(pal, m, p, cls, sex):
    """The palette group a piece's main colour is drawn from: men's and boys' shoes from shoes_m, any
    other piece from its class's cloth (or the clothes' class)."""
    # men's and boys' shoes in sober leathers and dark cloths: a pale or pink one read as a woman's
    if m['slot'] == 'shoes' and sex == 'm': return pal['shoes_m']
    k = m.get('class', cls)
    return pal['cloth'][k if k in pal['cloth'] else cls]


def accents_for(group, main):
    """The second colours of a big pattern zone (flowers, an overcoat's lapels): the colours of the main
    colour's own group that stand apart from it, in the palette's order. A shade of the main colour read
    as dirt on printed cloths (the author chose a second colour)."""
    return [list(c) for c in group.values() if apart(c, main) >= TRIM_APART]


def zone_colour(pal, group, main, i, share, choose):
    """The colour of zone i (1 or 2 after the main) with this share: a big zone takes an accent (a shade
    of the main if its group has no colour apart), a small one a trim; choose picks one of a list."""
    if share > TRIM_SHARE:
        accents = accents_for(group, main)
        return list(choose(accents)) if accents else shade(main, 0.55 if i == 1 else 1.35)
    return list(choose(trims_for(pal, main)))


def trims_for(pal, main):
    """The trims that show on a cloth of this colour, in the palette's order; should none, the one that
    shows most (a palette changed by hand never leaves a trim zone without a colour)."""
    shows = [list(t) for t in pal['trim'].values() if apart(t, main) >= TRIM_APART]
    return shows or [list(max(pal['trim'].values(), key=lambda t: apart(t, main)))]


def shade(rgb, k):
    return [max(0, min(255, int(c * k))) for c in rgb]


def drift(rgb, rng):
    """The hair a little lighter or darker: the same step on every channel, so its hue stays. A step
    drawn per channel turned white hair lilac and grey hair pink or green."""
    k = rng.randint(-DRIFT, DRIFT)
    return [max(0, min(255, c + k)) for c in rgb]


def pick(rng, d):
    k = rng.choice(sorted(d)); return k, d[k]


# how old someone looks, as the game will set it from the time spent without reaching a new realm:
# 0 young, 1 grown (the first wrinkles), 2 old (deep wrinkles, grey hair, long beards); drawn here
# with these chances until the game decides it
# among the grown-ups of a group, the grown and the old within these ranges, the young the rest
AGE_RANGE = {1: (0.20, 0.30), 2: (0.10, 0.20)}
REST = 'mujer'


def middle(r):
    return (r[0] + r[1]) / 2


def rest_of(shares, rest):
    """The shares with the one left out of the ranges taking what remains."""
    out = dict(shares); out[rest] = 1.0 - sum(shares.values()); return out


# a character drawn alone, outside any group, takes the middle of every range
BODY_CHANCE = rest_of({b: middle(r) for b, r in BODY_RANGE.items()}, REST)
AGE_CHANCE = [rest_of({a: middle(r) for a, r in AGE_RANGE.items()}, 0)[a] for a in (0, 1, 2)]


def group_chances(rng):
    """The shares of one group: each body and age in its range, drawn evenly; the women and the young
    take the rest. Returns (body chances, age chances), to pass to draw()."""
    bodies = rest_of({b: rng.uniform(*r) for b, r in sorted(BODY_RANGE.items())}, REST)
    ages = rest_of({a: rng.uniform(*r) for a, r in sorted(AGE_RANGE.items())}, 0)
    return bodies, [ages[a] for a in (0, 1, 2)]
# the plain look the review sheets (review_sheets.py, add_piece.py) show one thing at a time on: pieces
# every body of the sex can wear (h154076's hair is kept off the girl, 'not_on')
PLAIN_LOOK = {'m': {'hair': 'h671560__hair', 'robe': 'h452488__N00_007_01_Tops_01', 'shoes': 'o10__N00_002_01_Shoes_01'},
              'f': {'hair': 'h452488__hair', 'robe': 'h226465__N00_007_01_Tops_01', 'shoes': 'h598057__F00_001_01_Shoes_01'}}
# the beards of a man of each age, with their chances: none, painted on the face (shadow, short,
# full), or a 3D one hanging from the chin (curation.json, slot beard)
BEARDS = {0: {None: 0.85, 'shadow': 0.15},
          1: {None: 0.45, 'shadow': 0.15, 'short': 0.15, 'full': 0.10, 'a__beard_bushy': 0.08,
              'a__beard_moustache_goatee': 0.07},
          2: {None: 0.20, 'short': 0.12, 'full': 0.18, 'a__beard_immortal': 0.22, 'a__beard_bushy': 0.14,
              'a__beard_moustache_goatee': 0.14}}
# grey hair: how likely at each age, and its shades at each age (the grown only begin to grey). Raised in
# block 6 (from 0.25 and 0.8) so age shows in the old women, whose faces their hair often frames
GREY_CHANCE = [0.0, 0.35, 0.9]
GREYS = {1: ['canoso'], 2: ['canoso', 'plateado', 'blanco']}


# sober hairstyles ('sober' in curation.json: tied back, or plain and neat) for the old: from this age on
# only those are drawn, when the body has any (the men's hairs, all short, carry no mark and stay as they
# are); at the ages in SOBER_WEIGHT they weigh that much against one for any other hairstyle
SOBER_FROM = 2
SOBER_WEIGHT = {1: 2.0}


def hair_choices(pieces, names, age):
    """The hairstyles someone of this age may draw among names (the body's hairs, their curation entries
    in pieces), with their weights: never a girlish one (young_only) past youth; at SOBER_FROM or older
    only the sober ones, if there are any; at an age in SOBER_WEIGHT the sober ones weigh more."""
    hairs = [n for n in names if not (age > 0 and pieces[n].get('young_only'))]
    sober = [n for n in hairs if pieces[n].get('sober')]
    if age >= SOBER_FROM and sober: return [(n, 1.0) for n in sober]
    w = SOBER_WEIGHT.get(age, 1.0)
    return [(n, w if pieces[n].get('sober') else 1.0) for n in hairs]


def weighted(rng, d):
    keys = list(d)
    return rng.choices(keys, weights=[d[k] for k in keys])[0]


def accessory_fits(m, cls, hair, clothes):
    """Whether an accessory (its curation entry m) may be worn with this hair and these clothes (the
    entries of the robe or top worn), whatever its place: not one of a class far from the clothes' (a
    martial ornament on a fine robe); not arm wraps under long sleeves, where they would not show
    (clothes are long-sleeved unless curation says 'sleeves': 'short' or 'none'); not an ornament made to
    sit on a bun ('needs': 'bun', the topknot crown) on a hairstyle with none ('bun'); not a hat ('hat') on a
    hairstyle it does not go over ('no_hat': a ponytail born under its crown comes out through it, a shaved
    head leaves the crown's inside showing at the temples)."""
    if 'class' in m and m['class'] not in NEAR[cls]: return False
    if m.get('place') == 'arms' and any(c.get('sleeves', 'long') == 'long' for c in clothes): return False
    if m.get('needs') == 'bun' and not hair.get('bun'): return False
    if m.get('hat') and hair.get('no_hat'): return False
    return True


def check_body_age(body=None, age=None):
    """Refuses a body or an age draw() cannot give, before anything is drawn."""
    if body is not None and body not in BODIES:
        raise ValueError('body %r: one of %s' % (body, ', '.join(sorted(BODIES))))
    if age is not None and (type(age) is not int or age not in range(len(AGE_CHANCE))):
        raise ValueError('age %r: 0 young, 1 grown or 2 old' % (age,))
    if body in CHILDREN and age not in (None, 0):
        raise ValueError('a child (%s) is only young: age %r' % (body, age))


def everyday_expressions(cur, body):
    """The everyday expressions this body is drawn with and their weights: those of the curation, less
    the ones kept off it because they open its mouth there (curation expressions.not_on)."""
    off = cur['expressions'].get('not_on', {})
    ex = {k: w for k, w in cur['expressions']['everyday'].items() if body not in off.get(k, ()) and w > 0}
    if not ex: raise ValueError('no everyday expression left for body %r' % body)
    return ex


def draw(lib, cur, pal, rng, age=None, body=None, chances=None):
    """One character. body and age, when given, are kept; otherwise drawn with the group's chances
    (group_chances()) or, alone, with BODY_CHANCE and AGE_CHANCE (an age given alone is for the grown-ups:
    only they are drawn then)."""
    check_body_age(body, age)
    body_chance, age_chance = chances or (BODY_CHANCE, AGE_CHANCE)
    if body is None:
        bodies = [b for b in sorted(body_chance) if age in (None, 0) or b not in CHILDREN]
        body = rng.choices(bodies, weights=[body_chance[b] for b in bodies])[0]
    sex = BODIES[body]
    child = body in CHILDREN
    if child: age = 0
    elif age is None: age = rng.choices([0, 1, 2], weights=age_chance)[0]
    have = lambda p: os.path.exists(os.path.join(lib, body, p + '.glb'))
    pieces = {n: m for n, m in cur['pieces'].items()
              if m['sex'] in (sex, 'both') and m.get('generate', True) and have(n) and body not in m.get('not_on', [])}
    by = lambda slot, cls=None: sorted(n for n, m in pieces.items() if m['slot'] == slot and (cls is None or m.get('class') in cls))
    hairs = hair_choices(pieces, by('hair'), age)
    if len({w for _, w in hairs}) == 1: worn = [rng.choice([n for n, _ in hairs])]
    else: worn = [rng.choices([n for n, _ in hairs], weights=[w for _, w in hairs])[0]]
    robes, tops = by('robe'), by('top')
    if tops and (not robes or rng.random() < 0.3):
        top = rng.choice(tops); cls = pieces[top]['class']
        bottoms = by('bottom', NEAR[cls]) or by('bottom')
        worn += [top, rng.choice(bottoms)]
    else:
        top = rng.choice(robes); cls = pieces[top]['class']; worn.append(top)
    worn.append(rng.choice(by('shoes')))
    # accessories: at most one in each place (head, face, waist, arms), each only where it fits
    # (accessory_fits); a hairstyle with its own ornaments takes no more on the head
    taken = set()
    if cur['pieces'][worn[0]].get('ornamented'): taken.add('head')
    clothes = [pieces[p] for p in worn[1:] if pieces[p]['slot'] in ('robe', 'top')]
    for a in rng.sample(by('accessory'), len(by('accessory'))):
        m = pieces[a]; place = m.get('place', 'head')
        if place in taken or not accessory_fits(m, cls, pieces[worn[0]], clothes): continue
        if rng.random() < accessory_chance(m):
            worn.append(a); taken.add(place)
    if rng.random() < GREY_CHANCE[age]:
        hair_name = rng.choice(GREYS[age]); hair_rgb = pal['hair'][hair_name]
    else:
        # greying is only by the chance above; silver and white stay for the young too, as the
        # striking colours of cultivators they are, but nobody young is drawn greying
        hair_name, hair_rgb = pick(rng, {k: v for k, v in pal['hair'].items() if k != 'canoso'})
    beard = beard_paint = None
    if sex == 'm' and not child:
        beard = weighted(rng, BEARDS[age])
        if beard and beard.startswith('a__'):
            if beard in pieces: worn.append(beard)
            # the beard painted under it stays even if this body has no 3D one (none for a beard not curated)
            beard_paint = cur['pieces'].get(beard, {}).get('paint')
        else: beard_paint = beard
    skin_name, skin_rgb = pick(rng, pal['skin'])
    eyes_name, eyes_rgb = pick(rng, pal['eyes'])
    colours = {worn[0]: [drift(hair_rgb, rng)]}
    for p in worn[1:]:
        if pieces[p]['slot'] == 'beard':
            # the very colour of the hair: drifted apart, hair, 3D beard and painted beard were three shades
            colours[p] = [list(colours[worn[0]][0])]; continue
        if not dyed(lib, body, p):
            colours[p] = []; continue
        group = cloth_group(pal, pieces[p], p, cls, sex)
        main = pick(rng, group)[1]
        shares = zones_of(lib, body, p)
        colours[p] = [main] + [zone_colour(pal, group, main, i, share, rng.choice)
                               for i, share in enumerate(shares[1:3], 1)]
    ex = everyday_expressions(cur, body)
    expr = rng.choices(sorted(ex), weights=[ex[k] for k in sorted(ex)])[0]
    out = {'body': body, 'sex': sex, 'class': cls, 'age': age, 'pieces': worn, 'colours': colours,
           'skin': skin_rgb, 'eyes': eyes_rgb, 'expression': expr,
           'names': {'hair': hair_name, 'skin': skin_name, 'eyes': eyes_name}}
    if beard_paint: out['beard'] = beard_paint
    return out


def look(c):
    """What makes two characters look the same: the same body, age, beard, pieces (in any order: the
    accessories are drawn in a random one), colours, skin, eyes and expression."""
    return json.dumps([c['body'], c['age'], c.get('beard'), sorted(c['pieces']), c['colours'], c['skin'], c['eyes'],
                       c['expression']], sort_keys=True)


def parse_args(argv):
    """The positional arguments and the --body / --age options, checked."""
    args, opts, i = [], {'body': None, 'age': None}, 0
    while i < len(argv):
        a = argv[i]
        if a in ('--body', '--age'):
            if i + 1 >= len(argv): raise ValueError('%s needs a value' % a)
            v = argv[i + 1]
            if a == '--age':
                if not v.isdigit(): raise ValueError('age %r: 0 young, 1 grown or 2 old' % v)
                v = int(v)
            opts[a[2:]] = v; i += 2
        else:
            args.append(a); i += 1
    if len(args) not in (4, 5): raise ValueError(__doc__.split('\n\n')[1])
    check_body_age(opts['body'], opts['age'])
    return args, opts


def main():
    try: args, opts = parse_args(sys.argv[1:])
    except ValueError as e: sys.exit('generate.py: %s' % e)
    lib, count, seed, out = args[0], int(args[1]), int(args[2]), args[3]
    reserved = set()
    if len(args) > 4 and os.path.exists(args[4]):
        with open(args[4]) as f: reserved.add(look(json.load(f)))
    cur, pal = load(lib)
    rng = random.Random(seed)
    chances = group_chances(rng)
    people, seen = [], set(reserved)
    tries = 0
    while len(people) < count and tries < count * 50:
        tries += 1
        c = draw(lib, cur, pal, rng, opts['age'], opts['body'], chances)
        if look(c) in seen: continue
        seen.add(look(c)); people.append(c)
    with open(out, 'w') as f: json.dump(people, f, ensure_ascii=False, indent=1)
    print(len(people), 'characters drawn in', tries, 'tries; this group:',
          ', '.join('%s %.1f %%' % (b, 100 * w) for b, w in sorted(chances[0].items())) + ';',
          'young, grown, old among the grown-ups:', ', '.join('%.1f %%' % (100 * w) for w in chances[1]))


if __name__ == '__main__':
    main()
