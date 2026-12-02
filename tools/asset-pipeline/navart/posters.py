"""Boss posters (overhaul plan БС-3): a lubok card shown when a lair boss wakes.

    python3 tools/asset-pipeline/navart/posters.py

For every boss writes assets/art/sprites/boss_posters/<id>.png: the boss's
full-figure piece of the approved character sheet (navart/chars) standing over
a parchment plaque (the approved dialogue-box parchment) in a red-ochre lubok
border with corner rosettes and a rhombus band. The text (name, nickname, a
line of the bylina) is drawn by the game (src/ui/boss_poster.gd) into the
plaque rect stored in boss_posters.json. Deterministic.

Баба Яга and Змей Горыныч stand as painted cloud figures (FIGURES, on #FF00FF,
keyed with prepare.key) instead of a character-sheet piece.
"""
import json
import math
import os

import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from prepare import key  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
CHARS = os.path.join(REPO, 'assets', 'art', 'navart', 'chars')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'boss_posters')

# boss id -> (char folder, piece)
PIECES = {
    'kikimora': ('char_boss_kikimora', 3),
    'likho': ('char_boss_likho', 2),
    'morena': ('char_boss_morena', 4),
    'gorynych': ('char_boss_zmey_gorynych', 5),
    'koschei': ('char_boss_koschei', 4),
}
# boss id -> a painted full figure on magenta (assets/art/incoming/w5-cloud/posters)
FIGURES = {
    'gorynych': 'gorynych_figure.png',
    'yaga': 'yaga_figure.png',
}
INCOMING = os.path.join(REPO, 'assets', 'art', 'incoming', 'w5-cloud', 'posters')
W, H = 1280, 640
FIG_H = 600
FIG_W = 500  # widest figure: from 16 px in to just past the plaque's text inset
PLAQUE = (440, 250, 1240, 560)  # x0, y0, x1, y1 in the poster
RED = (150, 38, 30, 255)
OCHRE = (214, 150, 52, 255)
INK = (52, 30, 20, 255)


def parchment(w, h):
    box = Image.open(os.path.join(REPO, 'assets', 'art', 'ui', 'dialogue_box.webp')).convert('RGBA')
    p = box.crop((70, 95, 780, 255)).resize((w, h), Image.LANCZOS)
    return p


def rosette(d, c, r):
    for i in range(8):
        a = i * math.pi / 4
        pts = [c, (c[0] + math.cos(a - 0.3) * r * 0.6, c[1] + math.sin(a - 0.3) * r * 0.6),
               (c[0] + math.cos(a) * r, c[1] + math.sin(a) * r),
               (c[0] + math.cos(a + 0.3) * r * 0.6, c[1] + math.sin(a + 0.3) * r * 0.6)]
        d.polygon(pts, fill=RED if i % 2 == 0 else OCHRE, outline=INK)
    d.ellipse((c[0] - r * 0.3, c[1] - r * 0.3, c[0] + r * 0.3, c[1] + r * 0.3), fill=OCHRE, outline=INK, width=2)


def band(d, x0, x1, y, step=26, s=7):
    x = x0 + step
    while x < x1 - step / 2:
        d.polygon([(x, y - s), (x + s, y), (x, y + s), (x - s, y)], fill=RED, outline=INK)
        d.ellipse((x + step / 2 - 2.5, y - 2.5, x + step / 2 + 2.5, y + 2.5), fill=OCHRE)
        x += step


def plaque():
    x0, y0, x1, y1 = PLAQUE
    w, h = x1 - x0, y1 - y0
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    im.alpha_composite(parchment(w - 16, h - 16), (8, 8))
    d = ImageDraw.Draw(im)
    d.rectangle((3, 3, w - 4, h - 4), outline=INK, width=4)
    d.rectangle((10, 10, w - 11, h - 11), outline=RED, width=6)
    d.rectangle((19, 19, w - 20, h - 20), outline=INK, width=2)
    band(d, 30, w - 30, 34)
    band(d, 30, w - 30, h - 34)
    for c in ((22, 22), (w - 23, 22), (22, h - 23), (w - 23, h - 23)):
        rosette(d, c, 20)
    return im


def figure(folder, i):
    if folder in FIGURES:
        rgb = np.asarray(Image.open(os.path.join(INCOMING, FIGURES[folder])).convert('RGB'))
        im = Image.fromarray((np.clip(key(rgb), 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    else:
        im = Image.open(os.path.join(CHARS, folder, '%02d.webp' % i)).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())
    k = FIG_H / im.height
    # a wide figure (Горыныч) may not run off the left edge or over the text
    if im.width * k > FIG_W:
        k = FIG_W / im.width
    return im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)


def build(bid, folder, i):
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    out.alpha_composite(plaque(), PLAQUE[:2])
    fig = figure(folder, i)
    fx = max(16, 260 - fig.width // 2)
    fy = H - 20 - fig.height
    shadow = Image.new('RGBA', out.size, (0, 0, 0, 0))
    sh = fig.getchannel('A').point(lambda v: int(v * 0.55))
    blk = Image.new('RGBA', fig.size, (10, 6, 4, 255))
    blk.putalpha(sh)
    shadow.alpha_composite(blk, (fx + 14, fy + 10))
    out.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(8)))
    out.alpha_composite(fig, (fx, fy))
    out.save(os.path.join(OUT, '%s.png' % bid), optimize=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for bid, (folder, i) in PIECES.items():
        build(bid, bid if bid in FIGURES else folder, i)
    for bid in FIGURES:
        if bid not in PIECES:
            build(bid, bid, 0)
    x0, y0, x1, y1 = PLAQUE
    meta = {'_note': 'Boss posters (tools/asset-pipeline/navart/posters.py): poster size and the plaque rect the text goes in, px.',
            'size': [W, H], 'plaque': [x0 + 44, y0 + 52, x1 - x0 - 88, y1 - y0 - 104]}
    with open(os.path.join(OUT, 'boss_posters.json'), 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print('posters:', ', '.join(list(PIECES) + [b for b in FIGURES if b not in PIECES]))


if __name__ == '__main__':
    main()
