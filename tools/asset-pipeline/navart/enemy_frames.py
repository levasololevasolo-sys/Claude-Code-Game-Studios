"""Whole-frame enemy and boss animation from generated sheets (the owner's
2026-11-28 ask: real animations for mobs and bosses, not one puppeted picture).

    python3 tools/asset-pipeline/navart/enemy_frames.py KIND DIR [--preview OUT.png]

DIR holds <kind>_<anim>.png sheets: the frames of one animation left to right
on a magenta #FF00FF background, the creature facing LEFT (flipped here: the
game's sheets face right). Every anim the kind's registry row
(assets/art/sprites/enemies_drawn/*.json) lists and DIR has is rewritten in
place, keeping the registry's cell, origin, frame count, cols and rows, so
gameplay and hit boxes do not move:
- the creature is scaled once per kind so its idle stands as tall as the old
  idle frame (and fits the cell), feet on the origin; flyers keep their
  height above the origin;
- frame counts are resampled to the registry's count (nearest frame);
- variants: "rage" reddens, "nohead" cuts above the neck with a dark stump,
  "noarm" keeps the frame (the severed arm flies off as its own part);
  death_sever_arm / death_sever_head reuse the death frames (nohead cut for
  the head).
Anims missing in DIR keep their old sheets. Deterministic.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from frames import key_sheet, figures  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'enemies_drawn')
REGS = ['enemies_drawn', 'enemies_drawn_forest', 'enemies_drawn_frost', 'enemies_drawn_bosses',
        'enemies_drawn_bridge', 'enemies_drawn_koschei']
NECK = 0.22  # share of the figure height above the neck cut
# Anims scaled by their first frame (they start standing, end lying down).
FIRST_FRAME = {'death', 'dive', 'explode'}
# Anims scaled by their last frame (they rise out of the ground, end standing).
LAST_FRAME = {'intro', 'surface'}
# A cut figure under this share of the median ink is a loose bit of its neighbour.
BIT_SHARE = 0.3
# Figure height of an anim against the idle (a crouch, a hummock).
# Anims drawn hanging head-down from a thread: the thread is cut (the game
# draws its own) and the frame turned 180 degrees, because the boss node itself
# turns by PI while it hangs (kikimora_boss.gd), so it shows as drawn.
HANG = {'hang'}
# Sheets cut as equal columns (registry frame count), per kind: their frames
# split or touch, so figure finding miscounts them.
# Kinds whose new sheets have no idle of their own: this anim stands for the
# idle when the scale is measured (its old idle sheet is kept), at this share
# of the idle's height (a crouched wind-up is lower than standing).
REF = {'likho': ('blind_idle', 1.0), 'koschei': ('dash_w', 0.72)}
GRID = {'kikimora': {'dive', 'surface', 'surface_w', 'hang', 'drop'}}
ANIM_H = {'dash': 0.68, 'surface_w': 0.3, 'blind_smash': 0.92, 'blind_stun': 0.62, 'hummock': 0.35, 'bubble': 0.35, 'surface': 1.0, 'cling': 1.0, 'charge': 0.9}


def registry_row(kind):
    for r in REGS:
        p = os.path.join(OUT, r + '.json')
        if os.path.exists(p):
            d = json.load(open(p))
            if kind in d.get('kinds', {}):
                return d['kinds'][kind]
    raise SystemExit('no registry row for %s' % kind)


def alpha_rows(a):
    return np.where(a.max(1) > 128)[0]


def old_idle_height(kind, row):
    p = os.path.join(OUT, kind, '%s_idle.png' % kind)
    cw, ch = row['cell']
    im = np.asarray(Image.open(p).convert('RGBA'))[:int(ch), :int(cw), 3]
    r = alpha_rows(im)
    return float(r.max() - r.min()) if len(r) else ch * 0.8


def merge_bits(sl, alpha):
    """Figures with a loose bit (a dropped spindle beside a falling body) as one
    frame: a figure under BIT_SHARE of the median ink joins its nearest one."""
    ink = [float((alpha[s] > 60).sum()) for s in sl]
    if len(sl) < 3:
        return sl
    med = float(np.median(ink))
    big = [i for i, v in enumerate(ink) if v >= med * BIT_SHARE]
    out = {i: (sl[i][0], sl[i][1]) for i in big}
    for i, v in enumerate(ink):
        if i in out:
            continue
        cx = (sl[i][1].start + sl[i][1].stop) / 2
        j = min(big, key=lambda b: min(abs(cx - sl[b][1].start), abs(cx - sl[b][1].stop)))
        a, b = out[j]
        out[j] = (slice(min(a.start, sl[i][0].start), max(a.stop, sl[i][0].stop)),
                  slice(min(b.start, sl[i][1].start), max(b.stop, sl[i][1].stop)))
    return [out[i] for i in sorted(out, key=lambda i: out[i][1].start)]


def grid_cut(alpha, n):
    """n equal columns of the sheet, each cropped to its ink: for sheets whose
    frames split or touch (a splash, a puddle, spread hair)."""
    out = []
    w = alpha.shape[1] / n
    for i in range(n):
        x0, x1 = int(i * w), int((i + 1) * w)
        a = alpha[:, x0:x1]
        ys, xs = np.where(a > 60)
        if not len(ys):
            continue
        out.append((slice(ys.min(), ys.max() + 1), slice(x0 + xs.min(), x0 + xs.max() + 1)))
    return out


def cut_frames(sheet, grid=0):
    arr, _ = key_sheet(Image.open(sheet))
    out = []
    sl = grid_cut(arr[..., 3], grid) if grid else merge_bits(figures(arr[..., 3]), arr[..., 3])
    for s in sl:
        f = arr[s].copy()
        f = f[:, ::-1]  # faces left in the sheet, right in the game
        out.append(f)
    return out


def place(f, k, row, ground_y=None):
    """One frame in a cell: scaled by k, horizontally centred on the origin by
    its lower body, feet (or ground_y, the kind's idle foot line for flyers) on
    the origin."""
    cw, ch = int(row['cell'][0]), int(row['cell'][1])
    ox, oy = row['origin']
    a = f[..., 3]
    rows = alpha_rows(a)
    foot = float(rows.max()) if len(rows) else f.shape[0]
    band = a[int(rows.min() + 0.5 * (foot - rows.min())):int(foot) + 1] if len(rows) else a
    cols = np.where(band.max(0) > 128)[0]
    cx = float(np.median(cols)) if len(cols) else f.shape[1] / 2
    im = Image.fromarray(np.clip(f, 0, 255).astype(np.uint8), 'RGBA')
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    fy = foot if ground_y is None else ground_y
    x, y = round(ox - cx * k), round(oy - fy * k)
    cell = Image.new('RGBA', (cw, ch))
    cell.paste(im, (x, y), im)
    return cell


def variant(cell, v):
    if v == 'rage':
        a = np.asarray(cell).astype(np.float32)
        a[..., 0] = np.minimum(255, a[..., 0] * 1.15 + 18)
        a[..., 1] *= 0.82
        a[..., 2] *= 0.82
        return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGBA')
    if v == 'nohead':
        a = np.asarray(cell).astype(np.float32).copy()
        r = alpha_rows(a[..., 3])
        if len(r):
            cut = int(r.min() + NECK * (r.max() - r.min()))
            a[:cut, :, 3] = 0
            band = slice(cut, cut + 3)
            m = a[band, :, 3] > 0
            a[band, :, :3][m] = [52, 14, 12]  # a dark stump
        return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGBA')
    return cell


def resample(frames, n):
    if not frames:
        return []
    return [frames[min(len(frames) - 1, int(i * len(frames) / n))] for i in range(n)]


def cut_thread(f):
    """Drops the rows above the body: the thin thread a hanging figure is
    drawn on (rows narrower than a quarter of the widest row)."""
    n = (f[..., 3] > 128).sum(1)
    big = np.where(n > 0.25 * n.max())[0]
    return f[big.min():] if len(big) else f


def sheet(cells, row_a, row):
    cw, ch = int(row['cell'][0]), int(row['cell'][1])
    cols, rows = int(row_a['cols']), int(row_a['rows'])
    big = Image.new('RGBA', (cw * cols, ch * rows))
    for i, c in enumerate(cells):
        big.alpha_composite(c, ((i % cols) * cw, (i // cols) * ch))
    return big


def build(kind, src, preview=None):
    row = registry_row(kind)
    anims = row['anims']
    got = {a: os.path.join(src, '%s_%s.png' % (kind, a)) for a in anims}
    got = {a: p for a, p in got.items() if os.path.exists(p)}
    ref_a, ref_k = REF.get(kind, ('idle', 1.0)) if 'idle' not in got else ('idle', 1.0)
    if ref_a not in got:
        raise SystemExit('%s: no idle sheet in %s' % (kind, src))
    grid = GRID.get(kind, set())
    raw = {a: cut_frames(p, int(anims[a]['frames']) if a in grid else 0) for a, p in got.items()}
    for a in HANG & set(raw):
        raw[a] = [np.ascontiguousarray(cut_thread(f)[::-1, ::-1]) for f in raw[a]]
    hs = [alpha_rows(f[..., 3]) for f in raw[ref_a]]
    h = float(np.median([r.max() - r.min() for r in hs if len(r)]))
    w = float(np.median([np.ptp(np.where(f[..., 3].max(0) > 128)[0]) for f in raw[ref_a]]))
    k = old_idle_height(kind, row) * ref_k / h
    k = min(k, float(row['cell'][0]) * 0.98 / max(w, 1), float(row['origin'][1]) * 0.98 / h)
    fly = bool(row.get('fly', False))
    idle_foot = float(np.median([alpha_rows(f[..., 3]).max() for f in raw[ref_a]]))
    done = {}
    for a, frames in raw.items():
        n = int(anims[a]['frames'])
        # the generator draws every sheet at its own size: each anim is scaled
        # so its figure stands as tall as the idle one (a death or intro by
        # its first, still standing frame; a dive or hummock by its own height)
        if a != ref_a:
            ref = alpha_rows(frames[0][..., 3]) if a in FIRST_FRAME else \
                (alpha_rows(frames[-1][..., 3]) if a in LAST_FRAME else None)
            hh = [alpha_rows(f[..., 3]) for f in frames]
            ha = float(ref.max() - ref.min()) if ref is not None and len(ref) else \
                float(np.median([r.max() - r.min() for r in hh if len(r)]))
            ka = k * h / ref_k * ANIM_H.get(a, 1.0) / max(ha, 1.0)
        else:
            ka = k
        # flyers keep the idle foot line; a death falls to the ground
        gy = None
        if fly and a not in ('death',):
            gy = idle_foot
        cells = [place(f, ka, row, gy) for f in resample(frames, n)]
        done[a] = cells
    for a, cells in list(done.items()):
        if a == 'death':
            for extra in ('death_sever_arm', 'death_sever_head'):
                if extra in anims and extra not in got:
                    done[extra] = [variant(c, 'nohead') if extra.endswith('head') else c for c in cells]
    d = os.path.join(OUT, kind)
    for a, cells in done.items():
        ra = anims[a]
        sheet(cells, ra, row).save(os.path.join(d, '%s_%s.png' % (kind, a)))
        for v in ra.get('variants', []):
            sheet([variant(c, v) for c in cells], ra, row).save(os.path.join(d, '%s_%s_%s.png' % (kind, a, v)))
    print('%s: %s (k %.3f)' % (kind, ', '.join('%s %d' % (a, len(c)) for a, c in done.items()), k))
    if preview:
        rows_ = [sheet(c, {'cols': len(c), 'rows': 1}, row) for c in done.values()]
        W = max(r.width for r in rows_)
        pv = Image.new('RGBA', (W, sum(r.height for r in rows_)), (52, 60, 72, 255))
        y = 0
        for r in rows_:
            pv.alpha_composite(r, (0, y))
            y += r.height
        pv.save(preview)


def main():
    args = sys.argv[1:]
    pv = args[args.index('--preview') + 1] if '--preview' in args else None
    build(args[0], args[1], pv)


if __name__ == '__main__':
    main()
