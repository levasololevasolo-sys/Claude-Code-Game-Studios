"""Two-module cave layers from local generation (art order: cave scene over
two module heights, LR-35; assets/art/incoming/w5-local/caves/<loc>/): the
bottom 941 px are the original layer, the upper module is new. The new part is
not seamless in x, so its edge zones are crossfaded with the layer rolled by
half its width (seamless wrap), fading into the untouched original below.
Writes assets/art/backgrounds/<loc>/cave_far.webp / cave_mid.webp; far stays
opaque. Only locations whose far AND mid both came in are written (both layers
fit the same number of module rows).

    python3 tools/asset-pipeline/navart/cave_two_module.py
Needs numpy, Pillow. Deterministic.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from layout import OUT, REPO, save  # noqa: E402

SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'w5-local', 'caves')
ORIG_H = 941
EDGE = 260
FADE = 60


def seamless_top(a):
    h, w, _ = a.shape
    top = h - ORIG_H
    x = np.arange(w, dtype=np.float32)
    d = np.minimum(x, w - 1 - x) / EDGE
    wx = np.clip(d, 0.0, 1.0)
    wx = wx * wx * (3 - 2 * wx)
    y = np.arange(h, dtype=np.float32)
    wy = np.clip((top - y) / FADE, 0.0, 1.0)  # 1 in the new part, 0 in the original
    k = (1.0 - wx)[None, :] * wy[:, None]
    rolled = np.roll(a, w // 2, axis=1)
    return a * (1.0 - k[..., None]) + rolled * k[..., None]


def main():
    n = 0
    for loc in sorted(os.listdir(SRC)):
        far = os.path.join(SRC, loc, 'cave_far.png')
        mid = os.path.join(SRC, loc, 'cave_mid.png')
        if not (os.path.exists(far) and os.path.exists(mid)):
            print('skip', loc, '(needs both far and mid)')
            continue
        for name, p in (('cave_far', far), ('cave_mid', mid)):
            a = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) / 255.0
            a = seamless_top(a)
            if name == 'cave_far':
                a[..., 3] = 1.0
            save(a, os.path.join(OUT, loc, name + '.webp'))
            n += 1
        print('two-module cave', loc)
    print('wrote %d layers' % n)


if __name__ == '__main__':
    main()
