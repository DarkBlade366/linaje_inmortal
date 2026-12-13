"""add_piece.py: tries one new piece (a garment, hairstyle, shoes or ornament) on a copy of the packed
library, so the author sees it on every body that may wear it before it joins the real one.

  python3 add_piece.py harvest <character.vrm> [--prefix P]
      every piece of a VRoid character, fitted to the four bodies and given its dye maps, into
      candidatas/cosecha/<prefix>/, with a sheet of each candidate photographed on each body;
  python3 add_piece.py try <piece> --slot S --sex m|f|both --name "..." [--class C] [--place P]
                       [--open] [--closes-torso] [--young-only] [--sober] [--not-on body ...] [--sleeves short|none]
                       [--bun] [--needs bun] [--ornamented] [--again]
      the piece on a copy of the pack (candidatas/prueba/<piece>/): packed, its covered skin worked out
      (cover_skin.py, precompute_hide.gd), checked for skin poking out (poke_check.py), photographed
      worn on every body and age that may wear it, beside the pieces it combines with and in every
      colour of its palette; the count of characters before and after, thousands of draws checked
      against the count, and the megabytes it adds. All of it in informe.md;
  python3 add_piece.py keep <piece>
      the author said yes: the piece goes into lib/, paquete_nuevo/ and curation.json;
  python3 add_piece.py drop <piece> [--why "..."]
      the author said no: the trial is removed (and the reason, if given, kept in curation.json).

paquete_nuevo/ (read by the game) is never written until keep. Everything runs under nice: one harvest at
a time (two took the machine to 74 % of its memory), at most two other Blender and two Godot runs.
"""
import argparse, json, os, random, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import generate as g
import pack_library as P

GAME = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
ART = os.path.join(GAME, 'art_bases', 'generador')
LIB = os.path.join(ART, 'lib')
PACK = os.path.join(ART, 'paquete_nuevo')
BODIES_DIR = os.path.join(ART, 'cuerpos')
STAGE = os.path.join(ART, 'candidatas')
CURATION = os.path.join(HERE, 'curation.json')

SLOTS = ('hair', 'robe', 'top', 'bottom', 'shoes', 'accessory', 'beard')
CLASSES = ('rags', 'work', 'common', 'martial', 'fine')
PLACES = ('head', 'face', 'waist', 'arms')
SEX_BODIES = {'m': ['hombre', 'nino'], 'f': ['mujer', 'nina'], 'both': ['hombre', 'mujer', 'nino', 'nina']}
BODY_NAME = {'hombre': 'hombre', 'mujer': 'mujer', 'nino': 'niño', 'nina': 'niña'}
AGE_NAME = ['joven', 'mayor', 'anciano']
# what cover_skin.py and poke_check.py look at: garments over the skin
GARMENTS = ('tops', 'bottoms', 'onepiece', 'shoes')
# how many characters are drawn with the trial piece and checked against the count
DRAWS = 4000


# ---- pure parts (tested) ----

def prefix_for(path):
    """The prefix of a character's pieces, as the library names them: h + the first six digits of a
    VRoid Hub model, o<n> for opcion<n>, u_<name> for any other."""
    stem = os.path.splitext(os.path.basename(path))[0]
    if stem.isdigit(): return 'h' + stem[:6]
    m = re.fullmatch(r'opcion(\d+)', stem)
    if m: return 'o' + m.group(1)
    return 'u_' + re.sub(r'[^a-z0-9]+', '_', stem.lower()).strip('_')


def make_card(slot, sex, name, cls=None, place=None, open_=False, closes_torso=False, young_only=False,
              not_on=(), sleeves=None, bun=False, needs=None, sober=False, ornamented=False):
    """The piece's entry in curation.json, checked against what the generator reads; raises ValueError
    on anything it would not understand or would draw wrong."""
    if slot not in SLOTS: raise ValueError('slot %r: one of %s' % (slot, ', '.join(SLOTS)))
    if sex not in SEX_BODIES: raise ValueError('sex %r: m, f or both' % sex)
    if not name or not name.strip(): raise ValueError('a piece needs its Spanish name')
    if cls is not None and cls not in CLASSES: raise ValueError('class %r: one of %s' % (cls, ', '.join(CLASSES)))
    if slot in ('robe', 'top', 'bottom') and cls is None: raise ValueError('a %s needs its class' % slot)
    if slot == 'accessory' and place not in PLACES: raise ValueError('an accessory needs its place: %s' % ', '.join(PLACES))
    if slot != 'accessory' and place is not None: raise ValueError('only accessories have a place')
    if open_ and slot != 'shoes': raise ValueError('only shoes are open')
    if closes_torso and slot != 'robe': raise ValueError('only robes close over the torso')
    if young_only and slot != 'hair': raise ValueError('only hairstyles are young_only')
    if slot == 'beard' and sex != 'm': raise ValueError('beards are for men')
    if sleeves is not None and (slot not in ('robe', 'top') or sleeves not in ('long', 'short', 'none')):
        raise ValueError('sleeves: long, short or none, and only on robes and tops')
    if bun and slot != 'hair': raise ValueError('only hairstyles have a bun')
    if sober and slot != 'hair': raise ValueError('only hairstyles are sober')
    if sober and young_only: raise ValueError('a sober hairstyle is for the old: not young_only')
    if ornamented and slot != 'hair': raise ValueError('only hairstyles carry ornaments of their own')
    if needs is not None and (slot != 'accessory' or needs != 'bun'):
        raise ValueError('needs: only bun, and only on accessories')
    bad = [b for b in not_on if b not in SEX_BODIES['both']]
    if bad: raise ValueError('not_on: unknown bodies %s' % bad)
    card = {'sex': sex, 'slot': slot, 'name': name.strip()}
    if cls: card['class'] = cls
    if place: card['place'] = place
    if open_: card['open'] = True
    if closes_torso: card['closes_torso'] = True
    if young_only: card['young_only'] = True
    if not_on: card['not_on'] = sorted(set(not_on))
    if sleeves and sleeves != 'long': card['sleeves'] = sleeves
    if bun: card['bun'] = True
    if needs: card['needs'] = needs
    if sober: card['sober'] = True
    if ornamented: card['ornamented'] = True
    return card


def bodies_for(card):
    """The bodies that may wear the piece."""
    return [b for b in SEX_BODIES[card['sex']] if b not in card.get('not_on', [])]


def ages_for(body, card):
    """The ages it is shown at: children are only young; a young_only hairstyle is not drawn on the
    grown-ups' older ages (draw() leaves it out past 0)."""
    if body in ('nino', 'nina') or card.get('young_only'): return [0]
    return [0, 1, 2]


def piece_files(lib_body, piece):
    """A harvested piece's own files in one body's library folder, relative to it: its mesh, card,
    dye maps and the skin paint its card names."""
    out = [piece + '.glb', piece + '.json']
    with open(os.path.join(lib_body, piece + '.json')) as f: meta = json.load(f)
    if meta.get('paint'): out.append(meta['paint'])
    dye = os.path.join(lib_body, 'dye')
    if os.path.isdir(dye):
        out += sorted('dye/' + f for f in os.listdir(dye) if f.startswith(piece + '__'))
    return out


def trial_lib(lib, cand, out, bodies, piece):
    """A library for the trial without copying it: per body, links to every file of the real one plus
    the candidate's own files."""
    os.makedirs(out, exist_ok=True)
    for body in SEX_BODIES['both']:
        here = os.path.join(out, body)
        src = os.path.join(lib, body)
        if body not in bodies:
            os.symlink(src, here); continue
        os.makedirs(os.path.join(here, 'dye'))
        for f in os.listdir(src):
            if f == 'dye': continue
            os.symlink(os.path.join(src, f), os.path.join(here, f))
        for f in os.listdir(os.path.join(src, 'dye')):
            os.symlink(os.path.join(src, 'dye', f), os.path.join(here, 'dye', f))
        for f in piece_files(os.path.join(cand, body), piece):
            dst = os.path.join(here, f)
            if os.path.lexists(dst): raise ValueError('%s already in the library for %s' % (f, body))
            os.symlink(os.path.join(cand, body, f), dst)


def with_card(cur, piece, card):
    """curation with the piece added (a copy)."""
    if piece in cur['pieces']: raise ValueError('%s is already curated' % piece)
    new = json.loads(json.dumps(cur))
    new['pieces'][piece] = card
    return new


def without_trial(cur, piece, name, why):
    """curation with the author's no and its reason kept in 'dropped', so the piece is not tried again."""
    new = json.loads(json.dumps(cur))
    new['dropped'].setdefault('rejected by the author', []).append('%s %s: %s' % (piece, name, why))
    return new


def new_textures(trial_pack, pack):
    """The textures the trial added: in its pack, not in the real one."""
    have = set(os.listdir(os.path.join(pack, 'textures')))
    return sorted(f for f in os.listdir(os.path.join(trial_pack, 'textures')) if f not in have)


def added_bytes(trial_pack, pack, bodies, piece):
    """What the piece adds to the shipped pack: its meshes and cards and its new textures."""
    n = sum(os.path.getsize(os.path.join(trial_pack, b, piece + e)) for b in bodies for e in ('.glb', '.json'))
    return n + sum(os.path.getsize(os.path.join(trial_pack, 'textures', f)) for f in new_textures(trial_pack, pack))


def colours_of(lib, body, piece, main, trim=None, pal=None, group=None):
    """A piece's colours as draw() makes them from a main colour: the first accent of its group for big
    zones (a shade without a group or an accent), the trim for small (left out: the first of the
    palette's trims that shows on this cloth, generate.trims_for)."""
    if not g.dyed(lib, body, piece): return []
    first = lambda xs: xs[0]
    cols = [list(main)]
    for i, share in enumerate(g.zones_of(lib, body, piece)[1:3], 1):
        if share > g.TRIM_SHARE: cols.append(g.zone_colour(pal, group or {}, main, i, share, first))
        else: cols.append(list(trim) if trim is not None else g.zone_colour(pal, {}, main, i, share, first))
    return cols


def main_colour(pal, body, card, cls):
    """The colour a piece is shown in: the hair's for hair and beards, brown for men's shoes, the
    second of its class's cloths otherwise (as the review sheets do)."""
    if card['slot'] in ('hair', 'beard'): return pal['hair']['castaño oscuro']
    if card['slot'] == 'shoes' and g.BODIES[body] == 'm': return pal['shoes_m']['marrón']
    k = card.get('class', cls)
    return list(pal['cloth'].get(k, pal['cloth']['common']).values())[1]


def palette_of(pal, body, card, piece):
    """Every colour the generator can paint the piece in, by name."""
    if card['slot'] in ('hair', 'beard'): return pal['hair']
    if card['slot'] == 'shoes' and g.BODIES[body] == 'm': return pal['shoes_m']
    return pal['cloth'][card.get('class', 'common')]


class Dresser:
    """Builds the people the trial photographs, from the curation and library of the trial."""

    def __init__(self, cur, pal, lib, pack):
        self.cur, self.pal, self.lib, self.pack = cur, pal, lib, pack
        self.pieces = cur['pieces']

    def has(self, body, piece):
        if body in self.pieces.get(piece, {}).get('not_on', []): return False
        return os.path.exists(os.path.join(self.pack, body, piece + '.glb'))

    def outfit(self, body, piece):
        """The plain look (generate.PLAIN_LOOK) with the piece put in its place: a top gets a bottom of
        a near class, a bottom a top that takes it."""
        sex = g.BODIES[body]; b = g.PLAIN_LOOK[sex]; m = self.pieces[piece]; slot = m['slot']
        hair, worn, shoes, extra = b['hair'], [b['robe']], b['shoes'], []
        if slot == 'hair': hair = piece
        elif slot == 'robe': worn = [piece]
        elif slot == 'top': worn = [piece] + self.partners(body, piece)[:1]
        elif slot == 'bottom': worn = self.partners(body, piece)[:1] + [piece]
        elif slot == 'shoes': shoes = piece
        else: extra = [piece]
        return [hair] + worn + [shoes] + extra

    def partners(self, body, piece):
        """What the generator may wear with a top or a bottom on this body, as draw() pairs them."""
        sex = g.BODIES[body]; m = self.pieces[piece]
        ok = lambda n, x, slot: x['slot'] == slot and x['sex'] in (sex, 'both') and self.has(body, n) \
            and x.get('generate', True)
        if m['slot'] == 'top':
            near = sorted(n for n, x in self.pieces.items() if ok(n, x, 'bottom') and x.get('class') in g.NEAR[m['class']])
            return near or sorted(n for n, x in self.pieces.items() if ok(n, x, 'bottom'))
        if m['slot'] == 'bottom':
            return sorted(n for n, x in self.pieces.items() if ok(n, x, 'top')
                          and (m.get('class') in g.NEAR[x['class']]
                               or not any(ok(o, y, 'bottom') and y.get('class') in g.NEAR[x['class']]
                                          for o, y in self.pieces.items())))
        return []

    def person(self, body, pieces, label, age=0, cols=None):
        cls = next((self.pieces[p].get('class') for p in pieces if self.pieces[p]['slot'] in ('robe', 'top')), 'common')
        hair = self.pal['hair']['canoso'] if age == 2 and 'canoso' in self.pal['hair'] else main_colour(self.pal, body, {'slot': 'hair'}, cls)
        c = {}
        for p in pieces:
            m = self.pieces[p]
            if cols and p in cols: c[p] = cols[p]
            elif m['slot'] in ('hair', 'beard'): c[p] = [list(hair)]
            else: c[p] = colours_of(self.lib, body, p, main_colour(self.pal, body, m, cls), pal=self.pal,
                                         group=g.cloth_group(self.pal, m, p, cls, g.BODIES[body]))
        out = {'body': body, 'sex': g.BODIES[body], 'age': age, 'pieces': pieces, 'colours': c,
               'skin': list(self.pal['skin']['melocotón']), 'eyes': list(self.pal['eyes']['castaño']),
               'expression': 'Fcl_ALL_Neutral', 'names': {}, 'label': label}
        if age and g.BODIES[body] == 'm': out['beard'] = 'short' if age == 1 else 'full'
        return out

    def sheets(self, body, piece):
        """{sheet name: (people, shot, yaws, cols)} for one body."""
        card = self.pieces[piece]; name = card['name']; out = {}
        out['puesta'] = ([self.person(body, self.outfit(body, piece), '%s %s · %s' % (
            BODY_NAME[body], 'anciana' if a == 2 and g.BODIES[body] == 'f' else AGE_NAME[a], name), a)
            for a in ages_for(body, card)], '', '0,90,180', 1)
        close = 'feet' if card['slot'] == 'shoes' else 'head' if card['slot'] in ('hair', 'beard') or \
            card.get('place') in ('head', 'face') else ''
        if close:
            out['cerca'] = ([self.person(body, self.outfit(body, piece), name)], close, '0,90,180', 1)
        if card['slot'] in ('top', 'bottom'):
            people = []
            for other in self.partners(body, piece):
                worn = self.outfit(body, piece)
                worn = [p for p in worn if self.pieces[p]['slot'] not in ('top', 'bottom', 'robe')]
                pair = [piece, other] if card['slot'] == 'top' else [other, piece]
                people.append(self.person(body, worn[:1] + pair + worn[1:], 'con ' + self.pieces[other]['name']))
            if people: out['combina'] = (people, '', '0', 4)
        if g.dyed(self.lib, body, piece) or card['slot'] in ('hair', 'beard'):
            people = []
            cls = card.get('class', 'common')
            for cname, rgb in palette_of(self.pal, body, card, piece).items():
                cols = {piece: [list(rgb)] if card['slot'] in ('hair', 'beard') else
                        colours_of(self.lib, body, piece, rgb, pal=self.pal,
                                   group=palette_of(self.pal, body, card, piece))}
                people.append(self.person(body, self.outfit(body, piece), cname, cols=cols))
            out['colores'] = (people, 'head' if card['slot'] in ('hair', 'beard') else '', '0', 6)
        return out


# ---- the runs ----

def run(cmd, env=None, log=None):
    r = subprocess.run(['nice'] + cmd, capture_output=True, text=True, env=dict(os.environ, **(env or {})))
    if log:
        with open(log, 'a') as f: f.write('$ %s\n%s%s\n' % (' '.join(cmd), r.stdout, r.stderr))
    return r


def memory_used():
    """The share of the machine's memory in use, 0..1 (Linux)."""
    m = {}
    with open('/proc/meminfo') as f:
        for line in f:
            k, v = line.split(':'); m[k] = int(v.split()[0])
    return 1 - m['MemAvailable'] / m['MemTotal']


# two Blender or Godot runs side by side only while this much of the memory is free: with the machine at
# 65 % before starting, two cover_skin.py runs took it to 78 %, over the 75 % it must stay under
TWO_RUNS_BELOW = 0.55


def workers(used=None):
    return 2 if (memory_used() if used is None else used) < TWO_RUNS_BELOW else 1


def two_at_a_time(fn, items):
    """fn over items, two at a time when the memory allows, else one after the other."""
    with ThreadPoolExecutor(workers()) as pool: return list(pool.map(fn, items))


def shoot(people, out, pack, shot='', yaws='0', cols=0):
    pj = out[:-4] + '.json'
    json.dump(people, open(pj, 'w'), ensure_ascii=False)
    cmd = ['python3', os.path.join(HERE, 'shoot.py'), pj, out, '--pack', pack, '--yaws', yaws]
    if shot: cmd += ['--shot', shot]
    if cols: cmd += ['--cols', str(cols)]
    r = run(cmd)
    return out, r.returncode, (r.stdout + r.stderr).strip()[-400:]


def link_pack(pack, out):
    """A pack to photograph candidates in: the real one's bodies, faces and textures linked, the
    candidates packed beside them."""
    os.makedirs(os.path.join(out, 'textures'))
    for d in ('bodies', 'faces'): os.symlink(os.path.join(pack, d), os.path.join(out, d))
    for f in os.listdir(os.path.join(pack, 'textures')):
        os.symlink(os.path.join(pack, 'textures', f), os.path.join(out, 'textures', f))


def harvest(src, prefix=None):
    prefix = prefix or prefix_for(src)
    if any(f.startswith(prefix + '__') for f in os.listdir(os.path.join(LIB, 'hombre'))):
        sys.exit('%s: the library already has pieces of this prefix; give another with --prefix' % prefix)
    base = os.path.join(STAGE, 'cosecha', prefix)
    if os.path.exists(base): sys.exit('%s already harvested: %s' % (prefix, base))
    os.makedirs(base)
    log = os.path.join(base, 'cosecha.log')
    stem = os.path.splitext(os.path.basename(src))[0]
    glb = os.path.join(base, stem + '.glb')
    shutil.copyfile(src, glb)

    def one(body):
        out = os.path.join(base, body)
        r = run([P.BLENDER, '--background', '--python', os.path.join(HERE, 'harvest.py'), '--', glb,
                 os.path.join(BODIES_DIR, P.BODIES[body] + '.glb'), out, prefix], log=log)
        pieces = sorted(f for f in os.listdir(out) if f.endswith('.glb')) if os.path.isdir(out) else []
        if r.returncode or not pieces: return body, 'harvest failed (see cosecha.log)'
        r = run([P.BLENDER, '--background', '--python', os.path.join(HERE, 'dye_zones.py'), '--',
                 os.path.join(out, 'dye')] + [os.path.join(out, f) for f in pieces], log=log)
        return body, 'dye maps failed (see cosecha.log)' if r.returncode else None
    # one harvest at a time: two took the machine to 74 % of its memory
    for body in SEX_BODIES['both']:
        print(body, one(body)[1] or 'ok', flush=True)
    # every candidate packed beside the real pieces and photographed alone, front and side
    sheet_pack = os.path.join(base, 'paquete')
    link_pack(PACK, sheet_pack)
    sheets = []
    for body in SEX_BODIES['both']:
        here = os.path.join(base, body)
        if not os.path.isdir(here): continue
        names = sorted(f[:-5] for f in os.listdir(here) if f.endswith('.json'))
        metas = {n: json.load(open(os.path.join(here, n + '.json'))) for n in names}
        n, code = P.pack_pieces(base, sheet_pack, body, {n: P.RATIO.get('hair' if metas[n]['kind'] == 'hair' else '', 1.0)
                                                          for n in names})
        people = []
        for i, n in enumerate(names, 1):
            cols = []
            dp = os.path.join(here, 'dye', n + '__dye.json')
            if os.path.exists(dp):
                imgs = [v for v in json.load(open(dp))['images'].values() if not v.get('keep')]
                if imgs:
                    main = max(imgs, key=lambda v: len(v['zones']))
                    cols = [[round(c * 255) for c in z['colour']] for z in main['zones']]
            people.append({'body': body, 'sex': g.BODIES[body], 'age': 0, 'pieces': [n], 'colours': {n: cols},
                           'skin': [236, 200, 170], 'eyes': [90, 60, 40], 'expression': 'Fcl_ALL_Neutral',
                           'names': {}, 'label': '%d. %s\n%s' % (i, n, metas[n]['kind'])})
        sheets.append((people, os.path.join(base, 'candidatas_%s.png' % body)))
    for out, code, msg in two_at_a_time(lambda s: shoot(s[0], s[1], sheet_pack, yaws='0,90', cols=3), sheets):
        print('OK' if code == 0 else 'FAIL', out, '' if code == 0 else msg)
    print('HARVESTED', base)


def candidate_dir(piece):
    """The harvest folder holding the piece."""
    prefix = piece.split('__')[0]
    base = os.path.join(STAGE, 'cosecha', prefix)
    if not os.path.isdir(base): sys.exit('no harvest of %s in %s' % (prefix, os.path.join(STAGE, 'cosecha')))
    return base


def count(lib, env=None):
    r = run(['python3', os.path.join(HERE, 'count_looks.py'), lib, '--json'], env=env)
    if r.returncode: sys.exit('count_looks.py failed:\n' + r.stderr[-1500:])
    return json.loads(r.stdout)


def check_draws(lib, curation, piece, n=DRAWS):
    """n characters drawn with the trial curation, each checked against the counted space; how many are
    valid and how many wear the piece."""
    import count_looks as cl
    old = os.environ.get('CLOTH_CURATION')
    os.environ['CLOTH_CURATION'] = curation
    try:
        cur, pal = g.load(lib)
        spaces = cl.spaces_of(lib, cur, pal)
        bad, wearing = [], 0
        for seed in range(n):
            c = g.draw(lib, cur, pal, random.Random(seed))
            errs = cl.is_valid(c, spaces)
            if errs: bad.append((seed, errs))
            wearing += piece in c['pieces']
        return n - len(bad), wearing, bad[:5]
    finally:
        if old is None: os.environ.pop('CLOTH_CURATION')
        else: os.environ['CLOTH_CURATION'] = old


def try_piece(piece, card, again=False):
    base = candidate_dir(piece)
    cur = json.load(open(CURATION))
    if piece in cur['pieces']: sys.exit('%s is already in curation.json' % piece)
    bodies = [b for b in bodies_for(card) if os.path.exists(os.path.join(base, b, piece + '.glb'))]
    if not bodies: sys.exit('%s was not harvested for any body that may wear it (%s)' % (piece, bodies_for(card)))
    meta = json.load(open(os.path.join(base, bodies[0], piece + '.json')))
    tdir = os.path.join(STAGE, 'prueba', piece)
    if os.path.exists(tdir):
        if not again: sys.exit('%s is being tried already (%s); --again starts over' % (piece, tdir))
        shutil.rmtree(tdir)
    os.makedirs(tdir)
    log = os.path.join(tdir, 'prueba.log')
    json.dump({'piece': piece, 'card': card, 'bodies': bodies, 'harvest': base}, open(os.path.join(tdir, 'prueba.json'), 'w'),
              ensure_ascii=False, indent=1)
    curation = os.path.join(tdir, 'curation.json')
    json.dump(with_card(cur, piece, card), open(curation, 'w'), ensure_ascii=False, indent=1)
    lib = os.path.join(tdir, 'lib'); os.makedirs(lib)
    trial_lib(LIB, base, lib, bodies, piece)
    pack = os.path.join(tdir, 'paquete')
    print('copying the pack'); shutil.copytree(PACK, pack, symlinks=True)
    # a new garment is checked in the poses seen up close too, not only standing still
    env = {'CLOTH_CURATION': curation, 'ONLY': piece, 'POSES': 'close'}
    ratio = P.ratio_for(card['slot'], meta)
    for body, (n, code) in zip(bodies, two_at_a_time(lambda b: P.pack_pieces(lib, pack, b, {piece: ratio}), bodies)):
        if code or n != 1: sys.exit('packing %s for %s failed' % (piece, body))
    print('packed for', ', '.join(bodies))
    warnings = []
    if meta['kind'] in GARMENTS:
        res = two_at_a_time(lambda b: run([P.BLENDER, '--background', '--python', os.path.join(HERE, 'cover_skin.py'),
                                           '--', pack, b], env=env, log=log), bodies)
        if any(r.returncode for r in res): sys.exit('cover_skin.py failed (see %s)' % log)
        r = run(['godot', '--headless', '--path', GAME, '-s', os.path.join(HERE, 'precompute_hide.gd'), '--', pack],
                log=log)
        if r.returncode: sys.exit('precompute_hide.gd failed (see %s)' % log)
        print('covered skin worked out')
        r = run(['python3', os.path.join(HERE, 'poke_check.py'), pack, os.path.join(tdir, 'piel')] + bodies, env=env, log=log)
        warnings = [l for l in r.stdout.splitlines() if l.split(' ')[0] in ('POKE', 'HOLE', 'TOES', 'NOFOOT')]
        if not any(l.startswith('CHECKED') for l in r.stdout.splitlines()): sys.exit('poke_check.py failed (see %s)' % log)
        print('skin check:', len(warnings), 'warnings')
    old_env = os.environ.get('CLOTH_CURATION'); os.environ['CLOTH_CURATION'] = curation
    try:
        tcur, pal = g.load(lib)
    finally:
        if old_env is None: os.environ.pop('CLOTH_CURATION')
        else: os.environ['CLOTH_CURATION'] = old_env
    dresser = Dresser(tcur, pal, lib, pack)
    jobs = []
    for body in bodies:
        for name, (people, shot, yaws, cols) in dresser.sheets(body, piece).items():
            jobs.append((people, os.path.join(tdir, 'fotos', '%s_%s.png' % (body, name)), shot, yaws, cols))
    os.makedirs(os.path.join(tdir, 'fotos'))
    shots = two_at_a_time(lambda j: shoot(j[0], j[1], pack, j[2], j[3], j[4]), jobs)
    failed = [(o, m) for o, c, m in shots if c]
    print('photographed', len(shots) - len(failed), 'of', len(shots), 'sheets')
    before, after = count(LIB), count(lib, {'CLOTH_CURATION': curation})
    valid, wearing, bad = check_draws(lib, curation, piece)
    size = added_bytes(pack, PACK, bodies, piece)
    report(tdir, piece, card, bodies, warnings, shots, failed, before, after, valid, wearing, bad, size)
    print('TRIED', piece, '->', os.path.join(tdir, 'informe.md'))


def num(n):
    """A whole number written the Spanish way: 9 074 969 344 980."""
    return f'{n:,}'.replace(',', ' ')


def report(tdir, piece, card, bodies, warnings, shots, failed, before, after, valid, wearing, bad, size):
    rows = {(r['body'], r['age']): r['count'] for r in before['rows']}
    lines = ['# Prueba de %s: %s' % (piece, card['name']), '',
             'Ficha: `%s`' % json.dumps(card, ensure_ascii=False), '',
             'Cuerpos: %s.' % ', '.join(BODY_NAME[b] for b in bodies), '',
             '## Piel que asoma', '']
    lines += ['- `%s`' % w for w in warnings] or ['Sin avisos (o no es una prenda sobre la piel).']
    lines += ['', '## Cuántos personajes suma', '',
              '| cuerpo | edad | antes | después |', '|---|---|---:|---:|']
    for r in after['rows']:
        lines.append('| %s | %d | %s | %s |' % (BODY_NAME[r['body']], r['age'], num(rows.get((r['body'], r['age']), 0)),
                                                num(r['count'])))
    lines += ['', 'Total: %s → %s (×%s).' % (num(before['total']), num(after['total']),
                                          ('%.3f' % (after['total'] / before['total'])).replace('.', ',')),
              '', '## Sorteo', '',
              '%d de %d personajes sorteados con la pieza dentro de la cuenta; %d la llevan.' % (valid, DRAWS, wearing)]
    lines += ['- semilla %d: %s' % (s, '; '.join(e)) for s, e in bad]
    lines += ['', '## Peso', '', 'Añade %s MB al paquete.' % ('%.2f' % (size / 1e6)).replace('.', ','), '', '## Fotos', '']
    lines += ['- %s' % os.path.relpath(o, tdir) for o, c, m in shots if not c]
    lines += ['- FALLÓ %s: %s' % (os.path.relpath(o, tdir), m) for o, m in failed]
    if warnings: lines += ['', 'Recortes de cada aviso en `piel/`.']
    open(os.path.join(tdir, 'informe.md'), 'w').write('\n'.join(lines) + '\n')


def keep(piece):
    tdir = os.path.join(STAGE, 'prueba', piece)
    if not os.path.exists(os.path.join(tdir, 'informe.md')): sys.exit('%s has no finished trial in %s' % (piece, tdir))
    t = json.load(open(os.path.join(tdir, 'prueba.json')))
    cur = json.load(open(CURATION))
    new = with_card(cur, piece, t['card'])
    pack = os.path.join(tdir, 'paquete')
    for body in t['bodies']:
        for f in piece_files(os.path.join(t['harvest'], body), piece):
            if os.path.lexists(os.path.join(LIB, body, f)): sys.exit('%s already in lib/%s' % (f, body))
        for e in ('.glb', '.json'):
            if os.path.lexists(os.path.join(PACK, body, piece + e)): sys.exit('%s%s already in the pack' % (piece, e))
    for body in t['bodies']:
        for f in piece_files(os.path.join(t['harvest'], body), piece):
            os.makedirs(os.path.dirname(os.path.join(LIB, body, f)), exist_ok=True)
            shutil.copyfile(os.path.join(t['harvest'], body, f), os.path.join(LIB, body, f))
        for e in ('.glb', '.json'):
            shutil.copyfile(os.path.join(pack, body, piece + e), os.path.join(PACK, body, piece + e))
    for f in new_textures(pack, PACK):
        shutil.copyfile(os.path.join(pack, 'textures', f), os.path.join(PACK, 'textures', f))
    write_curation(new)
    done = os.path.join(STAGE, 'aprobadas', piece)
    os.makedirs(os.path.dirname(done), exist_ok=True)
    shutil.rmtree(pack); shutil.rmtree(os.path.join(tdir, 'lib'))
    shutil.move(tdir, done)
    print('KEPT', piece, 'on', ', '.join(t['bodies']), '- photos and report in', done)


def drop(piece, why=None):
    tdir = os.path.join(STAGE, 'prueba', piece)
    if not os.path.exists(tdir): sys.exit('%s is not being tried' % piece)
    if why:
        t = json.load(open(os.path.join(tdir, 'prueba.json')))
        write_curation(without_trial(json.load(open(CURATION)), piece, t['card']['name'], why))
    shutil.rmtree(tdir)
    print('DROPPED', piece)


def write_curation(cur):
    with open(CURATION, 'w') as f:
        json.dump(cur, f, ensure_ascii=False, indent=1)
        f.write('\n')


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    h = sub.add_parser('harvest'); h.add_argument('character'); h.add_argument('--prefix')
    t = sub.add_parser('try'); t.add_argument('piece')
    t.add_argument('--slot', required=True); t.add_argument('--sex', required=True); t.add_argument('--name', required=True)
    t.add_argument('--class', dest='cls'); t.add_argument('--place')
    t.add_argument('--open', action='store_true'); t.add_argument('--closes-torso', action='store_true')
    t.add_argument('--young-only', action='store_true'); t.add_argument('--not-on', nargs='*', default=[])
    t.add_argument('--sleeves', choices=('long', 'short', 'none')); t.add_argument('--bun', action='store_true')
    t.add_argument('--needs', choices=('bun',))
    # sober: one of the hairstyles the old women are drawn with (generate.hair_choices)
    t.add_argument('--sober', action='store_true')
    # ornamented: a hairstyle with its own ornaments (a pin, a flower) takes no other on the head (generate.draw)
    t.add_argument('--ornamented', action='store_true')
    t.add_argument('--again', action='store_true')
    k = sub.add_parser('keep'); k.add_argument('piece')
    d = sub.add_parser('drop'); d.add_argument('piece'); d.add_argument('--why')
    a = ap.parse_args(argv)
    if a.cmd == 'harvest': harvest(a.character, a.prefix)
    elif a.cmd == 'try':
        try:
            card = make_card(a.slot, a.sex, a.name, a.cls, a.place, a.open, a.closes_torso, a.young_only, a.not_on,
                             a.sleeves, a.bun, a.needs, a.sober, a.ornamented)
        except ValueError as e:
            sys.exit(str(e))
        try_piece(a.piece, card, a.again)
    elif a.cmd == 'keep': keep(a.piece)
    else: drop(a.piece, a.why)


if __name__ == '__main__':
    main()
