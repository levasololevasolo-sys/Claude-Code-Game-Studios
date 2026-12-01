"""Painted Гнездо of the nest encounter (owner 2026-12-01: the nest was a flat
triangle with three purple circles). Draws a heap of twigs with PIL in two
layers so the eggs (drawn in code, they go as the nest is hit) sit inside it:
assets/art/props/nest_back.webp (the heap and the back of the bowl) and
nest_front.webp (the front rim of the bowl). Both share one box, feet at the
bottom middle; EncounterNest draws them w px wide.

    python3 tools/asset-pipeline/navart/nest.py

Deterministic (fixed seed).
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props')
W, H = 1320, 760          # 4x of the 330 x 190 saved box
CX, BASE = W / 2, H - 30  # feet
INK = (14, 10, 8)
TW = [(74, 52, 34), (98, 70, 44), (122, 90, 56), (60, 42, 28), (140, 108, 70), (86, 62, 40)]
rng = np.random.default_rng(11)


def twig(d, p0, ang, ln, wid, col, bend):
    pts = []
    for u in np.linspace(0, 1, 8):
        a = ang + bend * u
        pts.append((p0[0] + math.cos(a) * ln * u, p0[1] + math.sin(a) * ln * u))
    d.line(pts, fill=INK + (255,), width=wid + 6, joint='curve')
    d.line(pts, fill=col + (255,), width=wid, joint='curve')
    hl = tuple(min(255, c + 40) for c in col)
    d.line([(x, y - wid * 0.25) for x, y in pts], fill=hl + (150,), width=max(2, wid // 3))
    # a small side branch
    if rng.random() < 0.4:
        k = int(rng.integers(2, 6))
        a2 = ang + bend * k / 7 + rng.choice([-1, 1]) * 0.7
        q = pts[k]
        q2 = (q[0] + math.cos(a2) * ln * 0.25, q[1] + math.sin(a2) * ln * 0.25)
        d.line([q, q2], fill=INK + (255,), width=wid // 2 + 5)
        d.line([q, q2], fill=col + (255,), width=max(3, wid // 2))


def inside_heap(x, y):
    # a low dome: half-width 600 at the base, 300 tall, a dip on top
    dx = (x - CX) / 600.0
    top = BASE - 400 * max(0.0, 1 - dx * dx) ** 0.6 + 70 * math.exp(-((x - CX) / 210) ** 2)
    return y >= top and abs(dx) <= 1


def layer(front):
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, 'RGBA')
    n = 240 if not front else 110
    for _ in range(n):
        for _try in range(30):
            x = rng.uniform(CX - 600, CX + 600)
            y = rng.uniform(BASE - 420, BASE)
            if not inside_heap(x, y):
                continue
            if front and not (y > BASE - 290 and abs(x - CX) < 330):
                continue
            if not front and y > BASE - 290 and abs(x - CX) < 300 and rng.random() < 0.5:
                continue
            break
        ang = rng.uniform(-0.45, 0.45) + (math.pi if rng.random() < 0.5 else 0.0)
        ln = rng.uniform(120, 300)
        wid = int(rng.uniform(9, 17))
        col = TW[int(rng.integers(0, len(TW)))]
        twig(d, (x - math.cos(ang) * ln / 2, y - math.sin(ang) * ln / 2), ang, ln, wid, col, rng.uniform(-0.3, 0.3))
    if not front:
        # the dark hollow the eggs sit in
        d.ellipse([CX - 250, BASE - 400, CX + 250, BASE - 250], fill=(36, 24, 16, 255))
        d.ellipse([CX - 220, BASE - 390, CX + 220, BASE - 270], fill=(24, 16, 10, 255))
        # down feathers
        for _ in range(18):
            x = rng.uniform(CX - 200, CX + 200)
            y = rng.uniform(BASE - 370, BASE - 280)
            d.ellipse([x - 16, y - 8, x + 16, y + 8], fill=(200, 190, 175, 200))
    im = im.filter(ImageFilter.GaussianBlur(1.0))
    a = np.asarray(im)[..., 3]
    # keep inside the heap and give it an ink rim
    rim = ndimage.grey_dilation(a, size=(7, 7))
    out = np.zeros((H, W, 4), np.uint8)
    out[..., :3] = INK
    out[..., 3] = (rim * 0.9).astype(np.uint8)
    base = Image.fromarray(out, 'RGBA')
    base.alpha_composite(im)
    return base


back = layer(False)
front = layer(True)
box = back.getbbox()
u = Image.new('RGBA', (W, H))
u.alpha_composite(back)
u.alpha_composite(front)
box = u.getbbox()
sz = (330, round(330 * (box[3] - box[1]) / (box[2] - box[0])))
for name, im in (('nest_back', back), ('nest_front', front)):
    im.crop(box).resize(sz, Image.LANCZOS).save(os.path.join(OUT, name + '.webp'), 'WEBP', quality=92, method=6)
prev = Image.new('RGBA', sz, (40, 40, 70, 255))
prev.alpha_composite(back.crop(box).resize(sz, Image.LANCZOS))
pd = ImageDraw.Draw(prev)
for i in range(3):
    ex = sz[0] / 2 - 50 + i * 50
    pd.ellipse([ex - 22, sz[1] * 0.28 - 30, ex + 22, sz[1] * 0.28 + 24], fill=(232, 226, 210))
prev.alpha_composite(front.crop(box).resize(sz, Image.LANCZOS))
prev.convert('RGB').save('/tmp/nest_preview.jpg')
print(sz)
