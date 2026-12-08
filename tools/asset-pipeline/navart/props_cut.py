"""Painted level props from the PC (art order
/mnt/project-files/last-lumen/art-requests/props/ORDER.md) cut for the game.

Input: assets/art/incoming/props/<name>.png, one prop on flat #FF00FF.
Output: assets/art/props/<out>.webp (RGBA), cropped to the prop, ground line
at the bottom edge, scaled to OUT_H px tall (about 2.4x the drawn height, like
the chests). The code draws each at its own height (CurioProp sprite_h,
BerryBush ART_H, LoreProp SIGN_H, Peddler BOX_H, EncounterNest ART_W...).

Derived files (the PC sent one picture where the game needs two):
- berry_bush_picked: the same bush with the red berries turned into dark
  green buds (no ripe fruit left to pick);
- nest_back / nest_front: the back is the whole nest, the front the rim
  below its dark hollow, so the eggs the game draws between the two sit in
  the hollow (EncounterNest.EGG_Y is the printed egg_y).

    python3 tools/asset-pipeline/navart/props_cut.py [name ...]

Deterministic; re-run after a new picture arrives. Replaces the PIL stand-ins
of curios.py, curio_feather.py, berry_bush.py, nest.py, lore_sign.py and
peddler_box.py.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from chests import key_magenta  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'props')
OUT = os.path.join(REPO, 'assets', 'art', 'props')

# incoming name -> (output name, px tall in the saved file)
PROPS = {
    'curio_zhar_pero': ('curio_zhar_pero', 330),
    'curio_kamennaya_baba': ('curio_kamennaya_baba', 330),
    'curio_chudo_kost': ('curio_chudo_kost', 220),
    'curio_veschiy_cherep': ('curio_veschiy_cherep', 330),
    'berry_bush': ('berry_bush', 170),
    'lore_sign': ('lore_sign', 300),
    'peddler_box': ('peddler_box', 190),
    'nest': ('nest', 180),
    'shrine': ('shrine', 430),
    'chur_idol': ('chur_idol', 400),
    'rooster_vane': ('rooster_vane', 120),
}


def crop(rgba):
    a = rgba[..., 3]
    ys, xs = np.nonzero(a > 8)
    return rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def scaled(rgba, h):
    im = Image.fromarray(rgba, 'RGBA')
    w = max(1, round(im.width * h / im.height))
    return im.resize((w, h), Image.LANCZOS)


def berries_out(im):
    """The bush without ripe berries: the red-orange berry paint turns into dark
    green buds (same shapes and ink, leaf-shadow colours), so nothing is cut out."""
    a = np.asarray(im).astype(np.float32)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    berry = (r > 90) & (r > g * 1.4) & (r > b * 1.5) & (al > 0)
    berry = ndimage.binary_dilation(berry, iterations=1) & (r > g * 1.15) & (al > 0)
    lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255.0
    dark, light = np.array([38.0, 48.0, 34.0]), np.array([92.0, 112.0, 70.0])
    t = np.clip(lum * 1.1, 0.0, 1.0)[..., None]
    bud = dark + (light - dark) * t
    out = a.copy()
    out[..., :3] = np.where(berry[..., None], bud, a[..., :3])
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')


def nest_split(im):
    """(back, front, egg_y): the front is the rim below the dark hollow.

    The hollow is dark; the front keeps every row from the first lit row
    under it (the top edge of the front rim), so eggs drawn with their centre
    at egg_y (a fraction from the top) sit in the hollow, their lower part
    behind the front rim."""
    a = np.asarray(im).astype(np.float32)
    h, w = a.shape[:2]
    lum = a[..., :3].mean(axis=2)
    mid = slice(int(w * 0.35), int(w * 0.65))
    # the hollow is dark; the front rim's top edge is the first lit row under it
    cut = int(h * 0.42)
    for y in range(int(h * 0.2), int(h * 0.7)):
        al = a[y, mid, 3] > 200
        if al.mean() > 0.9 and lum[y, mid][al].mean() > 70.0:
            cut = y - 1
            break
    front = a.copy()
    ramp = np.clip((np.arange(h) - cut) / 3.0, 0.0, 1.0)[:, None]
    front[..., 3] *= ramp
    egg = (cut - 0.05 * h) / h
    return im, Image.fromarray(front.astype(np.uint8), 'RGBA'), egg


def main(names):
    index = {}
    for name in names or list(PROPS):
        src = os.path.join(SRC, name + '.png')
        if not os.path.exists(src):
            print('missing', src)
            continue
        out, h = PROPS[name]
        im = scaled(crop(key_magenta(Image.open(src))), h)
        if name == 'nest':
            back, front, ey = nest_split(im)
            back.save(os.path.join(OUT, 'nest_back.webp'), 'WEBP', quality=92, method=6)
            front.save(os.path.join(OUT, 'nest_front.webp'), 'WEBP', quality=92, method=6)
            index['nest'] = {'w': im.width, 'h': im.height, 'egg_y': round(ey, 3)}
        else:
            im.save(os.path.join(OUT, out + '.webp'), 'WEBP', quality=92, method=6)
            index[out] = {'w': im.width, 'h': im.height}
            if name == 'berry_bush':
                berries_out(im).save(os.path.join(OUT, 'berry_bush_picked.webp'), 'WEBP', quality=92, method=6)
        print(out, index.get(out, index.get('nest')))
    return index


if __name__ == '__main__':
    print(json.dumps(main(sys.argv[1:])))
