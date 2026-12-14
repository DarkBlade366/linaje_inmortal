"""retouch_dye.py: retouches the dye map of a harvested piece (dye_zones.py's R = how light each texel is
against its zone, A = the texture's alpha) when what the character's painter drew does not suit the game.

  python3 retouch_dye.py fill <dye.png> <out.png>
      large white patches (R saturated) are filled with the cloth around them, its grain included: the martial trousers
      (h386108) had pale thigh panels that read as skin seen through the cloth;
  python3 retouch_dye.py plain <dye.png> <out.png>
      the cloth made plain: only its broad folds kept, softened, and a faint weave laid over; seams,
      pockets, belt loops and the strong sheen go (the work trousers, o15, read as modern jeans).

  python3 retouch_dye.py trim <piece__dye.json> <image> [x0,y0,x1,y1]
      the whole texture, or only its texels in that box (fractions of its width and height, top left first), is a
      trim (a belt, a sash made as its own material): it is painted in the piece's trim
      colour, which never matches the cloth's (generate.zone_colour). Its texels go to the zone the trim takes
      (trim_zone): the second, or the third when the second is a pattern; the image's json entry keeps it as
      "trim" (and the box). h299121's dress had its belt the colour of the dress; the bow on its neckline shares
      the belt's texture and, trim coloured, read as a crumpled stain: only the belt's band is boxed.

The alpha is left as it is. plain keeps the cloth's average lightness (the zone's colour stays the colour
the game paints); fill leaves the cloth round the patch as it was.
"""
import math, sys
import numpy as np
from PIL import Image, ImageFilter

# a texel this light is part of a white patch
WHITE = 250
# a patch thinner than this (pixels) is a highlight or a stitch, not a patch
PATCH = 9
# how far round a patch its soft pale rim reaches (pixels, odd)
RIM_GROW = 11
# the folds kept by plain: lightness blurred this much (pixels of a 1024 texture), and their strength
FOLD_BLUR = 14
FOLD_KEEP = 0.55
# the weave: how strong its noise is, in lightness, and how fine
WEAVE = 0.035
SEED = 7
# a second or third zone over this share of the cloth is a pattern, not a trim
from generate import TRIM_SHARE


def white_patches(r, a):
    """The texels of large white patches: saturated, opaque, and in a blob at least PATCH across."""
    m = Image.fromarray(((r >= WHITE) & (a > 0)).astype(np.uint8) * 255)
    opened = m.filter(ImageFilter.MinFilter(PATCH)).filter(ImageFilter.MaxFilter(PATCH))
    # grown by a few texels, so the patch's soft rim goes with it
    return np.array(opened.filter(ImageFilter.MaxFilter(RIM_GROW))) > 0


def fill(r, hole, steps=4000, source=None):
    """The hole filled from its edge inwards with the average of its known neighbours (only those in
    source, when given: the cloth, not the empty texture round it)."""
    r = r.astype(np.float32).copy()
    known = ~hole if source is None else (~hole & source)
    for _ in range(steps):
        if (known | ~hole).all() if source is not None else known.all(): break
        s = np.zeros_like(r); n = np.zeros_like(r)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s += np.roll(np.where(known, r, 0), (dy, dx), (0, 1))
            n += np.roll(known.astype(np.float32), (dy, dx), (0, 1))
        new = (~known) & (n > 0) & (hole if source is not None else True)
        r[new] = s[new] / n[new]
        known = known | new
    return r


def patch(r, a, hole):
    """A white patch filled with the cloth round it: the fill from its rim, smoothed so it shows no
    streaks, and given the cloth's own grain (its fine noise, measured round the patch)."""
    cloth = (a > 0) & ~hole
    f = fill(r, hole, source=cloth)
    smooth = np.array(Image.fromarray(f.clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(12))).astype(np.float32)
    rim = np.array(Image.fromarray(hole.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(15))) > 0
    near = rim & cloth
    # as light as the cloth round it (the fill drew light in from a pale waistband it touches), the
    # change fading out towards the patch's edge, where the fill already meets the cloth
    inside = np.array(Image.fromarray(hole.astype(np.uint8) * 255).filter(ImageFilter.MinFilter(9)).filter(
        ImageFilter.GaussianBlur(8))).astype(np.float32) / 255
    smooth += (np.median(r[near]) - smooth[hole].mean()) * inside
    base = np.where(hole, smooth, f)
    grain_src = r.astype(np.float32) - np.array(Image.fromarray(r).filter(ImageFilter.GaussianBlur(2))).astype(np.float32)
    rng = np.random.default_rng(SEED)
    grain = rng.normal(0, grain_src[near].std(), r.shape).astype(np.float32)
    return np.where(hole, base + grain, r.astype(np.float32))


def plain(r, a):
    """Broad folds, softened, with a faint weave; the opaque cloth's mean lightness kept."""
    opaque = a > 0
    mean = r[opaque].mean()
    # blur only the cloth: the empty texture around would darken its edges
    filled = fill(r, ~opaque, steps=60)
    blurred = np.array(Image.fromarray(filled.clip(0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(FOLD_BLUR))).astype(np.float32)
    out = mean + (blurred - mean) * FOLD_KEEP
    rng = np.random.default_rng(SEED)
    weave = rng.normal(0, 1, r.shape).astype(np.float32)
    weave = np.array(Image.fromarray(((weave * 40) + 128).clip(0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(0.7))).astype(np.float32) - 128
    out += weave / 40 * WEAVE * 255
    out += mean - out[opaque].mean()
    return np.where(opaque, out, r)


def trim_zone(dye, image):
    """The zone a trim texture paints in: after the zones of the piece's main texture (the one with most
    zones, trims aside), the second when it has one only; a second zone that is already a trim is shared;
    one that is a pattern (more than TRIM_SHARE of the cloth) leaves the third."""
    others = [v for k, v in dye['images'].items() if k != image and not v.get('keep') and not v.get('trim')]
    if not others: raise ValueError('%s: no texture besides the trim to take the cloth colour' % image)
    shares = [z['share'] for z in max(others, key=lambda v: len(v['zones']))['zones']] or [1.0]
    if len(shares) == 1: return 1
    if shares[1] <= TRIM_SHARE: return 1
    if len(shares) == 2 or shares[2] <= TRIM_SHARE: return 2
    raise ValueError('%s: the main texture has a pattern in both its second and third zone' % image)


def trim(dye_json, image, box=None):
    """Marks one texture of a dye map as a trim, rewriting its dye png (R and A kept): all of it, or the texels
    in box (x0, y0, x1, y1, fractions); the rest is cloth (the first zone)."""
    import json, os
    with open(dye_json) as f: dye = json.load(f)
    if image not in dye['images']: raise ValueError('%s: no such image (%s)' % (image, ', '.join(dye['images'])))
    entry = dye['images'][image]
    if entry.get('keep'): raise ValueError('%s keeps its own colours: it is not dyed' % image)
    entry.pop('trim', None); entry.pop('trim_box', None)
    if box is not None and not (0 <= box[0] < box[2] <= 1 and 0 <= box[1] < box[3] <= 1):
        raise ValueError('box %s: x0 < x1 and y0 < y1, all within 0..1' % (box,))
    zone = trim_zone(dye, image)
    png = os.path.join(os.path.dirname(dye_json), entry['dye'])
    px = np.array(Image.open(png).convert('RGBA'))
    h, w = px.shape[:2]
    inside = np.zeros((h, w), bool)
    if box is None: inside[:] = True
    else: inside[int(box[1] * h):int(math.ceil(box[3] * h)), int(box[0] * w):int(math.ceil(box[2] * w))] = True
    px[..., 1] = np.where(inside, 255 if zone == 1 else 0, 0)
    px[..., 2] = np.where(inside, 255 if zone == 2 else 0, 0)
    Image.fromarray(px).save(png)
    entry['trim'] = zone
    if box is not None: entry['trim_box'] = list(box)
    with open(dye_json, 'w') as f: json.dump(dye, f, indent=1)
    return zone


def main():
    if sys.argv[1:2] == ['trim']:
        box = [float(x) for x in sys.argv[4].split(',')] if len(sys.argv) > 4 else None
        print('TRIM', sys.argv[3], 'zone', trim(sys.argv[2], sys.argv[3], box))
        return
    op, src, dst = sys.argv[1:4]
    im = Image.open(src).convert('RGBA')
    px = np.array(im)
    r, a = px[..., 0], px[..., 3]
    if op == 'fill':
        hole = white_patches(r, a)
        print('FILL', src, 'texels', int(hole.sum()))
        new = patch(r, a, hole)
    elif op == 'plain':
        new = plain(r, a)
    else:
        sys.exit(__doc__)
    px[..., 0] = new.clip(0, 255).round().astype(np.uint8)
    Image.fromarray(px).save(dst)


if __name__ == '__main__':
    main()
