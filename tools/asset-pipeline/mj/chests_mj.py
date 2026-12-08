"""Location chests redrawn in Midjourney (owner 2026-12-08: the plain chests
read as a door with a cross; redraw them).

Input: assets/art/incoming/chests_mj/<land>_<grade>.png, one Midjourney render
of the same chest twice on a flat magenta background: closed on the left, open
(lid thrown back, empty) on the right.

Output: assets/art/incoming/chests/<land>_<grade>.png, the 5-cell strip on
#FF00FF that navart/chests.py cuts into the game frames:
1. closed;
2. closed, tipped 3 deg and lifted (the rattle);
3. open with a strong warm light from the mouth;
4. open with a softer light;
5. open and empty.
Both chests keep the scale they have in the render (the closed one is
CHEST_W px wide in a cell) and stand on the same ground line, centred.

    python3 tools/asset-pipeline/mj/chests_mj.py [key ...]
    python3 tools/asset-pipeline/navart/chests.py [key ...]

Deterministic.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mj_key  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'chests_mj')
OUT = os.path.join(REPO, 'assets', 'art', 'incoming', 'chests')
CELL_W, CELL_H = 520, 560
CHEST_W = 380          # px of the closed chest in a cell
MAGENTA = (255, 0, 255, 255)


def two(path):
    """(closed, open) RGBA images of one render."""
    rgba = mj_key.key(Image.open(path))
    ps = mj_key.pieces(rgba, min_area=0.02, join=4)
    ps = sorted(ps, key=lambda p: -p.shape[0] * p.shape[1])[:2]
    if len(ps) < 2:
        raise SystemExit('%s: want 2 chests, found %d' % (path, len(ps)))
    # left to right is not kept by size order: the closed one is the shorter
    ps.sort(key=lambda p: p.shape[0] / float(p.shape[1]))
    return [Image.fromarray(p, 'RGBA') for p in ps]


def glow(cell, box, k):
    """Warm light rising from the chest mouth, strength k."""
    x0, y0, x1, y1 = box
    w = x1 - x0
    lay = Image.new('RGBA', cell.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    cx = (x0 + x1) // 2
    top = y0 + (y1 - y0) * 0.45
    d.ellipse((cx - w * 0.42, top - w * 0.42, cx + w * 0.42, top + w * 0.18), fill=(255, 196, 90, int(170 * k)))
    lay = lay.filter(ImageFilter.GaussianBlur(w * 0.12))
    # light only on the chest itself: outside it would tint the magenta key
    la = np.asarray(lay).copy()
    ca = np.asarray(cell)[..., 3].astype(np.float32) / 255.0
    la[..., 3] = (la[..., 3] * ca).astype(np.uint8)
    out = cell.copy()
    out.alpha_composite(Image.fromarray(la, 'RGBA'))
    return out


def strip(closed, opened):
    s = CHEST_W / float(closed.width)
    closed = closed.resize((CHEST_W, round(closed.height * s)), Image.LANCZOS)
    so = s  # both chests are drawn at one scale in the render
    opened = opened.resize((round(opened.width * so), round(opened.height * so)), Image.LANCZOS)
    ground = CELL_H - 20
    cells = []

    def place(im, dy=0, rot=0.0):
        c = Image.new('RGBA', (CELL_W, CELL_H), (0, 0, 0, 0))
        src = im.rotate(rot, resample=Image.BICUBIC, expand=True) if rot else im
        x = (CELL_W - src.width) // 2
        y = ground - src.height + dy
        c.alpha_composite(src, (x, max(0, y)))
        return c, (x, max(0, y), x + src.width, max(0, y) + src.height)

    cells.append(place(closed)[0])
    cells.append(place(closed, dy=-4, rot=3.0)[0])
    o, box = place(opened)
    cells.append(glow(o, box, 1.0))
    cells.append(glow(o, box, 0.55))
    cells.append(o)
    sheet = Image.new('RGBA', (CELL_W * 5, CELL_H), MAGENTA)
    for i, c in enumerate(cells):
        sheet.alpha_composite(c, (i * CELL_W, 0))
    return sheet.convert('RGB')


def main(keys):
    os.makedirs(OUT, exist_ok=True)
    if not keys:
        keys = sorted(f[:-4] for f in os.listdir(SRC) if f.endswith('.png'))
    for k in keys:
        closed, opened = two(os.path.join(SRC, k + '.png'))
        strip(closed, opened).save(os.path.join(OUT, k + '.png'))
        print(k, closed.size, opened.size)


if __name__ == '__main__':
    main(sys.argv[1:])
