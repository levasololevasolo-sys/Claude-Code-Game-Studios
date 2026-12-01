"""Painted curios of a level (owner 2026-12-01: the curios were boxes and
circles). PIL paintings in the comic ink look with soft shading:
- kamennaya_baba: a weathered stone idol (каменная баба), hands on the belly,
  moss on the shoulders;
- chudo_kost: a giant's ribs arching out of the ground, an ember glowing at
  their root;
- veschiy_cherep: a talking skull on a stake, eyes with a pale blue light.
Saves assets/art/props/curio_<id>.webp (feet at the bottom middle; CurioProp
draws each sprite_h px tall, mutators.json). The carved oak (idol_dub) reuses
the painted Велес idol (mutators.json art).

    python3 tools/asset-pipeline/navart/curios.py

Deterministic (fixed seeds).
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props')
INK = (14, 10, 8)


def shade(mask, base, light, dark, rng, noise=18, lx=-0.6, ly=-0.8):
    """RGBA of `mask` (float 0..1) lit from the upper left with a stone grain."""
    h, w = mask.shape
    dist = ndimage.distance_transform_edt(mask > 0.5)
    gy, gx = np.gradient(ndimage.gaussian_filter(np.minimum(dist, 40.0), 6))
    n = np.hypot(gx, gy) + 1e-6
    lam = np.clip((gx * lx + gy * ly) / n, -1, 1) * np.clip(n * 0.25, 0, 1)
    lam = ndimage.gaussian_filter(lam, 3)
    col = np.zeros((h, w, 3), np.float32)
    for i in range(3):
        col[..., i] = base[i] + np.where(lam > 0, lam * (light[i] - base[i]), -lam * (dark[i] - base[i]))
    grain = ndimage.gaussian_filter(rng.normal(0, 1, (h, w)), 1.6) * noise
    col += grain[..., None]
    rimd = np.clip(1 - dist / 10.0, 0, 1) * 0.35
    col *= (1 - rimd)[..., None]
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(col, 0, 255)
    out[..., 3] = (np.clip(mask, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')


def ink_rim(im, size=9):
    a = np.asarray(im)[..., 3]
    rim = ndimage.grey_dilation(a, size=(size, size))
    out = np.zeros(a.shape + (4,), np.uint8)
    out[..., :3] = INK
    out[..., 3] = rim
    base = Image.fromarray(out, 'RGBA')
    base.alpha_composite(im)
    return base


def mask_of(size, draw_fn):
    m = Image.new('L', size, 0)
    draw_fn(ImageDraw.Draw(m))
    return np.asarray(m).astype(np.float32) / 255.0


def save(im, name, h):
    im = im.filter(ImageFilter.GaussianBlur(0.7))
    im = im.crop(im.getbbox())
    im = im.resize((round(im.width * h / im.height), h), Image.LANCZOS)
    im.save(os.path.join(OUT, 'curio_%s.webp' % name), 'WEBP', quality=92, method=6)
    return im


def baba():
    rng = np.random.default_rng(3)
    W, H = 520, 1000
    def body(d):
        d.polygon([(130, 990), (110, 700), (120, 480), (160, 380), (200, 330), (320, 330), (360, 380), (400, 480), (410, 700), (390, 990)], fill=255)
        d.ellipse([170, 110, 350, 360], fill=255)  # head
        d.rounded_rectangle([160, 80, 360, 170], 60, fill=255)  # the cap
    m = mask_of((W, H), body)
    im = shade(m, (118, 120, 128), (186, 188, 192), (58, 60, 70), rng, noise=22)
    d = ImageDraw.Draw(im, 'RGBA')
    # face: brow ridge, eyes, nose, mouth
    d.line([(195, 215), (240, 205)], fill=INK + (255,), width=10)
    d.line([(280, 205), (325, 215)], fill=INK + (255,), width=10)
    d.ellipse([205, 225, 240, 250], fill=(30, 28, 34, 255))
    d.ellipse([280, 225, 315, 250], fill=(30, 28, 34, 255))
    d.polygon([(260, 235), (245, 290), (275, 290)], fill=(90, 92, 100, 255))
    d.line([(245, 292), (275, 292)], fill=INK + (200,), width=6)
    d.line([(225, 318), (295, 318)], fill=INK + (255,), width=8)
    # arms folded on the belly holding a horn
    d.line([(150, 470), (190, 600), (260, 620)], fill=INK + (230,), width=10, joint='curve')
    d.line([(370, 470), (330, 600), (260, 620)], fill=INK + (230,), width=10, joint='curve')
    d.polygon([(235, 560), (300, 540), (285, 660), (250, 665)], fill=(96, 98, 106, 255), outline=INK + (255,))
    # belt and cracks
    d.line([(118, 700), (402, 700)], fill=INK + (200,), width=8)
    for _ in range(9):
        x, y = rng.uniform(140, 380), rng.uniform(380, 950)
        d.line([(x, y), (x + rng.uniform(-30, 30), y + rng.uniform(20, 60)), (x + rng.uniform(-40, 40), y + rng.uniform(60, 110))], fill=(40, 40, 48, 170), width=4)
    # moss on the shoulders and the cap
    for _ in range(220):
        x = rng.uniform(120, 400)
        y = rng.choice([rng.uniform(330, 420), rng.uniform(80, 120), rng.uniform(900, 990)])
        if m[int(min(y, H - 1)), int(x)] < 0.5:
            continue
        r = rng.uniform(6, 16)
        g = rng.uniform(0.7, 1.0)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(int(70 * g), int(118 * g), int(52 * g), 220))
    im.putalpha(Image.fromarray((m * 255).astype(np.uint8)))
    return save(ink_rim(im), 'kamennaya_baba', 360)


def rib():
    rng = np.random.default_rng(4)
    W, H = 1100, 800
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    # four ribs arching from the left root, each a thick curved bone
    for k in range(4):
        m = mask_of((W, H), lambda d, k=k: [
            d.ellipse([c[0] - (34 - k * 4), c[1] - (34 - k * 4), c[0] + (34 - k * 4), c[1] + (34 - k * 4)], fill=255)
            for c in [(150 + k * 180 + 520 * (1 - math.cos(t * math.pi * 0.55)) * 0.45 - 40 * t,
                       780 - (640 - k * 90) * math.sin(t * math.pi * 0.72))
                      for t in np.linspace(0, 1, 120)]])
        layer = shade(m, (214, 202, 178), (246, 238, 222), (130, 116, 92), rng, noise=8)
        layer = ink_rim(layer, 11)
        im.alpha_composite(layer)
    d = ImageDraw.Draw(im, 'RGBA')
    # the ground mound at the root and an ember between the bones
    d.ellipse([60, 700, 1040, 860], fill=(58, 44, 34, 255), outline=INK + (255,), width=10)
    for r, a in ((90, 60), (60, 120), (34, 220)):
        d.ellipse([520 - r, 700 - r, 520 + r, 700 + r * 0.6], fill=(255, 150, 60, a))
    return save(im.crop((0, 0, W, 790)), 'chudo_kost', 200)


def skull():
    rng = np.random.default_rng(6)
    W, H = 520, 1200
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    stake = mask_of((W, H), lambda d: d.polygon([(235, 1190), (230, 420), (290, 420), (285, 1190)], fill=255))
    im.alpha_composite(ink_rim(shade(stake, (96, 70, 46), (140, 104, 70), (52, 36, 24), rng, noise=14), 9))
    def head(d):
        d.ellipse([110, 120, 410, 420], fill=255)
        d.rounded_rectangle([170, 340, 350, 500], 40, fill=255)
    m = mask_of((W, H), head)
    sk = shade(m, (222, 212, 188), (250, 244, 228), (132, 118, 96), rng, noise=10)
    d = ImageDraw.Draw(sk, 'RGBA')
    for ex in (200, 320):
        d.ellipse([ex - 48, 250, ex + 48, 340], fill=(20, 16, 18, 255))
        for r, a in ((26, 90), (16, 180), (8, 255)):
            d.ellipse([ex - r, 300 - r, ex + r, 300 + r], fill=(150, 220, 255, a))
    d.polygon([(260, 350), (238, 400), (282, 400)], fill=(30, 24, 22, 255))
    for i in range(6):
        x = 190 + i * 28
        d.rectangle([x, 440, x + 20, 490], fill=(236, 228, 206, 255), outline=INK + (255,), width=4)
    d.line([(170, 180), (230, 230)], fill=(110, 96, 76, 200), width=5)
    sk.putalpha(Image.fromarray((m * 255).astype(np.uint8)))
    im.alpha_composite(ink_rim(sk, 11))
    return save(im, 'veschiy_cherep', 300)


if __name__ == '__main__':
    prev = [baba(), rib(), skull()]
    hh = max(p.height for p in prev)
    sheet = Image.new('RGBA', (sum(p.width for p in prev) + 40, hh), (40, 40, 70, 255))
    x = 0
    for p in prev:
        sheet.alpha_composite(p, (x, hh - p.height))
        x += p.width + 20
    sheet.convert('RGB').save('/tmp/curios_preview.jpg')
    print('ok')
