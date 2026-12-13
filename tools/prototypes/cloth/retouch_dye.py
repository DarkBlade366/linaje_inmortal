"""retouch_dye.py: retouches the dye map of a harvested piece (dye_zones.py's R = how light each texel is
against its zone, A = the texture's alpha) when what the character's painter drew does not suit the game.

  python3 retouch_dye.py fill <dye.png> <out.png>
      large white patches (R saturated) are filled with the cloth around them, its grain included: the martial trousers
      (h386108) had pale thigh panels that read as skin seen through the cloth;
  python3 retouch_dye.py plain <dye.png> <out.png>
      the cloth made plain: only its broad folds kept, softened, and a faint weave laid over; seams,
      pockets, belt loops and the strong sheen go (the work trousers, o15, read as modern jeans).

The alpha is left as it is. plain keeps the cloth's average lightness (the zone's colour stays the colour
the game paints); fill leaves the cloth round the patch as it was.
"""
import sys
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


def main():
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
