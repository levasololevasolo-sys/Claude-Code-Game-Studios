"""Cuts the profile hero parts generated for the developer report of 2026-11-28
(fists that wrap the grip, boots in profile, the bear hood) out of their
magenta sheets:

    python3 tools/asset-pipeline/navart/profile_parts.py [SRC_DIR]

SRC_DIR (default /mnt/project-files/last-lumen/art-requests/hero-profile)
holds nav_grip_<look>.png, nav_feet_<look>.png, nav_hood_zhdan.png,
nav_kit_<look>.png (background #FF00FF, side view, facing right). Writes
assets/art/navart/hero_profile/<kind>_<look>_<i>.webp, the pieces left to
right then top to bottom (grip/feet: 0 = near, 1 = far). Deterministic.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'navart', 'hero_profile')
SRC = '/mnt/project-files/last-lumen/art-requests/hero-profile'
MIN_AREA = 3000


def key(im):
    """RGBA with the magenta background keyed out and its spill pulled."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g  # high on magenta
    alpha = np.clip((150.0 - mag) / 70.0, 0.0, 1.0)
    spill = np.clip(mag - 40.0, 0, None) * (1.0 - alpha) + np.clip(np.minimum(r, b) - g - 60.0, 0, None) * 0.5
    r2 = np.clip(r - spill * 0.6, 0, 255)
    b2 = np.clip(b - spill * 0.6, 0, 255)
    out = np.dstack([r2, g, b2, alpha * 255.0]).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')


def pieces(im):
    a = np.asarray(im)[..., 3] > 40
    lab, n = ndimage.label(ndimage.binary_dilation(a, iterations=6))
    boxes = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        if sl is None:
            continue
        area = int((lab[sl] == i + 1).sum())
        if area < MIN_AREA:
            continue
        boxes.append((sl[1].start, sl[0].start, sl[1].stop, sl[0].stop))
    # rows first (by centre y, 120 px bands), then left to right
    boxes.sort(key=lambda bx: (round((bx[1] + bx[3]) / 2 / 240), bx[0]))
    return [im.crop(bx) for bx in boxes]


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else SRC
    os.makedirs(OUT, exist_ok=True)
    for f in sorted(glob.glob(os.path.join(src, 'nav_*.png'))):
        name = os.path.basename(f)[4:-4]  # grip_zhdan
        if name.startswith('boss_'):
            continue
        ps = pieces(key(Image.open(f)))
        for i, p in enumerate(ps):
            p.save(os.path.join(OUT, '%s_%d.webp' % (name, i)), lossless=True)
        print(name, len(ps), [p.size for p in ps])


if __name__ == '__main__':
    main()
