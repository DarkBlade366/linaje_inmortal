"""Cut the icons of the game out of their AI sheet.

The base lives in art_bases/icons/ (kept out of git): one picture made with
Gemini with nine icons in a 3 x 3 grid on plain white (see docs
006-Arte-y-Sonido/003-arte-con-ia). Each cell is cut on its own.

The white around each icon is taken away by filling from the borders of its
cell, not by colour alone, so white inside an icon (the robes, the shine of
the crystal) stays. The flame and the crystal were painted with a soft glow
that fades into the white: for those two only, near the cut edge, how far a
very light pixel is from white becomes how opaque it is, and its colour is taken back out of the white, so
on the dark bar the glow stays a glow and leaves no pale rim.

    python3 -I tools/art/cut_icons.py

Writes one png per icon to assets/icons/.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHEET = os.path.join(ROOT, "art_bases", "icons", "icon_sheet.jpeg")
OUT = os.path.join(ROOT, "assets", "icons")

# The icons in the order of the grid, left to right and top to bottom.
NAMES = [
    "valley", "cultivation", "family",
    "hall", "storage", "stones",
    "herbs", "roots", "pills",
]
# The icons painted with a soft glow that fades into the white, and how light
# a pixel near their edge must be to be taken as glow: darker ones are paint
# and keep their colour. The lotus has pale pink petals at its edge, so only
# the lightest pixels count there.
GLOWING = {"cultivation": 190, "stones": 120}
# How far from pure white a pixel may be and still count as background.
WHITE_TOLERANCE = 22
# How wide, in pixels of the sheet, the band along the cut edge is where a
# glow fading into the white is turned into transparency.
GLOW_BAND = 18
# The longest side of the files the game uses: the bar shows them at about
# 50 points, so this is enough on dense phone screens.
SIDE = 160
MARGIN = 4


def outside(cell: Image.Image) -> Image.Image:
    """The background reached from the borders of the cell: 255 there, 0 on the icon."""
    marker = (255, 0, 0)
    flood = cell.copy()
    grey = cell.convert("L")
    width, height = flood.size
    starts = [(x, y) for x in range(0, width, 8) for y in (0, height - 1)]
    starts += [(x, y) for y in range(0, height, 8) for x in (0, width - 1)]
    for point in starts:
        if grey.getpixel(point) >= 255 - WHITE_TOLERANCE and flood.getpixel(point) != marker:
            ImageDraw.floodfill(flood, point, marker, thresh=WHITE_TOLERANCE)
    red, green, blue = flood.split()
    is_marker = ImageChops.multiply(red.point(lambda v: 255 if v == 255 else 0),
                                    ImageChops.invert(green).point(lambda v: 255 if v == 255 else 0))
    return ImageChops.multiply(is_marker, ImageChops.invert(blue).point(lambda v: 255 if v == 255 else 0))


def cut(cell: Image.Image, glow_lightness: int) -> Image.Image:
    """The icon of one cell on transparency, trimmed to its edges."""
    background = outside(cell)
    # The band along the cut edge, inside the icon.
    near = background
    for _ in range(GLOW_BAND // 4):
        near = near.filter(ImageFilter.MaxFilter(9))
    band = ImageChops.multiply(near, ImageChops.invert(background))
    pixels = cell.load()
    band_pixels = band.load()
    alpha = ImageChops.invert(background)
    alpha_pixels = alpha.load()
    out = Image.new("RGBA", cell.size)
    out_pixels = out.load()
    width, height = cell.size
    for y in range(height):
        for x in range(width):
            r, g, b = pixels[x, y]
            a = alpha_pixels[x, y]
            if glow_lightness and a and band_pixels[x, y] and min(r, g, b) >= glow_lightness:
                # The share of the pixel that is not white.
                cover = max(255 - r, 255 - g, 255 - b) / float(255 - 0)
                cover = min(1.0, cover * 1.6)
                if cover <= 0.0:
                    a = 0
                else:
                    a = round(a * cover)
                    r, g, b = (max(0, min(255, round((c - 255 * (1.0 - cover)) / cover))) for c in (r, g, b))
            out_pixels[x, y] = (r, g, b, a)
    # Soften the cut edge by a pixel so it does not look jagged once scaled.
    a = out.getchannel("A").filter(ImageFilter.GaussianBlur(0.7))
    out.putalpha(ImageChops.darker(a, out.getchannel("A")))
    box = out.getchannel("A").point(lambda v: 255 if v > 12 else 0).getbbox()
    if box is None:
        return None
    box = (max(0, box[0] - MARGIN), max(0, box[1] - MARGIN),
           min(width, box[2] + MARGIN), min(height, box[3] + MARGIN))
    out = out.crop(box)
    scale = SIDE / float(max(out.size))
    return out.resize((max(1, round(out.width * scale)), max(1, round(out.height * scale))), Image.LANCZOS)


def main() -> int:
    if not os.path.exists(SHEET):
        print("missing base: %s" % SHEET, file=sys.stderr)
        return 1
    sheet = Image.open(SHEET).convert("RGB")
    side = sheet.width // 3
    os.makedirs(OUT, exist_ok=True)
    for index, name in enumerate(NAMES):
        row, column = divmod(index, 3)
        cell = sheet.crop((column * side, row * side, (column + 1) * side, (row + 1) * side))
        icon = cut(cell, GLOWING.get(name, 0))
        if icon is None:
            print("no icon found in cell %d (%s)" % (index + 1, name), file=sys.stderr)
            return 1
        icon.save(os.path.join(OUT, name + ".png"))
    print("wrote %d files to %s" % (len(NAMES), OUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
