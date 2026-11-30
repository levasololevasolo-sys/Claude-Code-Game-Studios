"""Builds the redrawn hero's sheets for the game from generated sheets
(design/art/hero-v2-order.md).

    python3 tools/asset-pipeline/hero_v2/build_look.py SRC_DIR [--out DIR] [--partial] [--no-colour-match]

SRC_DIR holds one PNG per animation, named <anim>.png: the frames of the
animation left to right in equal cells, drawn over guide_<anim>.png of
guides.py (same layout, any uniform scale), on #FF00FF. Cyan #00FFFF and lime
#00FF00 grip rods are optional: when a frame has one, its grip point and angle
are measured from it; otherwise the guide's grip is used (img2img keeps the
layout of the guide).

Writes into assets/art/sprites/hero_v2/ (or --out), all at once (built in a
temporary folder, then swapped in):
- hero_<anim>.png       the frames in a grid of CELL cells, one scale for every
                        frame of every animation (the guide's), feet on ORIGIN;
- hero_<anim>_fist.png  the near fist, drawn over the game's weapon;
- hero_v2_sheets.json   cell, origin, height_px, complete, anims{frames, cols,
                        rows, fps, loop, durations, hand, grip_a, far, far_a,
                        layer, weapon}: what HeroSprite reads;
- report.md             observations per frame (figure height against the
                        guide, its offset, magenta left, rod or guide grip).
The set is marked complete only when every REQUIRED animation is there with
the guide's frame count; HeroSprite shows the new look only then, so the hero
never mixes old and new sheets. --partial writes an incomplete set (QA only).
Deterministic.
"""
import json
import math
import os
import shutil
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'navart'))
import guides as G  # noqa: E402
import poses as P  # noqa: E402
from frames import key_sheet, body_x  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'hero_v2')
HEIGHT_PX = 241                       # hero height in a game cell (hero_drawn_sheets.json)
K = HEIGHT_PX / G.HERO_PX             # guide px -> game px
CELL = (int(math.ceil(G.CELL * K)),) * 2
ORIGIN = (round(G.ROOT_X * K, 1), round(G.GROUND_Y * K, 1))
FIST_R = 20.0


def guide_rows(name):
    """Per frame of the guide: near/far grip (guide px), angles, layer, weapon,
    and the mannequin's height (px)."""
    fn = P.ANIMS[name][0]
    rows = []
    for f in fn():
        j = G.skeleton(f)
        im = Image.new('RGB', (G.CELL * G.SS, G.CELL * G.SS), G.MAGENTA)
        G.draw_figure(im, f, False)
        a = np.asarray(im.resize((G.CELL, G.CELL)).convert('RGB')).astype(np.int16)
        fig = (np.abs(a - np.array(G.MAGENTA)).sum(2) > 60)
        ys, xs = np.where(fig)
        rot = f['rot'] or 0.0
        rows.append({
            'near': G.to_px(j['hN']), 'far': G.to_px(j['hF']),
            'angle': f['wa'] + rot, 'far_angle': (f['wa2'] if f['wa2'] is not None else f['wa']) + rot,
            'layer': f['layer'], 'weapon': bool(f['weapon']),
            'h': float(ys.max() - ys.min()) if len(ys) else 0.0,
            'cx': float(xs.mean()) if len(xs) else G.CELL / 2,
            'bottom': float(ys.max()) if len(ys) else float(G.GROUND_Y),
            'bx': body_x(fig.astype(np.float32) * 255.0) if len(ys) else G.CELL / 2,
            'amulet': G.to_px(G.add(G.add(j['sh'], j['up'], 0.02), (-j['up'][1], j['up'][0]), 0.06)),
        })
    return rows


def lime_mask(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    m = (g - np.maximum(r, b) > 90) & (g > 150)
    return ndimage.binary_opening(m, iterations=1)


# A rod grip further than this (hero heights) from the guide's is hidden by the body.
OCCLUDED_K = 0.06
# Fist radius, hero heights (guides.py draws the fist this size over the rod).
FIST_K = 0.045


def rod_grip(mask, guide_angle, fist_px, fill=None):
    """(x, y, angle, through) of a grip rod: its pixels' main axis, the head end the one
    the guide's angle points to, the grip a fist radius behind the other end
    (the fist hides the rod's grip end), or the middle of the gap the fist
    leaves when the rod also shows behind it. None for fewer than 30 pixels."""
    ys, xs = np.where(mask)
    if len(xs) < 30:
        return None
    pts = np.stack([xs, ys], 1).astype(np.float64)
    c = pts.mean(0)
    d = np.linalg.svd(pts - c, full_matrices=False)[2][0]
    if d[0] * math.cos(guide_angle) + d[1] * math.sin(guide_angle) < 0:
        d = -d
    t = (pts - c) @ d
    # a rod drawn through the fist shows on both sides of it: the grip is the
    # middle of the widest gap along the rod (cloud sheets, 2026-11-30)
    occ = np.zeros(int(t.max() - t.min()) + 2, bool)
    occ[np.round(t - t.min()).astype(int)] = True
    if fill is not None:
        # the other marker drawn on the rod's line (a lime piece inside the
        # cyan rod, fin_raise) is no gap
        fy, fx = np.where(fill)
        if len(fx):
            q = np.stack([fx, fy], 1).astype(np.float64) - c
            tf = q @ d
            off = np.abs(q @ np.array([-d[1], d[0]]))
            j = np.round(tf[(off < 6) & (tf >= t.min()) & (tf <= t.max())] - t.min()).astype(int)
            occ[j] = True
    best, run, start = (0, 0), 0, 0
    for j, on in enumerate(occ):
        if not on:
            if run == 0:
                start = j
            run += 1
            if run > best[0]:
                best = (run, start)
        else:
            run = 0
    gap = best[0] >= max(3.0, 0.8 * fist_px)
    if gap:
        g = c + d * (t.min() + best[1] + best[0] / 2.0)
    else:
        g = c + d * t.min() - d * fist_px
    return float(g[0]), float(g[1]), float(math.atan2(d[1], d[0])), gap


def fill_marker_holes(rgba, marks, reach=9):
    """Repaint, in place, the marker pixels that lie over the figure (a rod
    drawn across the legs, a lime stub over the chest): keying them leaves a
    hole the game's weapon does not cover. A marker pixel is over the figure
    when the figure closes over it (figure on both sides within `reach` px);
    it gets the mean of its painted neighbours, peeled inwards ring by ring."""
    fig = (rgba[..., 3] > 128) & ~marks
    st = ndimage.generate_binary_structure(2, 1)
    closed = ndimage.binary_closing(np.pad(fig, reach), structure=st, iterations=reach)[reach:-reach, reach:-reach]
    hole = marks & closed & ~fig
    if not hole.any():
        return
    known = fig.copy()
    k = np.ones((3, 3), np.float32)
    for _ in range(4 * reach):
        if not hole.any():
            break
        w = ndimage.convolve(known.astype(np.float32), k, mode='constant')
        ring = hole & (w > 0)
        if not ring.any():
            break
        for c in range(4):
            v = ndimage.convolve(np.where(known, rgba[..., c], 0.0), k, mode='constant')
            rgba[..., c] = np.where(ring, v / np.maximum(w, 1e-6), rgba[..., c])
        known |= ring
        hole &= ~ring


def grid_of(n, w, h):
    """(cols, rows, cell_w, cell_h) of a sheet: the guide's own layout (one row
    of n square cells, img2img) or the order's grid on a free canvas
    (hero-v2-order: up to 4 frames in one row, 5-8 in 4x2, 9-10 in 5x2)."""
    if abs(w / float(h) - n) < 0.05 * n:
        return n, 1, w / float(n), float(h)
    cols, rows = G.order_grid(n)
    return cols, rows, w / float(cols), h / float(rows)


def cell_figure(rgba, x0, y0, x1, y1):
    """The figure of one cell: alpha of the biggest blob and those at least
    15% of it (a loose cape tip), the rest cleared. Returns the cell copy."""
    fa = rgba[y0:y1, x0:x1].copy()
    lab, k = ndimage.label(ndimage.binary_dilation(fa[..., 3] > 60, iterations=6))
    if k:
        sizes = ndimage.sum(np.ones_like(lab), lab, index=range(1, k + 1))
        keep = np.zeros(k + 1, bool)
        keep[1:] = sizes >= 0.15 * sizes.max()
        fa[..., 3] = np.where(keep[lab], fa[..., 3], 0)
    return fa


def build_anim(name, path, ref_stats=None, colour_match=True):
    """One animation: every frame scaled by ONE factor for the sheet (its
    figures against the guide's heights, so the hero keeps the idle's size in
    every sheet) and placed on the guide's figure (feet and centre column)."""
    rows = guide_rows(name)
    n = len(rows)
    src = Image.open(path).convert('RGB')
    gcols, grows, cw, ch = grid_of(n, src.width, src.height)
    # img2img over the guide keeps its layout: place every frame on the
    # guide's own cell, no re-anchoring (no jitter between frames)
    on_guide = grows == 1 and gcols == n and abs(cw - ch) < 0.03 * ch
    rgba, cyan = key_sheet(src)
    # key_sheet keeps an enclosed keyed patch as painted glow, and a rod drawn
    # across the body is such a patch: clear every rod pixel and its tinted,
    # shaded edge again (batch 1 left cyan by the fists, 2026-11-30)
    o = np.asarray(src.convert('RGB')).astype(np.float32)
    tint = np.minimum(o[..., 1], o[..., 2]) - o[..., 0]
    rod = (tint > 60) & (o[..., 2] > 100)
    rod = rod | ((tint > 25) & (o[..., 2] > 50) & ndimage.binary_dilation(rod, iterations=5))
    rgba[..., 3] = np.where(ndimage.binary_dilation(rod, iterations=1), 0.0, rgba[..., 3])
    # the hero has no painted magenta glow: background shut in between the
    # arms and the head, off-white of the flat key (g ~64, batch 2 strike_3),
    # is background too
    bright = (np.minimum(o[..., 0], o[..., 2]) > 190) & (o[..., 1] < 110)
    rgba[..., 3] = np.where(ndimage.binary_dilation(bright, iterations=1), 0.0, rgba[..., 3])
    cyan = cyan | ndimage.binary_opening((tint > 60) & (o[..., 2] > 100))
    lime = lime_mask(np.asarray(src).astype(np.float32))
    rgba[..., 3] = np.where(ndimage.binary_dilation(lime, iterations=2), 0.0, rgba[..., 3])
    marks = ndimage.binary_dilation(rod | cyan, iterations=2) | ndimage.binary_dilation(lime, iterations=3)
    fill_marker_holes(rgba, marks)
    if colour_match and ref_stats is not None:
        m = rgba[..., 3] > 200
        for c in range(3):
            v = rgba[..., c][m]
            mu, sd = ref_stats[c]
            rgba[..., c] = np.clip((rgba[..., c] - v.mean()) / max(v.std(), 1e-3) * sd + mu, 0, 255)
    idle_h = guide_rows('idle')[0]['h'] if name != 'idle' else rows[0]['h']
    figs = []
    for i in range(n):
        x0, y0 = int(round((i % gcols) * cw)), int(round((i // gcols) * ch))
        x1, y1 = int(round(x0 + cw)), int(round(y0 + ch))
        fa = cell_figure(rgba, x0, y0, x1, y1)
        ys, xs = np.where(fa[..., 3] > 128)
        figs.append((x0, y0, x1, y1, fa, ys, xs))
    # one scale for the sheet: game px of the hero's height in this pose
    # (HEIGHT_PX x the guide's height against its idle) over the drawn height
    ks = [HEIGHT_PX * (r['h'] / idle_h) / float(ys.max() - ys.min())
          for r, (_, _, _, _, _, ys, _) in zip(rows, figs) if len(ys) and r['h'] > 0]
    k = float(np.median(ks)) if ks else K
    if on_guide:
        k = CELL[0] / cw
    cols = min(n, 8)
    nrows = (n + cols - 1) // cols
    big = Image.new('RGBA', (CELL[0] * cols, CELL[1] * nrows))
    fist = Image.new('RGBA', big.size)
    meta = {'frames': n, 'cols': cols, 'rows': nrows, 'fps': P.ANIMS[name][1], 'loop': P.ANIMS[name][2],
            'hand': [], 'grip_a': [], 'far': [], 'far_a': [], 'layer': [], 'weapon': [], 'amulet': []}
    if P.ANIMS[name][3]:
        meta['durations'] = P.ANIMS[name][3]
    obs = []
    for i, r in enumerate(rows):
        x0, y0, x1, y1, fa, ys, xs = figs[i]
        cx0, cy0 = (i % cols) * CELL[0], (i // cols) * CELL[1]
        if on_guide:
            sa, da = (0.0, 0.0), (0.0, 0.0)
        elif len(ys):
            # source anchor (feet, torso column) -> the guide's, in game px: the
            # torso column ignores a thrust arm or a streaming cape
            sa = (body_x(fa[..., 3]), float(ys.max()))
            da = (r['bx'] * K, r['bottom'] * K)
        else:
            sa, da = (0.0, 0.0), (0.0, 0.0)

        def to_game(pt):
            return (da[0] + (pt[0] - sa[0]) * k, da[1] + (pt[1] - sa[1]) * k)
        im = Image.fromarray(np.clip(fa, 0, 255).astype(np.uint8), 'RGBA')
        w2, h2 = max(1, round(im.width * k)), max(1, round(im.height * k))
        im = im.resize((w2, h2), Image.LANCZOS)
        ox, oy = to_game((0.0, 0.0))
        cell = Image.new('RGBA', CELL)
        cell.paste(im, (int(round(ox)), int(round(oy))), im)
        big.alpha_composite(cell, (cx0, cy0))
        fist_px = FIST_K * HEIGHT_PX / k   # the fist radius in sheet px
        g_near = rod_grip(cyan[y0:y1, x0:x1], r['angle'], fist_px, lime[y0:y1, x0:x1])
        g_far = rod_grip(lime[y0:y1, x0:x1], r['far_angle'], fist_px, cyan[y0:y1, x0:x1])

        def place(g, guide_pt, guide_a):
            gp = [round(guide_pt[0] * K, 1), round(guide_pt[1] * K, 1)]
            if g is None:
                return gp, round(guide_a, 4), 'guide'
            q = to_game((g[0], g[1]))
            rp = [round(q[0], 1), round(q[1], 1)]
            if not g[3] and math.hypot(rp[0] - gp[0], rp[1] - gp[1]) > OCCLUDED_K * HEIGHT_PX:
                # the body hides the rod's grip end (a weapon behind the back):
                # the guide's point slid onto the rod's line, the rod's angle
                ux, uy = math.cos(g[2]), math.sin(g[2])
                t = (gp[0] - rp[0]) * ux + (gp[1] - rp[1]) * uy
                return [round(rp[0] + ux * t, 1), round(rp[1] + uy * t, 1)], round(g[2], 4), 'rod line, guide point'
            return rp, round(g[2], 4), 'rod'
        near, na, nsrc = place(g_near, r['near'], r['angle'])
        far, fa_, fsrc = place(g_far, r['far'], r['far_angle'])
        meta['hand'].append(near)
        meta['grip_a'].append(na)
        meta['far'].append(far)
        meta['far_a'].append(fa_)
        meta['layer'].append('f' if r['layer'] == 'front' else 'b')
        meta['weapon'].append(r['weapon'])
        meta['amulet'].append([round(r['amulet'][0] * K, 1), round(r['amulet'][1] * K, 1)])
        if r['weapon']:
            ca = np.asarray(cell).astype(np.float32)
            yy, xx = np.mgrid[0:CELL[1], 0:CELL[0]]
            m = np.clip((FIST_R + 3 - np.hypot(xx - near[0], yy - near[1])) / 3, 0, 1)
            ca[..., 3] *= m
            fist.alpha_composite(Image.fromarray(ca.astype(np.uint8), 'RGBA'), (cx0, cy0))
        h = (ys.max() - ys.min()) * k if len(ys) else 0.0
        want = HEIGHT_PX * r['h'] / idle_h
        magenta = float(((fa[..., 0] > 200) & (fa[..., 2] > 200) & (fa[..., 1] < 80) & (fa[..., 3] > 30)).sum()) / max(len(ys), 1)
        clipped = len(ys) and (ys.min() <= 1 or ys.max() >= fa.shape[0] - 2 or xs.min() <= 1 or xs.max() >= fa.shape[1] - 2)
        obs.append({'frame': i + 1, 'h_ratio': round(h / max(want, 1.0), 3), 'dx': 0.0,
                    'magenta': round(magenta, 4), 'near': nsrc, 'far': fsrc, 'empty': not len(ys),
                    'clipped': bool(clipped), 'scale': round(k, 4)})
    return big, fist, meta, obs


def idle_stats(path):
    rgba, _ = key_sheet(Image.open(path).convert('RGB'))
    m = rgba[..., 3] > 200
    return [(rgba[..., c][m].mean(), rgba[..., c][m].std()) for c in range(3)]


# Observation thresholds the report flags (the reviewer decides).
H_TOL = 0.15       # figure height vs the guide mannequin (the hero is bulkier: the pelt, the hood)
MAGENTA_TOL = 0.002


def main():
    args = sys.argv[1:]
    src = args[0]
    out = args[args.index('--out') + 1] if '--out' in args else OUT
    partial = '--partial' in args
    anims = [a for a in P.ANIMS if os.path.exists(os.path.join(src, a + '.png'))]
    missing = [a for a in P.REQUIRED if a not in anims]
    if missing and not partial:
        raise SystemExit('missing required sheets: %s (use --partial for a QA build)' % ', '.join(missing))
    ref = idle_stats(os.path.join(src, 'idle.png')) if 'idle' in anims and '--no-colour-match' not in args else None
    tmp = out.rstrip('/') + '.tmp'
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    sheets = {'_note': 'Redrawn hero (design/art/hero-v2-order.md), built by tools/asset-pipeline/hero_v2/build_look.py. '
                       'Per frame: hand/far = near/far grip (cell px), grip_a/far_a = weapon angle (rad, facing right, '
                       '0 forward, + down), layer f = weapon over the body, weapon = held.',
              'cell': list(CELL), 'origin': list(ORIGIN), 'height_px': HEIGHT_PX, 'complete': False, 'anims': {}}
    lines = ['# Hero v2 build report', '', 'Observations, not a verdict. Flags: height off the guide by more than %d%%, '
             'a figure touching its cell edge, magenta over %.1f%%, empty frame.' % (H_TOL * 100, MAGENTA_TOL * 100), '']
    flagged = 0
    empty_frames = 0
    for a in anims:
        big, fist, meta, obs = build_anim(a, os.path.join(src, a + '.png'), None if a == 'idle' else ref)
        big.save(os.path.join(tmp, 'hero_%s.png' % a))
        fist.save(os.path.join(tmp, 'hero_%s_fist.png' % a))
        sheets['anims'][a] = meta
        lines.append('## %s (%d frames)' % (a, meta['frames']))
        lines.append('')
        lines.append('| frame | height/expected | scale | magenta | near grip | far grip | flag |')
        lines.append('|---|---|---|---|---|---|---|')
        for o in obs:
            flag = []
            if o['empty']:
                flag.append('EMPTY')
                empty_frames += 1
            if abs(o['h_ratio'] - 1.0) > H_TOL:
                flag.append('height')
            if o.get('clipped'):
                flag.append('touches the cell edge')
            if o['magenta'] > MAGENTA_TOL:
                flag.append('magenta')
            flagged += bool(flag)
            lines.append('| %d | %.2f | %.3f | %.2f%% | %s | %s | %s |' % (o['frame'], o['h_ratio'], o['scale'], o['magenta'] * 100,
                                                                         o['near'], o['far'], ', '.join(flag)))
        lines.append('')
    sheets['complete'] = not missing and not empty_frames
    lines.insert(4, 'Complete set: %s. Missing: %s. Flagged frames: %d.' % (
        'yes' if not missing else 'no', ', '.join(missing) or 'none', flagged))
    json.dump(sheets, open(os.path.join(tmp, 'hero_v2_sheets.json'), 'w'), ensure_ascii=False, indent=1)
    open(os.path.join(tmp, 'report.md'), 'w').write('\n'.join(lines) + '\n')
    # keep Godot's .import files of an earlier build (same names)
    if os.path.isdir(out):
        for fn in os.listdir(out):
            if fn.endswith('.import') and os.path.exists(os.path.join(tmp, fn[:-7])):
                shutil.copy(os.path.join(out, fn), os.path.join(tmp, fn))
        shutil.rmtree(out)
    os.rename(tmp, out)
    print('%d anims -> %s (complete: %s, flagged frames: %d)' % (len(anims), out, sheets['complete'], flagged))


if __name__ == '__main__':
    main()
