"""Paints the layers that age a face and the beards drawn on the skin, over the VRoid face texture.

python3 paint_age.py <face texture png> <out dir>

The face texture is laid out from the front (eyes, nose and mouth at fixed places), so each layer is
drawn once for all bodies of that face and laid over the skin in the game like the other skin paints:
  wrinkles_1.png  grown-up: the folds from the nose to the mouth, a line under each eye
  wrinkles_2.png  old: those deeper, with crow's feet, the lines from the mouth down, a hollow under
                  the cheekbone and the brow's lines
  beard_shadow.png  a day's shadow on the jaw, the chin and over the lip
  beard_short.png   a short trimmed beard and moustache
  beard_full.png    a full beard down the jaw, moustache joined to it
Wrinkles are a darker shade of the skin (the game multiplies them by its tone). Beards are white
masks the game tints with the hair's colour, so grey-haired elders have grey beards.
"""
import math, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SRC, OUT = sys.argv[1], sys.argv[2]
S = 1024
# the face's landmarks on its texture (pixels), from the VRoid face: eyes' outer and inner corners,
# the nose's tip, the mouth's corners and middle
EYE_L_OUT, EYE_L_IN = (295, 545), (405, 560)
EYE_R_OUT, EYE_R_IN = (730, 545), (620, 560)
NOSE = (507, 670)
MOUTH_L, MOUTH_R, MOUTH = (448, 775), (576, 775), (512, 775)
CHIN = (512, 935)
# wrinkles: a shade of the skin, multiplied in the game by its tone
WRINKLE = (165, 110, 96)


def face_mask():
    """The face itself on the texture: lighter than the margin around it."""
    im = Image.open(SRC).convert('L')
    margin = im.getpixel((5, 5))  # the corner is always margin; the bottom edge can still be face
    face = im.point(lambda v: 255 if v > margin + 9 else 0).filter(ImageFilter.MinFilter(9))
    # the ears and the strips at the bottom corners are cut apart from the face: keep the face's round
    keep = Image.new('L', (S, S), 0); ImageDraw.Draw(keep).ellipse((20, 0, S - 20, 990), fill=255)
    return ImageChops.multiply(face, keep)


def curve(pts, steps=24):
    """A smooth line through three points (a quadratic curve)."""
    (x0, y0), (x1, y1), (x2, y2) = pts
    out = []
    for k in range(steps + 1):
        t = k / steps
        out.append(((1 - t) ** 2 * x0 + 2 * (1 - t) * t * x1 + t * t * x2,
                    (1 - t) ** 2 * y0 + 2 * (1 - t) * t * y1 + t * t * y2))
    return out


def mirror(pts):
    return [(S - x, y) for x, y in pts]


def stroke(draw, pts, width, alpha, both=True):
    """A line that fades at both ends, as a brush stroke: drawn as segments thinning out."""
    for side in ([pts, mirror(pts)] if both else [pts]):
        n = len(side) - 1
        for k in range(n):
            t = k / n
            fade = math.sin(math.pi * t) ** 0.6
            w = max(1, round(width * fade))
            draw.line([side[k], side[k + 1]], fill=WRINKLE + (round(alpha * fade),), width=w)


def wrinkles(level):
    im = Image.new('RGBA', (S, S), WRINKLE + (0,))
    d = ImageDraw.Draw(im)
    a = 120 if level == 1 else 190
    w = 5 if level == 1 else 7
    # from the nose's wing down round the mouth's corner
    stroke(d, curve([(462, 690), (418, 730), (424, 800)]), w, a)
    # under the eye
    stroke(d, curve([(318, 605), (352, 618), (398, 605)]), w - 1, a * 0.7)
    if level >= 2:
        # crow's feet: three short lines fanning from the eye's outer corner
        for dy, ey in ((-14, -30), (2, 0), (16, 28)):
            stroke(d, curve([(278, 548 + dy), (262, 548 + dy + ey * 0.4), (246, 548 + dy + ey)]), 4, a * 0.8)
        # from the mouth's corner down
        stroke(d, curve([(436, 790), (428, 830), (432, 872)]), w - 1, a * 0.8)
        # a second line under the eye, and the hollow under the cheekbone
        stroke(d, curve([(322, 628), (358, 644), (402, 630)]), w - 2, a * 0.5)
        stroke(d, curve([(250, 650), (290, 700), (330, 730)]), 10, a * 0.35)
        # the brow's lines, above the eyes (under the fringe for most hairstyles)
        for y in (430, 462):
            stroke(d, curve([(400, y + 8), (512, y - 6), (624, y + 8)]), 4, a * 0.6, both=False)
        # between the brows
        stroke(d, curve([(492, 500), (490, 520), (492, 540)]), 4, a * 0.6, both=False)
    return im.filter(ImageFilter.GaussianBlur(1.6))


def jaw_band(face, depth, top):
    """The face's edge from the jaw up to a height: the strip of the face within depth pixels of its
    outline, below top, as a mask."""
    # the holes of the eyes, nose and mouth closed first, or the strip would ring them too
    whole = face.copy(); ImageDraw.Draw(whole).ellipse((200, 300, S - 200, 880), fill=255)
    inner = whole
    for _ in range(depth // 3): inner = inner.filter(ImageFilter.MinFilter(7))
    band = ImageChops.subtract(whole, inner)
    cut = Image.new('L', (S, S), 0); ImageDraw.Draw(cut).rectangle((0, top, S, S), fill=255)
    return ImageChops.multiply(band, cut)


def beard(kind, face):
    """A white mask of a beard on the texture: its alpha is how much of the hair's colour shows."""
    mouth = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mouth).ellipse((MOUTH_L[0] - 8, MOUTH[1] - 9, MOUTH_R[0] + 8, MOUTH[1] + 11), fill=255)
    if kind == 'shadow':
        # a day's growth: the jaw and chin and over the lip, faint, fading up the cheeks
        m = jaw_band(face, 120, 690).point(lambda v: v * 70 // 255)
        lip = Image.new('L', (S, S), 0)
        ImageDraw.Draw(lip).polygon([(440, 760), (470, 742), (512, 738), (554, 742), (584, 760), (600, 800),
                                     (560, 850), (512, 860), (464, 850), (424, 800)], fill=70)
        m = ImageChops.lighter(m, lip).filter(ImageFilter.GaussianBlur(14))
    else:
        full = kind == 'full'
        # along the jaw: a full beard climbs to the cheeks, a short one keeps to the chin's sides
        m = jaw_band(face, 110 if full else 60, 700 if full else 800)
        if not full:
            sides = Image.new('L', (S, S), 0)
            ImageDraw.Draw(sides).ellipse((300, 700, 724, 1060), fill=255)
            m = ImageChops.multiply(m, sides)
        d = ImageDraw.Draw(m)
        # the chin under the mouth, and the moustache over the lip down round the corners
        d.polygon([(450, 800), (512, 808), (574, 800), (600, 860), (560, 940), (512, 955), (464, 940), (424, 860)], fill=255)
        d.polygon([(446, 754), (480, 742), (512, 746), (544, 742), (578, 754), (602, 800), (588, 806),
                   (566, 770), (512, 762), (458, 770), (436, 806), (422, 800)], fill=255)
        m = m.filter(ImageFilter.GaussianBlur(5)).point(lambda v: min(255, v * 2))
        # strands: a fine vertical grain, so it reads as hair and not as a stain
        grain = Image.effect_noise((S, S // 8), 70).resize((S, S)).filter(ImageFilter.GaussianBlur(0.8))
        m = ImageChops.multiply(m, grain.point(lambda v: min(255, 150 + v)))
    m = ImageChops.subtract(ImageChops.multiply(m, face), mouth)
    im = Image.new('RGBA', (S, S), (255, 255, 255, 0))
    im.putalpha(m)
    return im


os.makedirs(OUT, exist_ok=True)
face = face_mask()
for level in (1, 2):
    wrinkles(level).save(os.path.join(OUT, 'wrinkles_%d.png' % level))
for kind in ('shadow', 'short', 'full'):
    beard(kind, face).save(os.path.join(OUT, 'beard_%s.png' % kind))
print('painted', OUT)
