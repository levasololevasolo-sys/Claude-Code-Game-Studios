"""Paints Лихо's evil eye (the phase-change motif, PhaseFx "eye") as two
textures the game draws inside the eye's almond (src/enemies/phase_fx.gd):

- evil_eye_ball.png: the eyeball, a yellowed sclera shaded round, red veins
  running in from the rim;
- evil_eye_iris.png: the iris, burning orange-red fibres round a slit pupil,
  a dark limbal ring and a wet highlight. A clear 4 px border, so the game can
  clip it to the almond by UV (a clamped texture past its edge is clear).

Deterministic (seeded). No outside art: painted here from noise and strokes.

    python3 tools/asset-pipeline/navart/likho_eye.py [--preview DIR]
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'fx', 'bosses', 'likho')
SEED = 7
BALL = 256
IRIS = 160


def _noise(n, rng, blur):
    """Soft value noise in [0, 1], n x n."""
    im = Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8))
    im = im.filter(ImageFilter.GaussianBlur(blur))
    a = np.asarray(im).astype(np.float32)
    return (a - a.min()) / max(a.max() - a.min(), 1.0)


def ball(rng):
    n = BALL
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2.0
    d = np.hypot(x - c, y - c) / c  # 0 centre .. 1 rim
    base = np.array([236, 222, 176], np.float32)   # yellowed white
    rim = np.array([128, 78, 52], np.float32)      # sick, blood-dark edge
    k = np.clip(d, 0, 1) ** 1.8
    rgb = base * (1 - k[..., None]) + rim * k[..., None]
    # mottling
    m = _noise(n, rng, 6)[..., None]
    rgb *= 0.9 + 0.14 * m
    # light from above-left: brighter top, darker under the upper lid line
    rgb *= (1.05 - 0.18 * (y / n))[..., None]
    im = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')
    # veins: branching strokes from the rim toward the centre
    veins = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    dr = ImageDraw.Draw(veins)
    for i in range(22):
        ang = rng.random() * math.tau
        r = c * (0.98 - 0.08 * rng.random())
        px, py = c + math.cos(ang) * r, c + math.sin(ang) * r
        w = 3.2
        a = ang + math.pi
        for s in range(int(14 + rng.random() * 12)):
            a += (rng.random() - 0.5) * 0.7
            nx, ny = px + math.cos(a) * 4.5, py + math.sin(a) * 4.5
            dr.line([(px, py), (nx, ny)], fill=(170, 24, 20, int(200 * w / 3.2)), width=max(1, int(round(w))))
            if rng.random() < 0.16:
                b = a + (rng.random() - 0.5) * 2.0
                qx, qy = px, py
                for _ in range(5):
                    b += (rng.random() - 0.5) * 0.6
                    tx, ty = qx + math.cos(b) * 4, qy + math.sin(b) * 4
                    dr.line([(qx, qy), (tx, ty)], fill=(160, 30, 24, 120), width=1)
                    qx, qy = tx, ty
            px, py = nx, ny
            w = max(0.8, w * 0.9)
            if math.hypot(px - c, py - c) < c * 0.42:
                break
    veins = veins.filter(ImageFilter.GaussianBlur(0.8))
    im.alpha_composite(veins)
    return im


def iris(rng):
    n = IRIS
    pad = 4
    c = (n - 1) / 2.0
    R = c - pad
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    dx, dy = x - c, y - c
    d = np.hypot(dx, dy) / R
    ang = np.arctan2(dy, dx)
    # radial fibres: a noise strip wrapped round
    strip = _noise(256, rng, 1.2)[0]
    fib = strip[((ang + math.pi) / math.tau * 255).astype(int) % 256]
    fib2 = strip[((ang + math.pi) / math.tau * 255 * 3).astype(int) % 256]
    f = 0.55 * fib + 0.45 * fib2
    inner = np.array([255, 214, 110], np.float32)  # hot ring round the pupil
    mid = np.array([236, 84, 34], np.float32)      # the boss's danger hue
    outer = np.array([110, 18, 10], np.float32)
    t = np.clip(d, 0, 1)
    rgb = np.where((t < 0.45)[..., None],
                   inner * (1 - (t / 0.45))[..., None] + mid * (t / 0.45)[..., None],
                   mid * (1 - ((t - 0.45) / 0.55))[..., None] + outer * ((t - 0.45) / 0.55)[..., None])
    rgb *= (0.72 + 0.5 * f)[..., None]
    # dark limbal ring
    lim = np.clip((d - 0.86) / 0.14, 0, 1)
    rgb *= (1 - 0.85 * lim)[..., None]
    # slit pupil: an ellipse, narrow and tall
    pe = (dx / (R * 0.16)) ** 2 + (dy / (R * 0.74)) ** 2
    pk = np.clip((pe - 0.8) / 0.4, 0, 1)
    rgb = rgb * pk[..., None] + np.array([12, 4, 4], np.float32) * (1 - pk)[..., None]
    alpha = np.clip((1.0 - d) * R / 1.5, 0, 1) * 255
    im = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha]).astype(np.uint8), 'RGBA')
    # wet highlight, up-left
    hl = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hx, hy, hr = c - R * 0.38, c - R * 0.42, R * 0.16
    hd.ellipse([hx - hr, hy - hr * 0.8, hx + hr, hy + hr * 0.8], fill=(255, 250, 235, 220))
    hd.ellipse([c + R * 0.3 - 4, c + R * 0.36 - 3, c + R * 0.3 + 4, c + R * 0.36 + 3], fill=(255, 240, 220, 120))
    hl = hl.filter(ImageFilter.GaussianBlur(1.6))
    im.alpha_composite(hl)
    a = np.asarray(im).copy()
    a[:pad, :, 3] = 0
    a[-pad:, :, 3] = 0
    a[:, :pad, 3] = 0
    a[:, -pad:, 3] = 0
    return Image.fromarray(a, 'RGBA')


def main(argv):
    rng = np.random.default_rng(SEED)
    os.makedirs(OUT, exist_ok=True)
    b = ball(rng)
    i = iris(rng)
    b.save(os.path.join(OUT, 'evil_eye_ball.png'))
    i.save(os.path.join(OUT, 'evil_eye_iris.png'))
    if '--preview' in argv:
        d = argv[argv.index('--preview') + 1]
        os.makedirs(d, exist_ok=True)
        pv = Image.new('RGBA', (BALL + IRIS + 20, BALL), (40, 40, 60, 255))
        pv.alpha_composite(b, (0, 0))
        pv.alpha_composite(i, (BALL + 20, 0))
        pv.save(os.path.join(d, 'likho-eye-parts.png'))
    print('wrote', OUT)


if __name__ == '__main__':
    main(sys.argv[1:])
