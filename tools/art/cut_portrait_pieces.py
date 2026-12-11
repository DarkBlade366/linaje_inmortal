"""Cut the painted portrait pieces of one body into game layers.

usage: python3 -I tools/art/cut_portrait_pieces.py young_man

Reads art_bases/characters/<body>/ (the bald mannequin base.jpeg and one
image per piece, each painted over that same mannequin) and writes
assets/characters/<body>/2d/<piece>.png at half size:

- base.png: the mannequin itself, kept in colour, cut from the white.
- face_*.png: the face only, kept in colour.
- every grey piece: its shading spread over the full grey range (red =
  how light, from the darkest to the lightest of that piece) and its shape
  in alpha, so the game paints it with any three tones. The white of the
  background that shows between an arm and the body, or between fingers,
  is never part of it, nor are loose specks away from the piece.
- <piece>_skin.png: the skin a grey piece repainted (a hand Gemini drew
  again inside a sleeve, toes in a sandal), kept in colour so it is not
  dyed like cloth. Only written when the piece has some.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
FACE_BOX = {"young_man": (318, 160, 440, 320), "young_woman": (318, 155, 440, 315)}
SCALE = 0.5
# How light, in every channel, a pixel must be to count as the white
# background.
WHITE = 236
# Where the head ends (full size): above it white is the whites of the eyes.
BELOW_HEAD = 330
# Fewest skin pixels (full size) worth a skin layer of their own.
MIN_SKIN = 400


def fill_holes(m):
    inv = m.copy()
    ImageDraw.floodfill(inv, (0, 0), 128)
    return inv.point(lambda v: 0 if v == 128 else 255)


def silhouette(img):
    g = img.convert("L").point(lambda v: 255 if v < 238 else 0)
    g = g.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    return fill_holes(g)


def layer_mask(base, img):
    """Where the piece differs from the bare mannequin, holes filled,
    never outside what is drawn in its own image."""
    # The channel that changes most: grey cloth over light skin barely
    # changes the lightness, but it does change the colour.
    r, g, b = ImageChops.difference(base, img).split()
    d = ImageChops.lighter(ImageChops.lighter(r, g), b)
    m = d.point(lambda v: 255 if v > 30 else 0).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    m = fill_holes(m).filter(ImageFilter.MinFilter(3))
    m = ImageChops.multiply(m, silhouette(img))
    return m.filter(ImageFilter.GaussianBlur(1))


def background_white(base, img):
    """White in the piece and white in the bare mannequin: background that
    shows through a gap, never cloth."""
    def white(i):
        r, g, b = i.split()
        return ImageChops.darker(ImageChops.darker(r, g), b).point(lambda v: 255 if v >= WHITE else 0)
    return ImageChops.multiply(white(img), white(base))


def skin(img):
    """Warm, coloured pixels: the grey pieces have no colour, so any of
    these is skin."""
    h, s, v = img.convert("HSV").split()
    r, _, b = img.split()
    warm = ImageChops.subtract(r, b).point(lambda d: 255 if d > 18 else 0)
    coloured = s.point(lambda x: 255 if x > 30 else 0)
    return ImageChops.multiply(warm, coloured).filter(ImageFilter.MaxFilter(3))


def without_specks(m):
    """Drops what stands alone away from the piece, keeps thin cords and
    strands that hang from it."""
    solid = m.point(lambda v: 255 if v > 128 else 0).filter(ImageFilter.MinFilter(7)).filter(ImageFilter.MaxFilter(7))
    return ImageChops.multiply(m, solid.filter(ImageFilter.MaxFilter(31)))


def invert(m):
    return m.point(lambda v: 255 - v)


def spread(img, mask):
    """The piece's lightness spread so its shadow sits at 0, its middle at
    128 and its light at 255: any three tones then map straight onto it."""
    lum = img.convert("L")
    vals = sorted(v for v, a in zip(lum.getdata(), mask.getdata()) if a > 200)
    if not vals:
        raise SystemExit("empty piece")
    p5, p50, p97 = vals[len(vals) * 5 // 100], vals[len(vals) // 2], vals[len(vals) * 97 // 100]

    def norm(v):
        if v <= p50:
            return max(0, min(127, round((v - p5) / max(1, p50 - p5) * 127)))
        return max(128, min(255, round(128 + (v - p50) / max(1, p97 - p50) * 127)))

    return lum.point(norm)


def save(img, path):
    w, h = img.size
    img.resize((round(w * SCALE), round(h * SCALE)), Image.LANCZOS).save(path, optimize=True)


def main():
    body = sys.argv[1]
    src = os.path.join(ROOT, "art_bases", "characters", body)
    out = os.path.join(ROOT, "assets", "characters", body, "2d")
    os.makedirs(out, exist_ok=True)
    base = Image.open(os.path.join(src, "base.jpeg")).convert("RGB")
    whole = base.convert("RGBA")
    # The white between curled fingers or an arm and the body is background,
    # but the whites of the eyes are not: the head is kept whole.
    gaps = background_white(base, base)
    ImageDraw.Draw(gaps).rectangle((0, 0, base.width, BELOW_HEAD), fill=0)
    whole.putalpha(ImageChops.multiply(silhouette(base), invert(gaps)).filter(ImageFilter.GaussianBlur(1)))
    save(whole, os.path.join(out, "base.png"))
    written = 1
    for name in sorted(os.listdir(src)):
        stem, ext = os.path.splitext(name)
        if ext != ".jpeg" or stem == "base" or not stem.startswith(("hair_", "face_", "top_", "bottom_", "robe_", "shoes_", "outer_", "ornament_")):
            continue
        img = Image.open(os.path.join(src, name)).convert("RGB")
        if img.size != base.size:
            raise SystemExit("%s is %s, the base is %s" % (name, img.size, base.size))
        mask = layer_mask(base, img)
        piece = stem[:-5] if stem.endswith("_grey") else stem
        if stem.startswith("face_"):
            box = Image.new("L", img.size, 0)
            ImageDraw.Draw(box).ellipse(FACE_BOX[body], fill=255)
            mask = ImageChops.multiply(mask, box.filter(ImageFilter.GaussianBlur(4)))
            layer = img.convert("RGBA")
        else:
            mask = ImageChops.multiply(mask, invert(background_white(base, img)))
            bare = skin(img)
            if not stem.startswith("hair_"):
                skin_mask = ImageChops.multiply(mask, bare)
                if sum(1 for v in skin_mask.getdata() if v > 128) >= MIN_SKIN:
                    flesh = img.convert("RGBA")
                    flesh.putalpha(skin_mask)
                    save(flesh, os.path.join(out, piece + "_skin.png"))
                    written += 1
                elif os.path.exists(os.path.join(out, piece + "_skin.png")):
                    os.remove(os.path.join(out, piece + "_skin.png"))
            mask = without_specks(ImageChops.multiply(mask, invert(bare)))
            grey = spread(img, mask)
            layer = Image.merge("RGBA", (grey, grey, grey, Image.new("L", img.size, 255)))
        layer.putalpha(mask)
        save(layer, os.path.join(out, piece + ".png"))
        written += 1
    print("wrote %d layers to %s" % (written, out))


main()
