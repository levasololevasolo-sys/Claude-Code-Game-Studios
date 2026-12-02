"""Б6: the Змей Горыныч rising out of the river (prologue, true finale),
painted on the PC: assets/art/incoming/gorynych_rise/gorynych_rise.png is a
strip of 6 cells 640x457 on #FF00FF, facing left, the cell's bottom edge the
water line. Frames 1-4 rise, 5-6 sway (looped).

    python3 tools/asset-pipeline/navart/gorynych_rise.py

Keys the magenta (prepare.key) and writes the strip, same cells, to
assets/art/sprites/enemies_drawn/gorynych/gorynych_rise.webp, drawn by
src/story/prologue.gd and src/story/finale.gd (StoryArt.serpent_frame).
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

SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'gorynych_rise', 'gorynych_rise.png')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'enemies_drawn', 'gorynych', 'gorynych_rise.webp')
CELL = (640, 457)
FRAMES = 6


def main():
    rgb = np.asarray(Image.open(SRC).convert('RGB'))
    assert rgb.shape[1] == CELL[0] * FRAMES and rgb.shape[0] == CELL[1], rgb.shape
    rgba = (np.clip(key(rgb), 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(rgba, 'RGBA').save(OUT, lossless=False, quality=92, method=6)
    print('gorynych_rise:', OUT, rgba.shape[1], 'x', rgba.shape[0])


if __name__ == '__main__':
    main()
