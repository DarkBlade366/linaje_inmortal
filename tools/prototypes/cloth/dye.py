"""dye.py <plain.png> <out.png> <main #hex> [<trim mask.png> <trim #hex>]: dyes a plain grey cloth
texture, the trim band in its own colour. In the game a shader does this; here it is baked to look."""
import sys
from PIL import Image, ImageChops
def col(h): h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
g = Image.open(sys.argv[1]).convert('RGBA'); a = g.getchannel('A'); L = g.convert('L')
out = ImageChops.multiply(Image.merge('RGB', (L, L, L)), Image.new('RGB', g.size, col(sys.argv[3])))
if len(sys.argv) > 5:
    t = ImageChops.multiply(Image.merge('RGB', (L, L, L)), Image.new('RGB', g.size, col(sys.argv[5])))
    out = Image.composite(t, out, Image.open(sys.argv[4]).convert('L'))
out.putalpha(a); out.save(sys.argv[2])
