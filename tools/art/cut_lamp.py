"""Cut the official lamp of the game out of its AI bases.

The bases live in art_bases/lamp/ (kept out of git): the lamp lit and the
same lamp unlit, both on plain white, made with Gemini (see docs
006-Arte-y-Sonido/003-arte-con-ia). The unlit one came smaller; it is the same
picture at another size, so it is brought to the size of the lit one first.

The white around the lamp is taken away by filling from the borders, not by
colour alone: the lit glass is almost white too and must stay. Both files
share one mask and one box, so the game lays the lit one over the unlit one
and the lamp lights by fading, without anything moving.

    python3 -I tools/art/cut_lamp.py

Writes assets/lamp/lamp_unlit.png and assets/lamp/lamp_lit.png.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASES = os.path.join(ROOT, "art_bases", "lamp")
OUT = os.path.join(ROOT, "assets", "lamp")

LIT = "lamp_lit.png"
UNLIT = "lamp_unlit.jpeg"

# How far from pure white a pixel may be and still count as background.
WHITE_TOLERANCE = 22
# Height of the files the game uses, in pixels: the lamp is never shown
# taller than about 250 points, so this is enough on dense phone screens.
HEIGHT = 640
MARGIN = 8


def outside(image: Image.Image) -> Image.Image:
    """The background reached from the borders: 255 there, 0 on the lamp."""
    grey = image.convert("L")
    marker = (255, 0, 0)
    flood = image.convert("RGB").copy()
    width, height = flood.size
    for x in range(0, width, 16):
        for y in (0, height - 1):
            if grey.getpixel((x, y)) >= 255 - WHITE_TOLERANCE and flood.getpixel((x, y)) != marker:
                ImageDraw.floodfill(flood, (x, y), marker, thresh=WHITE_TOLERANCE)
    for y in range(0, height, 16):
        for x in (0, width - 1):
            if grey.getpixel((x, y)) >= 255 - WHITE_TOLERANCE and flood.getpixel((x, y)) != marker:
                ImageDraw.floodfill(flood, (x, y), marker, thresh=WHITE_TOLERANCE)
    red, green, blue = flood.split()
    is_marker = ImageChops.multiply(red.point(lambda v: 255 if v == 255 else 0),
                                    ImageChops.invert(green).point(lambda v: 255 if v == 255 else 0))
    return ImageChops.multiply(is_marker, ImageChops.invert(blue).point(lambda v: 255 if v == 255 else 0))


def white(image: Image.Image) -> Image.Image:
    """255 where every channel is close to pure white."""
    bands = [band.point(lambda v: 255 if v >= 255 - WHITE_TOLERANCE else 0) for band in image.split()]
    return ImageChops.multiply(ImageChops.multiply(bands[0], bands[1]), bands[2])


def main() -> int:
    lit_path = os.path.join(BASES, LIT)
    unlit_path = os.path.join(BASES, UNLIT)
    for path in (lit_path, unlit_path):
        if not os.path.exists(path):
            print("missing base: %s" % path, file=sys.stderr)
            return 1
    lit = Image.open(lit_path).convert("RGB")
    unlit = Image.open(unlit_path).convert("RGB").resize(lit.size, Image.LANCZOS)

    # One mask for both: the lamp is wherever either of them is not background.
    # White closed in by the lamp (the holes of the jade discs) is background
    # too when both versions have it: the lit glass is white only when lit.
    background = ImageChops.multiply(outside(lit), outside(unlit))
    background = ImageChops.lighter(background, ImageChops.multiply(white(lit), white(unlit)))
    alpha = ImageChops.invert(background)
    # Soften the cut edge by a pixel so it does not look jagged once scaled.
    alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.0))
    box = alpha.point(lambda v: 255 if v > 8 else 0).getbbox()
    if box is None:
        print("no lamp found on the bases", file=sys.stderr)
        return 1
    box = (max(0, box[0] - MARGIN), max(0, box[1] - MARGIN),
           min(lit.width, box[2] + MARGIN), min(lit.height, box[3] + MARGIN))

    os.makedirs(OUT, exist_ok=True)
    scale = HEIGHT / float(box[3] - box[1])
    size = (round((box[2] - box[0]) * scale), HEIGHT)
    for name, image in (("lamp_lit", lit), ("lamp_unlit", unlit)):
        cut = image.copy()
        cut.putalpha(alpha)
        cut = cut.crop(box).resize(size, Image.LANCZOS)
        cut.save(os.path.join(OUT, name + ".png"))
    print("wrote 2 files to %s (%d x %d)" % (OUT, size[0], size[1]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
