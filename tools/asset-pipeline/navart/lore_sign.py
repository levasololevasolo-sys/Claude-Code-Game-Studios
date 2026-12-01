"""Painted lore letter on its post (owner 2026-12-01: the sign was a flat beige
plank with stripes for text, hanging in the air). An oak post dug into the
ground with a little roof board, a curled birch-bark letter nailed to it,
dark cut runes on the bark. Saves assets/art/props/lore_sign.webp (feet at the
bottom middle; LoreProp draws it SIGN_H px tall).

    python3 tools/asset-pipeline/navart/lore_sign.py

Deterministic.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props', 'lore_sign.webp')
W, H = 600, 1000
INK = (14, 10, 8, 255)
rng = np.random.default_rng(9)
im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(im, 'RGBA')


def vgrad_poly(poly, top, bot, y0, y1):
    m = Image.new('L', (W, H), 0)
    ImageDraw.Draw(m).polygon(poly, fill=255)
    g = np.zeros((H, W, 4), np.uint8)
    for y in range(H):
        u = np.clip((y - y0) / max(1, y1 - y0), 0, 1)
        g[y, :, :3] = [int(top[i] + (bot[i] - top[i]) * u) for i in range(3)]
    g[..., 3] = np.asarray(m)
    return Image.fromarray(g, 'RGBA')


# the post, dug in: a mound of earth at its foot
post = [(270, 990), (262, 300), (338, 300), (330, 990)]
d.polygon([(p[0] - 8, p[1]) for p in post[:2]] + [(p[0] + 8, p[1]) for p in post[2:]], fill=INK)
im.alpha_composite(vgrad_poly(post, (128, 92, 60), (70, 48, 30), 300, 990))
for x in (282, 300, 318):
    d.line([(x, 320), (x + rng.uniform(-4, 4), 980)], fill=(60, 40, 24, 150), width=3)
# a small gabled board on top
roof = [(200, 300), (300, 230), (400, 300), (385, 312), (300, 252), (215, 312)]
d.polygon(roof, fill=(84, 58, 36, 255))
d.line(roof + [roof[0]], fill=INK, width=8)
# the birch-bark letter: pale bark with dark lenticels, curled ends
bark = [(150, 360), (450, 350), (465, 380), (455, 600), (440, 630), (160, 640), (140, 610), (145, 390)]
d.polygon([(x + (-10 if x < 300 else 10), y + (-10 if y < 500 else 10)) for x, y in bark], fill=INK)
im.alpha_composite(vgrad_poly(bark, (240, 232, 212), (206, 192, 164), 350, 640))
for _ in range(26):
    x, y = rng.uniform(165, 440), rng.uniform(375, 620)
    d.line([(x, y), (x + rng.uniform(12, 30), y + rng.uniform(-1, 1))], fill=(70, 60, 52, 200), width=3)
# the curls at the top and bottom
for y, up in ((362, True), (632, False)):
    d.ellipse([150, y - 16, 450, y + 16], fill=(222, 210, 186, 255), outline=INK, width=6)
# cut runes (the letter's text), three rows
for row, y in enumerate((430, 490, 550)):
    x = 185
    while x < 420 - row * 30:
        w = rng.uniform(14, 26)
        kind = int(rng.integers(0, 4))
        if kind == 0:
            d.line([(x, y - 16), (x, y + 16)], fill=(48, 32, 22, 255), width=5)
            d.line([(x, y - 4), (x + w, y - 14)], fill=(48, 32, 22, 255), width=5)
        elif kind == 1:
            d.line([(x, y + 14), (x + w / 2, y - 16), (x + w, y + 14)], fill=(48, 32, 22, 255), width=5)
        elif kind == 2:
            d.line([(x, y - 14), (x + w, y + 14)], fill=(48, 32, 22, 255), width=5)
            d.line([(x + w, y - 14), (x, y + 14)], fill=(48, 32, 22, 255), width=5)
        else:
            d.ellipse([x, y - 10, x + w, y + 10], outline=(48, 32, 22, 255), width=5)
        x += w + rng.uniform(10, 18)
# nails
for p in ((300, 380), (300, 612)):
    d.ellipse([p[0] - 9, p[1] - 9, p[0] + 9, p[1] + 9], fill=(70, 66, 74, 255), outline=INK, width=4)
# the mound
d.ellipse([200, 960, 400, 1010], fill=(58, 42, 30, 255), outline=INK, width=6)
im = im.filter(ImageFilter.GaussianBlur(0.8))
im = im.crop(im.getbbox())
h = 300
im = im.resize((round(im.width * h / im.height), h), Image.LANCZOS)
im.save(OUT, 'WEBP', quality=92, method=6)
prev = Image.new('RGBA', im.size, (40, 40, 70, 255))
prev.alpha_composite(im)
prev.convert('RGB').save('/tmp/lore_sign_preview.jpg')
print(im.size)
