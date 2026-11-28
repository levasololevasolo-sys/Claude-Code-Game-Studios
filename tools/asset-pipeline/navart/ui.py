"""Menu skin from the approved «Навь» UI art (sheets 050, 127, 130):

    python3 tools/asset-pipeline/navart/ui.py

Writes assets/art/ui/<name>.webp and assets/art/ui/ui.json {name: {file,
margin: [left, top, right, bottom] px of the nine-patch}} read by UiArt
(src/ui/ui_art.gd): panel_big (window frame), panel_card (card frame),
button_normal / _hover / _pressed (the three plaques of the menu sheet),
check_on / check_off, dialogue_box (parchment), portrait_frame, bar_hp / bar_shield (HeroBars). Deterministic.
"""
import json
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'ui')
OUT = os.path.join(REPO, 'assets', 'art', 'ui')


def load(sheet, i):
    im = Image.open(os.path.join(SRC, sheet, '%02d.webp' % i)).convert('RGBA')
    return im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())


def rows(im):
    """Splits a vertical stack of pieces at the transparent rows."""
    a = np.asarray(im)[..., 3].max(axis=1) > 30
    out, y = [], 0
    while y < len(a):
        if a[y]:
            s = y
            while y < len(a) and a[y]:
                y += 1
            if y - s > 10:
                piece = im.crop((0, s, im.width, y))
                out.append(piece.crop(piece.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox()))
        y += 1
    return out


def fit_w(im, w):
    k = w / im.width
    return im.resize((w, max(1, round(im.height * k))), Image.LANCZOS), k


def main():
    os.makedirs(OUT, exist_ok=True)
    meta = {'_note': 'Menu skin (tools/asset-pipeline/navart/ui.py): nine-patch margins in px of each texture.'}

    def put(name, im, margin):
        im.save(os.path.join(OUT, name + '.webp'), 'WEBP', quality=92)
        meta[name] = {'file': 'res://assets/art/ui/%s.webp' % name, 'size': list(im.size),
                      'margin': [int(round(m)) for m in margin]}

    big, _ = fit_w(load('ui_panels', 0), 640)
    put('panel_big', big, (60, 56, 60, 56))
    card, _ = fit_w(load('ui_boon_cards', 9), 400)
    put('panel_card', card, (44, 44, 44, 44))
    plaques = rows(load('ui_menus', 11))
    for name, im in zip(('button_normal', 'button_hover', 'button_pressed'), plaques):
        im, _ = fit_w(im, 360)
        put(name, im, (52, im.height * 0.42, 52, im.height * 0.42))
    box, _ = fit_w(load('ui_dialogue', 1), 900)
    put('dialogue_box', box, (70, 70, 70, 60))
    frame, _ = fit_w(load('ui_panels', 8), 256)
    put('portrait_frame', frame, (44, 44, 44, 44))
    bars = rows(load('ui_panels', 5))
    for name, im in zip(('bar_hp', 'bar_shield'), bars):
        im, _ = fit_w(im, 480)
        put(name, im, (0, 0, 0, 0))
    for name, i in (('check_on', 7), ('check_off', 8)):
        im = load('ui_menus', i).resize((40, 40), Image.LANCZOS)
        put(name, im, (0, 0, 0, 0))
    with open(os.path.join(OUT, 'ui.json'), 'w') as f:
        json.dump(meta, f, indent=1)
    print('ui:', ' '.join(k for k in meta if k[0] != '_'), '| plaques', len(plaques))


if __name__ == '__main__':
    main()
