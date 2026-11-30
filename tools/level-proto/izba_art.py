#!/usr/bin/env python3
"""LR-9: cuts the izba art (assets/art/rooms/<loc>/izba_*.png, raw on a magenta
key) for the game. Per art file:
  * keys the magenta out (navart/prepare.py key + demagenta);
  * trims to the opaque box; the swamp facade loses its stilts (the house in a
    template stands on the yard floor, the stilts would sink into it);
  * scales to at most MAX_W px wide and saves <name>_cut.webp beside it;
  * finds the lit windows (warm orange blobs) and stores their centres and
    sizes as fractions of the cut image in assets/data/izba_art.json, so
    IzbaHouse can put a warm glow on each window.

Usage: python3 tools/level-proto/izba_art.py [repo_root]   (deterministic)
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


def main(repo):
    rooms = os.path.join(repo, 'assets', 'art', 'rooms')
    path = os.path.join(repo, 'assets', 'data', 'izba_art.json')
    # hand-set keys (look, _note) survive a re-run; only the art entries are rewritten
    meta = json.load(open(path, encoding='utf-8')) if os.path.exists(path) else {}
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
    meta["_note"] = ("LR-9 izba art, made by tools/level-proto/izba_art.py: tex, cut size px, "
                     "windows [cx, cy, w, h] as fractions of the cut image (warm glow spots), door the drawn door x as a fraction of the width. "
                     "<loc>/cutaway: the same house in a cutaway (front wall off), on the facade's spot. look: hand-set, read by IzbaHouse (see its doc).")
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write('\n')


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else '.')
