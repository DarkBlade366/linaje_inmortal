"""Make the layers of the animated opening story out of their AI bases.

The bases live in art_bases/story_layers/ (kept out of git), made with Gemini
from the prompts in the story docs. Some are the same picture edited step by
step (the Hall dark and lit, the lamp dark and lit), so they line up pixel by
pixel: what differs between two of them is the light that was lit.

    python3 tools/art/cut_story_layers.py

Writes to assets/story/layers/:
- the plates, as painted (.jpg): funeral_valley, gate, hall_dark, lamp_dark,
  altar, hall_night;
- the lights (.png): hall_lights and lamp_lights, the lit picture where it is
  brighter than the dark one, with that difference as its alpha, so the game
  lights them over the dark plate; hall_lights.json and lamp_lights.json hold
  each light's box, so they can come on one by one;
- the figures, cut out of their flat green (.png, trimmed): mourners, elders,
  heir, messenger, guards;
- hand (.png): the arm that gives the lamp its qi, cut out of the lamp
  close up painted with it, by its difference with the same picture without
  it, so it has the very angle and light of the scene; hand.json holds its
  box in the painting;
- the flames, out of their black (.png): flame_lamp, flame_old;
- fog (.png): the band of mist at the foot of the sky picture, see-through
  where it is thin, mirrored at its right half so it can drift and repeat.

Sharper files: when art_bases/story_layers/x4/ holds the bases enlarged four
times (same names, .png, made with Real-ESRGAN), they are used, brought down
to twice the painting's size (1512 x 2688); else the bases are enlarged.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BASES = os.path.join(ROOT, "art_bases", "story_layers")
OUT = os.path.join(ROOT, "assets", "story", "layers")
PAINTING = (756, 1344)
SIZE = (PAINTING[0] * 2, PAINTING[1] * 2)

PLATES = {
    "funeral_valley": "01b_valle_sin_gente",
    "gate": "06a_puerta_sin_gente",
    "hall_dark": "H1a_salon_apagado",
    "lamp_dark": "H3a_lampara_de_cerca",
    "altar": "H4_lampara_antigua",
    "hall_night": "H5_noche",
}
LIGHTS = {
    "hall_lights": ("H1a_salon_apagado", "H1b_salon_encendido"),
    "lamp_lights": ("H3a_lampara_de_cerca", "H3b_lampara_de_cerca_encendida"),
}
# How wide each figure is cut at most, in pixels of its file: twice the
# widest it is drawn in the painting (StoryPicture.FIGURES), no more.
FIGURE_WIDTH = {
    "mourners": 1320,
    "elders": 320,
    "heir": 600,
    "messenger": 380,
    "guards": 250,
}
FIGURES = {
    "mourners": "01c_dolientes",
    "elders": "02b_mayores",
    "heir": "02c_heredero_espalda",
    "messenger": "06b_mensajero",
    "guards": "06c_guardias",
}
FLAMES = {
    "flame_lamp": "f1_llama_lampara",
    "flame_old": "f2_llama_antigua",
}
# How much brighter a lit pixel must be to count as light, and how much
# brighter it is when its light is whole (0-255 of lightness).
LIGHT_FROM = 10.0
LIGHT_FULL = 70.0
# A light smaller than this many pixels (at twice size) is a speck, not a lamp.
LIGHT_SMALLEST = 1500


def base(name):
    """A base at twice the painting's size, from its x4 file when there is one."""
    sharp = os.path.join(BASES, "x4", name + ".png")
    path = sharp if os.path.exists(sharp) else os.path.join(BASES, name + ".jpeg")
    picture = Image.open(path).convert("RGB")
    if picture.width > picture.height:
        return picture.resize((picture.width * SIZE[1] // picture.height // 2, SIZE[1] // 2), Image.LANCZOS)
    return picture.resize(SIZE, Image.LANCZOS)


def lightness(picture):
    pixels = np.asarray(picture, dtype=np.float32)
    return pixels.max(axis=2) * 0.5 + pixels.min(axis=2) * 0.5


def light_layer(dark, lit):
    """The lit picture with alpha where it is brighter than the dark one, and
    the boxes of its separate lights, in pixels of the painting."""
    gain = lightness(lit) - lightness(dark)
    alpha = np.clip((gain - LIGHT_FROM) / (LIGHT_FULL - LIGHT_FROM), 0.0, 1.0)
    mask = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3))
    layer = lit.copy()
    layer.putalpha(mask)
    return layer, boxes_of(np.asarray(mask) > 40)


def boxes_of(mask):
    """The boxes of the separate patches of a mask, joined when they touch:
    found on a coarse grid, so a lamp's glow and its flame are one."""
    cell = 12
    rows, cols = mask.shape[0] // cell, mask.shape[1] // cell
    grid = mask[: rows * cell, : cols * cell].reshape(rows, cell, cols, cell).any(axis=(1, 3))
    seen = np.zeros_like(grid)
    boxes = []
    for r in range(rows):
        for c in range(cols):
            if not grid[r, c] or seen[r, c]:
                continue
            stack = [(r, c)]
            seen[r, c] = True
            cells = []
            while stack:
                y, x = stack.pop()
                cells.append((y, x))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        ny, nx = y + dy, x + dx
                        if 0 <= ny < rows and 0 <= nx < cols and grid[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            stack.append((ny, nx))
            ys = [y for y, _ in cells]
            xs = [x for _, x in cells]
            top, left = min(ys) * cell, min(xs) * cell
            bottom, right = (max(ys) + 1) * cell, (max(xs) + 1) * cell
            if mask[top:bottom, left:right].sum() < LIGHT_SMALLEST:
                continue
            # In pixels of the painting, as the game places everything.
            boxes.append([left / 2, top / 2, (right - left) / 2, (bottom - top) / 2])
    boxes.sort(key=lambda box: (box[1], box[0]))
    return boxes


def cut_green(picture):
    """A figure out of its flat green: green that stands above red and blue
    is see-through, and what is left of it on the edges is greyed back."""
    pixels = np.asarray(picture, dtype=np.float32)
    red, green, blue = pixels[..., 0], pixels[..., 1], pixels[..., 2]
    spill = green - np.maximum(red, blue)
    alpha = 1.0 - np.clip((spill - 25.0) / 70.0, 0.0, 1.0)
    pixels[..., 1] = np.where(spill > 0, np.maximum(red, blue) + np.minimum(spill, 6.0), green)
    out = np.dstack([pixels, alpha * 255.0]).clip(0, 255).astype(np.uint8)
    figure = Image.fromarray(out, "RGBA")
    edge = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))
    figure.putalpha(edge.filter(ImageFilter.GaussianBlur(0.8)))
    return figure.crop(figure.getbbox())


def cut_black(picture):
    """A flame out of its black: as see-through as it is dark, its colour
    brought back to full where it is faint."""
    pixels = np.asarray(picture, dtype=np.float32) / 255.0
    alpha = np.clip(pixels.max(axis=2) * 1.15 - 0.04, 0.0, 1.0)
    colour = np.where(alpha[..., None] > 0.01, pixels / np.maximum(alpha[..., None], 0.01), 0.0)
    out = np.dstack([colour.clip(0, 1), alpha]) * 255.0
    flame = Image.fromarray(out.astype(np.uint8), "RGBA")
    return flame.crop(flame.getbbox())


def clean(picture):
    """A see-through picture with nothing kept where it cannot be seen, so the
    file stays small."""
    pixels = np.asarray(picture.convert("RGBA")).copy()
    pixels[pixels[..., 3] < 3] = 0
    return Image.fromarray(pixels, "RGBA")


def cut_fog(picture):
    """The mist at the foot of the sky picture: light where it is thick,
    see-through where the mountains show, faded at its top and bottom, and
    with its right half the mirror of its left so that it repeats."""
    band = picture.crop((0, int(picture.height * 0.58), picture.width, int(picture.height * 0.9)))
    shade = lightness(band)
    alpha = np.clip((shade - 150.0) / 65.0, 0.0, 1.0)
    rows = np.linspace(0.0, 1.0, alpha.shape[0])[:, None]
    alpha *= np.clip(rows / 0.3, 0.0, 1.0) * np.clip((1.0 - rows) / 0.3, 0.0, 1.0)
    half = band.width // 2
    pixels = np.asarray(band).copy()
    pixels[:, half:] = pixels[:, :half][:, ::-1][:, : band.width - half]
    alpha[:, half:] = alpha[:, :half][:, ::-1][:, : band.width - half]
    fog = Image.fromarray(np.dstack([pixels, alpha * 255.0]).astype(np.uint8), "RGBA")
    return fog.resize((fog.width // 2, fog.height // 2), Image.LANCZOS)


def largest_patch(mask, cell=8):
    """Where the largest patch of a mask lies, found on a coarse grid and
    grown by a cell: the specks around it are left out."""
    rows, cols = mask.shape[0] // cell, mask.shape[1] // cell
    grid = mask[: rows * cell, : cols * cell].reshape(rows, cell, cols, cell).mean(axis=(1, 3)) > 0.25
    seen = np.zeros_like(grid)
    best = []
    for r in range(rows):
        for c in range(cols):
            if not grid[r, c] or seen[r, c]:
                continue
            stack, cells = [(r, c)], []
            seen[r, c] = True
            while stack:
                y, x = stack.pop()
                cells.append((y, x))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < rows and 0 <= nx < cols and grid[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            if len(cells) > len(best):
                best = cells
    keep = np.zeros((rows, cols), dtype=bool)
    for y, x in best:
        keep[max(y - 1, 0): y + 2, max(x - 1, 0): x + 2] = True
    full = np.zeros(mask.shape, dtype=np.float32)
    full[: rows * cell, : cols * cell] = np.repeat(np.repeat(keep, cell, axis=0), cell, axis=1)
    return full


def cut_by_difference(without, with_it):
    """What was added to a picture, cut out by its difference with the same
    picture without it: the largest patch only, its holes filled, its edge
    soft. Returns the piece and its box in pixels of the painting."""
    pixels = np.asarray(with_it, dtype=np.float32)
    gap = np.abs(pixels - np.asarray(without, dtype=np.float32)).max(axis=2)
    seen = Image.fromarray((np.clip((gap - 14.0) / 30.0, 0.0, 1.0) * 255).astype(np.uint8))
    # Close the small holes where the piece happens to match what was behind.
    seen = seen.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.MinFilter(15))
    seen = np.asarray(seen).astype(np.float32) * largest_patch(np.asarray(seen) > 128)
    seen = Image.fromarray(seen.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
    piece = with_it.copy()
    piece.putalpha(seen)
    box = Image.fromarray((np.asarray(seen) > 128).astype(np.uint8) * 255).getbbox()
    margin = 6
    box = (max(box[0] - margin, 0), max(box[1] - margin, 0), min(box[2] + margin, piece.width), min(box[3] + margin, piece.height))
    return piece.crop(box), [box[0] / 2, box[1] / 2, (box[2] - box[0]) / 2, (box[3] - box[1]) / 2]


def main():
    if not os.path.isdir(BASES):
        sys.exit("No bases in " + BASES)
    os.makedirs(OUT, exist_ok=True)
    for name, source in PLATES.items():
        base(source).save(os.path.join(OUT, name + ".jpg"), quality=88)
    for name, (dark, lit) in LIGHTS.items():
        layer, boxes = light_layer(base(dark), base(lit))
        clean(layer).save(os.path.join(OUT, name + ".png"), optimize=True)
        with open(os.path.join(OUT, name + ".json"), "w") as out:
            json.dump(boxes, out, indent=1)
        print(name, len(boxes), "lights")
    for name, source in FIGURES.items():
        figure = cut_green(base(source))
        if figure.width > FIGURE_WIDTH[name]:
            tall = round(figure.height * FIGURE_WIDTH[name] / figure.width)
            figure = figure.resize((FIGURE_WIDTH[name], tall), Image.LANCZOS)
        clean(figure).save(os.path.join(OUT, name + ".png"), optimize=True)
    for name, source in FLAMES.items():
        flame = cut_black(base(source))
        flame.thumbnail((400, 800), Image.LANCZOS)
        clean(flame).save(os.path.join(OUT, name + ".png"), optimize=True)
    hand, box = cut_by_difference(base("H3a_lampara_de_cerca"), base("H3c_mano"))
    hand = hand.resize((hand.width // 2, hand.height // 2), Image.LANCZOS)
    clean(hand).save(os.path.join(OUT, "hand.png"), optimize=True)
    with open(os.path.join(OUT, "hand.json"), "w") as out:
        json.dump(box, out)
    print("hand", box)
    clean(cut_fog(base("01a_cielo"))).save(os.path.join(OUT, "fog.png"), optimize=True)
    print("written to", OUT)


if __name__ == "__main__":
    main()
