"""Навий витязь from the PC's painted animations (claude/local-art 4c41f8c0,
the sheet the user approved): assets/art/incoming/knight/knight_<anim>.png,
4 columns of 512 x 512 cells, facing left, feet at y = 492, clear ground.

Cuts each grid into one row of frames, turns it to face right (the game
mirrors it by `face`), halves it and writes assets/art/sprites/knight/
knight_<anim>.png (and knight_<anim>_bare.png from knight_<anim>_armless.png,
the set without the shield arm shown after the 3rd parry) plus knight_sheets.json read by Knight (src/enemies/knight.gd):
cell, origin (the feet point in a cell), height_px (the standing figure) and
per anim its frames, fps, loop and `bare` when an armless sheet exists. Replaces the stand-in frames that the
old knight_frames.py cut from the hero. Deterministic.

    python3 tools/asset-pipeline/navart/knight_pc.py
"""
import json
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'knight')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'knight')
COLS = 4
CELL = 512
FEET_Y = 492
K = 0.5
# anim: (frames, fps, loop)
ANIMS = {
    'idle': (6, 6, True),
    'walk': (8, 10, True),
    'wind': (4, 8, True),
    'lunge': (4, 14, False),
    'guard': (4, 10, False),
    'hurt': (2, 10, False),
    'death': (8, 12, False),
}


def frames(name, n):
    im = Image.open(os.path.join(SRC, 'knight_%s.png' % name)).convert('RGBA')
    out = []
    for i in range(n):
        x, y = (i % COLS) * CELL, (i // COLS) * CELL
        out.append(im.crop((x, y, x + CELL, y + CELL)).transpose(Image.FLIP_LEFT_RIGHT))
    return out


def strip(src, n, c, out):
    """Cuts knight_<src>.png into one row of n cells of c px, writes knight_<out>.png."""
    im = Image.new('RGBA', (c * n, c), (0, 0, 0, 0))
    for i, f in enumerate(frames(src, n)):
        im.paste(f.resize((c, c), Image.LANCZOS), (i * c, 0))
    name = 'knight_%s.png' % out
    im.save(os.path.join(OUT, name), optimize=True)
    return name


def main():
    os.makedirs(OUT, exist_ok=True)
    c = round(CELL * K)
    idle0 = frames('idle', 1)[0]
    bb = idle0.getchannel('A').point(lambda v: 255 if v > 40 else 0).getbbox()
    origin = [round((bb[0] + bb[2]) / 2 * K, 1), round(FEET_Y * K, 1)]
    meta = {
        '_note': 'Навий витязь, painted on the PC (claude/local-art 4c41f8c0, armless set 936edb26), '
                 'tools/asset-pipeline/navart/knight_pc.py. cell/origin in px; '
                 'height_px = the standing figure.',
        'cell': [c, c],
        'origin': origin,
        'height_px': round((FEET_Y - bb[1]) * K),
        'anims': {},
    }
    for name, (n, fps, loop) in ANIMS.items():
        row = {'sheet': strip(name, n, c, name), 'frames': n, 'fps': fps, 'loop': loop}
        if os.path.exists(os.path.join(SRC, 'knight_%s_armless.png' % name)):
            row['bare'] = strip(name + '_armless', n, c, name + '_bare')
        meta['anims'][name] = row
    with open(os.path.join(OUT, 'knight_sheets.json'), 'w', encoding='utf-8') as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=1)
        fh.write('\n')
    print('knight sheets', meta['cell'], meta['origin'], meta['height_px'])


if __name__ == '__main__':
    main()
