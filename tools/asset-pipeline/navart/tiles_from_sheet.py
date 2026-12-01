#!/usr/bin/env python3
"""Ground art of a location from its painted tile sheet (nav_tiles_<loc>.png,
magenta key, owner 2026-12-01: "the ground is the painted blocks with moss, not
a strip and a fill drawn by code").

    tiles_from_sheet.py <sheet.png> <out_dir> --edge X,Y,W,H [X,Y,W,H ...]
                        --plat X,Y,W,H --float X,Y,W,H [--body X,Y,W,H ...]

--body picks the pieces for the earth fill (default: the --edge ones).
Boxes are pieces of the sheet (tools/asset-pipeline/navart cut output names
carry them). Writes into out_dir:
  edge_1.webp, edge_2.webp  the blocks' moss / snow top + first stone rows,
                            seamless in x, bottom feathered into the earth fill
  earth_tile.webp           the blocks' stone body, seamless both ways
  plat.webp                 left cap | middle | right cap of the plank piece
  float.webp                the island piece below its top: a floating shape's
                            ragged underside
and prints the json values (edge_surface, plat cap / surface, float_top).
"""
import random
import sys

import numpy as np
from PIL import Image

OV = 48  # crossfade px between joined pieces


def key(sheet, box):
    """The piece at box (x, y, w, h) with the magenta keyed out, float RGBA."""
    x, y, w, h = box
    im = np.asarray(sheet.crop((x, y, x + w, y + h)).convert('RGB')).astype(np.float32)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    mag = np.minimum(r, b) - g
    a = np.clip(1 - (mag - 60) / 90, 0, 1)
    ex = np.clip(np.minimum(r, b) - g - 20, 0, None)
    im[..., 0] -= ex * (1 - a) * 0.9
    im[..., 2] -= ex * (1 - a) * 0.9
    return np.dstack([np.clip(im, 0, 255), a * 255])


def surface_row(p, cover=0.9):
    """First row where the piece is solid across (its walking line)."""
    a = p[..., 3] > 128
    for y in range(a.shape[0]):
        if a[y].mean() >= cover:
            return y
    return 0


def inner(p, m=14):
    """Drop the side ink outlines so pieces join without dark seams."""
    return p[:, m:p.shape[1] - m]


def join(parts):
    """Join pieces left to right with a linear crossfade of OV px, then wrap the
    right end onto the left so the strip repeats without a seam."""
    h = max(q.shape[0] for q in parts)
    parts = [np.pad(q, ((0, h - q.shape[0]), (0, 0), (0, 0))) for q in parts]
    out = parts[0]
    ramp = np.linspace(0, 1, OV)[None, :, None]
    for q in parts[1:]:
        mix = out[:, -OV:] * (1 - ramp) + q[:, :OV] * ramp
        out = np.concatenate([out[:, :-OV], mix, q[:, OV:]], axis=1)
    mix = out[:, -OV:] * (1 - ramp) + out[:, :OV] * ramp
    return np.concatenate([mix, out[:, OV:-OV]], axis=1)


def save(arr, path):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA').save(path, 'WEBP', quality=90)


def edge_strips(pieces, keep):
    """Two edge strips (different piece orders), common surface line."""
    surf = max(surface_row(p) for p in pieces)
    tops = []
    for p in pieces:
        s = surface_row(p)
        q = inner(p)[:, :, :]
        q = np.pad(q, ((surf - s, 0), (0, 0), (0, 0)))  # align the surface lines
        tops.append(q[:surf + keep])
    flips = [t[:, ::-1] for t in tops]
    a = join(tops + flips)
    b = join(tops[::-1] + flips[::-1]) if len(tops) > 1 else join(flips + tops)
    fade = 36
    for s in (a, b):
        s[-fade:, :, 3] *= np.linspace(1, 0, fade)[:, None]
    return a, b, surf


def earth(pieces, size=768, seed=7):
    """Seamless stone from the pieces' bodies: rows of body bands, each a
    crossfaded run of pieces at a random shift, stacked and wrapped."""
    bodies = []
    for p in pieces:
        s = surface_row(p)
        q = inner(p)
        top = s + int((q.shape[0] - s) * 0.45)  # below the moss drips
        bodies.append(q[top:q.shape[0] - 14])
    bh = min(b.shape[0] for b in bodies)
    bodies = [b[:bh] for b in bodies]
    rnd = random.Random(seed)
    row_src = join(bodies + [b[:, ::-1] for b in bodies])
    w = row_src.shape[1]
    vo = min(16, bh // 3)
    out = None
    while out is None or out.shape[0] < size:
        band = np.roll(row_src, rnd.randrange(w), axis=1)
        if out is None:
            out = band
        else:
            ramp = np.linspace(0, 1, vo)[:, None, None]
            mix = out[-vo:] * (1 - ramp) + band[:vo] * ramp
            out = np.concatenate([out[:-vo], mix, band[vo:]], axis=0)
    ramp = np.linspace(0, 1, vo)[:, None, None]
    mix = out[-vo:] * (1 - ramp) + out[:vo] * ramp
    out = np.concatenate([mix, out[vo:-vo]], axis=0)
    out[..., 3] = 255
    return out


def plat(p):
    """Plank piece as left cap | seamless middle | right cap."""
    s = surface_row(p, 0.6)
    w = p.shape[1]
    cap = max(24, w // 5)
    mid = p[:, cap:w - cap]
    ramp = np.linspace(0, 1, OV)[None, :, None]
    m = mid.copy()
    m[:, :OV] = mid[:, :OV] * ramp + mid[:, -OV:] * (1 - ramp)
    m = m[:, :-OV]
    return np.concatenate([p[:, :cap], m, m, p[:, w - cap:]], axis=1), cap, s


def main():
    a = sys.argv[1:]
    sheet = Image.open(a[0])
    out = a[1]
    boxes = {'--edge': [], '--plat': [], '--float': [], '--body': []}
    cur = None
    for t in a[2:]:
        if t in boxes:
            cur = t
        else:
            boxes[cur].append(tuple(int(v) for v in t.split(',')))
    edge_p = [key(sheet, b) for b in boxes['--edge']]
    keep = 64
    e1, e2, surf = edge_strips(edge_p, keep)
    save(e1, out + '/edge_1.webp')
    save(e2, out + '/edge_2.webp')
    save(earth([key(sheet, b) for b in boxes['--body']] or edge_p), out + '/earth_tile.webp')
    pl, cap, ps = plat(key(sheet, boxes['--plat'][0]))
    save(pl, out + '/plat.webp')
    fl = key(sheet, boxes['--float'][0])
    fs = surface_row(fl, 0.75)
    save(fl, out + '/float.webp')
    print({'edge_surface': surf, 'edge_size': e1.shape[1::-1], 'plat': [pl.shape[1], pl.shape[0]],
           'plat_cap': cap, 'plat_surface': ps, 'float_top': fs, 'float_size': fl.shape[1::-1]})


if __name__ == '__main__':
    main()
