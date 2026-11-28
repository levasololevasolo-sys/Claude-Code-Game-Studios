"""Навий витязь (Knight) sprite from the approved «Навь» art: the full figure
of the Nav armour sheet 090 (skins/skin_7_navi piece 5), darkened toward the
enemy palette, facing right:

    python3 tools/asset-pipeline/navart/knight.py

Writes assets/art/sprites/knight/knight.webp read by Knight
(src/enemies/knight.gd). Deterministic.
"""
import os

from PIL import Image, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'skins', 'skin_7_navi', '05.webp')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'knight')
FLIP = False  # the sheet figure already faces right
H = 320


def main():
    os.makedirs(OUT, exist_ok=True)
    im = Image.open(SRC).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())
    if FLIP:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    a = im.getchannel('A')
    rgb = ImageEnhance.Brightness(im.convert('RGB')).enhance(0.72)
    rgb = ImageEnhance.Color(rgb).enhance(0.8)
    im = rgb.convert('RGBA')
    im.putalpha(a)
    k = H / im.height
    im = im.resize((max(1, round(im.width * k)), H), Image.LANCZOS)
    im.save(os.path.join(OUT, 'knight.webp'), 'WEBP', quality=92)
    print('knight', im.size)


if __name__ == '__main__':
    main()
