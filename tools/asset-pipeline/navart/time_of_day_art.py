"""Day / dusk background layers (time of day, art order
art-requests/time-of-day/ORDER.md): takes the generated sheets in
assets/art/incoming/time-of-day/<loc>/ and writes the game layers next to the
night ones, assets/art/backgrounds/<loc>/<name>.webp:

- far_* : opaque sky + distance, left edge feathered like layout.py;
- mid_* : the #FF00FF key turned into alpha (soft edge, magenta spill pulled
  out of the rim), left edge feathered;
- koschei far_3 : an extra night far variant.

    python3 tools/asset-pipeline/navart/time_of_day_art.py
Needs numpy, Pillow. Deterministic.
"""
import glob
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from layout import OUT, REPO, feather_left, opaque, save  # noqa: E402
from PIL import Image  # noqa: E402

SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'time-of-day')


def key_magenta(a):
    """Alpha from how magenta a pixel is (r and b high, g low), then the spill
    pulled out of the half-transparent rim."""
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    m = np.minimum(r, b) - g
    alpha = 1.0 - np.clip((m - 0.28) / 0.3, 0.0, 1.0)
    out = a.copy()
    out[..., 3] = np.minimum(a[..., 3], alpha)
    # Spill: where the pixel is still a bit magenta, bring r and b down to g's side.
    spill = np.clip(m, 0.0, None)[..., None] * (alpha < 1.0)[..., None] + np.clip(m - 0.08, 0.0, None)[..., None]
    out[..., 0] = np.clip(r - spill[..., 0], 0, 1)
    out[..., 2] = np.clip(b - spill[..., 0], 0, 1)
    return out


def main():
    n = 0
    for p in sorted(glob.glob(os.path.join(SRC, '*', '*.png'))):
        loc = os.path.basename(os.path.dirname(p))
        name = os.path.splitext(os.path.basename(p))[0]
        a = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) / 255.0
        a = opaque(a) if name.startswith('far') else key_magenta(a)
        save(feather_left(a), os.path.join(OUT, loc, name + '.webp'))
        n += 1
        print(loc, name)
    print('wrote %d layers' % n)


if __name__ == '__main__':
    main()
