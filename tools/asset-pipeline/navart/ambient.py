"""Small living things of the levels from the approved «Навь» art (sheets
152-156):

    python3 tools/asset-pipeline/navart/ambient.py

Writes assets/art/critters/<species>_<nn>.webp and assets/art/critters/
critters.json: {"species": {name: {kind ground|bird|flyer, h px tall in the
world, idle: [res paths], move: [res paths]}}, "<location>": {"surface":
[names], "cave": [names]}} read by Critters (src/world/critters.gd). The art
faces right. Deterministic.
"""
import json
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'ambient')
OUT = os.path.join(REPO, 'assets', 'art', 'critters')
RES = 'res://assets/art/critters/'

# name -> (sheet, kind, world height px, idle pieces, move pieces, flip: art faces left)
SPECIES = {
    'frog': ('ambient_swamp_life', 'ground', 16, [0, 1], [2], False),
    'heron': ('ambient_swamp_life', 'bird', 44, [4, 5, 7], [6], False),
    'dragonfly': ('ambient_swamp_life', 'flyer', 12, [8, 9], [8, 9], False),
    'crow': ('ambient_forest_life', 'bird', 20, [0, 1], [2, 3], False),
    'hare': ('ambient_forest_life', 'ground', 24, [10, 11], [12, 13], False),
    'squirrel': ('ambient_forest_life', 'ground', 18, [8], [9], False),
    'moth': ('ambient_forest_life', 'flyer', 12, [14, 15, 16], [14, 15, 16], False),
    'stoat': ('ambient_frost_fx', 'ground', 16, [24, 25], [26, 27], False),
    'snow_owl': ('ambient_frost_fx', 'bird', 26, [20], [21, 22, 23], False),
    'rat': ('ambient_cave_life', 'ground', 11, [24], [24, 25, 26, 27], False),
    'beetle': ('ambient_cave_life', 'ground', 10, [28], [28, 29, 30, 31], False),
}
PLACES = {
    'swamp': {'surface': ['frog', 'heron', 'dragonfly'], 'cave': ['rat', 'beetle']},
    'forest': {'surface': ['crow', 'hare', 'squirrel', 'moth'], 'cave': ['rat', 'beetle', 'moth']},
    'frost': {'surface': ['stoat', 'snow_owl', 'crow'], 'cave': ['rat', 'beetle']},
    'hub': {'surface': ['crow', 'squirrel'], 'cave': ['rat']},
    'bridge': {'surface': ['crow', 'rat', 'beetle'], 'cave': ['rat', 'beetle']},
    'koschei': {'surface': ['crow', 'rat', 'moth'], 'cave': ['rat', 'beetle']},
}
SIDE = 160


def piece(sheet, i, flip):
    im = Image.open(os.path.join(SRC, sheet, '%02d.webp' % i)).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    k = min(1.0, SIDE / max(im.size))
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    meta = {'_note': 'Level critters (tools/asset-pipeline/navart/ambient.py), read by Critters. Art faces right.',
            'species': {}}
    for name, (sheet, kind, h, idle, move, flip) in SPECIES.items():
        paths = {}
        for i in sorted(set(idle + move)):
            fn = '%s_%02d.webp' % (name, i)
            piece(sheet, i, flip).save(os.path.join(OUT, fn), 'WEBP', quality=90)
            paths[i] = RES + fn
        meta['species'][name] = {'kind': kind, 'h': h, 'idle': [paths[i] for i in idle], 'move': [paths[i] for i in move]}
    meta.update(PLACES)
    with open(os.path.join(OUT, 'critters.json'), 'w') as f:
        json.dump(meta, f, indent=1)
    print('critters:', len(SPECIES))


if __name__ == '__main__':
    main()
