"""Whole-frame sheets of the giant and multi-form bosses (design/gdd/boss-fights.md
§3.0) from the generated art order (art-requests/boss-frames/ORDER.md).

    python3 tools/asset-pipeline/navart/boss_frames.py SRC [--preview OUT.png]

SRC holds <id>/<id>_<anim>.png or <boss>/<id>_<anim>.png (bf_ prefix allowed): the frames of one animation left to right on a
magenta #FF00FF background, the figure facing LEFT. Every known id (FORMS) is
cut into figures, flipped to face RIGHT, put into equal cells (one cell size
per form: the largest figure, feet on one line, centred) and written to
assets/art/sprites/bosses_giant/<boss>/<form>_<anim>.png with the form's row
in <boss>/sheets.json (read by src/enemies/boss_sheets.gd). Ids not present
are left as they are. Deterministic.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from frames import key_sheet, figures  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'bosses_giant')

# id -> (boss folder, form, world height of the idle figure, foot 0..1, anim renames)
FORMS = {
    'yaga': ('yaga', 'yaga', 160, 0.97, {}),
    'yaga_hut': ('yaga', 'hut', 420, 0.97, {}),
    'yaga_stupa': ('yaga', 'stupa', 190, 0.92, {}),
    'gorynych_head1': ('gorynych', 'head1', 240, 0.55, {}),
    'gorynych_head2': ('gorynych', 'head2', 250, 0.55, {}),
    'gorynych_head3': ('gorynych', 'head3', 260, 0.55, {}),
    'gorynych_death': ('gorynych', 'death', 260, 0.9, {}),
    'char_mb_vodyanoy': ('mb_vodyanoy', 'vodyanoy', 200, 0.97, {}),
    'char_mb_viy': ('mb_viy', 'viy', 210, 0.97, {}),
    'koschei_quest': ('koschei', 'quest', 56, 0.95,
                      {'chest_closed': 'chest', 'hare_run': 'hare', 'duck_fly': 'duck'}),
}
# frames per second and looping by anim name; anything else is 8 fps, looping
FPS = {'idle': 6, 'walk': 9, 'run': 12, 'fly': 8, 'move': 9, 'hare': 12, 'duck': 10}
ONCE = {'death', 'collapse', 'jump_in', 'land', 'intro', 'kneel', 'chest_open', 'down',
        'bite', 'stomp', 'kick', 'pestle', 'brew', 'dive', 'hurt'}
PAD = 8
# Per-sheet size fixes (the generator draws each sheet at its own scale): the
# quest egg came out taller than the chest, the needle as long as the hare
# runs. Factor on the cut figures, before the cells are laid out.
SHEET_SCALE = {('koschei_quest', 'egg'): 0.43, ('koschei_quest', 'needle'): 0.48}


def cut(path):
    """Figures of one sheet as RGBA images, facing right, bottom-aligned crops."""
    rgba, _ = key_sheet(Image.open(path))
    alpha = rgba[..., 3]
    out = []
    for s in figures(alpha):
        crop = rgba[s].astype(np.uint8)
        out.append(Image.fromarray(crop, 'RGBA').transpose(Image.FLIP_LEFT_RIGHT))
    return out


def owner(fname):
    """The longest known id the file name starts with (yaga_hut_walk -> yaga_hut)."""
    best = None
    for i in FORMS:
        if fname.startswith(i + '_') and (best is None or len(i) > len(best)):
            best = i
    return best


def sheet_files(src, ident):
    """Sheets of `ident` in SRC/<id>/ or SRC/<boss>/ (publish_frames.py puts the
    hut and the stupa into yaga/, the heads into gorynych/), bf_ prefix allowed."""
    out = {}
    for sub in (ident, FORMS[ident][0]):
        d = os.path.join(src, sub)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            name = f[3:] if f.startswith('bf_') else f
            if name.endswith('.png') and owner(name) == ident:
                out.setdefault(name, os.path.join(d, f))
    return [out[k] for k in sorted(out)]


def build(src, ident):
    boss, form, h, foot, ren = FORMS[ident]
    anims = {}
    for path in sheet_files(src, ident):
        b = os.path.basename(path)
        anim = (b[3:] if b.startswith('bf_') else b)[len(ident) + 1:-4]
        figs = cut(path)
        k = SHEET_SCALE.get((ident, anim), 1.0)
        if k != 1.0:
            figs = [im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS) for im in figs]
        if figs:
            anims[ren.get(anim, anim)] = figs
    if not anims:
        return None
    cw = max(im.width for figs in anims.values() for im in figs) + PAD * 2
    chh = max(im.height for figs in anims.values() for im in figs) + PAD * 2
    idle = anims.get('idle') or anims.get('fly') or next(iter(anims.values()))
    idle_h = max(im.height for im in idle)
    base = int(round(chh * foot))
    od = os.path.join(OUT, boss)
    os.makedirs(od, exist_ok=True)
    row = {'h': h, 'cell_h': idle_h, 'foot': foot, 'anims': {}}
    for anim, figs in anims.items():
        sheet = Image.new('RGBA', (cw * len(figs), chh), (0, 0, 0, 0))
        for i, im in enumerate(figs):
            x = i * cw + (cw - im.width) // 2
            y = max(base - im.height, 0) if foot > 0.8 else (chh - im.height) // 2
            sheet.alpha_composite(im, (x, y))
        sheet.save(os.path.join(od, '%s_%s.png' % (form, anim)), optimize=True)
        row['anims'][anim] = {'frames': len(figs), 'fps': FPS.get(anim, 8), 'loop': anim not in ONCE}
    meta_p = os.path.join(od, 'sheets.json')
    meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {'forms': {}}
    meta['forms'][form] = row
    json.dump(meta, open(meta_p, 'w'), indent=1, ensure_ascii=False, sort_keys=True)
    print('%s -> %s/%s: %s' % (ident, boss, form, ', '.join('%s %d' % (a, v['frames']) for a, v in row['anims'].items())))
    return od, form, anims


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    src = sys.argv[1]
    prev = sys.argv[sys.argv.index('--preview') + 1] if '--preview' in sys.argv else None
    done = [r for r in (build(src, i) for i in FORMS) if r]
    if prev and done:
        tiles = []
        for _, _, anims in done:
            for figs in anims.values():
                tiles.append(figs[0])
        th = 160
        tiles = [t.resize((max(1, t.width * th // max(t.height, 1)), th)) for t in tiles]
        w = sum(t.width + 6 for t in tiles[:12])
        rows = [tiles[i:i + 12] for i in range(0, len(tiles), 12)]
        pv = Image.new('RGBA', (max(w, 200), (th + 6) * len(rows)), (40, 30, 60, 255))
        for r, ts in enumerate(rows):
            x = 0
            for t in ts:
                pv.alpha_composite(t, (x, r * (th + 6)))
                x += t.width + 6
        pv.save(prev)
    if not done:
        print('nothing found in', src)


if __name__ == '__main__':
    main()
