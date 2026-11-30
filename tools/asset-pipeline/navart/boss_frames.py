"""Whole-frame sheets of the giant and multi-form bosses (design/gdd/boss-fights.md
§3.0) from the generated art order (art-requests/boss-frames/ORDER.md).

    python3 tools/asset-pipeline/navart/boss_frames.py SRC [--preview OUT.png]

SRC holds <id>/<id>_<anim>.png or <boss>/<id>_<anim>.png (bf_ prefix allowed): the frames of one animation left to right on a
magenta #FF00FF background, the figure facing LEFT. Every known id (FORMS) is
cut into figures, flipped to face RIGHT, put into equal cells (one cell size
per form: the largest figure, feet on one line, centred) and written to
assets/art/sprites/bosses_giant/<boss>/<form>_<anim>.png with the form's row
in <boss>/sheets.json (read by src/enemies/boss_sheets.gd). Ids not present
are left as they are. Deterministic.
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
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'bosses_giant')

# id -> (boss folder, form, world height of the idle figure, foot 0..1, anim renames)
FORMS = {
    'yaga': ('yaga', 'yaga', 160, 0.97, {}),
    'yaga_hut': ('yaga', 'hut', 420, 0.97, {}),
    'yaga_stupa': ('yaga', 'stupa', 190, 0.92, {}),
    'gorynych_head1': ('gorynych', 'head1', 240, 0.55, {}),
    'gorynych_head2': ('gorynych', 'head2', 250, 0.55, {}),
    'gorynych_head3': ('gorynych', 'head3', 260, 0.55, {}),
    'gorynych_death': ('gorynych', 'death', 260, 0.9, {}),
    'char_mb_vodyanoy': ('mb_vodyanoy', 'vodyanoy', 200, 0.97, {}),
    'char_mb_viy': ('mb_viy', 'viy', 210, 0.97, {}),
    'char_mb_leshy': ('mb_leshy', 'leshy', 220, 0.97, {}),
    'char_mb_metelitsa': ('mb_metelitsa', 'metelitsa', 200, 0.97, {}),
    'char_mb_solovey': ('mb_solovey', 'solovey', 200, 0.97, {}),
    'morena_brazier': ('morena', 'brazier', 84, 0.97, {}),
    'koschei_quest': ('koschei', 'quest', 56, 0.95,
                      {'chest_closed': 'chest', 'hare_run': 'hare', 'duck_fly': 'duck'}),
}
# frames per second and looping by anim name; anything else is 8 fps, looping
FPS = {'idle': 6, 'walk': 9, 'run': 12, 'fly': 8, 'move': 9, 'hare': 12, 'duck': 10}
ONCE = {'death', 'collapse', 'jump_in', 'land', 'intro', 'kneel', 'chest_open', 'down',
        'bite', 'stomp', 'kick', 'pestle', 'brew', 'dive', 'hurt'}
PAD = 8
# Per-sheet size fixes (the generator draws each sheet at its own scale): the
# quest egg came out taller than the chest, the needle as long as the hare
# runs. Factor on the cut figures, before the cells are laid out.
SHEET_SCALE = {('koschei_quest', 'egg'): 0.43, ('koschei_quest', 'needle'): 0.48}
# Per-sheet clean-up the art review asked for (assets/art/incoming/w4/review.md):
# Леший's hurt has black impact wedges floating by the head and a white speck
# on the chest. 'bits' drops pieces of a figure detached from its body (below
# 3% of the figure's largest piece); 'white' repaints near-white specks inside
# the body with the median of the colours round them.
# 'despill' repaints the magenta/purple key spill left on a figure (opaque spill
# takes the median of the clean colours round it, a soft edge goes to dark ink);
# 'despill_wide' also takes the mauve end (hue to 1.0) on sheets whose bark is
# already brown or carries no warm hue (Леший's hurt and kneel, Метелица;
# round 2 of the art review);
# 'warm' turns Леший's mauve bark (idle, attack1) to the brown of his hurt and
# kneel sheets (art director, 2026-11-30): hues -0.12..0.04 move by +0.065,
# fading out at the ends of that band, so moss, eyes and the bast shoe stay.
# Figures of a sheet to leave out, by index after the cut: a prop the sheet drew
# apart from the body (Solovey's dropped flail cut as a frame of its own).
DROP = {
    ('char_mb_solovey', 'death'): (3,),
}

CLEAN = {
    ('char_mb_leshy', 'idle'): ('bits', 'despill', 'warm'),
    ('char_mb_leshy', 'attack1'): ('despill', 'warm'),
    ('char_mb_leshy', 'hurt'): ('bits', 'white', 'despill', 'despill_wide'),
    ('char_mb_leshy', 'kneel'): ('despill', 'despill_wide'),
    ('char_mb_metelitsa', 'idle'): ('despill', 'despill_wide'),
    ('char_mb_metelitsa', 'kneel'): ('despill', 'despill_wide'),
}
WARM_SHIFT = 0.065
# Loops laid out by the body's centre of mass instead of the bounding box: the
# bottom 60% of the figure (legs, gown) is held on the cell centre, so a flicked
# hair tip or antler does not jerk the whole body sideways (frame QA 2026-11-30:
# Леший idle wandered 11.8 px, Метелица idle 9.8 px).
BODY_ALIGN = {('char_mb_leshy', 'idle'), ('char_mb_leshy', 'attack1'), ('char_mb_leshy', 'hurt'),
              ('char_mb_metelitsa', 'idle')}

# Forms whose foot is measured from the standing sheet (its lowest opaque row)
# instead of the FORMS value: the cut leaves 8-12 px of empty rows under the
# feet, so with foot 0.97 they stood 5-6 world px above the ground (frame QA
# 2026-11-30). The mini-bosses and the stood props.
MEASURED_FOOT = {'char_mb_vodyanoy', 'char_mb_viy', 'char_mb_leshy', 'char_mb_metelitsa',
                 'char_mb_solovey', 'morena_brazier'}


def measured_foot(path):
    """Lowest row with alpha over half of the sheet at `path`, as 0..1 of its height."""
    a = np.asarray(Image.open(path))[..., 3]
    rows = np.where(a.max(1) > 127)[0]
    return round(float(rows.max() + 1) / a.shape[0], 4) if len(rows) else 0.97


def body_cx(im):
    """x of the alpha centre of mass of the bottom 60% of `im`."""
    a = np.asarray(im)[..., 3].astype(np.float32)
    a = a[int(a.shape[0] * 0.4):]
    cols = a.sum(0)
    return float((cols * np.arange(a.shape[1])).sum() / max(cols.sum(), 1.0))


def _hsv(rgb):
    """(h 0..1, s, v) of an (..., 3) float 0..1 array."""
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    d = mx - mn + 1e-9
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6.0
    return h, np.where(mx > 0, (mx - mn) / (mx + 1e-9), 0.0), mx


def _rgb(h, s, v):
    """Inverse of _hsv."""
    h6 = (h % 1.0) * 6.0
    i = np.floor(h6).astype(int) % 6
    f = h6 - np.floor(h6)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    r = np.choose(i, [v, q, p, p, t, v])
    g = np.choose(i, [t, v, v, q, p, p])
    b = np.choose(i, [p, p, t, v, v, q])
    return np.stack([r, g, b], -1)


def clean(im, ops):
    """`im` (RGBA figure) with the CLEAN ops applied. Deterministic."""
    from scipy import ndimage
    a = np.asarray(im).copy()
    if 'bits' in ops:
        lab, n = ndimage.label(a[..., 3] > 0)
        if n > 1:
            size = ndimage.sum(np.ones_like(lab), lab, index=np.arange(1, n + 1))
            for i, sz in enumerate(size, 1):
                if sz < size.max() * 0.03:
                    a[lab == i] = 0
    if 'white' in ops:
        rgb = a[..., :3].astype(int)
        white = (rgb.min(axis=2) > 170) & (a[..., 3] > 0)
        lab, n = ndimage.label(white)
        for i in range(1, n + 1):
            m = lab == i
            if m.sum() > 400:
                continue
            ring = ndimage.binary_dilation(m, iterations=3) & ~m & (a[..., 3] > 0) & ~white
            if ring.any():
                a[m, :3] = np.median(a[ring, :3], axis=0).astype(np.uint8)
    if 'despill' in ops:
        rgb = a[..., :3].astype(np.float32) / 255.0
        h, sat, v = _hsv(rgb)
        top = 1.001 if 'despill_wide' in ops else 0.97
        spill = (a[..., 3] > 0) & (h > 0.75) & (h < top) & (sat > 0.2) & (v > 0.15)
        soft = spill & (a[..., 3] < 230)
        a[soft, :3] = (a[soft, :3].astype(np.float32) * 0.25 + np.array([14, 10, 8]) * 0.75).astype(np.uint8)
        hard = spill & ~soft
        lab, n = ndimage.label(hard)
        for i in range(1, n + 1):
            m = lab == i
            ring = ndimage.binary_dilation(m, iterations=2) & ~m & ~spill & (a[..., 3] > 200)
            if ring.any():
                a[m, :3] = np.median(a[ring, :3], axis=0).astype(np.uint8)
            else:
                g = a[m, 1:2]
                a[m, :3] = np.repeat(g, 3, axis=1)
    if 'warm' in ops:
        rgb = a[..., :3].astype(np.float32) / 255.0
        h, sat, v = _hsv(rgb)
        hc = np.where(h > 0.5, h - 1.0, h)
        lo, hi = -0.12, 0.04
        k = np.clip(np.minimum(hc - lo, hi - hc) / 0.03, 0.0, 1.0) * ((hc > lo) & (hc < hi))
        k = k * (a[..., 3] > 0) * (sat > 0.08)
        out = _rgb(h + WARM_SHIFT * k, sat, v)
        a[..., :3] = np.clip(out * 255.0 + 0.5, 0, 255).astype(np.uint8)
    return Image.fromarray(a, 'RGBA')


def cut(path):
    """Figures of one sheet as RGBA images, facing right, bottom-aligned crops."""
    rgba, _ = key_sheet(Image.open(path))
    alpha = rgba[..., 3]
    out = []
    for s in figures(alpha):
        crop = rgba[s].astype(np.uint8)
        out.append(Image.fromarray(crop, 'RGBA').transpose(Image.FLIP_LEFT_RIGHT))
    return out


def owner(fname):
    """The longest known id the file name starts with (yaga_hut_walk -> yaga_hut)."""
    best = None
    for i in FORMS:
        if fname.startswith(i + '_') and (best is None or len(i) > len(best)):
            best = i
    return best


def sheet_files(src, ident):
    """Sheets of `ident` in SRC/<id>/ or SRC/<boss>/ (publish_frames.py puts the
    hut and the stupa into yaga/, the heads into gorynych/), bf_ prefix allowed."""
    out = {}
    for sub in (ident, FORMS[ident][0]):
        d = os.path.join(src, sub)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            name = f[3:] if f.startswith('bf_') else f
            if name.endswith('.png') and owner(name) == ident:
                out.setdefault(name, os.path.join(d, f))
    return [out[k] for k in sorted(out)]


def build(src, ident):
    boss, form, h, foot, ren = FORMS[ident]
    anims = {}
    for path in sheet_files(src, ident):
        b = os.path.basename(path)
        anim = (b[3:] if b.startswith('bf_') else b)[len(ident) + 1:-4]
        figs = cut(path)
        figs = [im for i, im in enumerate(figs) if i not in DROP.get((ident, anim), ())]
        k = SHEET_SCALE.get((ident, anim), 1.0)
        if k != 1.0:
            figs = [im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS) for im in figs]
        if (ident, anim) in CLEAN:
            figs = [clean(im, CLEAN[(ident, anim)]) for im in figs]
        if figs:
            anims[ren.get(anim, anim)] = figs
    if not anims:
        return None
    # horizontal offset of each figure in its cell: centred, or by its body
    offs = {}
    for anim, figs in anims.items():
        if (ident, anim) in BODY_ALIGN:
            offs[anim] = [-body_cx(im) for im in figs]
        else:
            offs[anim] = [-im.width / 2.0 for im in figs]
    half = max(max(-o, im.width + o) for anim, figs in anims.items() for im, o in zip(figs, offs[anim]))
    cw = int(np.ceil(half)) * 2 + PAD * 2
    chh = max(im.height for figs in anims.values() for im in figs) + PAD * 2
    idle = anims.get('idle') or anims.get('fly') or next(iter(anims.values()))
    idle_h = max(im.height for im in idle)
    base = int(round(chh * foot))
    od = os.path.join(OUT, boss)
    os.makedirs(od, exist_ok=True)
    row = {'h': h, 'cell_h': idle_h, 'foot': foot, 'anims': {}}
    for anim, figs in anims.items():
        sheet = Image.new('RGBA', (cw * len(figs), chh), (0, 0, 0, 0))
        for i, im in enumerate(figs):
            x = i * cw + cw // 2 + int(round(offs[anim][i]))
            y = max(base - im.height, 0) if foot > 0.8 else (chh - im.height) // 2
            sheet.alpha_composite(im, (x, y))
        sheet.save(os.path.join(od, '%s_%s.png' % (form, anim)), optimize=True)
        row['anims'][anim] = {'frames': len(figs), 'fps': FPS.get(anim, 8), 'loop': anim not in ONCE}
    if ident in MEASURED_FOOT:
        row['foot'] = measured_foot(os.path.join(od, '%s_%s.png' % (form, 'idle' if 'idle' in anims else next(iter(anims)))))
    meta_p = os.path.join(od, 'sheets.json')
    meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {'forms': {}}
    meta['forms'][form] = row
    json.dump(meta, open(meta_p, 'w'), indent=1, ensure_ascii=False, sort_keys=True)
    print('%s -> %s/%s: %s' % (ident, boss, form, ', '.join('%s %d' % (a, v['frames']) for a, v in row['anims'].items())))
    return od, form, anims


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    src = sys.argv[1]
    prev = sys.argv[sys.argv.index('--preview') + 1] if '--preview' in sys.argv else None
    done = [r for r in (build(src, i) for i in FORMS) if r]
    if prev and done:
        tiles = []
        for _, _, anims in done:
            for figs in anims.values():
                tiles.append(figs[0])
        th = 160
        tiles = [t.resize((max(1, t.width * th // max(t.height, 1)), th)) for t in tiles]
        w = sum(t.width + 6 for t in tiles[:12])
        rows = [tiles[i:i + 12] for i in range(0, len(tiles), 12)]
        pv = Image.new('RGBA', (max(w, 200), (th + 6) * len(rows)), (40, 30, 60, 255))
        for r, ts in enumerate(rows):
            x = 0
            for t in ts:
                pv.alpha_composite(t, (x, r * (th + 6)))
                x += t.width + 6
        pv.save(prev)
    if not done:
        print('nothing found in', src)


if __name__ == '__main__':
    main()
