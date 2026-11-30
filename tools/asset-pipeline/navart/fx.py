"""Painted hit and death effects from the approved «Навь» art (sheets 096-102):

    python3 tools/asset-pipeline/navart/fx.py

Writes assets/art/fx/painted/<set>_<nn>.webp and assets/art/fx/painted.json:
{"hit": {material: [res paths]}, "pool": {material: [...]}, "puff": {material:
[...]}, "parry": [...], "hero_hurt": [...]}. Read by VfxSprites (src/vfx/
vfx_sprites.gd), which pops a splash on a hit, leaves a pool on the floor
after a kill and flashes the parry. Materials as in vfx.json. Deterministic.
"""
import json
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'fx')
OUT = os.path.join(REPO, 'assets', 'art', 'fx', 'painted')
RES = 'res://assets/art/fx/painted/'

# sheet -> piece numbers, per use and material
PLAN = {
    'hit': {
        'flesh': ('vfx_blood_red', [6, 8, 9, 10, 11, 12]),
        'undead': ('vfx_blood_green', [3, 5, 6, 7, 8]),
        'bone': ('vfx_bones', [10, 12, 16]),
        'wood': ('vfx_sparks', [18, 19, 20, 22]),
        'ice': ('vfx_sparks', [23, 24, 28, 29]),
        'metal': ('vfx_sparks', [0, 1, 2, 3, 4, 5]),
    },
    'pool': {
        'flesh': ('vfx_blood_pools', [0, 1, 2, 3, 4]),
        'undead': ('vfx_blood_green', [18, 19, 20, 21, 22, 23]),
        'bone': ('vfx_bones', [27, 28, 29, 30, 31]),
        'ice': ('vfx_spirit_death', [12]),
    },
    'puff': {
        'bone': ('vfx_bones', [17, 20]),
        'ice': ('vfx_spirit_death', [5]),
        'wood': ('vfx_slashes', [18, 19, 20]),
    },
    'parry': ('vfx_sparks', [6, 7, 8, 9, 10]),
    'hero_hurt': ('vfx_blood_red', [8, 10, 12]),
}
SIDE = 256
# Uses that pop in the air: their dark ink rim is faded and the edge feathered
# (boss_fx.soften), so a hit flashes and dissolves instead of reading as a
# sticker. The floor pools keep their ink: they lie on the ground.
SOFT = {'hit', 'puff', 'parry', 'hero_hurt'}


def piece(sheet, i):
    im = Image.open(os.path.join(SRC, sheet, '%02d.webp' % i)).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 20 else 0).getbbox())
    k = min(1.0, SIDE / max(im.size))
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def write(sheet, nums, soft=False):
    out = []
    for i in nums:
        name = '%s_%02d.webp' % (sheet.replace('vfx_', ''), i)
        path = os.path.join(OUT, name)
        im = piece(sheet, i)
        if soft:
            import sys
            sys.path.insert(0, HERE)
            from boss_fx import soften
            im = soften(im)
        im.save(path, 'WEBP', quality=88)
        out.append(RES + name)
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    meta = {'_note': 'Painted hit / death effects (tools/asset-pipeline/navart/fx.py), read by VfxSprites.'}
    for use, spec in PLAN.items():
        if isinstance(spec, dict):
            meta[use] = {m: write(*s, soft=use in SOFT) for m, s in spec.items()}
        else:
            meta[use] = write(*spec, soft=use in SOFT)
    with open(os.path.join(REPO, 'assets', 'art', 'fx', 'painted.json'), 'w') as f:
        json.dump(meta, f, indent=1)
    print('painted fx:', len(os.listdir(OUT)))


if __name__ == '__main__':
    main()
