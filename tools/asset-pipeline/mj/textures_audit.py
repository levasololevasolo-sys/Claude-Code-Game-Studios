"""Texture audit 2026-12-08 (thread «Убрать все заглушки текстур»): the code
stand-ins and off-biome tiles found by the room tour, redrawn in Midjourney.

Sources are Midjourney renders on a flat (or graded) background, saved from the
image view in assets/art/incoming/mj/textures/:

  scree_<loc>.png    heaps of the location's stones at a cliff foot
                     -> assets/art/props/scree/<loc>_<n>.webp, listed in
                        level_backdrop.json "scree_tex" (LevelArt._cliff_dress)
  rubble_b.png       five heaps of a cave-in -> assets/art/props/rubble_<n>.webp
  trophies.png       spring key, moss, sheaf, chain link, iron lid
                     -> assets/art/props/trophy_<icon>.webp (TrophyPickup)
  marks.png          skull lock, Мара's sickle, rune plank, sun seal
                     -> props/challenge_lock, challenge_sickle, seal_bridge, seal_mark
  koschei_*.png      the location's own plat, float and ground top strip
                     -> assets/art/backgrounds/koschei/{plat,float,top,edge_1,edge_2}.webp
  oak.png            Родовое древо -> assets/art/outpost/rodovoe_drevo.webp
  water.png          bog water -> assets/art/props/water_body.webp (LevelArt._water)

and the chain of the Кощей lair (assets/art/fx/bosses/koschei/chain.png) gives
the straight strip props/challenge_chain.webp. Deterministic:

    python3 tools/asset-pipeline/mj/textures_audit.py
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mj_key  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'mj', 'textures')
ART = os.path.join(REPO, 'assets', 'art')
LOCS = ['swamp', 'forest', 'frost', 'bridge', 'koschei']


def src(name):
    """The render `name`, without the image view's frame (the dark strip and
    rounded corners the zoom caught along the bottom)."""
    im = Image.open(os.path.join(SRC, name)).convert('RGB')
    a = np.asarray(im).astype(np.float32)
    h = a.shape[0]
    y1 = h
    while y1 > h // 2 and a[y1 - 1].mean() < 40.0:
        y1 -= 1
    return im.crop((6, 6, im.width - 6, y1 - 6))


def save(im, path, q=92):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, 'WEBP', quality=q, method=6)
    print('wrote', os.path.relpath(path, REPO), im.size)


def split_cols(rgba, n):
    """Cut a keyed strip of `n` heaps joined at the base into n pieces: the
    cuts go through the n-1 emptiest columns (least alpha) of the middle bands."""
    col = (rgba[..., 3] > 40).sum(axis=0).astype(np.float32)
    col = ndimage.uniform_filter1d(col, 9)
    xs = np.nonzero(col > 0)[0]
    x0, x1 = xs.min(), xs.max()
    w = x1 - x0
    cuts = []
    for k in range(1, n):
        c = x0 + w * k / n
        lo, hi = int(c - w / (2.6 * n)), int(c + w / (2.6 * n))
        cuts.append(lo + int(np.argmin(col[lo:hi])))
    edges = [x0] + cuts + [x1 + 1]
    out = []
    for a, b in zip(edges[:-1], edges[1:]):
        sub = rgba[:, a:b].copy()
        out.append(mj_key.trim(sub))
    return out


def demagenta(rgba, keep=0.2):
    """The magenta cast of the key colour taken out of the paint: pixels with a
    pink-to-purple hue (275..345 deg) keep `keep` of their saturation."""
    im = Image.fromarray(rgba[..., :3], 'RGB').convert('HSV')
    h, sat, v = [np.asarray(c).astype(np.float32) for c in im.split()]
    deg = h * 360.0 / 255.0
    pink = (deg > 275.0) & (deg < 345.0)
    sat = np.where(pink, sat * keep, sat)
    rgb = np.asarray(Image.merge('HSV', [Image.fromarray(c.astype(np.uint8)) for c in (h, sat, v)]).convert('RGB'))
    return np.dstack([rgb, rgba[..., 3]])


def key_vgrad(im, near=30.0, far=70.0):
    """Key of a background that shades from top to bottom while the object
    touches the sides: the key colour is the top row's median blended into the
    bottom row's median by height (mj_key.row_colour reads the object itself
    where it reaches the edge)."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    top = np.median(a[:4].reshape(-1, 3), axis=0)
    bot = np.median(a[-4:].reshape(-1, 3), axis=0)
    t = np.linspace(0.0, 1.0, a.shape[0])[:, None, None]
    bg = top * (1.0 - t) + bot * t
    d = np.sqrt(((a - bg) ** 2).sum(axis=2))
    lab, _ = ndimage.label(d < far)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    back = np.isin(lab, edge[edge > 0])
    # big enclosed background (sky between branches) too
    hl, _ = ndimage.label((d < far) & ~back)
    sizes = np.bincount(hl.ravel())
    big = np.nonzero(sizes > 0.0004 * hl.size)[0]
    back |= np.isin(hl, big[big > 0])
    alpha = np.where(back, np.clip((d - near) / (far - near), 0.0, 1.0), 1.0)
    return np.dstack([a, alpha * 255.0]).astype(np.uint8)


def keyed(name, **kw):
    return mj_key.key(src(name), **kw)


def heaps(name, n, split=False, **kw):
    rgba = keyed(name, **kw)
    ps = mj_key.pieces(rgba, min_area=0.002, join=4)
    if split or len(ps) < n:
        ps = split_cols(rgba, n)
    return ps[:n]


def scree():
    lb_path = os.path.join(REPO, 'assets', 'data', 'level_backdrop.json')
    lb = json.load(open(lb_path, encoding='utf-8'))
    for loc in LOCS:
        split = loc in ('swamp',)
        hs = heaps('scree_%s.png' % loc, 5 if loc != 'bridge' else 4, split=split, hue_shadow=None if loc == 'bridge' else 35.0)
        paths = []
        for i, h in enumerate(hs):
            im = mj_key.fit(h, 260, 160)
            p = os.path.join(ART, 'props', 'scree', '%s_%d.webp' % (loc, i))
            save(im, p)
            paths.append('res://' + os.path.relpath(p, REPO).replace(os.sep, '/'))
        lb['ruins' if loc == 'swamp' else loc]['scree_tex'] = paths
    # one line per block, after its "dress" key, so the file keeps its layout
    lines = [l for l in open(lb_path, encoding='utf-8').read().split('\n') if '"scree_tex":' not in l]
    out = []
    for l in lines:
        out.append(l)
        st = l.strip()
        if st.startswith('"dress": "'):
            loc = st.split('"')[3]
            ind = l[:len(l) - len(l.lstrip())]
            out.append(ind + '"scree_tex": ' + json.dumps(lb['ruins' if loc == 'swamp' else loc]['scree_tex']) + ',')
    with open(lb_path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out))


def rubble():
    for i, h in enumerate(heaps('rubble_b.png', 5, split=True)):
        save(mj_key.fit(demagenta(h), 240, 120), os.path.join(ART, 'props', 'rubble_%d.webp' % i))


def trophies():
    ps = mj_key.pieces(keyed('trophies.png', holes=0.0005), min_area=0.004, join=4)
    for icon, p in zip(['spring', 'moss', 'sheaf', 'link', 'lid'], ps):
        save(mj_key.fit(p, 160, 160), os.path.join(ART, 'props', 'trophy_%s.webp' % icon))


def marks():
    ps = mj_key.pieces(keyed('marks.png', holes=0.0005), min_area=0.004, join=4)
    lock, sickle, plank, seal = ps[:4]
    save(mj_key.fit(lock, 120, 120), os.path.join(ART, 'props', 'challenge_lock.webp'))
    save(mj_key.fit(sickle, 120, 120), os.path.join(ART, 'props', 'challenge_sickle.webp'))
    # the plank as a bridge board: its rune band between the iron straps
    h = plank.shape[0]
    board = plank[int(h * 0.28):int(h * 0.72)]
    save(mj_key.fit(board, 200, 60), os.path.join(ART, 'props', 'seal_bridge.webp'))
    save(mj_key.fit(seal, 128, 128), os.path.join(ART, 'props', 'seal_mark.webp'))


def chain():
    im = Image.open(os.path.join(ART, 'fx', 'bosses', 'koschei', 'chain.png')).convert('RGBA')
    save(im.crop((350, 128, 610, 200)), os.path.join(ART, 'props', 'challenge_chain.webp'))


def seamless_x(im, blend=48):
    """`im` made to repeat along x: its last `blend` px cross-fade into its first."""
    a = np.asarray(im).astype(np.float32)
    w = a.shape[1]
    head = a[:, :blend].copy()
    tail = a[:, w - blend:]
    k = np.linspace(0.0, 1.0, blend)[None, :, None]
    a[:, w - blend:] = tail * (1.0 - k) + head * k
    return Image.fromarray(np.clip(a[:, :w - blend], 0, 255).astype(np.uint8), 'RGBA')


def koschei():
    d = os.path.join(ART, 'backgrounds', 'koschei')
    plat = demagenta(mj_key.trim(keyed('koschei_plat.png', keep_largest=True)))
    save(Image.fromarray(plat, 'RGBA').resize((352, 101), Image.LANCZOS), os.path.join(d, 'plat.webp'))
    fl = demagenta(mj_key.trim(keyed('koschei_float.png', keep_largest=True)), 0.05)
    save(mj_key.fit(fl, 213 * 2, 132 * 2).resize((213, round(213 * fl.shape[0] / fl.shape[1])), Image.LANCZOS),
         os.path.join(d, 'float.webp'))
    # the ground strip: background above and below keyed out, made to repeat
    strip = keyed('koschei_top.png', hue_shadow=None)
    ys = np.nonzero((strip[..., 3] > 40).mean(axis=1) > 0.5)[0]
    surf = int(ys.min())  # first row the crust covers across
    full = Image.fromarray(strip, 'RGBA')
    # top.webp: 79 px tall at the old scale, the walking line at 23 px
    top_h = 160
    yt = max(0, surf - int(23 * top_h / 79))
    top = seamless_x(full.crop((0, yt, full.width, yt + top_h)))
    k = 79.0 / top_h
    save(top.resize((round(top.width * k), 79), Image.LANCZOS), os.path.join(d, 'top.webp'))
    # edge strips: 92 px tall, the walking line at 28 px (level_backdrop edge_surface)
    edge_h = 186
    ye = max(0, surf - int(28 * edge_h / 92))
    edge = seamless_x(full.crop((0, ye, full.width, ye + edge_h)))
    ke = 92.0 / edge_h
    e = edge.resize((round(edge.width * ke * 2), 92), Image.LANCZOS)
    save(e, os.path.join(d, 'edge_1.webp'))
    save(e.transpose(Image.FLIP_LEFT_RIGHT), os.path.join(d, 'edge_2.webp'))


def oak():
    rgba = demagenta(key_vgrad(src('oak.png')), 0.15)
    # the crown runs off the render's top and sides: feather those edges
    h, w = rgba.shape[:2]
    f = 28.0
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    k = np.clip(np.minimum(np.minimum(yy, xx), w - 1 - xx) / f, 0.0, 1.0)
    rgba = rgba.copy()
    rgba[..., 3] = (rgba[..., 3] * k).astype(np.uint8)
    save(mj_key.fit(mj_key.trim(rgba), 560, 700), os.path.join(ART, 'outpost', 'rodovoe_drevo.webp'))


def water():
    im = src('water.png').convert('RGBA')
    a = np.asarray(im).astype(np.float32)
    # from just above the foam line (brightest row band) down
    lum = a[..., :3].mean(axis=(1, 2))
    foam = int(np.argmax(lum[: len(lum) // 2]))
    body = im.crop((0, max(0, foam - 16), im.width, im.height))
    b = np.asarray(body).astype(np.float32)
    ramp = np.clip(np.arange(b.shape[0]) / 10.0, 0.0, 1.0)[:, None]
    b[..., 3] = 255.0 * ramp * 0.92
    save(seamless_x(Image.fromarray(b.astype(np.uint8), 'RGBA'), 60).resize((560, 120), Image.LANCZOS),
         os.path.join(ART, 'props', 'water_body.webp'))


if __name__ == '__main__':
    scree()
    rubble()
    trophies()
    marks()
    chain()
    koschei()
    oak()
    water()
