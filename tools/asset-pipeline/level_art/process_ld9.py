"""Cuts the LD-9 level art (wave 2, ORDER.md section B: B4-B7) out of the raw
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
- the figures are found as runs of opaque columns separated by empty gaps
  (states sit side by side), each trimmed to its opaque box;
- an optional crop (fractions of the figure box) takes a part of a figure: the
  grate is a 40 px column in the game, so a two-bar strip of the closed grate
  and of the raised teeth is used, without the stone frame;
- all states of one asset share one scale (the tallest/widest state fits the
  2x box) and one canvas, bottom-centre aligned, so the game swaps states
  without a jump;
- saved as assets/art/level/<loc>/<name>_<state>.webp (2x game size).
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
    {'loc': 'bridge', 'name': 'hero_shield', 'raw': 'bridge/broken_shield.png', 'box': (240, 240),
     'states': [(None, 0, None)]},
    {'loc': 'koschei', 'name': 'svetets', 'raw': 'koschei/svetets_Y.png', 'box': (80, 160),
     'states': [('unlit', 0, None), ('lit_1', 1, None), ('lit_2', 2, None), ('lit_3', 3, None)]},
    # Closed: the middle two bars of nine, full height (strip 1:4 = 40x160).
    # Raised: the same two bars, the top band and the teeth only.
    {'loc': 'koschei', 'name': 'portcullis', 'raw': 'koschei/portcullis_Q.png', 'box': (80, 320),
     'states': [('closed', 0, (0.338, 0.0, 0.567, 1.0)), ('raised', 1, (0.338, 0.0, 0.567, 0.36))],
     'canvas': 'own', 'align': 'top', 'fit': 'w'},
    {'loc': 'koschei', 'name': 'pendulum', 'raw': 'koschei/pendulum_M.png', 'box': (120, 200),
     'states': [('weight', 0, None)]},
    {'loc': 'koschei', 'name': 'pendulum', 'raw': 'koschei/pendulum_M.png', 'box': (40, 400),
     'states': [('link', 1, None)], 'fit': 'w'},
]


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


def figures(alpha):
    """Column ranges [x0, x1) of the figures of a sheet, left to right."""
    cols = (alpha > 0.1).any(0)
    runs, x, w = [], 0, len(cols)
    while x < w:
        if not cols[x]:
            x += 1
            continue
        x0 = x
        while x < w and cols[x]:
            x += 1
        runs.append([x0, x])
    merged = []
    for rn in runs:
        if merged and rn[0] - merged[-1][1] < GAP:
            merged[-1][1] = rn[1]
        else:
            merged.append(rn)
    return [m for m in merged if m[1] - m[0] >= MIN_W]


def trim(img):
    """The opaque box of an RGBA float image."""
    a = img[..., 3] > 0.03
    ys, xs = np.where(a)
    return img[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def figure(img, idx, crop):
    """Figure `idx` of a keyed sheet, trimmed, then cropped by fractions."""
    fs = figures(img[..., 3])
    x0, x1 = fs[idx]
    fig = trim(img[:, x0:x1])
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
    figs = [(st, figure(img, i, crop)) for st, i, crop in asset['states']]
    bw, bh = asset['box']
    mw = max(f.shape[1] for _, f in figs)
    mh = max(f.shape[0] for _, f in figs)
    scale = bw / mw if asset.get('fit') == 'w' else min(bw / mw, bh / mh)
    scaled = [(st, resize(f, scale)) for st, f in figs]
    cw = max(s.shape[1] for _, s in scaled)
    ch = max(s.shape[0] for _, s in scaled)
    lines = []
    for st, s in scaled:
        if asset.get('canvas') == 'own':
            canvas = s
        else:
            canvas = np.zeros((ch, cw, 4), np.float32)
            x = (cw - s.shape[1]) // 2
            y = 0 if asset.get('align') == 'top' else ch - s.shape[0]
            canvas[y:y + s.shape[0], x:x + s.shape[1]] = s
        name = asset['name'] + ('_' + st if st else '') + '.webp'
        path = os.path.join(OUT, asset['loc'], name)
        save(canvas, path)
        lines.append('%s/%s %dx%d (scale %.4f)' % (asset['loc'], name, canvas.shape[1], canvas.shape[0], scale))
    return lines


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
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
