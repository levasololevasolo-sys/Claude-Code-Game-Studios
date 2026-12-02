"""Кот Баюн sitting (bot QA 2026-11-28: the standing tabby read as a white wolf
at play size). Keys the approved sitting-cat sheet (nav_char_npc_kot_bayun.png,
magenta key) like prepare.py and saves its largest piece, the sitting cat, as
assets/art/navart/chars/char_npc_kot_bayun_sit/00.webp + sheet.json. npcs.py
then builds the Застава sheets from it.

    python3 tools/asset-pipeline/navart/bayun_sit.py SRC.png
"""
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import prepare  # noqa: E402

OUT = os.path.join(prepare.REPO if hasattr(prepare, 'REPO') else os.path.abspath(os.path.join(HERE, '..', '..', '..')),
                   'assets', 'art', 'navart', 'chars', 'char_npc_kot_bayun_sit')


def main():
    rgb = np.asarray(Image.open(sys.argv[1]).convert('RGB'))
    img = prepare.key(rgb)
    img, _ = prepare.demagenta(img)
    ps = prepare.pieces(img[..., 3])
    sl, m, area = max(ps, key=lambda p: p[2])
    piece = img[sl].copy()
    piece[..., 3] *= m
    prepare.save(piece, os.path.join(OUT, '00.webp'))
    with open(os.path.join(OUT, 'sheet.json'), 'w') as f:
        json.dump({'pieces': [{'i': 0, 'x': int(sl[1].start), 'y': int(sl[0].start), 'w': int(sl[1].stop - sl[1].start),
                               'h': int(sl[0].stop - sl[0].start), 'area': area}]}, f, indent=1)
    print(area)


if __name__ == '__main__':
    main()
