"""Make the pictures of the opening story out of their AI bases.

The bases live in art_bases/story/ (kept out of git), made with Gemini (see
docs 006-Arte-y-Sonido/003-arte-con-ia). Three of them are the same Hall of
Lamps edited step by step, so they line up pixel by pixel: whatever differs
between two of them is the one thing that was changed.

    python3 -I tools/art/cut_story.py

Writes to assets/story/:
- funeral.jpg, hall_heir.jpg, qi_lamp.jpg, shen_messenger.jpg: as painted;
- hall.jpg: the hall with the window of the ancient lamp dark, so the game
  can draw its flame on top and make it lean;
- old_window.png: the lit window of the ancient lamp without its flame, in
  its box, with an alpha made from the difference with the version where it
  is out;
- old_flame.png: the flame alone, in the same box: the brightest part of the
  window, so the game can make it lean while the lit glass stays;
- head_lit.png: the lantern of the head of the family lit, in its box, with
  an alpha made from the difference with the hall where it is unlit.

Sharper files: when art_bases/story/x4/ holds the bases enlarged four times
(same names, .png, made with Real-ESRGAN), they are brought down to twice the
size of the painting and used instead. The boxes below stay in pixels of the
painting as Gemini gave it (756 x 1344); they are scaled to the files, and
repeated in StoryPicture: a test keeps them equal.
"""
import os
import sys

from PIL import Image, ImageChops, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASES = os.path.join(ROOT, "art_bases", "story")
OUT = os.path.join(ROOT, "assets", "story")

PAINTING = (756, 1344)
PLAIN = ("funeral", "hall_heir", "qi_lamp", "shen_messenger")
HALL = "hall"
OLD_OUT = "hall_old_out"
HEAD_LIT = "hall_head_lit"

# The window of the ancient lamp, and the lantern of the head of the family.
OLD_FLAME_BOX = (362, 562, 394, 602)
HEAD_BOX = (348, 705, 410, 800)

# How different a pixel must be to belong to what changed.
THRESHOLD = 18
# How bright (0-255) the flame is, against the lit glass around it.
FLAME_FROM = 205
FLAME_FULL = 225
# How wide the soft edge of a piece is, in pixels of the painting.
FEATHER = 6
JPEG_QUALITY = 88


def factor() -> int:
    """2 when the enlarged bases are there, 1 when only the painted ones are."""
    return 2 if os.path.isdir(os.path.join(BASES, "x4")) else 1


def base(name: str) -> Image.Image:
    enlarged = os.path.join(BASES, "x4", name + ".png")
    if factor() == 2:
        if not os.path.exists(enlarged):
            raise SystemExit("missing enlarged base: %s" % enlarged)
        image = Image.open(enlarged).convert("RGB")
        if max(image.convert("L").getextrema()) < 8:
            raise SystemExit("enlarged base is black, enlarge it again: %s" % enlarged)
        return image.resize((PAINTING[0] * 2, PAINTING[1] * 2), Image.LANCZOS)
    painted = os.path.join(BASES, name + ".jpeg")
    if not os.path.exists(painted):
        raise SystemExit("missing base: %s" % painted)
    return Image.open(painted).convert("RGB")


def scaled(box: tuple) -> tuple:
    return tuple(v * factor() for v in box)


def difference_mask(one: Image.Image, other: Image.Image) -> Image.Image:
    """255 where the two differ, softened so the edge does not show."""
    grey = ImageChops.difference(one, other).convert("L")
    mask = grey.point(lambda v: 255 if v > THRESHOLD else int(255 * v / THRESHOLD))
    return mask.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.2 * factor()))


def feathered(mask: Image.Image) -> Image.Image:
    """The mask fading to nothing toward the edges of its box, so the box
    itself never shows."""
    width, height = mask.size
    edge = Image.new("L", mask.size)
    reach = FEATHER * factor()
    edge.putdata([int(255 * min(1.0, min(x, y, width - 1 - x, height - 1 - y) / reach))
                  for y in range(height) for x in range(width)])
    return ImageChops.multiply(mask, edge)


def piece(source: Image.Image, without: Image.Image, box: tuple) -> Image.Image:
    box = scaled(box)
    cut = source.crop(box)
    cut.putalpha(feathered(difference_mask(cut, without.crop(box))))
    return cut


def flame_mask(window: Image.Image) -> Image.Image:
    """255 on the flame, the brightest part of the window; soft at its edge."""
    span = float(FLAME_FULL - FLAME_FROM)
    grey = window.convert("L").point(lambda v: max(0, min(255, int(255 * (v - FLAME_FROM) / span))))
    return grey.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.8 * factor()))


def without_flame(window: Image.Image, flame: Image.Image) -> Image.Image:
    """The lit window with the flame painted over in the colour of its glass."""
    rgb = window.convert("RGB")
    glass = [rgb.getpixel((x, y)) for y in range(rgb.height) for x in range(rgb.width)
             if 170 <= sum(rgb.getpixel((x, y))) / 3 < FLAME_FROM and flame.getpixel((x, y)) == 0]
    if not glass:
        raise SystemExit("no lit glass found around the ancient flame")
    colour = tuple(sum(c[i] for c in glass) // len(glass) for i in range(3))
    filled = Image.composite(Image.new("RGB", rgb.size, colour), rgb, flame.filter(ImageFilter.GaussianBlur(factor())))
    filled.putalpha(window.getchannel("A"))
    return filled


def main() -> int:
    os.makedirs(OUT, exist_ok=True)
    for name in PLAIN:
        base(name).save(os.path.join(OUT, name + ".jpg"), quality=JPEG_QUALITY)

    hall = base(HALL)
    old_out = base(OLD_OUT)
    head_lit = base(HEAD_LIT)

    window = piece(hall, old_out, OLD_FLAME_BOX)
    flame_alpha = flame_mask(window)
    without_flame(window, flame_alpha).save(os.path.join(OUT, "old_window.png"))
    flame = window.convert("RGB")
    flame.putalpha(flame_alpha)
    flame.save(os.path.join(OUT, "old_flame.png"))
    piece(head_lit, hall, HEAD_BOX).save(os.path.join(OUT, "head_lit.png"))

    # The hall the game shows: the ancient lamp's window dark, nothing else.
    dark = hall.copy()
    box = scaled(OLD_FLAME_BOX)
    dark.paste(old_out.crop(box), box[:2])
    dark.save(os.path.join(OUT, HALL + ".jpg"), quality=JPEG_QUALITY)

    print("wrote 8 files to %s (x%d)" % (OUT, factor()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
