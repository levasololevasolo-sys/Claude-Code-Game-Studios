"""The чур-лампа of the «Лампа» meeting (Ф3, GD-08), painted on the PC:
assets/art/fx/fx_meeting_lamp.png is three cells on #FF00FF (lit, dying, out).

    python3 tools/asset-pipeline/navart/meeting_lamp.py

Keys the magenta (prepare.key), cuts the three states to one shared box (the
post's foot on the bottom edge, so the states swap in place) and writes
assets/art/fx/meeting_lamp_<state>.webp, drawn by src/world/encounter_site.gd.
Deterministic.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, HERE)
from prepare import key  # noqa: E402

SRC = os.path.join(REPO, 'assets', 'art', 'fx', 'fx_meeting_lamp.png')
OUT = os.path.join(REPO, 'assets', 'art', 'fx')
STATES = ['lit', 'dying', 'out']
MAX_H = 480  # px; the post is 186 world px in the game


def main():
    rgb = np.asarray(Image.open(SRC).convert('RGB'))
    cw = rgb.shape[1] // len(STATES)
    cells = [np.clip(key(rgb[:, i * cw:(i + 1) * cw]), 0, 1) for i in range(len(STATES))]
    a = np.maximum.reduce([c[..., 3] for c in cells]) > 0.03
    ys, xs = np.nonzero(a)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    for st, c in zip(STATES, cells):
        im = Image.fromarray((c * 255 + 0.5).astype(np.uint8), 'RGBA').crop(box)
        if im.height > MAX_H:
            im = im.resize((round(im.width * MAX_H / im.height), MAX_H), Image.LANCZOS)
        im.save(os.path.join(OUT, 'meeting_lamp_%s.webp' % st), lossless=True)
        print(st, im.size)


if __name__ == '__main__':
    main()
