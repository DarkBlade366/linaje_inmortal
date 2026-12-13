"""Cut the app icon out of the two Gemini bases in art_bases/app_icon/.

icon_lamp.jpeg is the lantern over the night background, icon_background.jpeg
the same background alone. The lantern is whatever differs from the
background; it is shrunk to fit inside the circle Android cuts icons to and
set back on the background.

Writes assets/app_icon/: icon.png (the whole icon), foreground.png (the
lantern alone, transparent) and background.png, all 1024 x 1024.
"""
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASE = os.path.join(ROOT, "art_bases", "app_icon")
OUT = os.path.join(ROOT, "assets", "app_icon")
SIZE = 1024
# How far a pixel must differ from the bare background to be the lantern.
DIFF = 38
# The share of the icon the lantern may span: Android keeps a circle of
# about 66 % of the adaptive icon, so the lantern stays inside it.
SPAN = 0.60
# The share of the lantern's height, from the bottom, that is its foot.
FOOT = 0.2


def lantern_mask(lamp: Image.Image, back: Image.Image) -> Image.Image:
    diff = ImageChops.difference(lamp, back).convert("L")
    hard = diff.point(lambda v: 255 if v > DIFF else 0)
    # Close the small holes (jade discs, dark bronze) and drop specks.
    hard = hard.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9))
    hard = hard.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    # Whatever the outside cannot reach is inside the lantern: dark bronze
    # as dark as the night still belongs to it.
    outside = hard.copy()
    ImageDraw.floodfill(outside, (0, 0), 128)
    hard = outside.point(lambda v: 0 if v == 128 else 255)
    # The foot is round and solid: below the tassels each row of it is
    # filled from its leftmost to its rightmost pixel.
    box = hard.getbbox()
    px = hard.load()
    for y in range(box[3] - round((box[3] - box[1]) * FOOT), box[3]):
        xs = [x for x in range(box[0], box[2]) if px[x, y]]
        for x in range(xs[0], xs[-1] + 1) if xs else ():
            px[x, y] = 255
    return hard.filter(ImageFilter.GaussianBlur(1.5))


def main() -> None:
    lamp = Image.open(os.path.join(BASE, "icon_lamp.jpeg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    back = Image.open(os.path.join(BASE, "icon_background.jpeg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    mask = lantern_mask(lamp, back)
    box = mask.point(lambda v: 255 if v > 128 else 0).getbbox()
    piece = lamp.convert("RGBA")
    piece.putalpha(mask)
    piece = piece.crop(box)
    scale = SPAN * SIZE / max(piece.width, piece.height)
    piece = piece.resize((round(piece.width * scale), round(piece.height * scale)), Image.LANCZOS)
    fore = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    fore.alpha_composite(piece, ((SIZE - piece.width) // 2, (SIZE - piece.height) // 2))
    os.makedirs(OUT, exist_ok=True)
    fore.save(os.path.join(OUT, "foreground.png"))
    back.save(os.path.join(OUT, "background.png"))
    whole = back.convert("RGBA")
    whole.alpha_composite(fore)
    whole.convert("RGB").save(os.path.join(OUT, "icon.png"))
    print("lantern box", box, "->", piece.size)


if __name__ == "__main__":
    main()
