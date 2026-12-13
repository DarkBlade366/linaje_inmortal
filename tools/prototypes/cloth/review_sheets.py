"""Makes the picture sheets for reviewing the character generator: every body at every age, every piece on
every body that can wear it, every palette as it looks worn, the ages and beards, and random characters
drawn by the real generator.

python3 review_sheets.py <pack dir> <lib dir> <out dir> [part ...]

Parts: cuerpos, piezas, colores, edades, aleatorios (all of them by default). Each sheet is photographed by
wardrobe.gd through shoot.py, at most two at a time, and labelled with the names the author knows (the
Spanish names in curation.json and palette.json). The out dir gets 01-cuerpos ... 05-aleatorios.
"""
import json, os, random, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import generate as g
from shoot import font

PACK, LIB, OUT = sys.argv[1:4]
PARTS = sys.argv[4:] or ['cuerpos', 'piezas', 'colores', 'edades', 'aleatorios']
CUR, PAL = g.load(LIB)
PIECES = CUR['pieces']
BODY_NAME = {'hombre': 'hombre', 'mujer': 'mujer', 'nino': 'niño', 'nina': 'niña'}
AGE_NAME = ['joven', 'mayor', 'anciano']


def age_name(body, a):
    return 'anciana' if a == 2 and g.BODIES[body] == 'f' else AGE_NAME[a]
SEX_BODIES = {'m': ['hombre', 'nino'], 'f': ['mujer', 'nina'], 'both': ['hombre', 'mujer', 'nino', 'nina']}
# a plain look to show one thing at a time on: a common hairstyle and robe, plain shoes, a middle skin
# the look every sheet starts from: pieces every body of the sex can wear (h154076's hair is kept off the
# girl, 'not_on')
BASE = {'m': {'hair': 'h671560__hair', 'robe': 'h452488__N00_007_01_Tops_01', 'shoes': 'o10__N00_002_01_Shoes_01'},
        'f': {'hair': 'h452488__hair', 'robe': 'h226465__N00_007_01_Tops_01', 'shoes': 'h598057__F00_001_01_Shoes_01'}}
SKIN = PAL['skin']['melocotón']; EYES = PAL['eyes']['castaño']; HAIR = PAL['hair']['castaño oscuro']
TRIM = PAL['trim']['dorado']
JOBS = []


def has(body, piece):
    """Whether the body can wear the piece: packed for it and not kept off it ('not_on')."""
    if body in PIECES.get(piece, {}).get('not_on', []): return False
    return os.path.exists(os.path.join(PACK, body, piece + '.glb'))


def colours(body, piece, main, trim=TRIM):
    """A piece's colours as draw() makes them from a main colour: shades for big zones, the trim for small."""
    cols = [list(main)]
    for i, share in enumerate(g.zones_of(LIB, body, piece)[1:3], 1):
        cols.append(g.shade(main, 0.55 if i == 1 else 1.35) if share > g.TRIM_SHARE else list(trim))
    return cols


def main_of(body, piece, cls='common'):
    m = PIECES[piece]
    if m['slot'] in ('hair', 'beard'): return HAIR
    if m['slot'] == 'shoes' and g.BODIES[body] == 'm': return PAL['shoes_m']['marrón']
    if piece == 'a__face_veil': return PAL['veil']['blanco nieve']
    k = m.get('class', cls)
    return list(PAL['cloth'].get(k, PAL['cloth'][cls]).values())[1]


def person(body, pieces, label, age=0, skin=SKIN, eyes=EYES, hair=HAIR, cols=None, beard=None, expression='Fcl_ALL_Neutral'):
    """A character wearing these pieces, each in its usual colours unless cols says otherwise."""
    sex = g.BODIES[body]
    pieces = [p for p in pieces if p and has(body, p)]
    cls = next((PIECES[p].get('class') for p in pieces if PIECES[p]['slot'] in ('robe', 'top')), 'common')
    c = {}
    for p in pieces:
        if cols and p in cols: c[p] = cols[p]
        elif PIECES[p]['slot'] in ('hair', 'beard'): c[p] = [list(hair)]
        else: c[p] = colours(body, p, main_of(body, p, cls))
    out = {'body': body, 'sex': sex, 'age': age, 'pieces': pieces, 'colours': c, 'skin': list(skin),
           'eyes': list(eyes), 'expression': expression, 'names': {}, 'label': label}
    if beard: out['beard'] = beard
    return out


def outfit(body, slot_piece=None):
    """The plain look, with one piece put in its place: a top gets a bottom of a near class, a bottom a top."""
    sex = g.BODIES[body]; b = BASE[sex]
    worn = {'hair': b['hair'], 'body': [b['robe']], 'shoes': b['shoes']}
    if slot_piece:
        m = PIECES[slot_piece]; slot = m['slot']
        if slot == 'hair': worn['hair'] = slot_piece
        elif slot == 'robe': worn['body'] = [slot_piece]
        elif slot == 'top':
            near = [n for n, x in PIECES.items() if x['slot'] == 'bottom' and x['sex'] in (sex, 'both')
                    and x.get('class') in g.NEAR[m['class']] and has(body, n)]
            worn['body'] = [slot_piece] + near[:1]
        elif slot == 'bottom':
            tops = [n for n, x in PIECES.items() if x['slot'] == 'top' and x['sex'] in (sex, 'both') and has(body, n)]
            worn['body'] = tops[:1] + [slot_piece]
        elif slot == 'shoes': worn['shoes'] = slot_piece
    return [worn['hair']] + worn['body'] + [worn['shoes']]


def sheet(name, people, shot='', yaws='0', cols=0):
    """Queues a sheet: its people's json and the shoot.py run that photographs them."""
    path = os.path.join(OUT, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pj = path[:-4] + '.json'
    json.dump(people, open(pj, 'w'), ensure_ascii=False)
    cmd = ['python3', os.path.join(HERE, 'shoot.py'), pj, path, '--pack', PACK, '--yaws', yaws]
    if shot: cmd += ['--shot', shot]
    if cols: cmd += ['--cols', str(cols)]
    JOBS.append(cmd)


def ages(body):
    return [0] if body in ('nino', 'nina') else [0, 1, 2]


# 01: every body at every age it can have, whole and close up
if 'cuerpos' in PARTS:
    for body in g.BODIES:
        ppl = [person(body, outfit(body), '%s, %s' % (BODY_NAME[body], age_name(body, a)), age=a) for a in ages(body)]
        sheet('01-cuerpos/%s_entero.png' % body, ppl, yaws='0,90')
        sheet('01-cuerpos/%s_cara.png' % body, ppl, shot='head', yaws='0,90')

# 02: every piece on every body that can wear it, front and side
if 'piezas' in PARTS:
    groups = [('peinados', 'hair', 'head'), ('tunicas', 'robe', ''), ('arriba', 'top', ''), ('abajo', 'bottom', ''),
              ('calzado', 'shoes', 'feet'), ('adornos', 'accessory', ''), ('barbas', 'beard', 'head')]
    for folder, slot, shot in groups:
        for body in g.BODIES:
            sex = g.BODIES[body]
            names = [n for n, m in PIECES.items() if m['slot'] == slot and m['sex'] in (sex, 'both')
                     and m.get('generate', True) and has(body, n)]
            if slot == 'beard' and body in ('nino', 'nina'): names = []
            if not names: continue
            ppl = []
            for n in names:
                who = ', '.join(BODY_NAME[b] for b in SEX_BODIES[PIECES[n]['sex']] if has(b, n))
                extra = ' · solo jóvenes' if PIECES[n].get('young_only') else ''
                extra += ' · %s' % PIECES[n]['class'] if 'class' in PIECES[n] else ''
                extra += ' · abierto' if PIECES[n].get('open') else (' · cerrado' if slot == 'shoes' else '')
                label = '%s\n%s · lo llevan: %s%s' % (PIECES[n]['name'], n.split('__')[0], who, extra)
                if slot == 'beard':
                    ppl.append(person(body, outfit(body) + [n], label, age=2, beard=PIECES[n]['paint']))
                elif slot == 'accessory':
                    ppl.append(person(body, outfit(body) + [n], label))
                else:
                    ppl.append(person(body, outfit(body, n), label))
            for k in range(0, len(ppl), 6):
                sheet('02-piezas/%s/%s_%02d.png' % (folder, body, k // 6 + 1), ppl[k:k + 6], shot=shot,
                      yaws='0,90', cols=3)
            if slot == 'accessory':  # the head and face ones close up too
                close = [p for p in ppl if PIECES[p['pieces'][-1]].get('place', 'head') in ('head', 'face')]
                if close: sheet('02-piezas/adornos/%s_cerca.png' % body, close, shot='head', yaws='0,90', cols=3)

# 03: every palette as it looks worn
if 'colores' in PARTS:
    def swatches(name, pal):
        """A strip of a palette's colours with their names."""
        n = len(pal); im = Image.new('RGB', (min(n, 9) * 180, ((n + 8) // 9) * 150), 'white')
        d = ImageDraw.Draw(im); f = font(18)
        for i, (k, v) in enumerate(pal.items()):
            x, y = (i % 9) * 180, (i // 9) * 150
            d.rectangle((x + 10, y + 10, x + 170, y + 100), fill=tuple(v), outline=(120, 120, 120))
            d.text((x + 10, y + 108), k, fill=(20, 20, 20), font=f)
        os.makedirs(os.path.join(OUT, '03-colores'), exist_ok=True)
        im.save(os.path.join(OUT, '03-colores', name))
    for body in g.BODIES:
        sex = g.BODIES[body]
        ppl = [person(body, outfit(body), 'piel %s' % k, skin=v) for k, v in PAL['skin'].items()]
        sheet('03-colores/piel/%s.png' % body, ppl, shot='head', cols=7)
        ppl = [person(body, outfit(body), 'ojos %s' % k, eyes=v) for k, v in PAL['eyes'].items()]
        sheet('03-colores/ojos/%s.png' % body, ppl, shot='head', cols=6)
        for a in ages(body):
            greys = set(g.GREYS.get(a, [])) if g.GREY_CHANCE[a] > 0 else set()
            names = [k for k in PAL['hair'] if k != 'canoso' or 'canoso' in greys]
            ppl = [person(body, outfit(body), 'pelo %s%s' % (k, ' (cana)' if k in greys else ''), age=a, hair=v)
                   for k, v in PAL['hair'].items() if k in names]
            sheet('03-colores/pelo/%s_%s.png' % (body, AGE_NAME[a]), ppl, shot='head', cols=6)
        # each clothing class on a robe of that class (or the plain one), every colour
        for cls, pal in PAL['cloth'].items():
            robes = [n for n, m in PIECES.items() if m['slot'] in ('robe', 'top') and m['sex'] == sex
                     and m.get('class') == cls and has(body, n)]
            piece = robes[0] if robes else BASE[sex]['robe']
            ppl = []
            for k, v in pal.items():
                look = outfit(body, piece)
                ppl.append(person(body, look, 'ropa %s: %s\n%s' % (cls, k, PIECES[piece]['name']),
                                  cols={piece: colours(body, piece, v)}))
            sheet('03-colores/ropa/%s_%s.png' % (body, cls), ppl, cols=5)
        # trims on a piece with a trim zone
        trimmed = next((n for n, m in PIECES.items() if m['slot'] in ('robe', 'top') and m['sex'] == sex and has(body, n)
                        and any(s <= g.TRIM_SHARE for s in g.zones_of(LIB, body, n)[1:3])), None)
        if trimmed:
            ppl = [person(body, outfit(body, trimmed), 'ribete %s\n%s' % (k, PIECES[trimmed]['name']),
                          cols={trimmed: colours(body, trimmed, main_of(body, trimmed), v)}) for k, v in PAL['trim'].items()]
            sheet('03-colores/ribetes/%s.png' % body, ppl, cols=7)
        if sex == 'm':
            shoe = BASE['m']['shoes']
            ppl = [person(body, outfit(body), 'calzado de hombre %s' % k, cols={shoe: colours(body, shoe, v)})
                   for k, v in PAL['shoes_m'].items()]
            sheet('03-colores/calzado_hombre/%s.png' % body, ppl, shot='feet', cols=4)
        else:
            ppl = [person(body, outfit(body) + ['a__face_veil'], 'velo %s' % k,
                          cols={'a__face_veil': colours(body, 'a__face_veil', v)}) for k, v in PAL['veil'].items()]
            sheet('03-colores/velo/%s.png' % body, ppl, shot='head', cols=6)
    for name in ('skin', 'eyes', 'hair', 'trim', 'shoes_m', 'veil'):
        swatches('paleta_%s.png' % name, PAL[name])
    for cls, pal in PAL['cloth'].items():
        swatches('paleta_ropa_%s.png' % cls, pal)

# 04: the ages: wrinkles in both grades, every beard painted and 3D, front and side, light and dark skin
if 'edades' in PARTS:
    for body in ('hombre', 'mujer'):
        ppl = [person(body, outfit(body), '%s, %s, piel %s' % (BODY_NAME[body], age_name(body, a), sk), age=a,
                      skin=PAL['skin'][sk]) for sk in ('clara', 'oscura') for a in (0, 1, 2)]
        sheet('04-edades/arrugas_%s.png' % body, ppl, shot='head', yaws='0,90', cols=3)
    beards = [('sombra', 'shadow', None), ('corta', 'short', None), ('completa', 'full', None)] + \
        [(PIECES[n]['name'] + ' (3D)', PIECES[n]['paint'], n) for n, m in PIECES.items() if m['slot'] == 'beard']
    for sk, hc in (('clara', 'negro azulado'), ('clara', 'canoso'), ('morena', 'castaño'), ('oscura', 'blanco'),
                   ('oscura', 'negro azulado')):
        ppl = [person('hombre', outfit('hombre') + ([n] if n else []), '%s\npiel %s, pelo %s' % (lab, sk, hc), age=2,
                      skin=PAL['skin'][sk], hair=PAL['hair'][hc], beard=paint) for lab, paint, n in beards]
        sheet('04-edades/barbas_piel-%s_pelo-%s.png' % (sk, hc.replace(' ', '-')), ppl, shot='head', yaws='0,90', cols=3)

# 05: random characters drawn by the real generator, three to a sheet, whole and close up
if 'aleatorios' in PARTS:
    rng = random.Random(20261213)
    people, seen = [], set()
    while len(people) < 45:
        c = g.draw(LIB, CUR, PAL, rng)
        if g.look(c) in seen: continue
        seen.add(g.look(c))
        n = c['names']
        c['label'] = '%d. %s, %s · %s\npelo %s, piel %s, ojos %s%s' % (
            len(people) + 1, BODY_NAME[c['body']], age_name(c['body'], c['age']), c['class'], n['hair'], n['skin'], n['eyes'],
            ' · barba ' + c['beard'] if c.get('beard') else '')
        people.append(c)
    os.makedirs(os.path.join(OUT, '05-aleatorios'), exist_ok=True)
    with open(os.path.join(OUT, '05-aleatorios', 'personajes.json'), 'w') as f:
        json.dump(people, f, ensure_ascii=False, indent=1)
    for k in range(0, len(people), 3):
        sheet('05-aleatorios/raw/%02d_entero.png' % (k // 3 + 1), people[k:k + 3], cols=3)
        sheet('05-aleatorios/raw/%02d_cara.png' % (k // 3 + 1), people[k:k + 3], shot='head', cols=3)


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return cmd[3], r.returncode, (r.stdout + r.stderr).strip()[-300:]


with ThreadPoolExecutor(2) as pool:
    for out, code, msg in pool.map(run, JOBS):
        print('OK' if code == 0 else 'FAIL', out, '' if code == 0 else msg, flush=True)

# 05: each sheet of three, whole above and close up below
if 'aleatorios' in PARTS:
    raw = os.path.join(OUT, '05-aleatorios', 'raw')
    for f in sorted(os.listdir(raw)):
        if not f.endswith('_entero.png'): continue
        a = Image.open(os.path.join(raw, f)); b = Image.open(os.path.join(raw, f.replace('_entero', '_cara')))
        im = Image.new('RGB', (max(a.width, b.width), a.height + b.height), 'white')
        im.paste(a, (0, 0)); im.paste(b, (0, a.height))
        im.save(os.path.join(OUT, '05-aleatorios', 'aleatorios_' + f.replace('_entero', '')))
print('DONE', len(JOBS), 'sheets')
