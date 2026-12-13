"""generate.py: draws random characters from the curated pieces (curation.json) and the palette
(palette.json), and writes them as a list the viewer can dress and photograph.

Usage: python3 generate.py <library dir> <count> <seed> <out.json> [<reserved.json>]

Every character gets a body (man, woman, boy, girl), a hairstyle of its sex, either a robe or a top with
a bottom of a nearby class, shoes of its sex, maybe an accessory, colours for its hair, skin, eyes and
every colour zone of its clothes, and an everyday expression (never one with the mouth open). No two
characters drawn share the same look, nor the one reserved for the protagonist.
"""
import json, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
BODIES = {'hombre': 'm', 'mujer': 'f', 'nino': 'm', 'nina': 'f'}
CLASSES = ['rags', 'work', 'common', 'martial', 'fine']
NEAR = {'rags': ['rags', 'work'], 'work': ['rags', 'work', 'common'], 'common': ['work', 'common', 'martial', 'fine'],
        'martial': ['common', 'martial'], 'fine': ['common', 'fine']}
ACCESSORY_CHANCE = 0.25
# a share of everyone's hair is drawn off its colour a little, so two black-haired people are not the
# same black
DRIFT = 18


def load(lib):
    cur = json.load(open(os.path.join(HERE, 'curation.json')))
    pal = json.load(open(os.path.join(HERE, 'palette.json')))
    return cur, pal


def zones_of(lib, body, piece):
    """The colour zones of a piece's main texture (from dye_zones.py): the share of the cloth each
    covers, biggest first."""
    p = os.path.join(lib, body, 'dye', piece + '__dye.json')
    if not os.path.exists(p): return [1.0]
    imgs = [v for v in json.load(open(p))['images'].values() if not v.get('keep')]
    if not imgs: return [1.0]
    main = max(imgs, key=lambda v: len(v['zones']))
    return [z['share'] for z in main['zones']] or [1.0]


# a second or third zone bigger than this is a pattern (flowers, ink), not a trim: it is painted in a
# shade of the cloth's own colour, or it would look like stains
TRIM_SHARE = 0.2


def shade(rgb, k):
    return [max(0, min(255, int(c * k))) for c in rgb]


def drift(rgb, rng):
    return [max(0, min(255, c + rng.randint(-DRIFT, DRIFT))) for c in rgb]


def pick(rng, d):
    k = rng.choice(sorted(d)); return k, d[k]


def draw(lib, cur, pal, rng):
    body = rng.choice(sorted(BODIES)); sex = BODIES[body]
    have = lambda p: os.path.exists(os.path.join(lib, body, p + '.glb'))
    pieces = {n: m for n, m in cur['pieces'].items()
              if m['sex'] in (sex, 'both') and m.get('generate', True) and have(n)}
    by = lambda slot, cls=None: sorted(n for n, m in pieces.items() if m['slot'] == slot and (cls is None or m.get('class') in cls))
    worn = [rng.choice(by('hair'))]
    robes, tops = by('robe'), by('top')
    if tops and (not robes or rng.random() < 0.3):
        top = rng.choice(tops); cls = pieces[top]['class']
        bottoms = by('bottom', NEAR[cls]) or by('bottom')
        worn += [top, rng.choice(bottoms)]
    else:
        top = rng.choice(robes); cls = pieces[top]['class']; worn.append(top)
    worn.append(rng.choice(by('shoes')))
    # accessories: at most one in each place (head, face, waist, arms); one of a class far from the
    # clothes' (arm wraps on a fine robe) is left out; a hairstyle with its own ornaments takes no more
    # on the head
    taken = set()
    if cur['pieces'][worn[0]].get('ornamented'): taken.add('head')
    for a in rng.sample(by('accessory'), len(by('accessory'))):
        m = pieces[a]; place = m.get('place', 'head')
        if place in taken or ('class' in m and m['class'] not in NEAR[cls]): continue
        if rng.random() < ACCESSORY_CHANCE:
            worn.append(a); taken.add(place)
    hair_name, hair_rgb = pick(rng, pal['hair'])
    skin_name, skin_rgb = pick(rng, pal['skin'])
    eyes_name, eyes_rgb = pick(rng, pal['eyes'])
    colours = {worn[0]: [drift(hair_rgb, rng)]}
    for p in worn[1:]:
        k = pieces[p].get('class', cls)
        if k not in pal['cloth']: k = cls
        main = pick(rng, pal['cloth'][k])[1]
        shares = zones_of(lib, body, p)
        cols = [main]
        for i, share in enumerate(shares[1:3], 1):
            if share > TRIM_SHARE: cols.append(shade(main, 0.55 if i == 1 else 1.35))
            else: cols.append(pick(rng, pal['trim'])[1])
        colours[p] = cols
    ex = cur['expressions']['everyday']
    expr = rng.choices(sorted(ex), weights=[ex[k] for k in sorted(ex)])[0]
    return {'body': body, 'sex': sex, 'class': cls, 'pieces': worn, 'colours': colours,
            'skin': skin_rgb, 'eyes': eyes_rgb, 'expression': expr,
            'names': {'hair': hair_name, 'skin': skin_name, 'eyes': eyes_name}}


def look(c):
    """What makes two characters look the same: the same body, pieces and colours."""
    return json.dumps([c['body'], c['pieces'], c['colours'], c['skin'], c['eyes']], sort_keys=True)


def main():
    lib, count, seed, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    reserved = set()
    if len(sys.argv) > 5 and os.path.exists(sys.argv[5]):
        reserved.add(look(json.load(open(sys.argv[5]))))
    cur, pal = load(lib)
    rng = random.Random(seed)
    people, seen = [], set(reserved)
    tries = 0
    while len(people) < count and tries < count * 50:
        tries += 1
        c = draw(lib, cur, pal, rng)
        if look(c) in seen: continue
        seen.add(look(c)); people.append(c)
    json.dump(people, open(out, 'w'), ensure_ascii=False, indent=1)
    print(len(people), 'characters drawn in', tries, 'tries')


if __name__ == '__main__':
    main()
