"""Painted box of the Коробейник at the Привал (owner 2026-12-01: it was a brown
rectangle with a red band). A plank box with iron corners, a red cloth with a
white woven border draped over its lid and a tied bundle of goods on top.
Saves assets/art/props/peddler_box.webp (feet at the bottom middle; Peddler
draws it box_h px tall).

    python3 tools/asset-pipeline/navart/peddler_box.py

Deterministic.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props', 'peddler_box.webp')
W, H = 800, 720
INK = (14, 10, 8, 255)
rng = np.random.default_rng(5)
im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(im, 'RGBA')


def vgrad(box, top, bot):
    x0, y0, x1, y1 = box
    for y in range(int(y0), int(y1)):
        u = (y - y0) / max(1, y1 - y0)
        c = tuple(int(top[i] + (bot[i] - top[i]) * u) for i in range(3)) + (255,)
        d.line([(x0, y), (x1, y)], fill=c)


# the box body: planks
bx = (110, 330, 690, 700)
d.rectangle([bx[0] - 10, bx[1] - 10, bx[2] + 10, bx[3] + 8], fill=INK)
pw = (bx[2] - bx[0]) / 5
for i in range(5):
    x0 = bx[0] + i * pw
    tone = [(122, 84, 50), (108, 74, 44), (130, 92, 56), (100, 70, 42), (118, 82, 48)][i]
    vgrad((x0, bx[1], x0 + pw, bx[3]), tuple(min(255, c + 18) for c in tone), tuple(int(c * 0.72) for c in tone))
    d.line([(x0, bx[1]), (x0, bx[3])], fill=INK, width=6)
    for _ in range(5):
        gx = x0 + rng.uniform(12, pw - 12)
        gy = rng.uniform(bx[1] + 20, bx[3] - 40)
        d.line([(gx, gy), (gx + rng.uniform(-4, 4), gy + rng.uniform(30, 80))], fill=(70, 46, 28, 160), width=3)
# a band across and iron corners with rivets
d.rectangle([bx[0], 560, bx[2], 590], fill=(58, 54, 62, 255))
d.line([(bx[0], 560), (bx[2], 560)], fill=INK, width=5)
d.line([(bx[0], 590), (bx[2], 590)], fill=INK, width=5)
for cx in (bx[0], bx[2]):
    for cy in (bx[1] + 70, bx[3] - 10):
        s = 54
        poly = [(cx, cy - s), (cx + (s if cx == bx[0] else -s), cy - s), (cx, cy + (s if cy < 500 else -s) * 0)]
        d.rectangle([cx - (0 if cx == bx[0] else 50), cy - 50, cx + (50 if cx == bx[0] else 0), cy], fill=(64, 60, 70, 255), outline=INK, width=5)
for rx in np.linspace(bx[0] + 30, bx[2] - 30, 8):
    d.ellipse([rx - 6, 569, rx + 6, 581], fill=(150, 146, 156, 255), outline=INK, width=2)
# the cloth draped over the lid: red with a white woven border, hanging folds
cloth = [(80, 340)]
for x in np.linspace(80, 720, 17):
    cloth.append((x, 300 - 18 * math.sin((x - 80) / 640 * math.pi)))
cloth += [(720, 340)]
hem = []
for x in np.linspace(720, 80, 33):
    hem.append((x, 450 + 26 * math.sin(x / 38.0) + (40 if x < 170 or x > 630 else 0)))
poly = cloth + hem
d.polygon(poly, fill=(170, 34, 34, 255))
# folds
for x in np.linspace(130, 680, 9):
    d.line([(x, 330), (x + rng.uniform(-10, 10), 455)], fill=(120, 20, 22, 200), width=10)
    d.line([(x + 10, 330), (x + 12, 445)], fill=(210, 70, 60, 120), width=4)
# the woven border along the hem: white rhombs
hem_pts = hem[::-1]
for i in range(0, len(hem_pts) - 1):
    (x0, y0), (x1, y1) = hem_pts[i], hem_pts[i + 1]
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2 - 22
    d.polygon([(mx - 9, my), (mx, my - 9), (mx + 9, my), (mx, my + 9)], fill=(240, 230, 210, 255))
    d.ellipse([mx - 3, my - 3, mx + 3, my + 3], fill=(170, 34, 34, 255))
d.line(poly + [poly[0]], fill=INK, width=8, joint='curve')
# the bundle of goods on top: a tied linen sack and a rolled ribbon
d.ellipse([270, 190, 540, 325], fill=(214, 196, 160, 255), outline=INK, width=7)
d.polygon([(385, 200), (380, 150), (360, 120), (400, 135), (440, 118), (425, 152), (420, 200)], fill=(204, 186, 150, 255))
d.line([(385, 200), (380, 150), (360, 120), (400, 135), (440, 118), (425, 152), (420, 200)], fill=INK, width=6)
d.line([(374, 168), (432, 166)], fill=(150, 40, 30, 255), width=12)
d.arc([300, 210, 510, 310], 200, 340, fill=(180, 160, 124, 255), width=6)
d.ellipse([530, 230, 620, 310], fill=(60, 110, 160, 255), outline=INK, width=6)
d.ellipse([555, 252, 595, 288], fill=(40, 80, 120, 255), outline=INK, width=4)
d.line([(590, 300), (640, 340)], fill=(60, 110, 160, 255), width=12)
im = im.filter(ImageFilter.GaussianBlur(0.8))
box = im.getbbox()
im = im.crop(box)
h = 180
im = im.resize((round(im.width * h / im.height), h), Image.LANCZOS)
im.save(OUT, 'WEBP', quality=92, method=6)
prev = Image.new('RGBA', im.size, (40, 40, 70, 255))
prev.alpha_composite(im)
prev.convert('RGB').resize((im.width * 2, h * 2)).save('/tmp/peddler_box_preview.jpg')
print(im.size)
