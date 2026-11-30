"""Main menu art (cloud order У1, art-requests/placeholders-orders/CLOUD_ORDER.md):
keys the magenta out of the logo, trims it, and places the logo and the menu key
art where src/ui/main_menu.gd reads them.

    python3 tools/asset-pipeline/navart/menu_art.py

In:  assets/art/incoming/w5-cloud/ui/logo_chur.png (1536x512 on #FF00FF)
     assets/art/incoming/w5-cloud/ui/keyart_menu.webp (1920x1080)
Out: assets/art/ui/logo_chur.webp (RGBA, trimmed, lossless)
     assets/art/ui/keyart_menu.webp (copied as is)
Deterministic. Needs numpy, scipy, Pillow.
"""
import os
import shutil
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from prepare import key  # noqa: E402  the magenta key + edge despill of the art drop

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'w5-cloud', 'ui')
OUT = os.path.join(REPO, 'assets', 'art', 'ui')
PAD = 8


def main():
    os.makedirs(OUT, exist_ok=True)
    rgb = np.asarray(Image.open(os.path.join(SRC, 'logo_chur.png')).convert('RGB'))
    img = key(rgb)
    ys, xs = np.nonzero(img[..., 3] > 0.02)
    y0, y1 = max(0, ys.min() - PAD), min(img.shape[0], ys.max() + 1 + PAD)
    x0, x1 = max(0, xs.min() - PAD), min(img.shape[1], xs.max() + 1 + PAD)
    img = img[y0:y1, x0:x1]
    im = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    path = os.path.join(OUT, 'logo_chur.webp')
    im.save(path, 'WEBP', lossless=True, method=6, exact=False)
    print('logo', im.size, '->', path)
    dst = os.path.join(OUT, 'keyart_menu.webp')
    shutil.copyfile(os.path.join(SRC, 'keyart_menu.webp'), dst)
    print('keyart ->', dst)


if __name__ == '__main__':
    main()
