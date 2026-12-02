"""The painted 8-frame campfire flame from the PC (art order
/mnt/project-files/last-lumen/art-requests/props/ORDER.md) cut for CampFire.

Input: assets/art/incoming/props/campfire_flame_<1..8>.png, 1024x1024 on flat
#FF00FF, the flame's base on y=900 in every frame, no logs.
Output: assets/art/props/campfire_flame_<1..8>.webp (RGBA), every frame cut
to the same box (the union of the 8 frames' alpha, so the base line and the
centre stay put), OUT_W px wide. CampFire plays them in a loop behind its
logs (campfire_base.webp), which hide the flat base line.

    python3 tools/asset-pipeline/navart/campfire_flames.py

Deterministic; re-run after a new set arrives.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from chests import key_magenta  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'props')
OUT = os.path.join(REPO, 'assets', 'art', 'props')
FRAMES = 8
OUT_W = 180  # px wide (about 3x the ~60 px the flame is drawn at)


def main():
    keyed = [key_magenta(Image.open(os.path.join(SRC, 'campfire_flame_%d.png' % i))) for i in range(1, FRAMES + 1)]
    alpha = np.max(np.stack([k[..., 3] for k in keyed]), axis=0)
    ys, xs = np.nonzero(alpha > 8)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    w, h = box[2] - box[0], box[3] - box[1]
    oh = round(h * OUT_W / w)
    for i, k in enumerate(keyed, 1):
        im = Image.fromarray(k, 'RGBA').crop(box).resize((OUT_W, oh), Image.LANCZOS)
        im.save(os.path.join(OUT, 'campfire_flame_%d.webp' % i), 'WEBP', quality=92, method=6)
    print('box', box, '->', (OUT_W, oh))


if __name__ == '__main__':
    main()
