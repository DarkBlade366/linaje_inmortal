"""Cut the moving figures of the title picture out of the AI bases.

The bases live in art_bases/title/ (kept out of git). Gemini edited the same
picture step by step, so the versions line up pixel by pixel: whatever differs
between two of them is a figure that was removed. Each figure is taken from the
version that still has it, with an alpha made from that difference.

    python3 -I tools/art/cut_title.py

Writes assets/title/background.jpg and one PNG per figure.

The two who talk on the path are cut differently: each keeps its whole box,
so the game lays it exactly where it was painted, and the two poses of the
one who gestures share one mask, so one fades into the other without the
first showing through. The path under them comes from a third version
without them.

Sharper files: when art_bases/title/x4/ holds the bases enlarged four times
(same names, .png, made with Real-ESRGAN; see
docs 006-Arte-y-Sonido/003-arte-con-ia), they are brought down to twice the
size of the painting and used instead. The boxes below stay in pixels of
the painting as Gemini gave it (756 x 1344); they are scaled to the files.
"""
import os
import sys

from PIL import Image, ImageChops, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASES = os.path.join(ROOT, "art_bases", "title")
OUT = os.path.join(ROOT, "assets", "title")

WITH_FIGHTERS = "title_with_fighters.jpeg"
NO_FIGHTERS = "title_no_fighters.jpeg"
EMPTY = "title_empty.jpeg"
TALK_REST = "path_talk_rest.jpeg"
TALK_GESTURE = "path_talk_gesture.jpeg"
PATH_EMPTY = "path_empty.jpeg"
BASES_USED = (WITH_FIGHTERS, NO_FIGHTERS, EMPTY, TALK_REST, TALK_GESTURE, PATH_EMPTY)

# Where the path without the two is taken from; outside it the versions match.
PATH_PATCH = (640, 840, 730, 935)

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
]

# name, version that has it, versions whose figure shares the mask, box.
# The boxes are repeated in TitleScenery.TALKERS: a test keeps them equal.
TALKERS = [
    ("talker_left", TALK_REST, (TALK_GESTURE,), (650, 860, 683, 926)),
    ("talker_left_gesture", TALK_GESTURE, (TALK_REST,), (650, 860, 683, 926)),
    ("talker_right", TALK_REST, (), (685, 862, 722, 930)),
]

PAINTING = (756, 1344)
SHARP = 2  # how many times bigger the files are when the enlarged bases exist

LOW = 14.0   # difference under this is noise of the JPEG: fully transparent
HIGH = 46.0  # difference over this is the figure: fully opaque


def enlarged(base: str) -> str:
    return os.path.join(BASES, "x4", os.path.splitext(base)[0] + ".png")


def sharp() -> bool:
    return all(os.path.exists(enlarged(base)) for base in BASES_USED)


def blank(path: str) -> bool:
    """An enlarged base that came out black: the enlarger did not find its models."""
    return Image.open(path).convert("L").getextrema()[1] < 8


def open_base(base: str) -> Image.Image:
    """A base at the size the game uses: the enlarged one brought down to
    SHARP times the painting, or the one Gemini gave."""
    if sharp():
        big = Image.open(enlarged(base)).convert("RGB")
        return big.resize((PAINTING[0] * SHARP, PAINTING[1] * SHARP), Image.LANCZOS)
    return Image.open(os.path.join(BASES, base)).convert("RGB")


def scaled(box: tuple) -> tuple:
    factor = SHARP if sharp() else 1
    return tuple(side * factor for side in box)


def mask(with_it: Image.Image, without: Image.Image) -> Image.Image:
    diff = ImageChops.difference(with_it, without)
    channels = diff.split()
    strongest = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
    alpha = strongest.point(lambda v: int(max(0.0, min(1.0, (v - LOW) / (HIGH - LOW))) * 255))
    # Close small holes inside the figure, then soften the edge by one pixel.
    alpha = alpha.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    return alpha.filter(ImageFilter.GaussianBlur(0.6))


def cut(name: str, source: str, clean: str, box: tuple) -> None:
    box = scaled(box)
    with_it = open_base(source).crop(box)
    alpha = mask(with_it, open_base(clean).crop(box))
    figure = with_it.convert("RGBA")
    figure.putalpha(alpha)
    figure = figure.crop(figure.getbbox() or (0, 0, 1, 1))
    figure.save(os.path.join(OUT, name + ".png"))


def cut_in_place(name: str, source: str, sharing: tuple, box: tuple) -> None:
    """A figure that keeps its whole box, its mask joined with those of the
    versions in `sharing`."""
    box = scaled(box)
    path = open_base(PATH_EMPTY).crop(box)
    with_it = open_base(source).crop(box)
    alpha = mask(with_it, path)
    for other in sharing:
        alpha = ImageChops.lighter(alpha, mask(open_base(other).crop(box), path))
    figure = with_it.convert("RGBA")
    figure.putalpha(alpha)
    figure.save(os.path.join(OUT, name + ".png"))


def background() -> Image.Image:
    """The picture with nobody who moves: the empty one, with the path
    taken from the version without the two who talk."""
    picture = open_base(EMPTY)
    box = scaled(PATH_PATCH)
    picture.paste(open_base(PATH_EMPTY).crop(box), box[:2])
    return picture


def main() -> int:
    for base in BASES_USED:
        if not os.path.exists(os.path.join(BASES, base)):
            print("missing base:", base)
            return 1
    for base in BASES_USED:
        if os.path.exists(enlarged(base)) and blank(enlarged(base)):
            print("enlarged base is black, enlarge it again:", enlarged(base))
            return 1
    os.makedirs(OUT, exist_ok=True)
    background().save(os.path.join(OUT, "background.jpg"), quality=90 if sharp() else 95)
    for name, source, clean, box in FIGURES:
        cut(name, source, clean, box)
    for name, source, sharing, box in TALKERS:
        cut_in_place(name, source, sharing, box)
    written = len(FIGURES) + len(TALKERS) + 1
    print("wrote", written, "files to", OUT, "(sharp, x%d)" % SHARP if sharp() else "(as Gemini gave it)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
