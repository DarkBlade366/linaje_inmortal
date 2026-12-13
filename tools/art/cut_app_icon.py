"""Build the app icon: the official lantern over the night background.

The background is Gemini's art_bases/app_icon/icon_background.jpeg (the night
and the misty mountains, without the lantern). The lantern is the game's own
lit lantern, assets/lamp/lamp_lit.png, already cut out cleanly: cutting the
one Gemini drew in the icon by difference lost the dark bronze, which is as
dark as the night behind it.

The lantern fits inside the circle Android cuts icons to, with a soft golden
glow behind it. Writes assets/app_icon/: icon.png (the whole icon),
foreground.png (the lantern and its glow, transparent) and background.png,
all 1024 x 1024.
"""
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BACK = os.path.join(ROOT, "art_bases", "app_icon", "icon_background.jpeg")
LAMP = os.path.join(ROOT, "assets", "lamp", "lamp_lit.png")
OUT = os.path.join(ROOT, "assets", "app_icon")
SIZE = 1024
# The share of the icon the lantern may span: Android keeps a circle of
# about 66 % of the adaptive icon, so the lantern stays inside it.
SPAN = 0.60
# The soft glow behind the flame.
GLOW_COLOUR = (255, 190, 90)
GLOW_RADIUS = 0.30
GLOW_STRENGTH = 150


def solid(lamp: Image.Image) -> Image.Image:
    """The lantern with its pinholes closed: where the lantern walls a pixel
    in on every side, the colour around it shows through from underneath."""
    closed = lamp.split()[3].filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    patch = lamp.filter(ImageFilter.MedianFilter(5))
    patch.putalpha(closed.point(lambda v: 255 if v > 200 else 0))
    under = Image.new("RGBA", lamp.size, (0, 0, 0, 0))
    under.alpha_composite(patch)
    under.alpha_composite(lamp)
    return under


def main() -> None:
    back = Image.open(BACK).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    lamp = solid(Image.open(LAMP).convert("RGBA"))
    lamp = lamp.crop(lamp.split()[3].getbbox())
    scale = SPAN * SIZE / max(lamp.width, lamp.height)
    lamp = lamp.resize((round(lamp.width * scale), round(lamp.height * scale)), Image.LANCZOS)
    at = ((SIZE - lamp.width) // 2, (SIZE - lamp.height) // 2)

    # A soft round glow; drawn on the whole canvas so its blur has room.
    glow = Image.new("L", (SIZE, SIZE), 0)
    r = round(SIZE * GLOW_RADIUS / 2)
    c = SIZE // 2
    ImageDraw.Draw(glow).ellipse((c - r, c - r, c + r, c + r), fill=GLOW_STRENGTH)
    glow = glow.filter(ImageFilter.GaussianBlur(r * 0.6))
    fore = Image.new("RGBA", (SIZE, SIZE), GLOW_COLOUR + (0,))
    fore.putalpha(glow)
    fore.alpha_composite(lamp, at)

    os.makedirs(OUT, exist_ok=True)
    fore.save(os.path.join(OUT, "foreground.png"))
    back.save(os.path.join(OUT, "background.png"))
    whole = back.convert("RGBA")
    whole.alpha_composite(fore)
    whole.convert("RGB").save(os.path.join(OUT, "icon.png"))
    print("lantern", lamp.size, "at", at)


if __name__ == "__main__":
    main()
