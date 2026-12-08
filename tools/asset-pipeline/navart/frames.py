"""Whole-frame hero animation from generated sheets (developer report
2026-11-28: the hero glued from parts looked broken; every frame is now one
drawing of the whole hero).

    python3 tools/asset-pipeline/navart/frames.py LOOK_TIER ANIM SHEET.png [--frames N] [--far]

--far: the rod is in the far fist; the game draws the weapon under the body.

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
(cell px; angle in radians, 0 = forward, + = down, pointing to the rod's
upper end). Deterministic.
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
# Figure height of an anim against the idle stance (a run crouches a little).
ANIM_H = {'run': 0.97, 'roll': 0.6, 'dash': 0.9, 'jump': 1.0, 'fall': 1.0, 'death': 0.7}


# Painted glow kept by key_sheet: share of flat background pixels below, mean
# green above (flat #FC04FC has ~4), size below (px of the generated sheet).
GLOW_MAX_FLAT = 0.05
GLOW_MIN_G = 12.0
GLOW_MAX_PX = 900


def key_sheet(im):
    """(rgba float array, cyan rod mask) with magenta keyed out."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    alpha = np.clip((110.0 - mag) / 50.0, 0.0, 1.0)
    spill = np.clip(mag - 40.0, 0, None) * (1.0 - alpha)
    r = np.clip(r - spill * 0.6, 0, 255)
    b = np.clip(b - spill * 0.6, 0, 255)
    cyan = (np.minimum(g, b) - r > 90) & (g > 150) & (b > 150)
    cyan = ndimage.binary_opening(cyan, iterations=1)
    # the rod's soft edge and glow: any clearly cyan-tinted pixel next to the
    # rod goes too, so no blue-grey ghost of the rod is left behind
    tint = (np.minimum(g, b) - r > 35) & (b > 70)
    near = ndimage.binary_dilation(cyan, iterations=6)
    cyan_all = cyan | (tint & near)
    alpha = np.where(ndimage.binary_dilation(cyan_all, iterations=1), 0.0, alpha)
    # Keep painted magenta glow inside a figure (eyes, w4 art review): a keyed
    # patch not joined to the sheet edge whose pixels are almost never the flat
    # background colour is glow; an enclosed gap (under an arm) still holds
    # flat background and is keyed out as before.
    o = np.asarray(im.convert('RGB')).astype(np.float32)
    keyed = alpha < 0.5
    lab, n = ndimage.label(keyed)
    if n:
        edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
        flat = (o[..., 1] < 15) & (o[..., 0] > 240) & (o[..., 2] > 240)
        idx = np.arange(1, n + 1)
        size = ndimage.sum(np.ones_like(lab), lab, index=idx)
        flat_share = ndimage.sum(flat, lab, index=idx) / np.maximum(size, 1)
        mean_g = ndimage.mean(o[..., 1], lab, index=idx)
        keep = np.zeros(n + 1, bool)
        keep[1:] = (flat_share < GLOW_MAX_FLAT) & (mean_g > GLOW_MIN_G) & (size < GLOW_MAX_PX)
        keep[edge] = False
        glow = keep[lab]
        if glow.any():
            r = np.where(glow, o[..., 0], r)
            g = np.where(glow, o[..., 1], g)
            b = np.where(glow, o[..., 2], b)
            alpha = np.where(glow, 1.0, alpha)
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
    # the weapon's head is the upper end: the hero holds it up, as in the
    # master style (a club on the shoulder or upright in the fist)
    e1, e2 = c + d * order[0], c + d * order[-1]
    tip = e1 if e1[1] < e2[1] else e2
    v = tip - grip
    return float(grip[0]), float(grip[1]), float(np.arctan2(v[1], v[0]))


def own_rods(cyan, alpha, sl):
    """Per figure, the cyan pieces that belong to it: frames sit close, so a
    figure's box can take in its neighbour's rod. Each rod piece goes to the
    figure whose body pixels are nearest to it."""
    lab, k = ndimage.label(ndimage.binary_dilation(cyan, iterations=2))
    out = [np.zeros_like(cyan) for _ in sl]
    body = alpha > 128
    for j, piece in enumerate(ndimage.find_objects(lab)):
        if piece is None:
            continue
        m = (lab == j + 1) & cyan
        ys, xs = np.where(m)
        if not len(xs):
            continue
        cy, cx = ys.mean(), xs.mean()
        best, bd = 0, 1e18
        for i, s in enumerate(sl):
            by, bx = np.where(body[s])
            if not len(bx):
                continue
            d = np.min((by + s[0].start - cy) ** 2 + (bx + s[1].start - cx) ** 2)
            if d < bd:
                best, bd = i, d
        out[best] |= m
    return out


def body_x(alpha):
    """The torso's centre column (rows 30-60% of the figure)."""
    rows = np.where(alpha.max(1) > 128)[0]
    if not len(rows):
        return alpha.shape[1] / 2
    y0, y1 = rows.min(), rows.max()
    band = alpha[int(y0 + 0.3 * (y1 - y0)):int(y0 + 0.6 * (y1 - y0)) + 1]
    cols = np.where(band.max(0) > 128)[0]
    return float(np.median(cols)) if len(cols) else alpha.shape[1] / 2


# Seconds each pose is held, for anims whose drawn poses have no in-betweens:
# HeroSprite uses them instead of fps when the count matches the frames (owner
# 2026-11-30: idle too fast; 1.8 s a breath, inhale and exhale held longer).
ANIM_DURATIONS = {'idle': [0.55, 0.35, 0.55, 0.35]}

ANIM_FPS = {'idle': (6, True), 'run': (12, True), 'jump': (10, False), 'fall': (10, True), 'death': (10, False), 'hurt': (12, False)}


def save_anim(tier, anim, k, n, cols, rows, grips, behind=False):
    """hero_drawn_frames.json "t<N>": the scale per anim and the anim rows
    HeroSprite lays over hero_drawn_sheets.json (frames, cols, rows, fps, loop,
    hand = the grip points)."""
    f = os.path.join(OUT, 'hero_drawn_frames.json')
    d = json.load(open(f)) if os.path.exists(f) else {}
    d['_note'] = 'frames.py: whole-frame sheets of a look. anims: rows laid over hero_drawn_sheets.json by HeroSprite.tier_meta; scale: sheet px -> cell px.'
    t = d.setdefault('t%d' % tier, {})
    if not isinstance(t.get('scale'), dict):
        t['scale'] = {}
    t['scale'][anim] = round(k, 5)
    fps, loop = ANIM_FPS.get(anim, (12, False))
    hand = [[g[0], g[1]] if g else [160.0, 170.0] for g in grips]
    row = {'frames': n, 'cols': cols, 'rows': rows, 'fps': fps, 'loop': loop, 'hand': hand}
    dur = ANIM_DURATIONS.get(anim)
    if dur and len(dur) == n:
        row['durations'] = dur
    if behind:
        row['behind'] = True  # weapon in the far fist: drawn under the body
    t.setdefault('anims', {})[anim] = row
    json.dump(d, open(f, 'w'), indent=1)


def match_colours(arr, tier):
    """Brings a sheet's colours to the look's idle sheet in place (mean and
    spread per channel over the opaque pixels): the generator draws each sheet
    with its own grade, and a red-skinned run beside a tan idle reads as two
    heroes."""
    ref = os.path.join(OUT, 't%d' % tier, 'hero_idle.png')
    if not os.path.exists(ref):
        return
    r = np.asarray(Image.open(ref).convert('RGBA')).astype(np.float32)
    rm = r[..., 3] > 200
    m = arr[..., 3] > 200
    for c in range(3):
        a, b = arr[..., c][m], r[..., c][rm]
        arr[..., c] = np.clip((arr[..., c] - a.mean()) / max(a.std(), 1e-3) * b.std() + b.mean(), 0, 255)


def build(tier, anim, sheet, n=None, behind=False):
    arr, cyan = key_sheet(Image.open(sheet))
    sl = figures(arr[..., 3], n)
    # every sheet is scaled on its own (the generator draws each at its own
    # size): its median figure height -> height_px times the anim's stance
    hs = [np.where(arr[s][..., 3].max(1) > 128)[0] for s in sl]
    h = float(np.median([r.max() - r.min() for r in hs if len(r)]))
    k = HEIGHT_PX * ANIM_H.get(anim, 1.0) / h
    if anim != 'idle':
        match_colours(arr, tier)
    cols = min(len(sl), 8)
    rows = (len(sl) + cols - 1) // cols
    big = Image.new('RGBA', (CELL[0] * cols, CELL[1] * rows))
    fist = Image.new('RGBA', big.size)
    grips = []
    own = own_rods(cyan, arr[..., 3], sl)
    lab, _ = ndimage.label(ndimage.binary_dilation(arr[..., 3] > 60, iterations=10))
    for i, s in enumerate(sl):
        fa = arr[s].copy()
        # keep only this figure: a neighbour's pelt or boot may reach into its box
        ids, cnt = np.unique(lab[s][lab[s] > 0], return_counts=True)
        if len(ids):
            fa[..., 3] = np.where(lab[s] == ids[np.argmax(cnt)], fa[..., 3], 0)
        fc = own[i][s]
        g = rod_grip(fc, fa[..., 3])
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
    json.dump(meta, open(fj, 'w'))
    save_anim(tier, anim, k, len(sl), cols, rows, grips, behind)
    return big, grips, cols, rows


def main():
    args = sys.argv[1:]
    tier, anim, sheet = int(args[0]), args[1], args[2]
    n = int(args[args.index('--frames') + 1]) if '--frames' in args else None
    big, grips, cols, rows = build(tier, anim, sheet, n, '--far' in args)
    print('t%d %s: %d frames, grips %s' % (tier, anim, len(grips), sum(1 for g in grips if g)))


if __name__ == '__main__':
    main()
