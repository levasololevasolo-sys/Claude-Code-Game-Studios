"""Whole-frame hero animation from generated sheets (developer report
2026-11-28: the hero glued from parts looked broken; every frame is now one
drawing of the whole hero).

    python3 tools/asset-pipeline/navart/frames.py LOOK_TIER ANIM SHEET.png [--frames N] [--preview DIR]

A sheet holds the frames of one animation left to right on a magenta #FF00FF
background. The near fist grips a flat cyan #00FFFF rod: the rod gives the
weapon's grip point and angle in that frame, then it is keyed out, so the
game's weapon (drawn behind the hero) shows exactly where the rod was and the
fingers wrap it.

Writes into assets/art/sprites/hero_drawn/t<N>/:
- hero_<anim>.png: the frames in the 320x288 cell grid (hero_drawn_sheets.json
  format), scaled by the look's idle height to height_px, feet on the origin;
- hero_<anim>_fist.png: the fist over the weapon (the pixels round the grip,
  rod cut out);
and updates hero_drawn_fists.json "grip"["t<N>"][anim] = [[x, y, angle], ...]
(cell px; angle in radians, 0 = forward, + = down, pointing to the rod's far
end from the body). Deterministic.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'hero_drawn')
CELL = (320, 288)
ORIGIN = (160.0, 270.5)
HEIGHT_PX = 241
FIST_R = 20.0


def key_sheet(im):
    """(rgba float array, cyan rod mask) with magenta keyed out."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    alpha = np.clip((150.0 - mag) / 70.0, 0.0, 1.0)
    spill = np.clip(mag - 40.0, 0, None) * (1.0 - alpha)
    r = np.clip(r - spill * 0.6, 0, 255)
    b = np.clip(b - spill * 0.6, 0, 255)
    cyan = (np.minimum(g, b) - r > 90) & (g > 150) & (b > 150)
    cyan = ndimage.binary_opening(cyan, iterations=1)
    out = np.dstack([r, g, b, alpha * 255.0])
    return out, cyan


def figures(alpha, n=None):
    """Bounding slices of the figures, left to right."""
    lab, k = ndimage.label(ndimage.binary_dilation(alpha > 60, iterations=10))
    sl = [s for i, s in enumerate(ndimage.find_objects(lab)) if s is not None and (lab[s] == i + 1).sum() > 4000]
    sl.sort(key=lambda s: s[1].start)
    if n and len(sl) != n:
        print('  warning: %d figures found, expected %d' % (len(sl), n))
    return sl


def rod_grip(cyan, body_alpha):
    """(x, y, angle) of the grip from the rod pixels of one figure, or None."""
    ys, xs = np.where(cyan)
    if len(xs) < 30:
        return None
    pts = np.stack([xs, ys], 1).astype(np.float64)
    c = pts.mean(0)
    u, s, vt = np.linalg.svd(pts - c, full_matrices=False)
    d = vt[0]
    t = (pts - c) @ d
    order = np.sort(t)
    gaps = np.diff(order)
    if len(gaps) and gaps.max() > 6:  # the fist hides the rod's middle
        i = int(np.argmax(gaps))
        mid = (order[i] + order[i + 1]) / 2.0
    else:
        mid = 0.0
    grip = c + d * mid
    # point at the rod end farther from the body's centre
    by, bx = np.where(body_alpha > 128)
    body = np.array([bx.mean(), by.mean()]) if len(bx) else grip
    e1, e2 = c + d * order[0], c + d * order[-1]
    tip = e1 if np.hypot(*(e1 - body)) > np.hypot(*(e2 - body)) else e2
    v = tip - grip
    return float(grip[0]), float(grip[1]), float(np.arctan2(v[1], v[0]))


def body_x(alpha):
    """The torso's centre column (rows 30-60% of the figure)."""
    rows = np.where(alpha.max(1) > 128)[0]
    if not len(rows):
        return alpha.shape[1] / 2
    y0, y1 = rows.min(), rows.max()
    band = alpha[int(y0 + 0.3 * (y1 - y0)):int(y0 + 0.6 * (y1 - y0)) + 1]
    cols = np.where(band.max(0) > 128)[0]
    return float(np.median(cols)) if len(cols) else alpha.shape[1] / 2


def scale_for(tier):
    f = os.path.join(OUT, 'hero_drawn_frames.json')
    d = json.load(open(f)) if os.path.exists(f) else {}
    return d.get('t%d' % tier, {}).get('scale')


def save_scale(tier, k):
    f = os.path.join(OUT, 'hero_drawn_frames.json')
    d = json.load(open(f)) if os.path.exists(f) else {'_note': 'frames.py: px scale of each look\'s generated sheets (idle height -> height_px).'}
    d.setdefault('t%d' % tier, {})['scale'] = k
    json.dump(d, open(f, 'w'), indent=1)


def build(tier, anim, sheet, n=None):
    arr, cyan = key_sheet(Image.open(sheet))
    sl = figures(arr[..., 3], n)
    k = scale_for(tier)
    if k is None or anim == 'idle':
        hs = [np.where(arr[s][..., 3].max(1) > 128)[0] for s in sl]
        h = float(np.median([r.max() - r.min() for r in hs if len(r)]))
        k = HEIGHT_PX / h
        save_scale(tier, k)
    cols = min(len(sl), 8)
    rows = (len(sl) + cols - 1) // cols
    big = Image.new('RGBA', (CELL[0] * cols, CELL[1] * rows))
    fist = Image.new('RGBA', big.size)
    grips = []
    for i, s in enumerate(sl):
        fa = arr[s].copy()
        fc = cyan[s]
        g = rod_grip(fc, fa[..., 3])
        fa[..., 3] = np.where(ndimage.binary_dilation(fc, iterations=2), 0, fa[..., 3])
        im = Image.fromarray(np.clip(fa, 0, 255).astype(np.uint8), 'RGBA')
        a = fa[..., 3]
        rows_ = np.where(a.max(1) > 128)[0]
        foot = float(rows_.max()) if len(rows_) else im.height
        bx = body_x(a)
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
        ox, oy = ORIGIN[0] - bx * k, ORIGIN[1] - foot * k
        cx, cy = (i % cols) * CELL[0], (i // cols) * CELL[1]
        cell = Image.new('RGBA', CELL)
        cell.alpha_composite(im, (int(round(ox)), int(round(oy)))) if ox >= 0 and oy >= 0 else cell.paste(im, (int(round(ox)), int(round(oy))), im)
        big.alpha_composite(cell, (cx, cy))
        if g:
            gx, gy = g[0] * k + ox, g[1] * k + oy
            grips.append([round(gx, 1), round(gy, 1), round(g[2], 3)])
            ca = np.asarray(cell).astype(np.float32)
            yy, xx = np.mgrid[0:CELL[1], 0:CELL[0]]
            m = np.clip((FIST_R + 3 - np.hypot(xx - gx, yy - gy)) / 3, 0, 1)
            ca[..., 3] *= m
            fist.alpha_composite(Image.fromarray(ca.astype(np.uint8), 'RGBA'), (cx, cy))
        else:
            grips.append(None)
            print('  frame %d: no cyan rod found' % i)
    d = os.path.join(OUT, 't%d' % tier)
    os.makedirs(d, exist_ok=True)
    big.save(os.path.join(d, 'hero_%s.png' % anim))
    fist.save(os.path.join(d, 'hero_%s_fist.png' % anim))
    fj = os.path.join(OUT, 'hero_drawn_fists.json')
    meta = json.load(open(fj)) if os.path.exists(fj) else {}
    meta.setdefault('grip', {}).setdefault('t%d' % tier, {})[anim] = grips
    json.dump(meta, open(fj, 'w'), indent=1)
    return big, grips, cols, rows


def main():
    args = sys.argv[1:]
    tier, anim, sheet = int(args[0]), args[1], args[2]
    n = int(args[args.index('--frames') + 1]) if '--frames' in args else None
    big, grips, cols, rows = build(tier, anim, sheet, n)
    print('t%d %s: %d frames, grips %s' % (tier, anim, len(grips), sum(1 for g in grips if g)))


if __name__ == '__main__':
    main()
