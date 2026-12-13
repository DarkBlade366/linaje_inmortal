"""hair_variant.py: a harvested hairstyle without some of its parts (an ornament: a flower, a pin), as a new
piece beside it, the rest of its mesh, skin and springs untouched.

  python3 hair_variant.py <lib body dir> <piece> <new piece> <material>... [--out DIR]

Every primitive painted with a material whose name holds one of <material> (e.g. HAIR_03) goes, and with
it the materials, textures and images nothing paints with any more. <new piece>.glb and its card
<new piece>.json are written to --out (the body dir by default); its dye maps are made by dye_zones.py as
for any harvested piece. Pure Python: no Blender, so the variant keeps every vertex of what stays.
"""
import argparse, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from pack_library import read_glb, write_glb, drop_unused


def renumber(items, used):
    """The kept items (indices in used, in order) and the map from their old index to the new."""
    keep = sorted(used)
    return [items[i] for i in keep], {old: new for new, old in enumerate(keep)}


def without_materials(doc, binary, names):
    """doc and binary with every primitive whose material name holds one of names removed, and the
    materials, textures, samplers, images, accessors and buffer views left unused dropped; the binary
    packed again with only what is used. Returns (doc, binary, the names of the materials removed)."""
    doc = json.loads(json.dumps(doc))
    mats = doc.get('materials', [])
    gone = {i for i, m in enumerate(mats) if any(n in m.get('name', '') for n in names)}
    for mesh in doc['meshes']:
        mesh['primitives'] = [p for p in mesh['primitives'] if p.get('material') not in gone]
        if not mesh['primitives']: raise ValueError('mesh %s would be left empty' % mesh.get('name'))
    used_mats = {p['material'] for mesh in doc['meshes'] for p in mesh['primitives'] if 'material' in p}
    removed = [mats[i]['name'] for i in sorted(set(range(len(mats))) - used_mats)]
    doc['materials'], mat_map = renumber(mats, used_mats)
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            if 'material' in p: p['material'] = mat_map[p['material']]
    # the textures the kept materials point at (any texture slot), then their images and samplers
    def tex_refs(node, out):
        if isinstance(node, dict):
            for k, v in node.items():
                if k.endswith('Texture') and isinstance(v, dict) and 'index' in v: out.append(v)
                else: tex_refs(v, out)
        elif isinstance(node, list):
            for v in node: tex_refs(v, out)
    refs = []
    tex_refs(doc['materials'], refs)
    if doc.get('textures'):
        doc['textures'], tex_map = renumber(doc['textures'], {r['index'] for r in refs})
        for r in refs: r['index'] = tex_map[r['index']]
        if doc.get('images'):
            doc['images'], im_map = renumber(doc['images'], {t['source'] for t in doc['textures'] if 'source' in t})
            for t in doc['textures']:
                if 'source' in t: t['source'] = im_map[t['source']]
        if doc.get('samplers'):
            doc['samplers'], sm_map = renumber(doc['samplers'], {t['sampler'] for t in doc['textures'] if 'sampler' in t})
            for t in doc['textures']:
                if 'sampler' in t: t['sampler'] = sm_map[t['sampler']]
    drop_unused(doc)
    # the binary with only the buffer views still pointed at, each on a 4-byte boundary
    out = bytearray()
    for bv in doc['bufferViews']:
        start = bv.get('byteOffset', 0)
        chunk = binary[start:start + bv['byteLength']]
        out += b'\0' * (-len(out) % 4)
        bv['byteOffset'] = len(out)
        out += chunk
    doc['buffers'] = [{'byteLength': len(out)}]
    for bv in doc['bufferViews']: bv['buffer'] = 0
    return doc, bytes(out), removed


def faces_of(doc):
    """The triangles of every primitive (from its index count)."""
    return sum(doc['accessors'][p['indices']]['count'] // 3 for m in doc['meshes'] for p in m['primitives'])


def make_variant(body_dir, piece, new, names, out=None):
    out = out or body_dir
    doc, binary = read_glb(os.path.join(body_dir, piece + '.glb'))
    doc, binary, removed = without_materials(doc, binary, names)
    if not removed: raise ValueError('no material of %s holds %s' % (piece, ', '.join(names)))
    os.makedirs(out, exist_ok=True)
    write_glb(os.path.join(out, new + '.glb'), doc, binary)
    card = json.load(open(os.path.join(body_dir, piece + '.json')))
    card.update({'piece': new, 'variant_of': piece, 'without': removed,
                 'materials': [m for m in card['materials'] if m not in removed], 'faces': faces_of(doc)})
    json.dump(card, open(os.path.join(out, new + '.json'), 'w'), indent=1)
    return removed


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('body_dir'); ap.add_argument('piece'); ap.add_argument('new')
    ap.add_argument('materials', nargs='+'); ap.add_argument('--out')
    a = ap.parse_args(argv)
    removed = make_variant(a.body_dir, a.piece, a.new, a.materials, a.out)
    print('VARIANT', a.new, 'without', removed)


if __name__ == '__main__':
    main()
