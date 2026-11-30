"""Застава yard pieces (lobby floor and NPC places, 2026-11-30): copies the
approved hub tile-sheet cut-outs (assets/art/navart/tiles/tiles_hub, keyed
already) that the yard stands up as props into assets/art/outpost/ as lossless
webp, so Godot imports them (assets/art/navart has a .gdignore). Structures
generated on the PC (art-requests/outpost/ORDER.md) arrive in
assets/art/incoming/outpost/<id>.png; this script keys their #FF00FF
background, trims them and writes assets/art/outpost/<id>.webp too.

    python3 tools/asset-pipeline/navart/outpost.py

Deterministic; placement lives in assets/data/outpost.json.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, HERE)
from frames import key_sheet  # noqa: E402

TILES = os.path.join(REPO, 'assets', 'art', 'navart', 'tiles', 'tiles_hub')
INCOMING = os.path.join(REPO, 'assets', 'art', 'incoming', 'outpost')
OUT = os.path.join(REPO, 'assets', 'art', 'outpost')

# out name -> piece of tiles_hub
FROM_TILES = {
    'anvil': 17,
    'barrel_small': 18,
    'barrel_big': 19,
    'weapon_rack': 20,
    'bench': 21,
    'lantern_post': 22,
    'banner': 23,
    'log_beam': 10,
    'stone_wall': 14,
}


def _trim(im):
    a = np.asarray(im)[..., 3]
    ys, xs = np.nonzero(a > 8)
    if len(xs) == 0:
        return im
    return im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))


# the yard's plank walk: the hub platform's deck and beam, cut seam to seam
# (columns 59..303: plank seams at both ends) so it repeats without a joint
DECK_SRC = os.path.join(REPO, 'assets', 'art', 'backgrounds', 'hub', 'plat.webp')
DECK_BOX = (59, 8, 303, 97)


def main():
    os.makedirs(OUT, exist_ok=True)
    deck = Image.open(DECK_SRC).convert('RGBA').crop(DECK_BOX)
    deck.save(os.path.join(OUT, 'walk_deck.webp'), lossless=True)
    print('deck', deck.size)
    for name, i in FROM_TILES.items():
        im = Image.open(os.path.join(TILES, '%02d.webp' % i)).convert('RGBA')
        _trim(im).save(os.path.join(OUT, name + '.webp'), lossless=True)
        print('tile', name)
    if os.path.isdir(INCOMING):
        for f in sorted(os.listdir(INCOMING)):
            if not f.endswith('.png'):
                continue
            rgba, _ = key_sheet(Image.open(os.path.join(INCOMING, f)))
            im = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), 'RGBA')
            im = _trim(im)
            # the yard shows a structure at most ~420 px tall: keep 2x of that
            if im.height > 840:
                im = im.resize((round(im.width * 840 / im.height), 840), Image.LANCZOS)
            im.save(os.path.join(OUT, f[:-4] + '.webp'), quality=92)
            print('structure', f)


if __name__ == '__main__':
    main()
