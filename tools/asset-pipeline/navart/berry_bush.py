"""Berry bush of an overgrown room (У-13 «заросло», BerryBush) from the
approved forest undergrowth sheet (dress_forest_undergrowth piece 5, the
red-berry bush), and its picked twin: the same bush with the berries gone
(each berry pixel takes the colour of the nearest leaf pixel, a touch darker).

    python3 tools/asset-pipeline/navart/berry_bush.py

Writes assets/art/props/berry_bush_full.webp and berry_bush_picked.webp,
drawn by src/world/berry_bush.gd. Deterministic.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'dress', 'dress_forest_undergrowth', '05.webp')
OUT = os.path.join(REPO, 'assets', 'art', 'props')
MAX_H = 200


def main():
    im = Image.open(SRC).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())
    if im.height > MAX_H:
        im = im.resize((round(im.width * MAX_H / im.height), MAX_H), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    # a berry: red well above green and blue, with its dark rim and glint grown in
    berry = (r > 90) & (r > g * 1.6) & (r > b * 1.4)
    berry = ndimage.binary_dilation(berry, iterations=2) & (a[..., 3] > 0)
    picked = a.copy()
    # the nearest leaf pixel (green, opaque) fills each berry
    src = ~berry & (a[..., 3] > 200) & (g > r * 1.15) & (g > b) & (g > 60)
    _, (iy, ix) = ndimage.distance_transform_edt(~src, return_indices=True)
    fill = ndimage.gaussian_filter(a[iy, ix, :3], sigma=(1.5, 1.5, 0)) * 0.85
    picked[..., :3] = np.where(berry[..., None], fill, a[..., :3])
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, 'berry_bush_full.webp'), lossless=True)
    Image.fromarray(np.clip(picked, 0, 255).astype(np.uint8), 'RGBA').save(
        os.path.join(OUT, 'berry_bush_picked.webp'), lossless=True)
    print('berry bush', im.size, 'berry px', int(berry.sum()))


if __name__ == '__main__':
    main()
