"""Cuts the cloud's boss effect sheets (FX_ORDER.md) into game strips.

Each delivery `assets/art/incoming/boss-redraw/<boss>/fx.png` (and the redo
`fx2.png`) holds one effect per row on #FF00FF, frames left to right. SPEC
below lists the rows of each sheet in order (from its fx.txt); a row named None
is skipped (rejected or replaced by a redo). The rows are found as the widest
empty horizontal gaps, the frames of a row as its widest empty vertical gaps
(equal slots when the frames touch).

Writes `assets/art/fx/bosses/<boss>/<name>.png`, one horizontal strip of
equal cells. Every frame keeps its height in the row as drawn (a ground effect
stays on its ground line), centred across its cell. The registry
`assets/art/fx/bosses/boss_fx.json` gives each strip's frame count, cell size
and phases (in/loop/out for zones, fly/hit/end for shots), read by BossFx
(src/enemies/boss_fx.gd).

    python3 tools/asset-pipeline/navart/boss_fx.py [boss ...] [--preview DIR]
"""
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import boss_redraw as br  # noqa: E402  (key(): the magenta key of the boss sheets)

REPO = br.REPO
SRC = br.SRC
OUT = os.path.join(REPO, 'assets', 'art', 'fx', 'bosses')
PAD = 4
# Strips whose frames fill their cell's width instead of sitting at its centre:
# a jet the game lays from the mouth (left edge) to where it hits.
LEFT = {'fire_breath'}
# The sheets are drawn about twice the game size (FX_ORDER.md, Формат).
SHEET_K = 0.5
# Effects with no solid body (fire, dust, water, light, shock): their painted
# dark outline is faded and their edge feathered, so they melt into the scene
# instead of sitting on it like a sticker. Solid props (spears, slabs, crows,
# flasks, hands) keep their ink.
SOFT = {'breath', 'scythe_arc', 'snow_burst', 'grave_breath', 'sword_arc', 'dash_trail', 'gaze_beam', 'gaze_hit',
        'shock_wave', 'woe', 'land_crack', 'bog_wave', 'ripple', 'whirl', 'water_column', 'splash', 'gaze',
        'fist_quake', 'fire_breath', 'fireball', 'fire_pool', 'tail_sweep', 'puddle', 'pestle_wave', 'broom_fire',
        'stomp_dust', 'bone_scatter', 'strand'}
# Projectiles keep their ink in flight, but the frames where they break
# (phase -> softened) melt like the other effects: shards, splashes, feathers.
SOFT_PH = {'flask': 'hit', 'crow': 'hit', 'window_shot': 'hit', 'glob': 'hit', 'spindle': 'hit', 'bone_shot': 'hit',
           'spear': 'hit'}
# Breaking glass: its pale shards are see-through, not cardboard.
GLASS = {'flask'}
# Dust and debris strips are drawn lighter still (alpha scale): the impact
# layers in the game carry the weight, the strip is only the texture.
THIN = {'stomp_dust': 0.6, 'tail_sweep': 0.6, 'land_crack': 0.75, 'fist_quake': 0.7, 'bone_scatter': 0.8,
        'snow_burst': 0.8, 'splash': 0.85}
# The impact layers the game adds under a burst (BossFx.Impact): kind (fire,
# ice, dark, water, dust, bone), colour of the flash and bits, size in game px.
IMPACT = {
    'morena': {'snow_burst': ('ice', '#bfe6ff', 70), 'spear': ('ice', '#cfeaff', 50),
               'ice_spikes': ('ice', '#bfe6ff', 60)},
    'koschei': {'bone_scatter': ('bone', '#e8e0c8', 60), 'bone_shot': ('dark', '#9fffc0', 40),
                'bone_spear': ('bone', '#d8d0b8', 55)},
    'likho': {'gaze_hit': ('dark', '#ff6a5a', 50), 'land_crack': ('dust', '#a08a70', 80),
              'woe': ('dark', '#b070ff', 50)},
    'kikimora': {'spindle': ('dust', '#c8b890', 50), 'glob': ('water', '#7fbf6a', 45)},
    'vodyanoy': {'splash': ('water', '#9fd8ff', 70), 'water_column': ('water', '#9fd8ff', 60)},
    'viy': {'fist_quake': ('dust', '#8a7a68', 90), 'grave_slab': ('dust', '#9a9080', 70)},
    'gorynych': {'fireball': ('fire', '#ffb04a', 60), 'tail_sweep': ('dust', '#8a7660', 80)},
    'yaga': {'flask': ('water', '#9fe07a', 45), 'crow': ('dark', '#c0a0ff', 55), 'window_shot': ('fire', '#ffc060', 55),
             'stomp_dust': ('dust', '#8a7a60', 80)},
}

# (name or None, frames, phases) per row, in sheet order.
SPEC = {
    'morena': {
        'fx.png': [('spear', 10, {'fall': 3, 'hit': 4, 'end': 3}), ('ice_pillar', 7, {'in': 3, 'loop': 1, 'out': 3}),
                   ('ice_clone', 4, {}), ('ice_spikes', 7, {'in': 3, 'loop': 1, 'out': 3})],
        'fx2.png': [('breath', 7, {'loop': 4, 'out': 3}), ('scythe_arc', 4, {}), ('snow_burst', 4, {})],
    },
    'koschei': {
        'fx.png': [('grave_breath', 7, {'loop': 4, 'out': 3}), ('bone_spear', 7, {'in': 3, 'loop': 1, 'out': 3}),
                   ('sword_arc', 4, {}), ('dash_trail', 4, {}), ('bone_scatter', 6, {}),
                   ('bone_shot', 9, {'fly': 4, 'hit': 5})],
    },
    'likho': {
        'fx.png': [('gaze_beam', 10, {'in': 3, 'loop': 4, 'out': 3}), ('gaze_hit', 5, {}),
                   ('shock_wave', 7, {'loop': 4, 'out': 3}), ('woe', 10, {'in': 3, 'loop': 4, 'hit': 3}),
                   ('land_crack', 4, {})],
    },
    'kikimora': {
        'fx.png': [('spindle', 9, {'fly': 4, 'hit': 5}), (None, 2, {}), ('bog_wave', 7, {'in': 3, 'out': 4}),
                   ('glob', 9, {'fly': 4, 'hit': 5}), (None, 4, {}), ('strand', 4, {})],
        'fx2.png': [('ripple', 4, {}), ('tow_pendulum', 4, {})],
    },
    'vodyanoy': {
        'fx.png': [('whirl', 7, {'loop': 4, 'out': 3}), ('water_column', 9, {}), ('drowned_rise', 4, {}),
                   ('splash', 4, {})],
    },
    'viy': {
        'fx.png': [('gaze', 10, {'in': 3, 'loop': 4, 'out': 3}), (None, 4, {}),
                   ('dead_hands', 9, {'in': 3, 'loop': 3, 'out': 3}), ('grave_slab', 4, {'whole': 1, 'crack': 3})],
        'fx2.png': [('fist_quake', 4, {})],
    },
    'gorynych': {
        'fx.png': [('fire_breath', 9, {'loop': 6, 'out': 3}), ('fireball', 8, {'fall': 4, 'hit': 4}),
                   ('fire_pool', 7, {'loop': 4, 'out': 3}), ('tail_sweep', 4, {})],
    },
    'yaga': {
        'fx.png': [('flask', 7, {'fly': 3, 'hit': 4}), ('puddle', 9, {'in': 3, 'loop': 3, 'out': 3}),
                   ('crow', 7, {'fly': 4, 'hit': 3}), ('pestle_wave', 7, {'loop': 4, 'out': 3}),
                   ('broom_fire', 7, {'loop': 4, 'out': 3}), (None, 4, {}), ('window_shot', 6, {'fly': 4, 'hit': 2})],
        'fx2.png': [('stomp_dust', 4, {})],
    },
}


def gaps(prof):
    """(start, end) of every empty run strictly inside the content of `prof`."""
    idx = np.flatnonzero(prof)
    if idx.size == 0:
        return [], None
    lo, hi = int(idx[0]), int(idx[-1]) + 1
    out, s = [], None
    for i in range(lo, hi):
        if not prof[i]:
            s = i if s is None else s
        elif s is not None:
            out.append((s, i))
            s = None
    return out, (lo, hi)


def split(prof, n):
    """n (start, end) spans of `prof` cut at its n-1 widest empty gaps."""
    gs, ext = gaps(prof)
    if ext is None:
        return []
    if n == 1:
        return [ext]
    big = sorted(gs, key=lambda g: g[1] - g[0], reverse=True)[:n - 1]
    if len(big) < n - 1 or min(g[1] - g[0] for g in big) < 3:
        # frames touch: equal slots over the content
        w = (ext[1] - ext[0]) / n
        return [(int(ext[0] + i * w), int(ext[0] + (i + 1) * w)) for i in range(n)]
    cuts = sorted((g[0] + g[1]) // 2 for g in big)
    edges = [ext[0]] + cuts + [ext[1]]
    return [(edges[i], edges[i + 1]) for i in range(n)]


def soften(im, k=1.0):
    """`im` (RGBA) with its dark rim faded and its edge feathered; alpha * k."""
    from PIL import ImageFilter
    a = np.asarray(im, dtype=np.float32).copy()
    al = a[..., 3] / 255.0
    lum = (a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11) / 255.0
    # distance-ish to the outside: blurred alpha is low near the edge
    near = np.asarray(Image.fromarray((al * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)),
                      dtype=np.float32) / 255.0
    rim = np.clip((0.9 - near) / 0.5, 0.0, 1.0)  # 1 at the edge, 0 well inside
    dark = np.clip((0.32 - lum) / 0.22, 0.0, 1.0)  # 1 for ink, 0 for lit paint
    edge = np.clip((0.5 - lum) / 0.25, 0.0, 1.0)  # the coloured outline (dark red, navy) at the rim
    al = al * (1.0 - 0.85 * edge * rim) * (1.0 - 0.35 * dark * (1.0 - rim))
    # feather: never more opaque than a blur of itself near the edge
    soft = np.asarray(Image.fromarray((al * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)),
                      dtype=np.float32) / 255.0
    al = np.minimum(al, np.clip(soft * 1.6, 0.0, 1.0)) * k
    a[..., 3] = np.clip(al * 255.0, 0, 255)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


def glassy(im, k=0.4):
    """`im` with its pale, colourless pixels (glass shards) see-through: alpha * k."""
    a = np.asarray(im, dtype=np.float32).copy()
    rgb = a[..., :3] / 255.0
    mx, mn = rgb.max(-1), rgb.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-3)
    pale = np.clip((0.22 - sat) / 0.12, 0.0, 1.0) * np.clip((mx - 0.5) / 0.2, 0.0, 1.0)
    a[..., 3] *= 1.0 - (1.0 - k) * pale
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


def cut_sheet(path, rows):
    rgba = br.key(Image.open(path))
    mask = rgba[..., 3] > 100
    bands = split(mask.any(1), len(rows))
    out = {}
    for (name, n, phases), (y0, y1) in zip(rows, bands):
        if name is None:
            continue
        band = mask[y0:y1]
        frames = []
        for x0, x1 in split(band.any(0), n):
            sub = rgba[y0:y1, x0:x1]
            m = sub[..., 3] > 8
            xs = np.flatnonzero(m.any(0))
            if xs.size == 0:
                frames.append(None)
                continue
            frames.append(Image.fromarray(sub[:, xs[0]:xs[-1] + 1].astype(np.uint8), 'RGBA'))
        if len(frames) != n:
            print('  WARN %s: %d frames found, %d expected' % (name, len(frames), n))
        out[name] = (frames, phases, y1 - y0)
    return out


def build(boss, preview=None):
    od = os.path.join(OUT, boss)
    os.makedirs(od, exist_ok=True)
    reg_p = os.path.join(OUT, 'boss_fx.json')
    reg = json.load(open(reg_p)) if os.path.exists(reg_p) else {}
    reg['_note'] = ('Boss effect strips cut by tools/asset-pipeline/navart/boss_fx.py from the cloud sheets '
                    '(art-requests/boss-redraw/FX_ORDER.md). frames = cells in the strip, cell = [w, h] px, '
                    'phases = [name, count] runs of frames in order, k = game px per strip px.')
    row = reg.setdefault(boss, {})
    for sheet, rows in SPEC[boss].items():
        p = os.path.join(SRC, boss, sheet)
        if not os.path.exists(p):
            print('  missing %s' % p)
            continue
        for name, (frames, phases, bh) in cut_sheet(p, rows).items():
            fs = [f for f in frames if f is not None]
            cw = max(f.width for f in fs) + PAD * 2
            ch = bh + PAD * 2
            strip = Image.new('RGBA', (cw * len(frames), ch), (0, 0, 0, 0))
            for i, f in enumerate(frames):
                if f is not None:
                    if name in LEFT:  # stretched to the cell: the game lays it mouth to target
                        f = f.resize((cw - PAD * 2, f.height), Image.LANCZOS)
                    strip.alpha_composite(f, (i * cw + (PAD if name in LEFT else (cw - f.width) // 2), PAD))
            # trim the common empty top and bottom
            bb = strip.getchannel('A').getbbox()
            strip = strip.crop((0, max(0, bb[1] - PAD), strip.width, min(strip.height, bb[3] + PAD)))
            if name in SOFT:
                strip = soften(strip, THIN.get(name, 1.0))
            elif name in SOFT_PH:
                i0 = 0
                for ph, cnt in phases.items():
                    if ph == SOFT_PH[name]:
                        box = (i0 * cw, 0, (i0 + cnt) * cw, strip.height)
                        part = soften(strip.crop(box))
                        strip.paste(glassy(part) if name in GLASS else part, box[:2])
                    i0 += cnt
            strip.save(os.path.join(od, name + '.png'))
            row[name] = {'path': 'res://assets/art/fx/bosses/%s/%s.png' % (boss, name), 'frames': len(frames),
                         'cell': [cw, strip.height], 'phases': [[k, v] for k, v in phases.items()], 'k': SHEET_K}
            imp = IMPACT.get(boss, {}).get(name)
            if imp:
                row[name]['impact'] = {'kind': imp[0], 'col': imp[1], 'size': imp[2]}
            print('%s/%s: %d frames, cell %dx%d' % (boss, name, len(frames), cw, strip.height))
            if preview:
                os.makedirs(preview, exist_ok=True)
                bg = Image.new('RGBA', strip.size, (50, 50, 60, 255))
                bg.alpha_composite(strip)
                bg.convert('RGB').save(os.path.join(preview, '%s_%s.png' % (boss, name)))
    with open(reg_p, 'w') as f:
        json.dump(reg, f, indent=1, sort_keys=True, ensure_ascii=False)
        f.write('\n')


def main():
    args = sys.argv[1:]
    preview = None
    if '--preview' in args:
        i = args.index('--preview')
        preview = args[i + 1]
        del args[i:i + 2]
    for b in args or list(SPEC):
        build(b, preview)


if __name__ == '__main__':
    main()
