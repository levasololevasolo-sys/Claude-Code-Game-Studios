"""Painted berry bush of an overgrown room (owner 2026-12-01: the bushes were
flat green clouds). A low leafy bush of many shaded leaves with an ink rim,
painted twice: berry_bush.webp with clusters of red berries and
berry_bush_picked.webp without them (BerryBush swaps on the first hit).
Feet at the bottom middle; BerryBush draws it ART_H px tall.

    python3 tools/asset-pipeline/navart/berry_bush.py

Deterministic.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props')
W, H = 900, 640
INK = (14, 10, 8)


def paint(berries):
    rng = np.random.default_rng(21)
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, 'RGBA')
    # stems
    for _ in range(9):
        x = rng.uniform(380, 520)
        d.line([(x, 630), (x + rng.uniform(-200, 200), rng.uniform(260, 420))], fill=(60, 44, 30, 255), width=10)
    # leaves from the back (dark) to the front (light), inside a low dome
    for layer in range(4):
        for _ in range(170):
            a = rng.uniform(math.pi, 2 * math.pi)
            r = math.sqrt(rng.uniform(0.05, 1.0))
            x = 450 + math.cos(a) * 400 * r
            y = 600 + math.sin(a) * 420 * r * 0.95
            y = min(y, 610)
            l = rng.uniform(30, 52)
            ang = rng.uniform(0, math.pi)
            base = [(34, 64, 40), (46, 86, 50), (62, 112, 60), (86, 140, 72)][layer]
            v = rng.uniform(0.85, 1.12)
            col = tuple(int(min(255, c * v)) for c in base)
            dx, dy = math.cos(ang) * l, math.sin(ang) * l * 0.5
            leaf = [(x - dx, y - dy), (x - dy * 0.5, y + dx * 0.3), (x + dx, y + dy), (x + dy * 0.5, y - dx * 0.3)]
            d.polygon(leaf, fill=col + (255,))
            d.line([(x - dx * 0.8, y - dy * 0.8), (x + dx * 0.8, y + dy * 0.8)], fill=tuple(max(0, c - 25) for c in col) + (200,), width=2)
    if berries:
        for _ in range(9):
            a = rng.uniform(math.pi * 1.1, math.pi * 1.9)
            r = rng.uniform(0.3, 0.8)
            cx = 450 + math.cos(a) * 380 * r
            cy = 600 + math.sin(a) * 400 * r * 0.95
            for _k in range(int(rng.integers(3, 6))):
                bx, by = cx + rng.uniform(-24, 24), cy + rng.uniform(-18, 18)
                d.ellipse([bx - 15, by - 15, bx + 15, by + 15], fill=INK + (255,))
                d.ellipse([bx - 11, by - 11, bx + 11, by + 11], fill=(196, 34, 58, 255))
                d.ellipse([bx - 6, by - 7, bx - 1, by - 2], fill=(255, 190, 200, 230))
    im = im.filter(ImageFilter.GaussianBlur(0.9))
    a = np.asarray(im)[..., 3]
    rim = ndimage.grey_dilation(a, size=(9, 9))
    out = np.zeros((H, W, 4), np.uint8)
    out[..., :3] = INK
    out[..., 3] = (rim * 0.9).astype(np.uint8)
    base = Image.fromarray(out, 'RGBA')
    base.alpha_composite(im)
    return base


full = paint(True)
picked = paint(False)
box = full.getbbox()
for name, im in (('berry_bush', full), ('berry_bush_picked', picked)):
    c = im.crop(box)
    c = c.resize((round(c.width * 180 / c.height), 180), Image.LANCZOS)
    c.save(os.path.join(OUT, name + '.webp'), 'WEBP', quality=92, method=6)
prev = Image.new('RGBA', (c.width * 2, 180), (40, 40, 70, 255))
prev.alpha_composite(full.crop(box).resize(c.size, Image.LANCZOS), (0, 0))
prev.alpha_composite(c, (c.width, 0))
prev.convert('RGB').save('/tmp/bush_preview.jpg')
print(c.size)
