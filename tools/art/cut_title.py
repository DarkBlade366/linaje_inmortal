"""Cut the moving figures of the title picture out of the AI bases.

The bases live in art_bases/title/ (kept out of git). Gemini edited the same
picture step by step, so the versions line up pixel by pixel: whatever differs
between two of them is a figure that was removed. Each figure is taken from the
version that still has it, with an alpha made from that difference.

    python3 -I tools/art/cut_title.py

Writes assets/title/background.jpg and one PNG per figure.
"""
import os
import shutil
import sys

from PIL import Image, ImageChops, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASES = os.path.join(ROOT, "art_bases", "title")
OUT = os.path.join(ROOT, "assets", "title")

WITH_FIGHTERS = "title_with_fighters.jpeg"
NO_FIGHTERS = "title_no_fighters.jpeg"
EMPTY = "title_empty.jpeg"

# name, version that has it, version without it, box (left, top, right, bottom)
FIGURES = [
    ("fighter_left", WITH_FIGHTERS, NO_FIGHTERS, (494, 795, 539, 844)),
    ("fighter_right", WITH_FIGHTERS, NO_FIGHTERS, (554, 784, 609, 836)),
    # The flyers without their painted trails: the game draws its own.
    ("flyer_big", NO_FIGHTERS, EMPTY, (232, 432, 300, 487)),
    ("flyer_high", NO_FIGHTERS, EMPTY, (459, 368, 506, 415)),
    ("flyer_low", NO_FIGHTERS, EMPTY, (160, 530, 201, 567)),
    ("crane_a", NO_FIGHTERS, EMPTY, (119, 334, 163, 365)),
    ("crane_b", NO_FIGHTERS, EMPTY, (175, 371, 223, 397)),
    ("crane_c", NO_FIGHTERS, EMPTY, (630, 419, 657, 442)),
]

LOW = 14.0   # difference under this is noise of the JPEG: fully transparent
HIGH = 46.0  # difference over this is the figure: fully opaque


def cut(name: str, source: str, clean: str, box: tuple) -> None:
    with_it = Image.open(os.path.join(BASES, source)).convert("RGB").crop(box)
    without = Image.open(os.path.join(BASES, clean)).convert("RGB").crop(box)
    diff = ImageChops.difference(with_it, without)
    channels = diff.split()
    strongest = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
    alpha = strongest.point(lambda v: int(max(0.0, min(1.0, (v - LOW) / (HIGH - LOW))) * 255))
    # Close small holes inside the figure, then soften the edge by one pixel.
    alpha = alpha.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    alpha = alpha.filter(ImageFilter.GaussianBlur(0.6))
    figure = with_it.convert("RGBA")
    figure.putalpha(alpha)
    figure = figure.crop(figure.getbbox() or (0, 0, 1, 1))
    figure.save(os.path.join(OUT, name + ".png"))


def main() -> int:
    for base in (WITH_FIGHTERS, NO_FIGHTERS, EMPTY):
        if not os.path.exists(os.path.join(BASES, base)):
            print("missing base:", base)
            return 1
    os.makedirs(OUT, exist_ok=True)
    shutil.copyfile(os.path.join(BASES, EMPTY), os.path.join(OUT, "background.jpg"))
    for name, source, clean, box in FIGURES:
        cut(name, source, clean, box)
    print("wrote", len(FIGURES) + 1, "files to", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
