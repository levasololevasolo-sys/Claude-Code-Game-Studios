"""Boss redraw sheets (art-requests/boss-redraw/ORDER.md) into the drawn-enemy
strips the game plays (assets/art/sprites/enemies_drawn/<kind>/<kind>_<anim>.png
and its registry row), replacing the puppet frames enemies.py made from one
painting:

    python3 tools/asset-pipeline/navart/boss_redraw.py morena [--preview DIR]

Input: assets/art/incoming/boss-redraw/<kind>/<anim>.png, 1536x1024 on #FF00FF,
the figure facing left, frames in the ORDER grid (up to 4: one row; 5-8: 4x2;
9-10: 5x2; 11-12: 4x3), read row by row. Each grid cell is keyed (every
magenta-ish pixel, enclosed gaps too: these sheets have no magenta glow),
flipped to face right, scaled so the new idle stands as tall as the old one
(the in-game size does not move), its feet on the cell origin and its body
centred on it. The cell grows to fit the widest and tallest frame. "rage"
variants are reddened as enemies.py does. Anims the drop does not have yet are
made from STAND_IN (another new sheet), so the old puppet never shows next to
the new art. Deterministic.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'boss-redraw')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'enemies_drawn')
REG = {'morena': 'enemies_drawn_bosses', 'koschei': 'enemies_drawn_koschei', 'likho': 'enemies_drawn_bosses',
       'kikimora': 'enemies_drawn_bosses'}

# kind -> {anim: frames on the delivered sheet}
FRAMES = {
    'morena': {'idle': 6, 'move': 4, 'breath_w': 4, 'breath': 6, 'spears_w': 6, 'spears': 4,
               'scythe_w': 6, 'scythe': 5, 'dive_w': 6, 'dive': 4, 'stuck': 4, 'unstick': 4,
               'hurt': 3, 'death': 10},
    'koschei': {'idle': 6, 'move': 6, 'breath_w': 6, 'breath': 6, 'spears_w': 6, 'spears': 4,
                'scythe_w': 6, 'scythe': 4, 'dive_w': 6, 'dive': 4, 'stuck': 4, 'unstick': 4,
                'dash_w': 6, 'dash': 4, 'teleport': 6, 'hurt': 3, 'death': 9},
    'likho': {'idle': 6, 'move': 6, 'leap_w': 6, 'leap': 6, 'land': 4, 'gaze_w': 6, 'gaze': 4,
              'lunge_w': 6, 'lunge': 4, 'woe_w': 6, 'woe': 4, 'hurt': 3, 'death': 10},
    'kikimora': {'idle': 6, 'move': 6, 'throw_w': 6, 'throw': 4, 'pend_w': 6, 'pend': 4, 'lunge_w': 6,
                 'lunge': 4, 'wave_w': 6, 'wave': 4, 'hurt': 3, 'dive': 6, 'surface_w': 4, 'surface': 6,
                 'hang': 6, 'drop': 4, 'death': 10},
}
# kind -> {anim: extra scale}: a sheet the generator drew larger than the model
ANIM_SCALE = {'kikimora': {'drop': 0.82}}
# kind -> {anim: frame indices to leave out}: a frame drawn out of order
DROP = {'koschei': {'death': (4,)}}
# kind -> {new anim: registry row} for anims the old registry did not have
NEW_ANIMS = {
    'koschei': {'teleport': {'fps': 8, 'loop': False, 'variants': ['rage']}},
}
# kind -> {missing anim: (source anim, frame indices or None = all)}
STAND_IN = {
    'morena': {'roar': ('scythe_w', None), 'mirror_w': ('spears_w', None), 'summon_w': ('spears_w', None),
               'summon': ('spears', None), 'intro': ('idle', None)},
    'koschei': {'roar': ('scythe_w', None), 'mirror_w': ('teleport', None), 'summon_w': ('spears_w', None),
                'summon': ('spears', None), 'intro': ('idle', None)},
    # blind Лихо: the code draws the bandage over the eye on top of these
    'likho': {'roar': ('woe_w', None), 'summon_w': ('woe_w', None), 'summon': ('woe', None), 'intro': ('idle', None),
              'blind_idle': ('idle', None), 'blind_charge': ('move', None), 'blind_smash': ('land', None),
              'blind_stun': ('hurt', None)},
    'kikimora': {'roar': ('wave_w', None), 'summon_w': ('wave_w', None), 'summon': ('wave', None),
                 'intro': ('surface', None)},
}
# kind -> anims not stood on the ground (centred on the idle body instead)
AIR = {'morena': {'dive'}, 'koschei': set(), 'likho': set(), 'kikimora': set()}
PAD = 6
# kind -> standing height (px, alpha > 30) of the idle the game showed before
# the redraw: the new idle is scaled to it, so the in-game size does not move.
# Fixed, not re-measured, so re-running the script does not drift.
IDLE_H = {'morena': 385.0, 'koschei': 388.0, 'likho': 446.5, 'kikimora': 320.0}


def grid(n):
    if n <= 4:
        return n, 1
    if n <= 8:
        return 4, 2
    if n <= 10:
        return 5, 2
    return 4, 3


def key(im):
    """RGBA float array of `im` with every magenta-ish pixel keyed out and the
    pink spill on the edges taken back."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    alpha = np.clip((120.0 - mag) / 60.0, 0.0, 1.0)
    spill = np.clip(mag - 30.0, 0, None) * (1.0 - alpha * 0.5)
    r = np.clip(r - spill * 0.7, 0, 255)
    b = np.clip(b - spill * 0.7, 0, 255)
    alpha = np.where(alpha < 0.08, 0.0, alpha)
    return np.dstack([r, g, b, alpha * 255.0])


def cells(path, n):
    """The n frames of a sheet as RGBA images cropped to their alpha, facing right.
    Prints a warning when a figure touches its cell's side or top."""
    im = Image.open(path)
    rgba = key(im)
    cols, rows = grid(n)
    H, W = rgba.shape[:2]
    cw, ch = W / cols, H / rows
    out = []
    for i in range(n):
        cx, cy = i % cols, i // cols
        x0, x1 = int(round(cx * cw)), int(round((cx + 1) * cw))
        y0, y1 = int(round(cy * ch)), int(round((cy + 1) * ch))
        c = rgba[y0:y1, x0:x1]
        al = c[..., 3] > 30
        ys, xs = np.where(al)
        if len(xs) == 0:
            print('  warning: %s frame %d is empty' % (os.path.basename(path), i))
            out.append(Image.new('RGBA', (1, 1)))
            continue
        if xs.min() <= 1 or xs.max() >= c.shape[1] - 2 or ys.min() <= 1:
            print('  warning: %s frame %d touches its cell edge' % (os.path.basename(path), i))
        crop = c[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        out.append(Image.fromarray(np.clip(crop, 0, 255).astype(np.uint8), 'RGBA').transpose(Image.FLIP_LEFT_RIGHT))
    return out


def blobs(path, n=0):
    """The figures of a sheet laid out freely (not on a grid), in reading order
    (rows top to bottom, then left to right), cropped and facing right. n > 0
    keeps the n largest. Small specks (sparks, smoke puffs apart from a figure)
    are left out."""
    from scipy import ndimage
    rgba = key(Image.open(path))
    al = rgba[..., 3] > 30
    lab, k = ndimage.label(ndimage.binary_dilation(al, iterations=8))
    sl = ndimage.find_objects(lab)
    sz = ndimage.sum(al, lab, range(1, k + 1))
    keep = [i for i in range(k) if sz[i] > 0.15 * sz.max()]
    if n:
        keep = sorted(keep, key=lambda i: -sz[i])[:n]
    boxes = [(sl[i][0].start, sl[i][0].stop, sl[i][1].start, sl[i][1].stop, i) for i in keep]
    boxes.sort(key=lambda b: (b[0] + b[1]) / 2.0)
    rows, cur = [], []
    for b in boxes:
        if cur and (b[0] + b[1]) / 2.0 > max(c[1] for c in cur):
            rows.append(cur)
            cur = []
        cur.append(b)
    if cur:
        rows.append(cur)
    out = []
    for r in rows:
        for y0, y1, x0, x1, i in sorted(r, key=lambda b: b[2]):
            c = rgba[y0:y1, x0:x1].copy()
            c[..., 3] *= (lab[y0:y1, x0:x1] == i + 1)
            m = c[..., 3] > 30
            ys, xs = np.where(m)
            c = c[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
            out.append(Image.fromarray(np.clip(c, 0, 255).astype(np.uint8), 'RGBA').transpose(Image.FLIP_LEFT_RIGHT))
    return out


def body_cx(im):
    """x of the alpha centre of mass of the bottom 60% of `im`."""
    a = np.asarray(im)[..., 3].astype(np.float32)
    a = a[int(a.shape[0] * 0.4):]
    cols = a.sum(0)
    return float((cols * np.arange(a.shape[1])).sum() / max(cols.sum(), 1.0))


def rage(im):
    a = np.asarray(im).astype(np.float32)
    a[..., 0] = np.minimum(255, a[..., 0] * 1.15 + 18)
    a[..., 1] *= 0.82
    a[..., 2] *= 0.82
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGBA')


def build(kind, preview=None):
    reg_p = os.path.join(OUT, REG[kind] + '.json')
    reg = json.load(open(reg_p))
    rows = reg['kinds'] if 'kinds' in reg else reg
    meta = rows[kind]
    target_h = IDLE_H[kind]
    src = os.path.join(SRC, kind)
    figs = {a: cells(os.path.join(src, a + '.png'), n) for a, n in FRAMES[kind].items()}
    for a, ks in ANIM_SCALE.get(kind, {}).items():
        figs[a] = [im.resize((max(1, round(im.width * ks)), max(1, round(im.height * ks))), Image.LANCZOS) for im in figs[a]]
    for a, idx in DROP.get(kind, {}).items():
        figs[a] = [im for i, im in enumerate(figs[a]) if i not in idx]
    for a, (s, idx) in STAND_IN.get(kind, {}).items():
        if a not in figs and a in meta['anims']:
            fs = figs[s]
            figs[a] = [fs[i] for i in idx] if idx else list(fs)
    for a, r in NEW_ANIMS.get(kind, {}).items():
        meta['anims'].setdefault(a, dict(r))
    new_h = float(np.median([im.height for im in figs['idle']]))
    k = target_h / new_h
    figs = {a: [im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS) for im in fs]
            for a, fs in figs.items()}
    idle_h = float(np.median([im.height for im in figs['idle']]))
    # cell: wide enough for every frame about its body centre, tall enough above the feet
    half = max(max(body_cx(im), im.width - body_cx(im)) for fs in figs.values() for im in fs)
    cw = max(int(meta['cell'][0]), int(math.ceil(half)) * 2 + PAD * 2)
    cw += cw % 2
    foot_gap = int(meta['cell'][1]) - float(meta['origin'][1])  # room under the feet kept
    top = max(im.height for fs in figs.values() for im in fs) + PAD
    oy = max(float(meta['origin'][1]), float(top))
    ch = int(math.ceil(oy + foot_gap))
    ox = cw / 2.0
    air = AIR.get(kind, set())
    kd = os.path.join(OUT, kind)
    for a, fs in figs.items():
        row = meta['anims'].setdefault(a, {'fps': 8, 'loop': False, 'variants': []})
        strip = Image.new('RGBA', (cw * len(fs), ch), (0, 0, 0, 0))
        for i, im in enumerate(fs):
            x = int(round(i * cw + ox - body_cx(im)))
            if a in air:
                y = int(round(oy - idle_h * 0.5 - im.height / 2.0))
            else:
                y = int(round(oy - im.height))
            strip.alpha_composite(im, (x, max(y, 0)))
        strip.save(os.path.join(kd, '%s_%s.png' % (kind, a)), optimize=True)
        for v in row.get('variants', []):
            if v == 'rage':
                rage(strip).save(os.path.join(kd, '%s_%s_rage.png' % (kind, a)), optimize=True)
        row['frames'] = len(fs)
        row['cols'] = len(fs)
        row['rows'] = 1
        if preview:
            os.makedirs(preview, exist_ok=True)
            strip.save(os.path.join(preview, '%s_%s.png' % (kind, a)))
    meta['cell'] = [cw, ch]
    meta['origin'] = [ox, round(oy, 1)]
    json.dump(reg, open(reg_p, 'w'), indent=1, ensure_ascii=False)
    open(reg_p, 'a').write('\n')
    print('%s: scale %.3f, cell %dx%d, origin (%.0f, %.1f): %s' % (kind, k, cw, ch, ox, oy,
          ', '.join('%s %d' % (a, len(fs)) for a, fs in figs.items())))


# BossSheets bosses (assets/art/sprites/bosses_giant/<boss>/sheets.json): the
# game sizes a form by its "h" over the idle cell height, so only the layout
# matters here. boss -> {form: (incoming folder, {anim: frames}, stand-ins)}
GIANT = {
    # Горыныч's heads: free layouts (frames 0 = cut by blobs()), profile left
    # with the neck leaving at the right; the game draws the neck itself.
    'gorynych': {'head%d' % h: ('gorynych_head%d' % h, {a: 0 for a in ('idle', 'bite_w', 'bite', 'breath_w', 'breath',
                                                                         'down', 'hurt')}, {}) for h in (1, 2, 3)},
    'yaga': {
        'yaga': ('yaga', {'idle': 6, 'move': 6, 'pestle_w': 8, 'pestle': 4, 'brew_w': 6, 'brew': 4,
                          'crows_w': 6, 'jump_in': 8, 'hurt': 3, 'death': 10}, {'intro': 'crows_w'}),
        'hut': ('yaga_hut', {'idle': 6, 'walk': 8, 'run': 8, 'stomp_w': 7, 'stomp': 6, 'kick_w': 6, 'kick': 4,
                             'kneel': 7, 'collapse': 8}, {}),
        'stupa': ('yaga_stupa', {'fly': 6, 'dive_w': 6, 'dive': 4, 'sweep': 6, 'land': 4, 'grounded': 8,
                                 'hurt': 3, 'death': 10}, {}),
    },
    'mb_vodyanoy': {
        'vodyanoy': ('vodyanoy', {'idle': 6, 'move': 6, 'attack1': 6, 'attack2': 7, 'attack3': 6, 'hurt': 3,
                                  'kneel': 6, 'death': 8}, {}),
    },
    'mb_viy': {
        'viy': ('viy', {'idle': 6, 'move': 6, 'attack1': 8, 'attack2': 7, 'attack3': 6, 'hurt': 3, 'kneel': 8,
                        'death': 10}, {}),
    },
}
# Sheets the cloud drew at another size than the form's idle (first frame measured against idle, 2026-11-30).
GIANT_SCALE = {
    'yaga': {'yaga': {'death': 1.5, 'brew': 1.2, 'jump_in': 1.2}, 'hut': {'collapse': 1.27},
             'stupa': {'death': 1.65, 'dive': 0.88, 'hurt': 0.85, 'land': 0.85}},
    'mb_viy': {'viy': {'death': 1.07}},
}
GIANT_OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'bosses_giant')


def build_giant(boss, preview=None):
    sys.path.insert(0, HERE)
    import boss_frames as bf  # noqa: E402  (FPS, ONCE: the same timing as the cut sheets)
    od = os.path.join(GIANT_OUT, boss)
    meta_p = os.path.join(od, 'sheets.json')
    meta = json.load(open(meta_p))
    for form, (folder, frames, stand) in GIANT[boss].items():
        row = meta['forms'][form]
        figs = {a: (cells(os.path.join(SRC, folder, a + '.png'), n) if n else blobs(os.path.join(SRC, folder, a + '.png')))
                for a, n in frames.items()}
        for a, k in GIANT_SCALE.get(boss, {}).get(form, {}).items():
            figs[a] = [im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
                       for im in figs[a]]
        for a, src_a in stand.items():
            figs.setdefault(a, list(figs[src_a]))
        if boss == 'gorynych':
            # the cloud drew the opening of the jaws with the fire in them on
            # breath_w: the blast loops its wide-open frames, the wind-up plays
            # the whole opening once and holds it
            ws = figs['breath_w']
            fire = [fire_px(im) for im in ws]
            figs['breath'] = [im for im, f in zip(ws, fire) if f >= 0.5 * max(fire)]
        foot = float(row.get('foot', 0.97))
        half = max(max(body_cx(im), im.width - body_cx(im)) for fs in figs.values() for im in fs)
        cw = int(math.ceil(half)) * 2 + PAD * 2
        chh = max(im.height for fs in figs.values() for im in fs) + PAD * 2
        idle = figs.get('idle') or figs.get('fly')
        base = int(round(chh * foot))
        for f in os.listdir(od):
            if f.startswith(form + '_') and f.endswith('.png') and f[len(form) + 1:-4] not in figs:
                print('  kept old %s' % f)
        row['anims'] = {}
        for a, fs in figs.items():
            sheet = Image.new('RGBA', (cw * len(fs), chh), (0, 0, 0, 0))
            # Горыныч's heads melt into their necks: the back of each head
            # (the cut, the nape spikes) fades out over BACK_FEATHER of its
            # width, and the neck the game lays under it shows through
            shown = [feather_back(im, BACK_FEATHER) for im in fs] if boss == 'gorynych' else fs
            for i, im in enumerate(shown):
                x = int(round(i * cw + cw / 2.0 - body_cx(im)))
                sheet.alpha_composite(im, (x, max(base - im.height, 0)))
            sheet.save(os.path.join(od, '%s_%s.png' % (form, a)), optimize=True)
            if preview:
                os.makedirs(preview, exist_ok=True)
                sheet.save(os.path.join(preview, '%s_%s.png' % (form, a)))
            row['anims'][a] = {'frames': len(fs), 'fps': bf.FPS.get(a, 8), 'loop': a not in bf.ONCE}
            if boss == 'gorynych':
                row['anims'][a]['stub'] = [stub(im, cw, base) for im in fs]
                row['anims'][a]['mouth'] = [mouth(im, cw, base) for im in fs]
                if a == 'breath_w':
                    row['anims'][a]['loop'] = False
        row['cell_h'] = max(im.height for im in idle)
        print('%s/%s: cell %dx%d, %s' % (boss, form, cw, chh, ', '.join('%s %d' % (a, len(fs)) for a, fs in figs.items())))
    if boss == 'gorynych':
        neck_tiles(od, meta)
    json.dump(meta, open(meta_p, 'w'), indent=1, ensure_ascii=False, sort_keys=True)


# Горыныч's neck: a horizontal tile per head, back on top, belly below, that the
# game lays bone by bone along the neck (GorynychBoss._draw_neck). The painted
# tiles from incoming/boss-redraw/gorynych/body/neck<h>.png when they are in,
# else the stub of the neck cut off the right edge of the head's idle frame.
# The painted spines body/crest<h>.png (seamless along X) ride its back:
# neck.crest = their height as a share of the neck's, crest_sink = how much of
# it sinks into the neck.
NECK = {'tuck': 0.9, 'collar': 0.0, 'bones': 16, 'thick': 0.55, 'flare': 0.9, 'flare_len': 0.2, 'taper': 2.0, 'wave': 26.0, 'wave_len': 1.15,
        'wave_speed': 0.55, 'breath': 0.05, 'breath_speed': 1.7, 'recoil': 70.0, 'crest': 0.42, 'crest_sink': 0.3}


# Share of a Горыныч head's width over which its back fades into the neck.
BACK_FEATHER = 0.2


def feather_back(im, k):
    """`im` (facing right, the neck cut on its left) with each row's back end
    fading in over `k` of the frame's width from that row's first pixel, so the
    nape and the cut dissolve into whatever lies under them."""
    a = np.asarray(im.convert('RGBA')).astype(np.float32)
    al = a[..., 3]
    r = max(8.0, im.width * k)
    xs = np.arange(im.width, dtype=np.float32)[None, :]
    on = al > 60
    first = np.where(on.any(1), on.argmax(1), im.width).astype(np.float32)[:, None]
    t = np.clip((xs - first) / r, 0.0, 1.0)
    a[..., 3] = al * (t * t * (3.0 - 2.0 * t))
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


def stub(im, cw, base):
    """[x, y, h] in cell px of the cut end of the neck on a head frame that faces
    right (the stub is its leftmost columns): its centre and its height."""
    a = np.asarray(im)[..., 3] > 60
    col = a[:, :10].any(1)
    ys = np.flatnonzero(col)
    if ys.size == 0:
        return [0, 0, 0]
    x0 = int(round(cw / 2.0 - body_cx(im)))
    y0 = max(base - im.height, 0)  # as build_giant places it
    return [x0 + 5, int(y0 + (ys[0] + ys[-1]) / 2), int(ys[-1] - ys[0])]


def _fire_mask(im):
    a = np.asarray(im.convert('RGBA')).astype(int)
    return (a[..., 3] > 100) & (a[..., 0] > 220) & (a[..., 1] > 110) & (a[..., 2] < 120)


def fire_px(im):
    """Fire-coloured pixels of a frame: how wide its jaws glow."""
    return int(_fire_mask(im).sum())


def mouth(im, cw, base):
    """[x, y] in cell px of the mouth of a head frame that faces right: the
    centre of the fire in its jaws, else a point behind and under the snout."""
    m = _fire_mask(im)
    x0 = int(round(cw / 2.0 - body_cx(im)))
    y0 = max(base - im.height, 0)
    if m.sum() > 150:
        ys, xs = np.nonzero(m)
        # the front of the glow: where the fire leaves the jaws
        k = xs >= np.percentile(xs, 70)
        return [int(x0 + xs[k].mean()), int(y0 + ys[k].mean())]
    al = np.asarray(im)[..., 3] > 60
    xs = np.flatnonzero(al.any(0))
    tip = xs[-1]
    rows = np.flatnonzero(al[:, max(tip - 4, 0):tip + 1].any(1))
    return [int(x0 + tip * 0.9), int(y0 + rows.mean() + im.height * 0.08)]


# The painted necks' belly plates take this share of their own height in the
# game tile (user 2026-11-30: the belly read too wide next to the head).
BELLY_K = 0.6


def belly_squash(im, k):
    """`im` (a neck tile, back on top) with its belly band, the pale run of rows at
    the bottom, squashed to `k` of its height."""
    a = np.asarray(im.convert('RGBA')).astype(int)
    med = np.median(a[..., :3], axis=1)
    tan = [bool(r > 140 and g > 110 and r - b > 40) for r, g, b in med]
    y = len(tan)
    while y > 0 and not tan[y - 1]:
        y -= 1
    end = y
    while y > 0 and tan[y - 1]:
        y -= 1
    if end - y < 8:
        return im
    top, belly, rest = im.crop((0, 0, im.width, y)), im.crop((0, y, im.width, end)), im.crop((0, end, im.width, im.height))
    bh = max(1, round(belly.height * k))
    out = Image.new('RGBA', (im.width, top.height + bh + rest.height), (0, 0, 0, 0))
    out.paste(top, (0, 0))
    out.paste(belly.resize((im.width, bh), Image.LANCZOS), (0, top.height))
    out.paste(rest, (0, top.height + bh))
    return out


def neck_tiles(od, meta):
    for h in (1, 2, 3):
        painted = os.path.join(SRC, 'gorynych', 'body', 'neck%d.png' % h)
        if os.path.exists(painted):
            im = belly_squash(blobs(painted, 1)[0].transpose(Image.FLIP_LEFT_RIGHT), BELLY_K)
        else:
            head = blobs(os.path.join(SRC, 'gorynych_head%d' % h, 'idle.png'))[0].transpose(Image.FLIP_LEFT_RIGHT)
            im = head.crop((head.width - 44, 0, head.width - 4, head.height))
            im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())
        im.save(os.path.join(od, 'neck%d.png' % h), optimize=True)
        meta['forms']['head%d' % h]['neck_tex'] = 'neck%d.png' % h
        print('gorynych/neck%d: %dx%d%s' % (h, im.width, im.height, ' (painted)' if os.path.exists(painted) else ' (from the head)'))
        crest = os.path.join(SRC, 'gorynych', 'body', 'crest%s.png' % ('' if h == 1 else h))
        if os.path.exists(crest):
            # the painted spines along the back of the neck: seamless along X, so
            # only the empty rows are cut (keyed whole, not split into blobs)
            c = Image.fromarray(key(Image.open(crest)).astype(np.uint8), 'RGBA').transpose(Image.FLIP_LEFT_RIGHT)
            bb = c.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox()
            c = c.crop((0, bb[1], c.width, bb[3]))
            c.save(os.path.join(od, 'crest%d.png' % h), optimize=True)
            meta['forms']['head%d' % h]['crest_tex'] = 'crest%d.png' % h
            print('gorynych/crest%d: %dx%d (painted)' % (h, c.width, c.height))
    meta['neck'] = dict(NECK, **meta.get('neck', {}))


def main():
    args = sys.argv[1:]
    preview = None
    if '--preview' in args:
        i = args.index('--preview')
        preview = args[i + 1]
        del args[i:i + 2]
    for kind in args or list(FRAMES) + list(GIANT):
        if kind in GIANT:
            build_giant(kind, preview)
        else:
            build(kind, preview)


if __name__ == '__main__':
    main()
