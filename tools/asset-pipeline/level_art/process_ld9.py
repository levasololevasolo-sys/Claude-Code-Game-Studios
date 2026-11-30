"""Cuts the LD-9 level art (wave 2, ORDER.md section B: B1-B9, B11 oak icon) out of the raw
Seedream sheets and writes the per-state game textures.

    python3 tools/asset-pipeline/level_art/process_ld9.py
    python3 tools/asset-pipeline/level_art/process_ld9.py --preview DIR

Raw sheets (~3000 px, flat #FF00FF key, the states side by side) live in
assets/art/incoming/w5-seedream/level/<loc>/ (that folder has a .gdignore, so
Godot never imports the big raws). Per sheet:
- enclosed key holes the model painted a hotter pink (#F91BB7, #F830C8, #FE2899:
  grate holes, chain links, gaps in the shield's rubble) are pulled to the key first, then the magenta is keyed and
  the pink fringe despilled, key-blended smoke/glow unmixed (unmix()) with the same key as the «Навь» drop
  (tools/asset-pipeline/navart/prepare.py key()), and leftover pink specks on
  the edges (the svetets flame) painted over with prepare.demagenta();
- the figures are found as rows of opaque pixels split by empty rows, each row
  split by empty columns (states sit side by side, the critter sheet has a row
  per creature), each figure trimmed to its opaque box;
- an optional crop (fractions of the figure box) takes a part of a figure: the
  grate is a 40 px column in the game, so a two-bar strip of the closed grate
  and of the raised teeth is used, without the stone frame;
- all states of one asset share one scale (the tallest/widest state fits the
  2x box) and one canvas, bottom-centre aligned, so the game swaps states
  without a jump;
- saved as assets/art/level/<loc>/<name>_<state>.webp (2x game size);
- the oak gate's door icon (assets/art/icons/ui_icon_door_oak.webp, 256 px,
  the SVG door icons' patina glow disc) is built from the oak minimap icon.
Deterministic. Needs numpy, scipy, Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, os.path.join(HERE, '..', 'navart'))
import prepare  # noqa: E402  (key(), the shared magenta key + despill)

RAW = os.path.join(REPO, 'assets', 'art', 'incoming', 'w5-seedream', 'level')
OUT = os.path.join(REPO, 'assets', 'art', 'level')
QUALITY = 92
# Empty columns between two figures of a sheet, raw px.
GAP = 30
# A figure narrower than this (raw px) is dust.
MIN_W = 40

# Per asset: the raw sheet, the 2x box every state fits in (w, h) and the states
# in sheet order (left to right): (state, figure index, crop fractions of the
# figure box (x0, y0, x1, y1) or None). "fit": "box" keeps all states inside the
# box at one scale; "w" fits the widest state to the box width only.
ASSETS = [
    # B4 «Щит героя» (LD-1 hall landmark `U`), game 120x120.
    {'loc': 'bridge', 'name': 'hero_shield', 'raw': 'bridge/broken_shield.png', 'box': (240, 240),
     'states': [(None, 0, None)]},
    # B1 crumbling span `R`: one plank per 40 px cell (game 40x~17), without
    # the posts and the fire under it (the river is its own piece).
    {'loc': 'bridge', 'name': 'span', 'raw': 'bridge/collapse_span_R.png', 'box': (80, 80),
     'states': [('whole', 0, (0.0, 0.0, 1.0, 0.70)), ('crack', 1, (0.0, 0.0, 1.0, 0.70)),
                ('fall', 2, (0.0, 0.0, 1.0, 0.52))], 'fit': 'w', 'align': 'top'},
    # B2 Smorodina fire river `f`: 8 loop frames, game 640x60, tiled along the
    # river: every frame is scaled to exactly the box width so the seams meet.
    # The 8th strip carries a baked-in «AI generated» badge over the flames
    # (no clean repair: inpainting smears the outline), so the loop is 7 frames.
    {'loc': 'bridge', 'name': 'fire_river', 'raw': 'bridge/fire_river_f.png', 'box': (1280, 160),
     'states': [('%d' % (i + 1), i, None) for i in range(7)], 'fit': 'each_w', 'gap': 8},
    # B3 fire vent `j`: 2 telegraph + 4 pillar frames, game 40x160 (the code
    # keeps the stone base and stretches the flame to the column height).
    {'loc': 'bridge', 'name': 'vent', 'raw': 'bridge/fire_vent_j.png', 'box': (80, 320),
     'states': [('warn_1', 0, None), ('warn_2', 1, None), ('burn_1', 2, None), ('burn_2', 3, None),
                ('burn_3', 4, None), ('burn_4', 5, None)], 'fit': 'w'},
    # B5 svetets `Y`: unlit + 3 lit flicker frames, game 40x80.
    {'loc': 'koschei', 'name': 'svetets', 'raw': 'koschei/svetets_Y.png', 'box': (80, 160),
     'states': [('unlit', 0, None), ('lit_1', 1, None), ('lit_2', 2, None), ('lit_3', 3, None)]},
    # B6 grate `Q` (game 40 x 4 cells). Closed: the middle two bars of nine, full
    # height (strip 1:4). Raised: the same two bars, the top band and the teeth.
    {'loc': 'koschei', 'name': 'portcullis', 'raw': 'koschei/portcullis_Q.png', 'box': (80, 320),
     'states': [('closed', 0, (0.338, 0.0, 0.567, 1.0)), ('raised', 1, (0.338, 0.0, 0.567, 0.36))],
     'canvas': 'own', 'fit': 'w'},
    # B7 chain pendulum `M`: the weight (game ~60x100) and a chain tile (game 20 wide).
    {'loc': 'koschei', 'name': 'pendulum', 'raw': 'koschei/pendulum_M.png', 'box': (120, 200),
     'states': [('weight', 0, None)]},
    {'loc': 'koschei', 'name': 'pendulum', 'raw': 'koschei/pendulum_M.png', 'box': (40, 400),
     'states': [('link', 1, None)], 'fit': 'w'},
    # B8 oak with chains and the chest (Дубовая тропа, Кощей phase 2), game 320x400.
    {'loc': 'koschei', 'name': 'oak', 'raw': 'koschei/oak_chained.png', 'box': (640, 800),
     'states': [('closed', 0, None), ('open', 1, None)]},
    # B9 hare run 6 / duck flight 6 (game ~60x40, facing left), egg, needle.
    {'loc': 'koschei', 'name': 'hare', 'raw': 'koschei/critters_hare_duck_egg_needle.png', 'box': (120, 80),
     'states': [('run_%d' % (i + 1), i, None) for i in range(6)]},
    {'loc': 'koschei', 'name': 'duck', 'raw': 'koschei/critters_hare_duck_egg_needle.png', 'box': (120, 80),
     'states': [('fly_%d' % (i + 1), 6 + i, None) for i in range(6)], 'align': 'center'},
    {'loc': 'koschei', 'name': 'egg', 'raw': 'koschei/critters_hare_duck_egg_needle.png', 'box': (48, 60),
     'states': [(None, 12, None)]},
    {'loc': 'koschei', 'name': 'needle', 'raw': 'koschei/critters_hare_duck_egg_needle.png', 'box': (120, 24),
     'states': [(None, 13, None)]},
    # B11 oak minimap icon, game 16x16 (square canvas).
    {'loc': 'oak', 'name': 'icon_oak', 'raw': 'oak/icon_oak.png', 'box': (32, 32),
     'states': [(None, 0, None)], 'square': 32},
]

# The oak gate's door icon in the medallion style of the SVG door icons
# (tools/asset-pipeline/icons: 256 px, patina glow to the rim r=124).
DOOR_ICON = os.path.join(REPO, 'assets', 'art', 'icons', 'ui_icon_door_oak.webp')


def key_sheet(rgb):
    """RGBA float (0..1) of a raw sheet: hot-pink holes to the key, then keyed."""
    f = rgb.astype(np.int32)
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    hot = (r > 225) & (b > 130) & (g < 80) & (b - g > 80)
    rgb = rgb.copy()
    rgb[hot] = prepare.KEY.astype(np.uint8)
    img, _ = prepare.demagenta(unmix(prepare.key(rgb)))
    return img


def unmix(img):
    """Smoke, glow and flame fringes blended with the key (dark purples, pinks:
    R and B close and well above G) are split back into a part of the key and
    the art over it: the key's share t = (min(R, B) - G) / 255 goes to alpha and
    is taken out of the colour."""
    f = img[..., :3]
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    hi = np.maximum(np.maximum(r, b), 1e-4)
    m = np.minimum(r, b) - g
    tint = (m > 0.12) & (np.abs(r - b) < 0.35 * hi) & (img[..., 3] > 0)
    t = np.where(tint, np.clip(m / prepare.KEY.max() * 255.0 / 0.97, 0.0, 0.95), 0.0)
    out = img.copy()
    k = prepare.KEY / 255.0
    out[..., :3] = np.clip((f - t[..., None] * k) / (1.0 - t[..., None]), 0.0, 1.0)
    out[..., 3] = img[..., 3] * (1.0 - t)
    return out


def _runs(mask, gap, min_len):
    """[a, b) runs of True in a 1-D mask; runs closer than `gap` are one run."""
    runs, x, n = [], 0, len(mask)
    while x < n:
        if not mask[x]:
            x += 1
            continue
        x0 = x
        while x < n and mask[x]:
            x += 1
        if runs and x0 - runs[-1][1] < gap:
            runs[-1][1] = x
        else:
            runs.append([x0, x])
    return [r for r in runs if r[1] - r[0] >= min_len]


def figures(alpha, gap=GAP):
    """Boxes (y0, y1, x0, x1) of the figures of a sheet in reading order: rows
    of figures split by empty rows, then each row split by empty columns."""
    solid = alpha > 0.1
    out = []
    for y0, y1 in _runs(solid.any(1), gap, MIN_W // 2):
        for x0, x1 in _runs(solid[y0:y1].any(0), GAP, MIN_W):
            out.append((y0, y1, x0, x1))
    return out


def trim(img):
    """The opaque box of an RGBA float image."""
    a = img[..., 3] > 0.03
    ys, xs = np.where(a)
    return img[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def figure(img, idx, crop, gap=GAP):
    """Figure `idx` of a keyed sheet, trimmed, then cropped by fractions."""
    y0, y1, x0, x1 = figures(img[..., 3], gap)[idx]
    fig = trim(img[y0:y1, x0:x1])
    if crop:
        h, w = fig.shape[:2]
        fig = fig[int(crop[1] * h):int(round(crop[3] * h)), int(crop[0] * w):int(round(crop[2] * w))]
        fig = trim(fig)
    return fig


def resize(img, scale):
    """Premultiplied Lanczos resize of an RGBA float image (no dark/pink halo)."""
    h, w = img.shape[:2]
    nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    pm = img.copy()
    pm[..., :3] *= pm[..., 3:4]
    chans = []
    for i in range(4):
        ch = Image.fromarray(pm[..., i].astype(np.float32), 'F').resize((nw, nh), Image.LANCZOS)
        chans.append(np.asarray(ch))
    out = np.clip(np.dstack(chans), 0.0, 1.0)
    a = out[..., 3:4]
    out[..., :3] = np.where(a > 1e-4, np.clip(out[..., :3] / np.maximum(a, 1e-4), 0, 1), 0)
    return out


def resize_to(img, w):
    """resize() to exactly `w` px wide (a tiling strip)."""
    out = resize(img, w / img.shape[1])
    if out.shape[1] != w:
        h = out.shape[0]
        chans = [np.asarray(Image.fromarray(out[..., i].astype(np.float32), 'F').resize((w, h), Image.LANCZOS)) for i in range(4)]
        out = np.clip(np.dstack(chans), 0.0, 1.0)
    return out


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    im.save(path, 'WEBP', quality=QUALITY, method=6, exact=False)
    return im


def build(asset, cache):
    raw = asset['raw']
    if raw not in cache:
        cache[raw] = key_sheet(np.array(Image.open(os.path.join(RAW, raw)).convert('RGB')))
    img = cache[raw]
    figs = [(st, figure(img, i, crop, asset.get('gap', GAP))) for st, i, crop in asset['states']]
    bw, bh = asset['box']
    mw = max(f.shape[1] for _, f in figs)
    mh = max(f.shape[0] for _, f in figs)
    scale = bw / mw if asset.get('fit') == 'w' else min(bw / mw, bh / mh)
    if asset.get('fit') == 'each_w':
        scaled = [(st, resize_to(f, bw)) for st, f in figs]
    else:
        scaled = [(st, resize(f, scale)) for st, f in figs]
    cw = max(s.shape[1] for _, s in scaled)
    ch = max(s.shape[0] for _, s in scaled)
    lines = []
    for st, s in scaled:
        if asset.get('square'):
            q = asset['square']
            canvas = np.zeros((q, q, 4), np.float32)
            y, x = (q - s.shape[0]) // 2, (q - s.shape[1]) // 2
            canvas[y:y + s.shape[0], x:x + s.shape[1]] = s
        elif asset.get('canvas') == 'own':
            canvas = s
        else:
            canvas = np.zeros((ch, cw, 4), np.float32)
            x = (cw - s.shape[1]) // 2
            y = {'top': 0, 'center': (ch - s.shape[0]) // 2}.get(asset.get('align'), ch - s.shape[0])
            canvas[y:y + s.shape[0], x:x + s.shape[1]] = s
        name = asset['name'] + ('_' + st if st else '') + '.webp'
        path = os.path.join(OUT, asset['loc'], name)
        save(canvas, path)
        lines.append('%s/%s %dx%d (scale %.4f)' % (asset['loc'], name, canvas.shape[1], canvas.shape[0], scale))
    return lines


def door_icon(cache):
    """256 px oak door icon: the patina glow disc of the SVG door icons and the
    oak icon art fitted inside the rim."""
    raw = 'oak/icon_oak.png'
    if raw not in cache:
        cache[raw] = key_sheet(np.array(Image.open(os.path.join(RAW, raw)).convert('RGB')))
    tree = figure(cache[raw], 0, None)
    n = 256
    yy, xx = np.mgrid[0:n, 0:n]
    d = np.sqrt((xx - 127.5) ** 2 + (yy - 127.5) ** 2) / 124.0
    inner, outer = np.array([0xc8, 0xe8, 0xdc]) / 255.0, np.array([0x9f, 0xe0, 0xc8]) / 255.0
    k = np.clip((d - 0.62) / 0.38, 0.0, 1.0)
    a = np.where(d <= 0.62, 0.5, 0.5 * (1.0 - k)) * (d <= 1.0)
    icon = np.zeros((n, n, 4), np.float32)
    icon[..., :3] = inner * (1 - k[..., None]) + outer * k[..., None]
    icon[..., 3] = a
    t = resize(tree, 196.0 / max(tree.shape[:2]))
    y, x = (n - t.shape[0]) // 2, (n - t.shape[1]) // 2
    sub = icon[y:y + t.shape[0], x:x + t.shape[1]]
    ta = t[..., 3:4]
    out_a = ta + sub[..., 3:4] * (1 - ta)
    sub[..., :3] = (t[..., :3] * ta + sub[..., :3] * sub[..., 3:4] * (1 - ta)) / np.maximum(out_a, 1e-4)
    sub[..., 3:4] = out_a
    save(icon, DOOR_ICON)
    return 'icons/ui_icon_door_oak.webp 256x256'


def preview(dirname):
    """Contact sheet of every output over the two location skies, for a look."""
    os.makedirs(dirname, exist_ok=True)
    for loc, sky in (('bridge', (26, 14, 12)), ('koschei', (18, 12, 28))):
        d = os.path.join(OUT, loc)
        ims = [Image.open(os.path.join(d, f)) for f in sorted(os.listdir(d)) if f.endswith('.webp')]
        if not ims:
            continue
        w = sum(i.width for i in ims) + 20 * (len(ims) + 1)
        h = max(i.height for i in ims) + 40
        sheet = Image.new('RGBA', (w, h), sky + (255,))
        x = 20
        for i in ims:
            sheet.alpha_composite(i, (x, h - 20 - i.height))
            x += i.width + 20
        sheet.save(os.path.join(dirname, 'ld9_%s.png' % loc))


def main():
    cache = {}
    for a in ASSETS:
        for line in build(a, cache):
            print(line)
    print(door_icon(cache))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
