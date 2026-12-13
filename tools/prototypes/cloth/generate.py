"""generate.py: draws random characters from the curated pieces (curation.json) and the palette
(palette.json), and writes them as a list the viewer can dress and photograph.

Usage: python3 generate.py <library dir> <count> <seed> <out.json> [<reserved.json>] [--body B] [--age A]
  --body hombre|mujer|nino|nina and --age 0|1|2 (0 young, 1 grown, 2 old; children are only 0) fix the
  body or the age of everyone drawn; left out, they are drawn with BODY_CHANCE and AGE_CHANCE.

Every character gets a body (man, woman, boy, girl), a hairstyle of its sex, either a robe or a top with
a bottom of a nearby class, shoes of its sex, maybe an accessory, colours for its hair, skin, eyes and
every colour zone of its clothes, an everyday expression (never one with the mouth open), and an age:
grown-ups and the old get wrinkles, more grey hair and, the men, beards (painted on the face or 3D). No two
characters drawn share the same look, nor the one reserved for the protagonist.
"""
import json, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
BODIES = {'hombre': 'm', 'mujer': 'f', 'nino': 'm', 'nina': 'f'}
CHILDREN = ('nino', 'nina')
# how often each body is drawn when the caller does not say (the author's choice): 8 % children (with the
# four alike, half were) and ten points more men than women; in the game a family's children are set by
# the family, passing the body
BODY_CHANCE = {'hombre': 0.51, 'mujer': 0.41, 'nino': 0.04, 'nina': 0.04}
CLASSES = ['rags', 'work', 'common', 'martial', 'fine']
NEAR = {'rags': ['rags', 'work'], 'work': ['rags', 'work', 'common'], 'common': ['work', 'common', 'martial', 'fine'],
        'martial': ['common', 'martial'], 'fine': ['common', 'fine']}
ACCESSORY_CHANCE = 0.25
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
    covers, biggest first."""
    p = os.path.join(lib, body, 'dye', piece + '__dye.json')
    if not os.path.exists(p): return [1.0]
    with open(p) as f: imgs = [v for v in json.load(f)['images'].values() if not v.get('keep')]
    if not imgs: return [1.0]
    main = max(imgs, key=lambda v: len(v['zones']))
    return [z['share'] for z in main['zones']] or [1.0]


def dyed(lib, body, piece):
    """Whether the piece has a texture the game dyes: the bamboo hat, the crown and the hairpin keep
    their own colours, and a colour drawn for them would show nowhere."""
    p = os.path.join(lib, body, 'dye', piece + '__dye.json')
    if not os.path.exists(p): return True  # harvested and never mapped: dyed whole, as zones_of says
    with open(p) as f: return any(not v.get('keep') for v in json.load(f)['images'].values())


# a second or third zone bigger than this is a pattern (flowers, ink), not a trim: it is painted in a
# shade of the cloth's own colour, or it would look like stains
TRIM_SHARE = 0.2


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
AGE_CHANCE = [0.6, 0.25, 0.15]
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
# grey hair: how likely at each age, and its shades at each age (the grown only begin to grey)
GREY_CHANCE = [0.0, 0.25, 0.8]
GREYS = {1: ['canoso'], 2: ['canoso', 'plateado', 'blanco']}


def weighted(rng, d):
    keys = list(d)
    return rng.choices(keys, weights=[d[k] for k in keys])[0]


def accessory_fits(m, cls, hair, clothes):
    """Whether an accessory (its curation entry m) may be worn with this hair and these clothes (the
    entries of the robe or top worn), whatever its place: not one of a class far from the clothes' (a
    martial ornament on a fine robe); not arm wraps under long sleeves, where they would not show
    (clothes are long-sleeved unless curation says 'sleeves': 'short' or 'none'); not an ornament made to
    sit on a bun ('needs': 'bun', the topknot crown) on a hairstyle with none ('bun')."""
    if 'class' in m and m['class'] not in NEAR[cls]: return False
    if m.get('place') == 'arms' and any(c.get('sleeves', 'long') == 'long' for c in clothes): return False
    if m.get('needs') == 'bun' and not hair.get('bun'): return False
    return True


def check_body_age(body=None, age=None):
    """Refuses a body or an age draw() cannot give, before anything is drawn."""
    if body is not None and body not in BODIES:
        raise ValueError('body %r: one of %s' % (body, ', '.join(sorted(BODIES))))
    if age is not None and (type(age) is not int or age not in range(len(AGE_CHANCE))):
        raise ValueError('age %r: 0 young, 1 grown or 2 old' % (age,))
    if body in CHILDREN and age not in (None, 0):
        raise ValueError('a child (%s) is only young: age %r' % (body, age))


def draw(lib, cur, pal, rng, age=None, body=None):
    """One character. body and age, when given, are kept; otherwise drawn with BODY_CHANCE and
    AGE_CHANCE (an age given alone is for the grown-ups: only they are drawn then)."""
    check_body_age(body, age)
    if body is None:
        bodies = [b for b in sorted(BODY_CHANCE) if age in (None, 0) or b not in CHILDREN]
        body = rng.choices(bodies, weights=[BODY_CHANCE[b] for b in bodies])[0]
    sex = BODIES[body]
    child = body in CHILDREN
    if child: age = 0
    elif age is None: age = rng.choices([0, 1, 2], weights=AGE_CHANCE)[0]
    have = lambda p: os.path.exists(os.path.join(lib, body, p + '.glb'))
    pieces = {n: m for n, m in cur['pieces'].items()
              if m['sex'] in (sex, 'both') and m.get('generate', True) and have(n) and body not in m.get('not_on', [])}
    by = lambda slot, cls=None: sorted(n for n, m in pieces.items() if m['slot'] == slot and (cls is None or m.get('class') in cls))
    hairs = [n for n in by('hair') if not (age > 0 and pieces[n].get('young_only'))]
    worn = [rng.choice(hairs)]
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
        if rng.random() < ACCESSORY_CHANCE:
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
        k = pieces[p].get('class', cls)
        if k not in pal['cloth']: k = cls
        # men's and boys' shoes in sober leathers and dark cloths: a pale or pink one read as a woman's
        if pieces[p]['slot'] == 'shoes' and sex == 'm': main = pick(rng, pal['shoes_m'])[1]
        # the veil is sheer and pale: dyed dark it read as a mask over the face
        elif p == 'a__face_veil': main = pick(rng, pal['veil'])[1]
        else: main = pick(rng, pal['cloth'][k])[1]
        shares = zones_of(lib, body, p)
        cols = [main]
        for i, share in enumerate(shares[1:3], 1):
            if share > TRIM_SHARE: cols.append(shade(main, 0.55 if i == 1 else 1.35))
            else: cols.append(pick(rng, pal['trim'])[1])
        colours[p] = cols
    ex = cur['expressions']['everyday']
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
    people, seen = [], set(reserved)
    tries = 0
    while len(people) < count and tries < count * 50:
        tries += 1
        c = draw(lib, cur, pal, rng, opts['age'], opts['body'])
        if look(c) in seen: continue
        seen.add(look(c)); people.append(c)
    with open(out, 'w') as f: json.dump(people, f, ensure_ascii=False, indent=1)
    print(len(people), 'characters drawn in', tries, 'tries')


if __name__ == '__main__':
    main()
