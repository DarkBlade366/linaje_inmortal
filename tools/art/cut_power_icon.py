"""Cut the icon of Power (a fist in a soft golden glow) out of its picture.

The base is art_bases/icons/power_source.jpeg (kept out of git): one fist
painted by Gemini on plain white, with the forearm below the wrist. The arm is
faded into the white from the wrist down, so the icon ends softly there and
not in a hard straight line; then it is cut like the sheet's glowing icons
(tools/art/cut_icons.py), keeping the glow as a glow on dark screens.

    python3 -I tools/art/cut_power_icon.py

Writes assets/icons/power.png.
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_icons  # noqa: E402

SOURCE = os.path.join(cut_icons.ROOT, "art_bases", "icons", "power_source.jpeg")
TARGET = os.path.join(cut_icons.OUT, "power.png")
# The picture is brought to about the size of one cell of the icon sheet, so
# the glow band of cut_icons has the same reach.
WORK_SIDE = 384
# Where the wrist starts and where the arm has faded into the white, as shares
# of the picture's height.
FADE_FROM = 0.74
FADE_TO = 0.84
# How light the glow's pixels are: the skin is darker and keeps its colour.
GLOW_LIGHTNESS = 190


def fade_arm(picture: Image.Image) -> Image.Image:
    """The picture with everything under the wrist blended into white."""
    out = picture.copy()
    pixels = out.load()
    width, height = out.size
    start, end = round(height * FADE_FROM), round(height * FADE_TO)
    for y in range(start, height):
        white = 1.0 if y >= end else (y - start) / float(end - start)
        for x in range(width):
            r, g, b = pixels[x, y]
            pixels[x, y] = tuple(round(c + (255 - c) * white) for c in (r, g, b))
    return out


def main() -> int:
    if not os.path.exists(SOURCE):
        print("missing base: %s" % SOURCE, file=sys.stderr)
        return 1
    picture = Image.open(SOURCE).convert("RGB").resize((WORK_SIDE, WORK_SIDE), Image.LANCZOS)
    icon = cut_icons.cut(fade_arm(picture), GLOW_LIGHTNESS)
    if icon is None:
        print("no icon found", file=sys.stderr)
        return 1
    icon.save(TARGET)
    print("%s %dx%d" % (TARGET, icon.width, icon.height))
    return 0


if __name__ == "__main__":
    sys.exit(main())
