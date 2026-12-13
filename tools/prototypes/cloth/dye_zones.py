"""dye_zones.py: turns every texture of a harvested piece into a dye map, so the game can paint the piece
in any colour and keep its shading, folds and embroidery.

Usage: blender --background --python dye_zones.py -- <out dir> <piece.glb>...

For each texture it finds up to three colour zones (the cloth, its trim, an embroidery), by grouping the
colours of its opaque texels. The dye map keeps, per texel: R = how light it is against the average of its
zone (0.62 = the zone's average), G = belongs to the second zone, B = belongs to the third, A = the
texture's own alpha. A json beside it keeps each zone's original colour and share.
"""
import bpy, json, math, os, struct, sys, tempfile
import numpy as np

ZONE_MERGE = 22.0   # two zones closer than this (Lab distance) are the same colour, shaded differently
MIN_SHARE = 0.04    # a zone smaller than this share of the opaque texels joins its nearest zone
SAMPLE = 30000


def glb_materials(path):
    """Which image each material of the piece paints with."""
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    j = json.loads(b[20:20 + n])
    out = {}
    for m in j.get('materials', []):
        t = m.get('pbrMetallicRoughness', {}).get('baseColorTexture')
        if t is None: continue
        im = j['images'][j['textures'][t['index']]['source']]
        out[m['name']] = im.get('name') or 'image%d' % j['textures'][t['index']]['source']
    return out


def glb_images(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    j = json.loads(b[20:20 + n])
    off = 20 + n
    bin_len = struct.unpack('<I', b[off:off + 4])[0]
    blob = b[off + 8:off + 8 + bin_len]
    out = []
    for i, im in enumerate(j.get('images', [])):
        bv = j['bufferViews'][im['bufferView']]
        s = bv.get('byteOffset', 0)
        out.append((im.get('name') or 'image%d' % i, blob[s:s + bv['byteLength']]))
    return out


def to_lab(rgb):
    c = np.where(rgb > 0.04045, ((rgb + 0.055) / 1.055) ** 2.4, rgb / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.9505, 1.0, 1.089])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)


def zones_of(lab):
    """k-means with three centres on a sample, then merges centres that are the same colour."""
    rng = np.random.default_rng(7)
    smp = lab[rng.choice(len(lab), min(SAMPLE, len(lab)), replace=False)]
    feat = smp * np.array([0.6, 1.0, 1.0])  # lightness counts less: shading is not a new colour
    cent = feat[rng.choice(len(feat), 3, replace=False)]
    for _ in range(25):
        lab_idx = np.argmin(((feat[:, None] - cent[None]) ** 2).sum(2), 1)
        cent = np.array([feat[lab_idx == k].mean(0) if (lab_idx == k).any() else cent[k] for k in range(3)])
    share = np.array([(lab_idx == k).mean() for k in range(3)])
    keep = list(np.argsort(-share))
    # merge the same colour and the tiny zones into a bigger one
    final = []
    for k in keep:
        near = [f for f in final if np.linalg.norm(cent[k] - cent[f]) < ZONE_MERGE]
        if near or share[k] < MIN_SHARE:
            continue
        final.append(k)
    return cent[final]


def is_ornament(lab, hair):
    """A hairstyle's texture is an ornament (a flower, a gold pin, a white bow) when its colour is
    another hue than the hair's, or near white over hair that is not: not when it is only lighter or
    darker, as the back of many hairstyles is a shade of their front (an orange front over a dark red
    back was kept orange, undyeable)."""
    da, db = lab[1] - hair[1], lab[2] - hair[2]
    if math.hypot(da, db) <= ZONE_MERGE: return bool(lab[0] > 85 and math.hypot(lab[1], lab[2]) < 10 and hair[0] < 60)
    chroma = math.hypot(hair[1], hair[2])
    if chroma < 12: return True  # a grey or black hair: any colourful texture on it is an ornament
    turn = abs(math.degrees(math.atan2(lab[2], lab[1]) - math.atan2(hair[2], hair[1]))) % 360
    return bool(min(turn, 360 - turn) > 30)


def dye_map(path_png, out_png, one_zone=False):
    img = bpy.data.images.load(path_png)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb, a = px[..., :3], px[..., 3]
    flat = rgb.reshape(-1, 3); alpha = a.reshape(-1)
    opaque = alpha > 0.5
    lab = to_lab(flat)
    zones = []
    if opaque.sum() < 50 or one_zone:
        idx = np.zeros(len(flat), int); cent = np.zeros((1, 3))
    else:
        cent = zones_of(lab[opaque])
        feat = lab * np.array([0.6, 1.0, 1.0])
        idx = np.argmin(((feat[:, None] - cent[None]) ** 2).sum(2), 1)
    lum = lab[:, 0] / 100.0
    norm = np.zeros_like(lum)
    for k in range(len(cent)):
        sel = (idx == k) & opaque
        if not sel.any():
            continue
        mean_l = max(lum[sel].mean(), 0.05)
        norm[idx == k] = lum[idx == k] / mean_l * 0.62
        zones.append({'colour': [round(float(v), 3) for v in flat[sel].mean(0)], 'share': round(float(sel.mean() / max(opaque.mean(), 1e-6)), 3)})
    out = np.stack([np.clip(norm, 0, 1), (idx == 1).astype(np.float32), (idx == 2).astype(np.float32), alpha], 1)
    dst = bpy.data.images.new('dye', w, h, alpha=True)
    dst.pixels[:] = out.reshape(-1).tolist()
    dst.filepath_raw = out_png; dst.file_format = 'PNG'; dst.save()
    bpy.data.images.remove(dst); bpy.data.images.remove(img)
    return zones


def main():
    a = sys.argv[sys.argv.index('--') + 1:]
    out_dir, pieces = a[0], a[1:]
    os.makedirs(out_dir, exist_ok=True)
    tmp = tempfile.mkdtemp()
    for p in pieces:
        base = os.path.splitext(os.path.basename(p))[0]
        info = {}
        for name, data in glb_images(p):
            src = os.path.join(tmp, 'src.png'); open(src, 'wb').write(data)
            out = os.path.join(out_dir, '%s__%s__dye.png' % (base, name))
            # hair is one colour: its lighter streaks are shine, not a second zone
            info[name] = {'dye': os.path.basename(out), 'zones': dye_map(src, out, '__hair' in base)}
        if '__hair' in base and info:
            # a hairstyle's ornaments (a flower, a gold pin) are their own textures in their own colour:
            # they keep it; only the textures the colour of the hair are dyed
            first = min(info, key=lambda k: (0 if 'Back' in k else 1, k))
            mats = glb_materials(p)
            back = [img for m, img in mats.items() if 'HairBack' in m]
            ref = info[back[0] if back and back[0] in info else first]['zones'][0]['colour']
            ref_lab = to_lab(np.array([ref]))[0]
            for k, v in info.items():
                lab = to_lab(np.array([v['zones'][0]['colour']]))[0]
                v['keep'] = is_ornament(lab, ref_lab)
        mats = glb_materials(p)
        # an ornament's stone or metal (a material named *_STONE or *_METAL, build_ornaments.py) is
        # painted in its own colour: its texture is kept, not dyed
        for m, img in mats.items():
            if ('_STONE' in m or '_METAL' in m) and img in info: info[img]['keep'] = True
        info = {'images': info, 'materials': mats}
        json.dump(info, open(os.path.join(out_dir, base + '__dye.json'), 'w'), indent=1)
        print('DYE', base, {k: len(v['zones']) for k, v in info['images'].items()})


main()
