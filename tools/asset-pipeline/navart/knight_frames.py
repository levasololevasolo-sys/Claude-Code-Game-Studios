"""Навий витязь (M7) animated, without new art: the redrawn hero's own frames
(assets/art/sprites/hero_v2, hero-v2-order.md) with the blade in his fist,
turned into a Nav ghost of him: cold, darkened, a teal sheen. Until the armour
tier sheets come, the knight is the hero «returned from Навь» (PLACEHOLDERS M7).

    python3 tools/asset-pipeline/navart/knight_frames.py

Writes assets/art/sprites/knight/knight_<state>.png (and _bare, the blade arm
lost), knight_sheets.json,
read by Knight (src/enemies/knight.gd); the knight's states map to hero moves
in STATES. Deterministic.
"""
import json
import math
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
HERO = os.path.join(REPO, 'assets', 'art', 'sprites', 'hero_v2')
WEAP = os.path.join(REPO, 'assets', 'art', 'sprites', 'weapons_drawn')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'knight')

# knight state -> (hero move, fps)
STATES = {
    'walk': ('run', 9),
    'wind': ('charge', 8),
    'lunge': ('strike_1', 18),
    'guard': ('parry', 10),
    'idle': ('idle', 6),
}
BLADE_LEN = 0.6  # blade tip from the grip, x the hero's height in px
TINT = np.array([0.55, 0.78, 0.84])  # the Nav cold, multiplied over the grey
KEEP_COLOUR = 0.25  # share of the hero's own colour left


def blade(height_px):
    w = json.load(open(os.path.join(WEAP, 'weapons_drawn.json')))['blade']
    im = Image.open(os.path.join(WEAP, w['file'])).convert('RGBA')
    k = height_px * BLADE_LEN / float(w['tip_px'])
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    return im, (w['grip'][0] * k, w['grip'][1] * k)


def place(canvas, wim, grip, at, ang):
    """Pastes weapon `wim` (lying along +x from `grip`) rotated by `ang`
    (rad, + down) with its grip at `at`."""
    pad = int(math.hypot(wim.width, wim.height)) + 2
    big = Image.new('RGBA', (pad * 2, pad * 2), (0, 0, 0, 0))
    big.alpha_composite(wim, (int(round(pad - grip[0])), int(round(pad - grip[1]))))
    rot = big.rotate(-math.degrees(ang), resample=Image.BICUBIC, center=(pad, pad))
    canvas.alpha_composite(rot, (int(round(at[0] - pad)), int(round(at[1] - pad))))


def navi(im):
    a = np.asarray(im).astype(np.float32) / 255.0
    rgb = a[..., :3]
    lum = (rgb * np.array([0.299, 0.587, 0.114])).sum(-1, keepdims=True)
    cold = np.clip(lum * 1.05, 0, 1) * TINT
    out = rgb * KEEP_COLOUR + cold * (1.0 - KEEP_COLOUR)
    a[..., :3] = np.clip(out * 0.92, 0, 1)
    return Image.fromarray((a * 255 + 0.5).astype(np.uint8), 'RGBA')


def build(meta, move, wim, grip, armed):
    cw, ch = meta['cell']
    m = meta['anims'][move]
    n, cols = m['frames'], m['cols']
    body = Image.open(os.path.join(HERO, 'hero_%s.png' % move)).convert('RGBA')
    fist_p = os.path.join(HERO, 'hero_%s_fist.png' % move)
    fist = Image.open(fist_p).convert('RGBA') if os.path.exists(fist_p) else None
    sheet = Image.new('RGBA', (cw * n, ch), (0, 0, 0, 0))
    for i in range(n):
        box = ((i % cols) * cw, (i // cols) * ch, (i % cols + 1) * cw, (i // cols + 1) * ch)
        cell = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
        behind = m.get('layer', ['f'] * n)[i] == 'b'
        held = armed and m.get('weapon', [True] * n)[i]
        if held and behind:
            place(cell, wim, grip, m['hand'][i], m['grip_a'][i])
        cell.alpha_composite(body.crop(box))
        if held and not behind:
            place(cell, wim, grip, m['hand'][i], m['grip_a'][i])
        if fist is not None:
            cell.alpha_composite(fist.crop(box))
        sheet.alpha_composite(navi(cell), (i * cw, 0))
    return sheet, n


def main():
    meta = json.load(open(os.path.join(HERO, 'hero_v2_sheets.json')))
    cw, ch = meta['cell']
    wim, grip = blade(float(meta['height_px']))  # noqa: F841 (cw, ch go to the json)
    os.makedirs(OUT, exist_ok=True)
    rows = {}
    for state, (move, fps) in STATES.items():
        sheet, n = build(meta, move, wim, grip, True)
        sheet.save(os.path.join(OUT, 'knight_%s.png' % state), optimize=True)
        # the blade arm flown off (limb zones, third parry): the same moves bare-handed
        bare, _ = build(meta, move, wim, grip, False)
        bare.save(os.path.join(OUT, 'knight_%s_bare.png' % state), optimize=True)
        rows[state] = {'sheet': 'knight_%s.png' % state, 'bare': 'knight_%s_bare.png' % state,
                       'frames': n, 'fps': fps, 'loop': state in ('walk', 'wind', 'idle'), 'from': move}
    out = {'_note': 'Навий витязь frames (tools/asset-pipeline/navart/knight_frames.py): the redrawn hero '
                    'with a blade, in the Nav cold. cell/origin in px; height_px = the figure.',
           'cell': [cw, ch], 'origin': meta['origin'], 'height_px': meta['height_px'], 'anims': rows}
    with open(os.path.join(OUT, 'knight_sheets.json'), 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
        f.write('\n')
    print('knight:', ', '.join('%s %d' % (k, v['frames']) for k, v in rows.items()))


if __name__ == '__main__':
    main()
