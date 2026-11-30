"""Пророк's painted frames (cloud order Н4) into his npc_drawn sheets.

    python3 tools/asset-pipeline/navart/prorok_frames.py

In:  assets/art/incoming/w5-cloud/npc/prorok/prorok_{idle_a,idle_b,talk,react}.png
     (4x2 / 4x2 / 4x2 / 5x2 grids on #FF00FF, the figure faces right, drawn in place)
Out: assets/art/sprites/npc_drawn/prorok/prorok_{idle,talk,react}.png in the
     layout npc_drawn.json keeps (cell, origin, cols x rows; idle 16, talk 8,
     react 10), replacing the puppet npcs.py made from the single painted figure.
Every grid cell is keyed (prepare.key) and scaled by one factor so the median
figure keeps the height the game had; one shared offset puts the median feet on
the cell origin, so the frames keep their own in-place motion. Deterministic.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from prepare import key  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'w5-cloud', 'npc', 'prorok')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'npc_drawn')
REG = os.path.join(OUT, 'npc_drawn.json')
# anim -> [(sheet, cols, rows)] in frame order
GRIDS = {
    'idle': [('prorok_idle_a.png', 4, 2), ('prorok_idle_b.png', 4, 2)],
    'talk': [('prorok_talk.png', 4, 2)],
    'react': [('prorok_react.png', 5, 2)],
}
A_MIN = 0.1


def cells(path, cols, rows):
    img = key(np.asarray(Image.open(path).convert('RGB')))
    h, w = img.shape[0] // rows, img.shape[1] // cols
    for r in range(rows):
        for c in range(cols):
            yield img[r * h:(r + 1) * h, c * w:(c + 1) * w]


def bbox(cell):
    ys, xs = np.nonzero(cell[..., 3] > A_MIN)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def feet(cell):
    """(x, y) of the feet: the middle of the opaque pixels in the figure's lowest
    24 px (the staff tip sits there too, so the median over a sheet is used)."""
    a = cell[..., 3] > A_MIN
    ys, xs = np.nonzero(a)
    y1 = ys.max()
    low = xs[ys > y1 - 24]
    return float(np.median(low)), float(y1 + 1)


def main():
    reg = json.load(open(REG))
    row = reg['npcs']['prorok']
    cw, ch = row['cell']
    ox, oy = row['origin']
    # (frame, the median feet of its source sheet): each sheet has its own cell size
    frames = {}
    for a, g in GRIDS.items():
        frames[a] = []
        for s, cols, rows in g:
            cs = list(cells(os.path.join(SRC, s), cols, rows))
            ft = [feet(c) for c in cs]
            anchor = (float(np.median([f[0] for f in ft])), float(np.median([f[1] for f in ft])))
            # each sheet is drawn at its own size: scale it so its median figure is the target
            hs = [bbox(c)[3] - bbox(c)[1] for c in cs]
            frames[a] += [(c, anchor, float(np.median(hs))) for c in cs]
    flat = [f for fs in frames.values() for f in fs]
    boxes = [bbox(c) for c, _, _ in flat]
    target = row['height_world'] * reg['px_per_world']
    # one sheet's scale; never taller than the cell above the origin
    ks = [min(target / mh, oy * 0.98 / (b[3] - b[1])) for (c, _, mh), b in zip(flat, boxes)]
    # the cell must hold the widest frame (staff and lantern) on both sides of the feet
    left = max((fx - b[0]) * k for (c, (fx, fy), _), b, k in zip(flat, boxes, ks))
    right = max((b[2] - fx) * k for (c, (fx, fy), _), b, k in zip(flat, boxes, ks))
    if left + 4 > ox or right + 4 > cw - ox:
        ox = float(round(left + 6))
        cw = int(round(ox + right + 6))
        row['cell'] = [cw, ch]
        row['origin'] = [ox, oy]
        with open(REG, 'w') as f:
            json.dump(reg, f, indent=1, ensure_ascii=False)
            f.write('\n')
        print('cell widened to', row['cell'], 'origin', row['origin'])
    for anim, fs in frames.items():
        m = row['anims'][anim]
        assert len(fs) == m['frames'], (anim, len(fs), m['frames'])
        sheet = Image.new('RGBA', (cw * m['cols'], ch * m['rows']), (0, 0, 0, 0))
        for i, (c, (fx, fy), mh) in enumerate(fs):
            k = min(target / mh, oy * 0.98 / (bbox(c)[3] - bbox(c)[1]))
            im = Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            cell = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
            dx, dy = round(ox - fx * k), round(oy - fy * k)
            cell.paste(im, (dx, dy), im)
            sheet.alpha_composite(cell, ((i % m['cols']) * cw, (i // m['cols']) * ch))
        sheet.save(os.path.join(OUT, m['sheet']), optimize=True)
        print(anim, len(fs), 'frames ->', m['sheet'])
    print('scales %.3f..%.3f, figure %.0f px' % (min(ks), max(ks), target))


if __name__ == '__main__':
    main()
