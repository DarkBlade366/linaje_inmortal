"""Cut the icons of the game out of their AI sheets.

The bases live in art_bases/icons/ (kept out of git): pictures made with
Gemini, each a grid of icons on plain white (see docs
006-Arte-y-Sonido/003-arte-con-ia). The first, the places and resources, is
3 x 3; then the tasks and states, the person, the actions and the groups of
the force, each 3 x 3, and the traits of character, 4 across and 3 down;
then the path, the debt and the lamps, 3 x 3, and the events of the valley,
4 across and 5 down.
Each cell is cut on its own.

The white around each icon is taken away by filling from the borders of its
cell, not by colour alone, so white inside an icon (the robes, the shine of
the crystal) stays. The flame and the crystal were painted with a soft glow
that fades into the white: for those two only, near the cut edge, how far a
very light pixel is from white becomes how opaque it is, and its colour is taken back out of the white, so
on the dark bar the glow stays a glow and leaves no pale rim.

    python3 -I tools/art/cut_icons.py [sheet.jpeg ...]

Writes one png per icon to assets/icons/; with sheet names, only theirs.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "icons")

# Each sheet: its file, how many icons across and down, and their names in
# the order of the grid, left to right and top to bottom.
SHEETS = [
    ("icon_sheet.jpeg", 3, 3, [
        "valley", "cultivation", "family",
        "hall", "storage", "stones",
        "herbs", "roots", "pills",
    ]),
    ("sheet_tasks.jpeg", 3, 3, [
        "task_vein", "task_fields", "task_mountains",
        "task_guard", "task_teach", "task_hall",
        "injury", "bottleneck", "insight",
    ]),
    ("sheet_person.jpeg", 3, 3, [
        "root", "loyalty", "foundation",
        "character", "lamp", "history",
        "authority", "report", "tide",
    ]),
    ("sheet_actions.jpeg", 3, 3, [
        "heal", "bath", "salute",
        "talk", "pact", "breakthrough",
        "speed", "impulse", "favour",
    ]),
    ("sheet_groups.jpeg", 3, 3, [
        "elders", "adults", "youths",
        "little", "branches", "pupils",
        "servants", "villagers", "disciples",
    ]),
    ("sheet_traits.jpeg", 4, 3, [
        "trait_disciplined", "trait_lazy", "trait_patient", "trait_reckless",
        "trait_loyal", "trait_ambitious", "trait_serene", "trait_proud",
        "trait_generous", "trait_envious", "trait_prudent", "trait_resentful",
    ]),
    ("sheet_path.jpeg", 3, 3, [
        "path", "ranking", "search",
        "realm_body", "realm_qi", "realm_unknown",
        "seal_done", "seal_missing", "bond",
    ]),
    ("sheet_events.jpeg", 4, 5, [
        "event_overwork", "event_herb_dispute", "event_beast", "event_merchant",
        "event_birthday", "event_shen_offer", "event_vein_crack", "event_thief",
        "event_spar", "event_blight", "event_wanderer", "event_villager",
        "event_stagnant_cave", "event_old_herb", "event_awakening", "event_master",
        "event_collapse", "shen", "stream", "duel",
    ]),
    ("sheet_shen.jpeg", 3, 3, [
        "debt", "pay", "dig",
        "face_shen", "meditation", "vein",
        "lamp_dim", "lamp_bright", "smoke",
    ]),
]
# The icons painted with a soft glow that fades into the white, and how light
# a pixel near their edge must be to be taken as glow: darker ones are paint
# and keep their colour. The lotus has pale pink petals at its edge, so only
# the lightest pixels count there.
GLOWING = {
    "event_old_herb": 190, "event_awakening": 190, "lamp_dim": 190, "lamp_bright": 190,
    "path": 150, "ranking": 190, "realm_body": 150, "realm_qi": 190, "bond": 120,
    "cultivation": 190, "stones": 120,
    "insight": 150, "loyalty": 190, "tide": 190, "salute": 190,
    "breakthrough": 190, "speed": 150, "impulse": 190, "branches": 190,
    "trait_ambitious": 190,
}
# Icons wrapped in mist or a pale glow that is not along their edge: anywhere
# inside them, a pixel this light or lighter turns into transparency in the
# share it is white, so the haze shows the screen behind instead of a white
# patch.
HAZY = {"event_blight": 240, "path": 238, "realm_qi": 215, "realm_unknown": 225}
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


def cut(cell: Image.Image, glow_lightness: int, haze_lightness: int = 0) -> Image.Image:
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
            glowing = glow_lightness and band_pixels[x, y] and min(r, g, b) >= glow_lightness
            hazy = haze_lightness and min(r, g, b) >= haze_lightness
            if a and (glowing or hazy):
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


def cut_sheet(path: str, across: int, down: int, names: list) -> int:
    """Cuts every cell of one sheet; returns how many it wrote, or -1."""
    if not os.path.exists(path):
        print("missing base: %s" % path, file=sys.stderr)
        return -1
    sheet = Image.open(path).convert("RGB")
    width = sheet.width / float(across)
    height = sheet.height / float(down)
    for index, name in enumerate(names):
        row, column = divmod(index, across)
        cell = sheet.crop((round(column * width), round(row * height),
                           round((column + 1) * width), round((row + 1) * height)))
        icon = cut(cell, GLOWING.get(name, 0), HAZY.get(name, 0))
        if icon is None:
            print("no icon found in cell %d of %s (%s)" % (index + 1, path, name), file=sys.stderr)
            return -1
        icon.save(os.path.join(OUT, name + ".png"))
    return len(names)


def main() -> int:
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:]
    written = 0
    for file, across, down, names in SHEETS:
        if only and file not in only:
            continue
        count = cut_sheet(os.path.join(ROOT, "art_bases", "icons", file), across, down, names)
        if count < 0:
            return 1
        written += count
    print("wrote %d files to %s" % (written, OUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
