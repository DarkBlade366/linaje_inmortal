"""Paints the layers that age a face and the beards drawn on the skin, over the VRoid face texture.

python3 paint_age.py <face texture png> <out dir> [--wrinkles-only]

--wrinkles-only repaints the wrinkles and leaves the beards as they are (their under-shade's ragged edge
is drawn from an unseeded noise, so every run paints them a little differently).

The face texture is laid out from the front (eyes, nose and mouth at fixed places), so each layer is
drawn once for all bodies of that face and laid over the skin in the game like the other skin paints:
  wrinkles_1.png  grown-up: the folds from the nose to the mouth, a line under each eye
  wrinkles_2.png  old: those deeper, with crow's feet, the lines from the mouth down, a hollow under
                  the cheekbone and the brow's lines
  beard_shadow.png  a day's shadow on the jaw, the chin and over the lip
  beard_short.png   a short trimmed beard and moustache
  beard_full.png    a full beard down the jaw, moustache joined to it
Wrinkles are a darker shade of the skin (the game multiplies them by its tone). Beards are strokes of
hair following the way it grows, over a darker under-shade; the game multiplies them by the hair's colour
(pushed off the skin's lightness when the two are too alike, so a dark beard on dark skin still reads), so
grey-haired elders have grey beards.
"""
import math, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 1024
# the face's landmarks on its texture (pixels), from the VRoid face: eyes' outer and inner corners,
# the nose's tip, the mouth's corners and middle
EYE_L_OUT, EYE_L_IN = (295, 545), (405, 560)
EYE_R_OUT, EYE_R_IN = (730, 545), (620, 560)
NOSE = (507, 670)
MOUTH_L, MOUTH_R, MOUTH = (448, 775), (576, 775), (512, 775)
CHIN = (512, 935)
# the full beard thins from full strength at the lower of these heights to 30 % at the upper (the sideburn)
SIDEBURN = (700, 830)
# wrinkles: a shade of the skin, multiplied in the game by its tone
WRINKLE = (165, 110, 96)


def face_mask(src):
    """The face itself on the texture: lighter than the margin around it."""
    im = Image.open(src).convert('L')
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


# how strongly each grade is drawn: the lines' opacity (0-255) and width (pixels), and the opacity of the
# soft shade laid along the deepest folds. The game draws the face mipmapped: seen whole, as a character
# stands in front of the camera, a face is some 60 pixels wide and thin lines alone faded out, the grown
# showing no age at all and the old little on dark skins. The shade, a few times wider than a line,
# survives that and reads as the fold's depth; the lines give it its drawing up close
GRADE = {1: {'alpha': 165, 'width': 6, 'shade': 55}, 2: {'alpha': 225, 'width': 8, 'shade': 80}}
# the width of the soft shade, in pixels of the texture
SHADE_WIDTH = 22


def wrinkles(level):
    im = Image.new('RGBA', (S, S), WRINKLE + (0,))
    d = ImageDraw.Draw(im)
    a, w, sh = GRADE[level]['alpha'], GRADE[level]['width'], GRADE[level]['shade']
    # the folds' depth first, soft and wide (blurred apart from the lines): from the nose's wing round the
    # mouth's corner, and the bag under the eye
    soft = Image.new('RGBA', (S, S), WRINKLE + (0,))
    ds = ImageDraw.Draw(soft)
    stroke(ds, curve([(466, 688), (420, 730), (426, 806)]), SHADE_WIDTH, sh)
    stroke(ds, curve([(316, 610), (354, 626), (400, 610)]), SHADE_WIDTH - 6, sh * 0.7)
    if level >= 2:
        # the cheek hollow under the cheekbone and the jowl's fold beside the chin
        stroke(ds, curve([(250, 650), (290, 700), (330, 730)]), SHADE_WIDTH + 8, sh * 0.8)
        stroke(ds, curve([(436, 796), (428, 834), (432, 876)]), SHADE_WIDTH - 6, sh * 0.6)
    soft = soft.filter(ImageFilter.GaussianBlur(7))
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
    return Image.alpha_composite(soft, im.filter(ImageFilter.GaussianBlur(1.6)))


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


def beard_area(kind, face):
    """Where the beard grows, as a soft mask: along the jaw (a full beard up the cheeks, a short one on the
    chin's sides), the chin under the mouth and the moustache over the lip; never the mouth."""
    full = kind == 'full'
    m = jaw_band(face, 110 if full else 60, 700 if full else 800)
    if full:
        # thinning up the cheek to the sideburn: at full strength up to the cheek it read, in profile, as a
        # dark band from the ear down
        fade = Image.new('L', (S, S), 0)
        for y in range(S):
            t = min(1.0, max(0.0, (y - SIDEBURN[0]) / (SIDEBURN[1] - SIDEBURN[0])))
            ImageDraw.Draw(fade).line([(0, y), (S, y)], fill=int(255 * (0.3 + 0.7 * t * t)))
        m = ImageChops.multiply(m, fade)
    if kind == 'short':
        sides = Image.new('L', (S, S), 0)
        ImageDraw.Draw(sides).ellipse((300, 700, 724, 1060), fill=255)
        m = ImageChops.multiply(m, sides)
    d = ImageDraw.Draw(m)
    d.polygon([(450, 800), (512, 808), (574, 800), (600, 860), (560, 940), (512, 955), (464, 940), (424, 860)], fill=255)
    d.polygon([(446, 754), (480, 742), (512, 746), (544, 742), (578, 754), (602, 800), (588, 806),
               (566, 770), (512, 762), (458, 770), (436, 806), (422, 800)], fill=255)
    return m.filter(ImageFilter.GaussianBlur(6))


def flow(x, y):
    """The way the hair grows at a point of the face texture: the moustache out from the middle and down,
    the cheeks down, the chin in towards its point."""
    if y < MOUTH[1] + 8 and abs(x - MOUTH[0]) < 110:
        side = 1 if x >= MOUTH[0] else -1
        return side * 0.75, 0.66
    dx = (CHIN[0] - x) / 400.0 * (1.0 if y > MOUTH[1] + 40 else 0.4)
    n = math.hypot(dx, 1.0)
    return dx / n, 1.0 / n


def beard(kind, face):
    """A beard on the texture as strokes of hair following the way it grows, over a darker shade that
    gives it depth. The RGB carries its own light (dark under-shade and gaps, light strands), so the colour
    the game multiplies it by reads as hair on any skin; the alpha is how much of it shows. Its edge is
    broken: strands thin out and some cross it."""
    import random
    rnd = random.Random({'shadow': 1, 'short': 2, 'full': 3}[kind])
    mouth = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mouth).ellipse((MOUTH_L[0] - 8, MOUTH[1] - 9, MOUTH_R[0] + 8, MOUTH[1] + 11), fill=255)
    if kind == 'shadow':
        # a day's growth keeps to the jaw, the chin and over the lip: short dark bristles with the skin
        # between them, and no shade under them. A faint shade under light strands read as a grey stain
        # on a pale face (the game blends in linear light: a dark wash at a third shows as ash)
        area = ImageChops.lighter(jaw_band(face, 70, 740), beard_area('short', face)).filter(ImageFilter.GaussianBlur(12))
        count, length, width, under, strand_a = 9000, (2, 5), 1, 0, (150, 210)
    elif kind == 'short':
        area = beard_area('short', face)
        count, length, width, under, strand_a = 5000, (12, 24), 2, 255, (200, 255)
    else:
        area = beard_area('full', face)
        # as many strands again for the sides the margins cut off before (a fifth of the area)
        count, length, width, under, strand_a = 11000, (16, 34), 2, 255, (200, 255)
    ap = area.load()
    # strands over the whole area: drawn only between fixed margins, the full beard's sides up the cheeks
    # kept the dark under-shade bare, a dark band in profile
    x0, y0, x1, y1 = area.getbbox()
    rgb = Image.new('RGB', (S, S), (255, 255, 255))
    alpha = Image.new('L', (S, S), 0)
    # the under-shade, the beard's body: seen small, a face averages the strands with the gaps between
    # them, and strands alone left it a see-through grey. Dark, nearly solid in the middle, thinning out
    # over a ragged edge; the strands over it give it its grain
    if under:
        noise = Image.effect_noise((S // 8, S // 8), 90).resize((S, S), Image.BILINEAR)
        ragged = ImageChops.multiply(area, noise.point(lambda v: min(255, 60 + v * 2)))
        shade = ragged.point(lambda v: 255 if v > 90 else v * 255 // 90).filter(ImageFilter.GaussianBlur(3))
        # solid in its middle: the game blends in linear light, where a dark beard at 80 % over a pale skin
        # already shows as mid grey
        alpha = shade.point(lambda v: v * under // 255)
        rgb.paste((120, 120, 120) if kind != 'shadow' else (90, 90, 90), mask=shade)
    dr, da = ImageDraw.Draw(rgb), ImageDraw.Draw(alpha)
    drawn = 0; tries = 0
    while drawn < count and tries < count * 20:
        tries += 1
        x, y = rnd.uniform(x0, x1 - 1), rnd.uniform(y0, y1 - 1)
        dens = ap[int(x), int(y)] / 255.0
        if rnd.random() > dens ** 1.5: continue
        drawn += 1
        fx, fy = flow(x, y)
        a = rnd.uniform(-0.25, 0.25)
        fx, fy = fx * math.cos(a) - fy * math.sin(a), fx * math.sin(a) + fy * math.cos(a)
        ln = rnd.uniform(*length)
        light = rnd.randint(60, 120) if kind == 'shadow' else rnd.randint(185, 255)  # bristles: dark
        op = int(rnd.uniform(*strand_a) * (0.55 + 0.45 * dens))
        # a strand: thick at its root, thin at its tip, in two pieces
        mid = (x + fx * ln * 0.5, y + fy * ln * 0.5); tip = (x + fx * ln, y + fy * ln)
        for (p, q), w in (((x, y), mid), width), ((mid, tip), max(1, width - 1)):
            dr.line([p, q], fill=(light,) * 3, width=w)
            da.line([p, q], fill=max(op, alpha.getpixel((int(min(max(p[0], 0), S - 1)), int(min(max(p[1], 0), S - 1))))), width=w)
    alpha = ImageChops.subtract(ImageChops.multiply(alpha, face.point(lambda v: 255 if v > 0 else 0)), mouth)
    im = rgb.convert('RGBA'); im.putalpha(alpha.filter(ImageFilter.GaussianBlur(0.5)))
    return im


def main(src, out, beards=True):
    os.makedirs(out, exist_ok=True)
    for level in (1, 2):
        wrinkles(level).save(os.path.join(out, 'wrinkles_%d.png' % level))
    if not beards:
        print('painted', out, '(wrinkles only)'); return
    face = face_mask(src)
    for kind in ('shadow', 'short', 'full'):
        beard(kind, face).save(os.path.join(out, 'beard_%s.png' % kind))
    print('painted', out)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], beards='--wrinkles-only' not in sys.argv[3:])
