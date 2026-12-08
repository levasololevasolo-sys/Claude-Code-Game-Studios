"""Chest frames for the game (design/gdd/loot-and-chests.md §3.2, art order
/mnt/project-files/last-lumen/art-requests/chests/ORDER.md).

Input: assets/art/incoming/chests/<land>_<grade>.png, a strip of 5 equal cells
on flat #FF00FF:
1. closed;
2. lid lifted ~10° (the rattle);
3. lid at ~45°, light inside;
4. lid thrown back;
5. open and empty.

Output: assets/art/props/chest/<land>_<grade>_<1..5>.webp (RGBA). Every frame
is cut to the same box (the union of the 5 cells' alpha, so the ground line
and the box stay put) and scaled so the closed chest is CLOSED_H px tall.
assets/art/props/chest/index.json then holds per key {w, h, closed_h, closed_w}
(px of the saved frames) and base, the sink that sets the chest's right
edge on the floor (base_gap); Chest scales them by chest_art_h / closed_h.

    python3 tools/asset-pipeline/navart/chests.py [key ...]
    python3 tools/asset-pipeline/navart/chests.py --base   # only re-measure 'base'

Deterministic; re-run after a new strip arrives.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'chests')
OUT = os.path.join(REPO, 'assets', 'art', 'props', 'chest')
CELLS = 5
CLOSED_H = 150  # px of the closed chest in the saved frames (about 2.4x the 62 px drawn)


def key_magenta(im):
    """RGBA uint8 array with the flat magenta keyed out (soft edge, spill pulled)."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    alpha = np.clip((120.0 - mag) / 50.0, 0.0, 1.0)
    # magenta spill on the rim: pull red and blue down to green where magenta leads
    # (only near the background, so purple paint inside the chest stays)
    rim = ndimage.binary_dilation(alpha < 0.99, iterations=2)
    spill = np.where(rim, np.clip(mag, 0, None), 0.0)
    r = np.clip(r - spill * 0.85, 0, 255)
    b = np.clip(b - spill * 0.85, 0, 255)
    # the 1 px antialiased rim still carries the key colour: shave it
    alpha = np.minimum(alpha, ndimage.grey_erosion(alpha, size=(3, 3)))
    # keep only the chest: the largest blob (and what touches it), no specks
    lab, n = ndimage.label(alpha > 0.5)
    if n > 1:
        sizes = ndimage.sum(np.ones_like(lab), lab, index=range(1, n + 1))
        big = int(np.argmax(sizes)) + 1
        keep = ndimage.binary_dilation(lab == big, iterations=3)
        alpha = np.where(keep, alpha, 0.0)
    return np.dstack([r, g, b, alpha * 255.0]).astype(np.uint8)


def bbox(alpha):
    ys, xs = np.nonzero(alpha > 20)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def base_gap(alpha, f=0.9):
    """Rows from the frame box's bottom up to the chest's bottom at fraction
    `f` of its width (median of 5 columns). The art is in 3/4 view: the front
    corner is the lowest point and the bottom climbs to the sides, so the game
    sinks the chest by this much and its right edge meets the floor (owner bug
    2026-12-08: a cave chest touched the ground with one corner)."""
    op = alpha > 127
    cols = np.nonzero(op.any(axis=0))[0]
    x = int(round(cols[0] + (cols[-1] - cols[0]) * f))
    bots = []
    for c in range(x - 2, x + 3):
        c = min(max(c, 0), op.shape[1] - 1)
        ys = np.nonzero(op[:, c])[0]
        bots.append(ys.max() + 1 if len(ys) else 0)
    return int(op.shape[0] - sorted(bots)[2])


def add_base(index):
    """Write 'base' (base_gap of the saved closed frame) into every key."""
    for k, info in index.items():
        p = os.path.join(OUT, '%s_1.webp' % k)
        if k.startswith('_') or not os.path.exists(p):
            continue
        info['base'] = base_gap(np.array(Image.open(p).convert('RGBA'))[..., 3])


def cut(path):
    im = Image.open(path)
    cw = im.width // CELLS
    cells = [key_magenta(im.crop((i * cw, 0, (i + 1) * cw, im.height))) for i in range(CELLS)]
    boxes = [bbox(c[..., 3]) for c in cells]
    x0 = min(b[0] for b in boxes)
    y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes)
    y1 = max(b[3] for b in boxes)
    cb = boxes[0]
    s = CLOSED_H / float(cb[3] - cb[1])
    w = max(1, round((x1 - x0) * s))
    h = max(1, round((y1 - y0) * s))
    frames = [Image.fromarray(c[y0:y1, x0:x1]).resize((w, h), Image.LANCZOS) for c in cells]
    info = {'w': w, 'h': h, 'closed_h': CLOSED_H, 'closed_w': round((cb[2] - cb[0]) * s),
            'ground': round((y1 - cb[3]) * s)}
    return frames, info


def main(keys):
    os.makedirs(OUT, exist_ok=True)
    idx_path = os.path.join(OUT, 'index.json')
    index = json.load(open(idx_path)) if os.path.exists(idx_path) else {}
    if keys == ['--base']:
        keys = []
    elif not keys:
        keys = sorted(f[:-4] for f in os.listdir(SRC) if f.endswith('.png'))
    for k in keys:
        frames, info = cut(os.path.join(SRC, k + '.png'))
        for i, fr in enumerate(frames):
            fr.save(os.path.join(OUT, '%s_%d.webp' % (k, i + 1)), 'WEBP', quality=92, method=6)
        index[k] = info
        print(k, info)
    add_base(index)
    with open(idx_path, 'w') as f:
        json.dump(dict(sorted(index.items())), f, indent=2)
        f.write('\n')


if __name__ == '__main__':
    main(sys.argv[1:])
