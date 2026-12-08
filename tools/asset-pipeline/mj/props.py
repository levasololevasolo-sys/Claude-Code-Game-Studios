"""Single props redrawn in Midjourney (owner 2026-12-08, location bugs report):

- curio_chudo_kost: the «Чудо-кость» curio read as worms sticking out of the
  floor; now the half-buried ribcage of a giant (spine, four ribs, embers inside).
  Source assets/art/incoming/mj/curio_chudo_kost.png ->
  assets/art/props/curio_chudo_kost.webp (feet at the bottom middle).
- bomb: the bomb subweapon was a painted clay pot, the same as the pots of the
  set dressing; now a black iron bomb in rope with a lit fuse.
  Source assets/art/incoming/mj/bomb.png ->
  assets/art/icons/weapons/sub_bomb.webp (the 128 px framed icon: the old
  frame kept, a fresh plate, the bomb inside). The floor art of the drop comes
  from the same source (tools/asset-pipeline/loot/loot_art.py MJ map).

    python3 tools/asset-pipeline/mj/props.py

Deterministic.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mj_key  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'mj')
PROPS = os.path.join(REPO, 'assets', 'art', 'props')
ICON = os.path.join(REPO, 'assets', 'art', 'icons', 'weapons', 'sub_bomb.webp')
FRAME = 17                       # icon frame width, px (128 px icon)
PLATE_IN = (40, 26, 78)          # plate colour at the centre of the icon
PLATE_OUT = (26, 16, 50)         # and at the frame


def keyed(name, **kw):
    return mj_key.trim(mj_key.key(Image.open(os.path.join(SRC, name + '.png')), **kw))


def curio():
    rgba = keyed('curio_chudo_kost', min_blob=120, holes=0.002)
    im = mj_key.fit(rgba, 420, 260)
    im.save(os.path.join(PROPS, 'curio_chudo_kost.webp'), 'WEBP', quality=92, method=6)
    print('curio_chudo_kost', im.size)


def plate(size):
    """Dark violet plate with a soft centre light."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2.0
    r = np.clip(np.hypot(xx - c, yy - c) / (size * 0.62), 0.0, 1.0)[..., None]
    col = np.array(PLATE_IN, np.float32) * (1 - r) + np.array(PLATE_OUT, np.float32) * r
    return Image.fromarray(np.dstack([col, np.full((size, size), 255.0)]).astype(np.uint8), 'RGBA')


def icon():
    old = Image.open(ICON).convert('RGBA')
    n = old.width
    out = old.copy()
    inner = n - 2 * FRAME
    out.paste(plate(inner), (FRAME, FRAME))
    bomb = mj_key.fit(keyed('bomb', min_blob=30), inner - 8, inner - 8)
    out.alpha_composite(bomb, (FRAME + (inner - bomb.width) // 2, FRAME + (inner - bomb.height) // 2))
    out.save(ICON, 'WEBP', quality=92, method=6)
    print('sub_bomb icon', out.size, 'bomb', bomb.size)


if __name__ == '__main__':
    curio()
    icon()
