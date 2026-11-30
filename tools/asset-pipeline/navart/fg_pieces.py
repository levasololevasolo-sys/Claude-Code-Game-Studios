"""Painted foreground pieces (art order sky-foreground C1; owner 2026-11-30:
no procedural reeds on every location): cuts each sheet
assets/art/incoming/sky-fg/<loc>/fg_c1.png (#FF00FF key, pieces with gaps)
into its pieces, each trimmed to its alpha box with a flat bottom, and writes
assets/art/backgrounds/<game loc>/fg_<n>.webp (morena -> frost). Pieces under
MIN_PX on a side are dropped as specks. Prints the res paths for visuals.json
foreground.sprites.

    python3 tools/asset-pipeline/navart/fg_pieces.py
Needs numpy, scipy, Pillow. Deterministic (pieces left to right).
"""
import glob
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from layout import OUT, REPO, save  # noqa: E402
from time_of_day_art import key_magenta  # noqa: E402

SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'sky-fg')
GAME_LOC = {'morena': 'frost'}
MIN_PX = 60


def pieces(a):
    solid = a[..., 3] > 0.1
    lab, n = ndimage.label(ndimage.binary_dilation(solid, iterations=6))
    out = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        ys, xs = sl
        if ys.stop - ys.start < MIN_PX or xs.stop - xs.start < MIN_PX:
            continue
        piece = a[ys, xs].copy()
        piece[..., 3] *= (lab[ys, xs] == i + 1)
        out.append((xs.start, piece))
    out.sort(key=lambda t: t[0])
    return [p for _, p in out]


def main():
    for p in sorted(glob.glob(os.path.join(SRC, '*', '*.png'))):
        loc = os.path.basename(os.path.dirname(p))
        gl = GAME_LOC.get(loc, loc)
        a = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) / 255.0
        a = key_magenta(a)
        for f in glob.glob(os.path.join(OUT, gl, 'fg_*.webp')):
            os.remove(f)
        paths = []
        for k, piece in enumerate(pieces(a)):
            dst = os.path.join(OUT, gl, 'fg_%d.webp' % (k + 1))
            save(piece, dst)
            paths.append('res://' + os.path.relpath(dst, REPO).replace(os.sep, '/'))
        print(gl, len(paths), paths)


if __name__ == '__main__':
    main()
