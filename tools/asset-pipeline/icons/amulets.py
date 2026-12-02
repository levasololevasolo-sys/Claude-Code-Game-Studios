"""HUD medallions of the four amulets (developer report 2026-11-28: the ring's
centre showed only a thin line glyph). Bronze discs with an engraved sign of
each Flare shape: Коло (solar wheel), Луч (ray), Волна (wave), Узел (knot).

    python3 tools/asset-pipeline/icons/amulets.py   # -> assets/art/icons/amulets/amulet_<id>.png

Deterministic, PIL only, painted at 4x and scaled down.
"""
import math
import os

import numpy as np

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'icons', 'amulets')
SIZE = 128
K = 4
S = SIZE * K
C = S / 2

RIM = (34, 22, 14, 255)
DARK = (86, 56, 30, 255)
LINE = (58, 36, 18, 255)
LIGHT = (246, 214, 150, 255)


def disc():
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    r0 = S * 0.47
    # bronze body: a radial gradient lit from the upper left
    body = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    px = body.load()
    lx, ly = C - S * 0.16, C - S * 0.18
    for y in range(S):
        for x in range(S):
            d = math.hypot(x - C, y - C)
            if d > r0:
                continue
            t = min(1.0, math.hypot(x - lx, y - ly) / (S * 0.62))
            a = (236, 190, 112)
            b = (112, 72, 36)
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)
    im.alpha_composite(body)
    d = ImageDraw.Draw(im)
    d.ellipse([C - r0, C - r0, C + r0, C + r0], outline=RIM, width=int(S * 0.045))
    r1 = r0 * 0.83
    d.ellipse([C - r1, C - r1, C + r1, C + r1], outline=DARK, width=int(S * 0.018))
    # small studs on the rim band
    for i in range(12):
        a = i * math.tau / 12
        x, y = C + math.cos(a) * r0 * 0.915, C + math.sin(a) * r0 * 0.915
        rr = S * 0.014
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=LIGHT)
    return im


def sign(kind):
    """The engraved sign as a white mask."""
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    w = int(S * 0.05)
    r = S * 0.27
    if kind == 'ring':  # an eight-armed solar wheel
        d.ellipse([C - r, C - r, C + r, C + r], outline=255, width=w)
        for i in range(8):
            a = i * math.tau / 8
            p0 = (C + math.cos(a) * r * 0.25, C + math.sin(a) * r * 0.25)
            p1 = (C + math.cos(a) * r, C + math.sin(a) * r)
            p2 = (C + math.cos(a + 0.55) * r * 1.0, C + math.sin(a + 0.55) * r * 1.0)
            d.line([p0, p1], fill=255, width=w)
            d.line([p1, p2], fill=255, width=int(w * 0.8))
        rr = r * 0.2
        d.ellipse([C - rr, C - rr, C + rr, C + rr], fill=255)
    elif kind == 'beam':  # a ray from a small sun
        rr = r * 0.32
        x0 = C - r * 0.75
        d.ellipse([x0 - rr, C - rr, x0 + rr, C + rr], fill=255)
        for i in range(8):
            a = i * math.tau / 8
            d.line([(x0 + math.cos(a) * rr * 1.4, C + math.sin(a) * rr * 1.4),
                    (x0 + math.cos(a) * rr * 2.0, C + math.sin(a) * rr * 2.0)], fill=255, width=int(w * 0.6))
        d.polygon([(x0 + rr * 1.6, C - w * 0.9), (C + r * 1.05, C - w * 0.35), (C + r * 1.15, C),
                   (C + r * 1.05, C + w * 0.35), (x0 + rr * 1.6, C + w * 0.9)], fill=255)
    elif kind == 'wave':  # three rolling waves
        for j, dy in enumerate((-0.42, 0.0, 0.42)):
            pts = []
            for i in range(41):
                t = i / 40
                x = C - r * 1.05 + t * r * 2.1
                y = C + dy * r + math.sin(t * math.tau * 1.25 + j * 0.6) * r * 0.2
                pts.append((x, y))
            d.line(pts, fill=255, width=int(w * 0.85), joint='curve')
    else:  # knot: an endless interlaced loop
        pts = []
        for i in range(241):
            t = i / 240 * math.tau
            # a four-lobed quatrefoil knot
            rad = r * (0.55 + 0.45 * abs(math.cos(2 * t)))
            x = C + math.cos(t) * rad
            y = C + math.sin(t) * rad
            pts.append((x, y))
        d.line(pts, fill=255, width=int(w * 0.8), joint='curve')
        d.rectangle([C - r * 0.28, C - r * 0.28, C + r * 0.28, C + r * 0.28], outline=255, width=int(w * 0.7))
    return m


def medallion(kind):
    im = disc()
    m = sign(kind)
    # engraving: a light edge below-right, the dark cut, a soft glow
    lit = Image.new('RGBA', (S, S), LIGHT)
    sh = m.transform(m.size, Image.AFFINE, (1, 0, -K * 2, 0, 1, -K * 2)).filter(ImageFilter.GaussianBlur(K))
    im.paste(lit, (0, 0), sh.point(lambda v: v * 0.8))
    cut = Image.new('RGBA', (S, S), LINE)
    im.paste(cut, (0, 0), m)
    # a glint at the upper left
    g = Image.new('L', (S, S), 0)
    ImageDraw.Draw(g).ellipse([C - S * 0.3, C - S * 0.36, C - S * 0.08, C - S * 0.24], fill=120)
    g = g.filter(ImageFilter.GaussianBlur(K * 3))
    im.paste(Image.new('RGBA', (S, S), (255, 244, 220, 255)), (0, 0), g)
    # keep it inside the disc
    a = Image.new('L', (S, S), 0)
    r0 = S * 0.47 + S * 0.025
    ImageDraw.Draw(a).ellipse([C - r0, C - r0, C + r0, C + r0], fill=255)
    im.putalpha(Image.fromarray(np.minimum(np.asarray(im.getchannel('A')), np.asarray(a))))
    return im.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    for kind in ('ring', 'beam', 'wave', 'knot'):
        medallion(kind).save(os.path.join(OUT, 'amulet_%s.png' % kind))
    print('amulet icons ->', OUT)


if __name__ == '__main__':
    main()
