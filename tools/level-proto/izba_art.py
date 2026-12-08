#!/usr/bin/env python3
"""LR-9: cuts the izba art (assets/art/rooms/<loc>/izba_*.png, raw on a magenta
key) for the game. Per art file:
  * keys the magenta out (navart/prepare.py key + demagenta);
  * trims to the opaque box; the swamp facade loses its stilts (the house in a
    template stands on the yard floor, the stilts would sink into it);
  * scales to at most MAX_W px wide and saves <name>_cut.webp beside it;
  * finds the lit windows (warm orange blobs) and stores their centres and
    sizes as fractions of the cut image in assets/data/izba_art.json, so
    IzbaHouse can put a warm glow on each window;
  * traces the roof's top line on a facade (`roof`, [[x, y]] fractions of
    the cut image, left eave to right eave): IzbaHouse lays the walkable roof
    on it (owner 2026-12-08: the hero ran on a flat line over the slopes).

Usage: python3 tools/level-proto/izba_art.py [repo_root]   (deterministic)
       python3 tools/level-proto/izba_art.py --roofs [repo_root]
           only the roof lines, from the cut facades already on disk
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'asset-pipeline', 'navart'))
from prepare import demagenta, key  # noqa: E402

MAX_W = 900
# name -> (source, bottom crop as a fraction of the trimmed height kept)
ARTS = {
    "swamp/facade": ("swamp/izba_facade.png", 0.70),
    "swamp/interior": ("swamp/izba_interior.png", 1.0),
    "forest/facade": ("forest/izba_facade.png", 1.0),
    "morena/facade": ("morena/izba_facade.png", 1.0),
    # LR-24: the crossroads idols, a different one at each fork of a level
    "idol/veles": ("swamp/idol_veles.png", 1.0),
    "idol/kikimora": ("swamp/idol_kikimora_spindle.png", 1.0),
    "idol/birch": ("swamp/shrine_birch.png", 1.0),
}
MAX_H = 640
# Boxes (x0, y0, x1, y1, fractions of the cut) of a cutaway taken back from its
# facade where the painter added what the facade lacks: Morena's cutaway grew a
# chimney the facade has not, so the roof there is the facade's own.
FACADE_PATCH = {"morena": [(0.58, 0.0, 0.69, 0.21)]}
# Where the door is drawn on a facade, as a fraction of the cut width (set by
# eye): IzbaHouse puts the "E — войти" spot there.
DOOR = {"swamp/facade": 0.5, "forest/facade": 0.495, "morena/facade": 0.40}
# How the roof line of a facade is read: "gable" fits one straight board line
# each side of the ridge (branches, tufts and ridge horns stand over it);
# "trace" follows the top of the art (Morena's snow roof with its dormer).
ROOF = {"swamp/facade": "gable", "forest/facade": "gable", "morena/facade": "trace"}
# More ledges a hero climbs a facade by, besides its window sills and frames
# (IzbaHouse.climb_rects): [[x, y], ...] lines in fractions of the cut, set by
# eye. Morena's windows sit under the high snow roof; its porch roof is the step.
LEDGES = {"morena/facade": [[[0.28, 0.50], [0.355, 0.405], [0.47, 0.50]]]}
# Art whose windows are drawn dark (frozen glass): glow spots set by eye on the cut image.
MANUAL_WINDOWS = {
    "morena/facade": [[0.233, 0.67, 0.07, 0.16], [0.79, 0.67, 0.07, 0.16]],
}


def windows(rgba):
    """Warm lit window blobs: [[cx, cy, w, h]] as fractions of the image."""
    f = rgba[..., :3] * 255.0
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    warm = (rgba[..., 3] > 0.5) & (r > 200) & (g > 90) & (g < 200) & (b < 90)
    warm = ndimage.binary_dilation(warm, iterations=8)
    lab, n = ndimage.label(warm)
    H, W = warm.shape
    out = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        area = int((lab[sl] == i + 1).sum())
        ys, xs = sl
        if area < W * H * 0.003 or (xs.stop - xs.start) < W * 0.04 or (ys.stop - ys.start) < H * 0.06:
            continue
        out.append([round((xs.start + xs.stop) / 2 / W, 4), round((ys.start + ys.stop) / 2 / H, 4),
                    round((xs.stop - xs.start) / W, 4), round((ys.stop - ys.start) / H, 4)])
    out.sort()
    return out


def _top(rgba):
    """Per column y of the art's top (alpha > 0.5), H where a column is empty."""
    al = rgba[..., 3] > 0.5
    H = al.shape[0]
    top = np.argmax(al, axis=0).astype(np.float64)
    top[~al.any(axis=0)] = H
    return top, al


def gable(rgba, mid=(0.4, 0.6), edge=0.05):
    """[[x, y]] fractions: left eave, ridge, right eave. One line is fitted to
    each slope's top between the eave (`edge` in) and the ridge zone (`mid`),
    dropping what stands over it (tufts, branches) until it settles."""
    top, al = _top(rgba)
    H, W = al.shape
    cols = np.nonzero(al.any(axis=0))[0]
    x0, x1 = int(cols[0]), int(cols[-1])

    def fit(xs):
        xs = np.asarray(list(xs), dtype=np.float64)
        ys = top[xs.astype(int)]
        keep = np.ones(len(xs), bool)
        for _ in range(6):
            k, b = np.polyfit(xs[keep], ys[keep], 1)
            keep = ys - (k * xs + b) > -0.01 * H
        return k, b

    lk, lb = fit(range(int(x0 + edge * W), int(mid[0] * W)))
    rk, rb = fit(range(int(mid[1] * W), int(x1 - edge * W)))
    px = (rb - lb) / (lk - rk)
    pts = [(x0, lk * x0 + lb), (px, lk * px + lb), (x1, rk * x1 + rb)]
    return [[round(float(x) / W, 4), round(float(y) / H, 4)] for x, y in pts]


def trace(rgba, horn=0.07, tol=0.03, steep=2.5):
    """[[x, y]] fractions along the art's top: thin spikes (icicle tips, a
    chimney cap) dropped by a grey opening of the height profile, simplified
    (Douglas-Peucker, `tol` of the height), the walls' drop at each end cut."""
    top, al = _top(rgba)
    H, W = al.shape
    cols = np.nonzero(al.any(axis=0))[0]
    hgt = ndimage.grey_opening(H - top, size=max(3, int(W * horn)))
    top = H - hgt
    pts = [(float(x), float(top[x])) for x in range(int(cols[0]), int(cols[-1]) + 1)]

    def dp(p):
        if len(p) < 3:
            return p
        (ax, ay), (bx, by) = p[0], p[-1]
        n = max(np.hypot(by - ay, bx - ax), 1e-6)
        d = [abs((by - ay) * x - (bx - ax) * y + bx * ay - by * ax) / n for x, y in p]
        i = int(np.argmax(d))
        if d[i] > tol * H:
            return dp(p[:i + 1])[:-1] + dp(p[i:])
        return [p[0], p[-1]]

    s = dp(pts)
    while len(s) > 2 and abs(s[1][1] - s[0][1]) > steep * abs(s[1][0] - s[0][0]):
        s = s[1:]
    while len(s) > 2 and abs(s[-1][1] - s[-2][1]) > steep * abs(s[-1][0] - s[-2][0]):
        s = s[:-1]
    return [[round(x / W, 4), round(y / H, 4)] for x, y in s]


def roof_line(name, rgba):
    """The roof line of facade `name` from its cut art (float RGBA 0..1)."""
    return gable(rgba) if ROOF.get(name) == "gable" else trace(rgba)


def roofs(repo, meta):
    """Sets meta[<facade>]["roof"] from the cut facades on disk."""
    for name in ROOF:
        if name not in meta:
            continue
        p = os.path.join(repo, meta[name]["tex"].replace("res://", ""))
        rgba = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) / 255.0
        meta[name]["roof"] = roof_line(name, rgba)
        if name in LEDGES:
            meta[name]["ledges"] = LEDGES[name]
        else:
            meta[name].pop("ledges", None)
        print(name, 'roof', meta[name]["roof"])


def cut(src, keep, box=None, canvas=None):
    """Keyed, trimmed and scaled art of `src`, and the trim box used.
    `box` (y0, y1, x0, x1) trims to another image's box (a cutaway takes its
    facade's, so the two lie on the same spot); `canvas` (w, h) first scales
    the source to that canvas."""
    src_im = Image.open(src).convert('RGB')
    if canvas is not None and src_im.size != canvas:
        src_im = src_im.resize(canvas, Image.LANCZOS)
    img = key(np.asarray(src_im))
    img, _n = demagenta(img)
    if box is None:
        ys, xs = np.nonzero(img[..., 3] > 0.1)
        box = (ys.min(), ys.max() + 1, xs.min(), xs.max() + 1)
    img = img[box[0]:box[1], box[2]:box[3]]
    if keep < 1.0:
        img = img[:int(img.shape[0] * keep)]
    im = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    if im.width > MAX_W:
        im = im.resize((MAX_W, round(im.height * MAX_W / im.width)), Image.LANCZOS)
    if im.height > MAX_H:
        im = im.resize((round(im.width * MAX_H / im.height), MAX_H), Image.LANCZOS)
    return im, box


def main(repo, only_roofs=False):
    rooms = os.path.join(repo, 'assets', 'art', 'rooms')
    path = os.path.join(repo, 'assets', 'data', 'izba_art.json')
    # hand-set keys (look, _note) survive a re-run; only the art entries are rewritten
    meta = json.load(open(path, encoding='utf-8')) if os.path.exists(path) else {}
    if only_roofs:
        roofs(repo, meta)
        _save(path, meta)
        return
    boxes = {}
    for name, (src, keep) in ARTS.items():
        im, boxes[name] = cut(os.path.join(rooms, src), keep)
        out = os.path.join(rooms, src.replace('.png', '_cut.webp'))
        if name.startswith("idol/"):
            rel = 'res://assets/art/rooms/' + src.replace('.png', '_cut.webp')
            im.save(out, 'WEBP', quality=92, method=6)
            meta[name] = {"tex": rel, "w": im.width, "h": im.height}
            print(name, im.size)
            continue
        im.save(out, 'WEBP', quality=92, method=6)
        rel = 'res://assets/art/rooms/' + src.replace('.png', '_cut.webp')
        meta[name] = {"tex": rel, "w": im.width, "h": im.height,
                      "door": DOOR.get(name, 0.5),
                      "windows": MANUAL_WINDOWS.get(name) or windows(np.asarray(im).astype(np.float32) / 255.0)}
        print(name, im.size, len(meta[name]["windows"]), 'windows')
    # Cutaways (izba-interiors-ORDER.md): the same house with its front wall
    # off, cut with its facade's box so it lies exactly on the facade's spot.
    for loc in ("swamp", "forest", "morena"):
        src = os.path.join(rooms, loc, "izba_cutaway.png")
        fac = loc + "/facade"
        if not os.path.exists(src) or fac not in boxes:
            continue
        canvas = Image.open(os.path.join(rooms, ARTS[fac][0])).size
        im, _b = cut(src, ARTS[fac][1], boxes[fac], canvas)
        if loc in FACADE_PATCH:
            face = Image.open(os.path.join(rooms, ARTS[fac][0].replace('.png', '_cut.webp'))).convert('RGBA')
            im = im.convert('RGBA')
            for (x0, y0, x1, y1) in FACADE_PATCH[loc]:
                b = (int(x0 * im.width), int(y0 * im.height), int(x1 * im.width), int(y1 * im.height))
                im.paste(face.crop(b), b[:2])
        out = os.path.join(rooms, loc, "izba_cutaway_cut.webp")
        im.save(out, 'WEBP', quality=92, method=6)
        meta[loc + "/cutaway"] = {"tex": "res://assets/art/rooms/%s/izba_cutaway_cut.webp" % loc, "w": im.width, "h": im.height}
        print(loc + "/cutaway", im.size)
    roofs(repo, meta)
    meta["_note"] = ("LR-9 izba art, made by tools/level-proto/izba_art.py: tex, cut size px, "
                     "windows [cx, cy, w, h] as fractions of the cut image (warm glow spots), door the drawn door x as a fraction of the width, "
                     "roof the roof's top line [[x, y]] (fractions, left eave to right eave) the hero walks on, "
                     "ledges more lines [[x, y], ...] he climbs the facade by (a porch roof). "
                     "<loc>/cutaway: the same house in a cutaway (front wall off), on the facade's spot. look: hand-set, read by IzbaHouse (see its doc).")
    _save(path, meta)


def _save(path, meta):
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write('\n')


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if a != '--roofs']
    main(args[0] if args else '.', only_roofs='--roofs' in sys.argv[1:])
