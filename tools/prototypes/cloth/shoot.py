"""Photographs a list of characters with wardrobe.gd and writes each one's label under its picture.

python3 shoot.py <people.json> <out.png> [--pack DIR] [--shot head|feet] [--yaws 0,90,180] [--nohide]
                 [--cols N]

people.json is what generate.py writes; each person may carry a 'label' (shown under its pictures, one
line per '\n'). With several yaws each person takes one picture per angle, in a row. --nohide shows
the skin a garment would hide, to compare with how it looked before that rule. The sheet is cut into
rows of --cols pictures so a long list stays readable.
"""
import argparse, json, os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
PACK = os.path.join(GAME, 'art_bases', 'generador', 'paquete')
CELLS = {'': (500, 900), 'head': (500, 600), 'feet': (500, 400)}
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'


def font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except OSError:
        return ImageFont.load_default()


def render(people, out, pack, shot, yaws, nohide):
    """One wardrobe.gd run: every person in a row of its yaws. Returns the sheet."""
    with tempfile.TemporaryDirectory() as tmp:
        pj = os.path.join(tmp, 'people.json')
        json.dump(people, open(pj, 'w'))
        raw = os.path.join(tmp, 'raw.png')
        env = dict(os.environ, PEOPLE=pj, PACK=pack, CELL='1', YAWS=','.join(map(str, yaws)))
        if shot: env['SHOT'] = shot
        if nohide: env['NO_HIDE'] = '1'
        r = subprocess.run(['nice', 'timeout', '600', 'godot', '--path', GAME, '-s',
                            os.path.join(HERE, 'wardrobe.gd'), '--', raw, 'x', 'x'],
                           env=env, capture_output=True, text=True)
        if not os.path.exists(raw):
            sys.exit('wardrobe.gd made no picture:\n' + r.stdout[-2000:] + r.stderr[-2000:])
        return Image.open(raw).convert('RGB')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('people'); ap.add_argument('out')
    ap.add_argument('--pack', default=PACK); ap.add_argument('--shot', default='')
    ap.add_argument('--yaws', default='0'); ap.add_argument('--nohide', action='store_true')
    ap.add_argument('--cols', type=int, default=0)
    a = ap.parse_args()
    people = json.load(open(a.people))
    yaws = [float(y) for y in a.yaws.split(',')]
    cw, ch = CELLS[a.shot]
    raw = render(people, a.out, a.pack, a.shot, yaws, a.nohide)
    # wardrobe.gd lays pictures out in rows of len(yaws) (or 5 with one yaw); cut them out in order
    per_row = len(yaws) if len(yaws) > 1 else 5
    pics = []
    for k in range(len(people) * len(yaws)):
        x, y = (k % per_row) * cw, (k // per_row) * ch
        pics.append(raw.crop((x, y, x + cw, y + ch)))
    # each person's pictures side by side; people laid out cols to a row, labelled underneath
    cols = a.cols or max(1, min(len(people), 6 // len(yaws) or 1))
    lab_h = 70
    pw = cw * len(yaws)
    rows = (len(people) + cols - 1) // cols
    sheet = Image.new('RGB', (cols * pw, rows * (ch + lab_h)), (255, 255, 255))
    d = ImageDraw.Draw(sheet); f = font(22)
    for i, p in enumerate(people):
        x0, y0 = (i % cols) * pw, (i // cols) * (ch + lab_h)
        for j in range(len(yaws)):
            sheet.paste(pics[i * len(yaws) + j], (x0 + j * cw, y0))
        for li, line in enumerate(str(p.get('label', '')).split('\n')[:2]):
            d.text((x0 + 10, y0 + ch + 6 + 30 * li), line, fill=(20, 20, 20), font=f)
        d.rectangle((x0, y0, x0 + pw - 1, y0 + ch + lab_h - 1), outline=(180, 180, 180))
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    sheet.save(a.out)
    print('SHOT', a.out, len(people), 'people')


if __name__ == '__main__':
    main()
