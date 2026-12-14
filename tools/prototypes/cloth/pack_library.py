"""Turn the harvested library into what the game ships:
python3 -I pack_library.py <lib dir> <bodies dir> <out dir>

<lib dir>/<body>/ holds each piece fitted to that body (.glb + .json) and its
dye maps (dye/); <bodies dir> the four base bodies (<file>.glb).

Writes into <out dir>:
- textures/<hash>.webp: every image once, lossless (dye maps, the images of
  ornaments that keep their own colour, the clothes painted on the skin, the
  cover for the band painted over the chest);
- <body>/<piece>.glb: the piece's mesh, hair thinned to 30 % of its
  triangles for the phone, without images;
- <body>/<piece>.json: its card, now saying which texture paints each of its
  materials;
- bodies/<body>.glb: the base body with only the face shapes the game uses
  and its images as lossless WebP;
- bodies/<body>.json: its skin's band cover, if it has one;
- faces/: the wrinkles and painted beards laid over grown faces (paint_age.py).
"""
import hashlib, io, json, os, struct, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
# add_piece.py tries a new piece with a copy of curation.json (CLOTH_CURATION)
CURATION = os.environ.get('CLOTH_CURATION') or os.path.join(HERE, 'curation.json')
BLENDER = os.path.expanduser('~/.local/share/blender/blender')
BODIES = {'hombre': 'hombredesnudo', 'mujer': 'mujerdesnuda', 'nino': 'ninodesnudo', 'nina': 'ninadesnuda'}
# Who wears what: a body gets only the pieces of its sex and those for both.
SEX = {'hombre': 'm', 'nino': 'm', 'mujer': 'f', 'nina': 'f'}
# The share of triangles a piece keeps, by what it is. Only hair is thinned:
# collapsing a garment's edges drags its seams across the texture and paints
# specks of the next colour on it, and garments are light anyway.
RATIO = {'hair': 0.3, 'accessory': 1.0}
RATIO_DEFAULT = 1.0


def ratio_for(slot, meta):
    """The share of its triangles a piece keeps: its slot's (RATIO), but all of them for a piece made by
    code (build_ornaments.py: its 'source'), already as light as it should be. A hairstyle made there,
    thinned like a harvested one, lost its parting, came out jagged at the crown and its strands blotched
    (revision/bloque6/monos/adelgazado_30.png)."""
    if meta.get('source') == 'build_ornaments.py': return 1.0
    return RATIO.get(slot, RATIO_DEFAULT)
# The face shapes the game uses: the everyday and special expressions, closed
# and smiling eyes (blinking, meditating) and the five vowels (speaking). The
# other forty-odd VRoid shapes are dropped: they were three quarters of a body.
KEEP_SHAPES = {'Fcl_ALL_Neutral', 'Fcl_ALL_Angry', 'Fcl_ALL_Fun', 'Fcl_ALL_Joy', 'Fcl_ALL_Sorrow',
               'Fcl_ALL_Surprised', 'Fcl_EYE_Joy', 'Fcl_EYE_Close', 'Fcl_MTH_A', 'Fcl_MTH_I',
               'Fcl_MTH_U', 'Fcl_MTH_E', 'Fcl_MTH_O'}
# Texels darker than this on the body's skin are the band painted over the chest.
BAND_DARK = 0.3


def read_glb(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    doc = json.loads(b[20:20 + n])
    start = 20 + n
    bin_len = struct.unpack('<I', b[start:start + 4])[0]
    return doc, b[start + 8:start + 8 + bin_len]


def write_glb(path, doc, binary):
    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    binary += b'\0' * (-len(binary) % 4)
    total = 12 + 8 + len(js) + 8 + len(binary)
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, total))
        f.write(struct.pack('<II', len(js), 0x4E4F534A) + js)
        f.write(struct.pack('<II', len(binary), 0x004E4942) + binary)


def image_bytes(doc, binary, index):
    bv = doc['bufferViews'][doc['images'][index]['bufferView']]
    off = bv.get('byteOffset', 0)
    return binary[off:off + bv['byteLength']]


def webp(image: Image.Image) -> bytes:
    out = io.BytesIO()
    image.save(out, 'WEBP', lossless=True, quality=100, method=6)
    return out.getvalue()


class Textures:
    """Every texture once, named by its content."""
    def __init__(self, out):
        self.dir = os.path.join(out, 'textures')
        os.makedirs(self.dir, exist_ok=True)
        self.done = {}

    def add(self, image: Image.Image) -> str:
        key = hashlib.md5(image.tobytes() + repr((image.mode, image.size)).encode()).hexdigest()[:16]
        if key not in self.done:
            path = os.path.join(self.dir, key + '.webp')
            if not os.path.exists(path):
                open(path, 'wb').write(webp(image))
            self.done[key] = True
        return 'textures/' + key + '.webp'


def drop_shapes(doc):
    """Only the face shapes in KEEP_SHAPES stay on every mesh."""
    for mesh in doc.get('meshes', []):
        names = mesh.get('extras', {}).get('targetNames')
        if not names:
            continue
        keep = [k for k, n in enumerate(names) if n in KEEP_SHAPES]
        mesh['extras']['targetNames'] = [names[k] for k in keep]
        if 'weights' in mesh:
            mesh['weights'] = [mesh['weights'][k] for k in keep]
        for prim in mesh['primitives']:
            if 'targets' in prim:
                prim['targets'] = [prim['targets'][k] for k in keep]
                if 'extras' in prim and 'targetNames' in prim['extras']:
                    prim['extras']['targetNames'] = mesh['extras']['targetNames']


def drop_unused(doc):
    """Accessors and buffer views nothing points at any more are removed, the rest renumbered."""
    used = set()
    for mesh in doc.get('meshes', []):
        for prim in mesh['primitives']:
            used.update(prim['attributes'].values())
            if 'indices' in prim:
                used.add(prim['indices'])
            for t in prim.get('targets', []):
                used.update(t.values())
    for skin in doc.get('skins', []):
        if 'inverseBindMatrices' in skin:
            used.add(skin['inverseBindMatrices'])
    for anim in doc.get('animations', []):
        for smp in anim['samplers']:
            used.update((smp['input'], smp['output']))
    acc_map = {old: new for new, old in enumerate(sorted(used))}
    doc['accessors'] = [doc['accessors'][old] for old in sorted(used)]
    remap = lambda a: acc_map[a]
    for mesh in doc.get('meshes', []):
        for prim in mesh['primitives']:
            prim['attributes'] = {k: remap(v) for k, v in prim['attributes'].items()}
            if 'indices' in prim:
                prim['indices'] = remap(prim['indices'])
            if 'targets' in prim:
                prim['targets'] = [{k: remap(v) for k, v in t.items()} for t in prim['targets']]
    for skin in doc.get('skins', []):
        if 'inverseBindMatrices' in skin:
            skin['inverseBindMatrices'] = remap(skin['inverseBindMatrices'])
    for anim in doc.get('animations', []):
        for smp in anim['samplers']:
            smp['input'], smp['output'] = remap(smp['input']), remap(smp['output'])
    views = {a['bufferView'] for a in doc['accessors'] if 'bufferView' in a}
    views |= {im['bufferView'] for im in doc.get('images', []) if 'bufferView' in im}
    view_map = {old: new for new, old in enumerate(sorted(views))}
    doc['bufferViews'] = [doc['bufferViews'][old] for old in sorted(views)]
    for a in doc['accessors']:
        if 'bufferView' in a:
            a['bufferView'] = view_map[a['bufferView']]
    for im in doc.get('images', []):
        if 'bufferView' in im:
            im['bufferView'] = view_map[im['bufferView']]


def body_to_webp(src, out_glb):
    """The base body with only the face shapes the game uses, its images
    re-encoded as lossless WebP."""
    doc, binary = read_glb(src)
    drop_shapes(doc)
    drop_unused(doc)
    blobs = []
    for i, im in enumerate(doc.get('images', [])):
        data = webp(Image.open(io.BytesIO(image_bytes(doc, binary, i))))
        blobs.append(data)
    # rebuild the binary: every buffer view as it was, images replaced
    image_views = {im['bufferView']: k for k, im in enumerate(doc.get('images', []))}
    new_bin = bytearray()
    for v, bv in enumerate(doc['bufferViews']):
        off = bv.get('byteOffset', 0)
        data = blobs[image_views[v]] if v in image_views else binary[off:off + bv['byteLength']]
        new_bin += b'\0' * (-len(new_bin) % 4)
        bv['byteOffset'] = len(new_bin)
        bv['byteLength'] = len(data)
        new_bin += data
    doc['buffers'] = [{'byteLength': len(new_bin)}]
    for im in doc.get('images', []):
        im['mimeType'] = 'image/webp'
    for t in doc.get('textures', []):
        src_index = t.pop('source', None)
        if src_index is not None:
            t.setdefault('extensions', {})['EXT_texture_webp'] = {'source': src_index}
    for key in ('extensionsUsed', 'extensionsRequired'):
        names = doc.setdefault(key, [])
        if 'EXT_texture_webp' not in names:
            names.append('EXT_texture_webp')
    write_glb(out_glb, doc, bytes(new_bin))
    return doc, binary


def band_cover(doc, binary, textures):
    """A layer for the skin: the dark band over the chest painted in the skin
    colour around it, clear everywhere else. None when the body has no band."""
    for mat in doc.get('materials', []):
        if 'Body_00_SKIN' not in mat.get('name', ''):
            continue
        tex = mat.get('pbrMetallicRoughness', {}).get('baseColorTexture')
        if tex is None:
            continue
        t = doc['textures'][tex['index']]
        src = t.get('source', t.get('extensions', {}).get('EXT_texture_webp', {}).get('source'))
        img = Image.open(io.BytesIO(image_bytes(doc, binary, src))).convert('RGBA')
        w, h = img.size
        px = img.load()
        lum = lambda c: (c[0] + c[1] + c[2]) / 765.0
        skin = max((px[x, y] for x, y in ((w // 4, h // 2), (w // 2, h // 3), (3 * w // 4, h // 2), (w // 2, h // 2))), key=lum)
        cover = Image.new('RGBA', img.size, (0, 0, 0, 0))
        cp = cover.load()
        found = 0
        for y in range(h):
            for x in range(w):
                c = px[x, y]
                if c[3] > 127 and lum(c) < BAND_DARK:
                    cp[x, y] = skin[:3] + (255,)
                    found += 1
        return textures.add(cover) if found else None
    return None


def card_of(lib, body, name, here, textures, ratio):
    """Writes the packed card of one piece (its json, saying which texture paints each material) into
    here and returns its line for pack_meshes.py."""
    glb = os.path.join(lib, body, name + '.glb')
    meta = json.load(open(os.path.join(lib, body, name + '.json')))
    dye_path = os.path.join(lib, body, 'dye', name + '__dye.json')
    dye = json.load(open(dye_path)) if os.path.exists(dye_path) else {'images': {}, 'materials': {}}
    src_doc, src_bin = read_glb(glb)
    named = {im.get('name'): k for k, im in enumerate(src_doc.get('images', []))}
    paints = {}
    for mat, image in dye['materials'].items():
        info = dye['images'].get(image)
        if info is None:
            continue
        if info.get('keep'):
            img = Image.open(io.BytesIO(image_bytes(src_doc, src_bin, named[image])))
            paints[mat] = {'texture': textures.add(img), 'keep': True}
        else:
            img = Image.open(os.path.join(lib, body, 'dye', info['dye']))
            paints[mat] = {'texture': textures.add(img), 'zones': info['zones']}
            # a belt dyed as a trim (retouch_dye.py trim): the zone of the colours it is painted in
            if info.get('trim'): paints[mat]['trim'] = info['trim']
    meta['paints'] = paints
    if 'paint' in meta:
        meta['skin_paint'] = textures.add(Image.open(os.path.join(lib, body, meta.pop('paint'))))
    meta.pop('dir', None)
    json.dump(meta, open(os.path.join(here, name + '.json'), 'w'), indent=1)
    return f'{glb} {os.path.join(here, name + ".glb")} {ratio}'


def repaint(lib, pack, body, name):
    """A packed piece given the textures its library dye maps now hold (retouch_dye.py), the rest of its
    card (the skin it hides, its swinging bones) and its mesh kept. Returns the textures it no longer
    uses (other pieces may still)."""
    path = os.path.join(pack, body, name + '.json')
    card = json.load(open(path))
    old = {p['texture'] for p in card.get('paints', {}).values()}
    with tempfile.TemporaryDirectory() as tmp:
        os.makedirs(os.path.join(tmp, body))
        card_of(lib, body, name, os.path.join(tmp, body), Textures(pack), 1.0)
        fresh = json.load(open(os.path.join(tmp, body, name + '.json')))
    card['paints'] = fresh['paints']
    if 'skin_paint' in fresh: card['skin_paint'] = fresh['skin_paint']
    json.dump(card, open(path, 'w'), indent=1)
    return sorted(old - {p['texture'] for p in card['paints'].values()})


def pack_meshes(listing):
    """pack_meshes.py over one listing: how many meshes it packed and its exit status."""
    r = subprocess.run(['nice', BLENDER, '--background', '--python', os.path.join(HERE, 'pack_meshes.py'), '--', listing],
                       capture_output=True, text=True)
    return sum(1 for l in r.stdout.splitlines() if l.startswith('PACKED')), r.returncode


def pack_pieces(lib, out, body, ratios):
    """Packs a few pieces of one body into an already packed library (add_piece.py): ratios is
    {piece: the share of its triangles kept}. Returns the count packed and pack_meshes' exit status."""
    textures = Textures(out)
    here = os.path.join(out, body)
    os.makedirs(here, exist_ok=True)
    lines = [card_of(lib, body, name, here, textures, ratio) for name, ratio in ratios.items()]
    listing = os.path.join(here, 'pieces.txt')
    open(listing, 'w').write('\n'.join(lines) + '\n')
    try:
        return pack_meshes(listing)
    finally:
        os.remove(listing)


def main():
    lib, bodies, out = sys.argv[1:4]
    cur = json.load(open(CURATION))['pieces']
    textures = Textures(out)
    os.makedirs(os.path.join(out, 'bodies'), exist_ok=True)
    jobs = {}
    for body, file in BODIES.items():
        src = os.path.join(bodies, file + '.glb')
        doc, binary = read_glb(src)
        cover = band_cover(doc, binary, textures)
        body_to_webp(src, os.path.join(out, 'bodies', body + '.glb'))
        json.dump({'body': body, 'band_cover': cover}, open(os.path.join(out, 'bodies', body + '.json'), 'w'), indent=1)
        here = os.path.join(out, body)
        os.makedirs(here, exist_ok=True)
        lines = []
        for name, card in cur.items():
            glb = os.path.join(lib, body, name + '.glb')
            if card['sex'] not in (SEX[body], 'both') or not os.path.exists(glb):
                continue
            meta = json.load(open(os.path.join(lib, body, name + '.json')))
            lines.append(card_of(lib, body, name, here, textures, ratio_for(card['slot'], meta)))
        listing = os.path.join(here, 'meshes.txt')
        open(listing, 'w').write('\n'.join(lines) + '\n')
        jobs[body] = listing
    # two Blender runs at a time keeps the machine well under its limits
    def run(listing):
        return (listing,) + pack_meshes(listing)
    with ThreadPoolExecutor(2) as pool:
        for listing, n, code in pool.map(run, jobs.values()):
            print('meshes', listing, n, 'exit', code)
    face_layers(os.path.join(out, 'bodies', 'hombre.glb'), os.path.join(out, 'faces'))


def face_layers(body_glb, out):
    """The wrinkles and painted beards (paint_age.py), drawn over the grown bodies' face texture: the man's
    and the woman's faces share its layout."""
    doc, binary = read_glb(body_glb)
    for m in doc['materials']:
        if 'Face_00_SKIN' not in m['name']: continue
        t = doc['textures'][m['pbrMetallicRoughness']['baseColorTexture']['index']]
        src = t.get('source', t.get('extensions', {}).get('EXT_texture_webp', {}).get('source'))
        os.makedirs(out, exist_ok=True)
        face = os.path.join(out, 'face.png')
        Image.open(io.BytesIO(image_bytes(doc, binary, src))).save(face)
        subprocess.run(['python3', '-I', os.path.join(HERE, 'paint_age.py'), face, out], check=True)
        os.remove(face)
        return


if __name__ == '__main__':
    main()
