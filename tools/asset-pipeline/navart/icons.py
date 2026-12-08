"""Weapon and sub-weapon icons from the approved «Навь» art (sheet 048):

    python3 tools/asset-pipeline/navart/icons.py

Writes assets/art/icons/weapons/<id>.webp (128 px) for every weapon and
sub-weapon that has a matching painted icon, and
assets/art/icons/weapons/weapon_icons.json {id: res path} read by the weapon
HUD (src/ui/weapon_hud.gd). Deterministic.
"""
import json
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'icons', 'icons_weapons')
OUT = os.path.join(REPO, 'assets', 'art', 'icons', 'weapons')
# painted icons: 0 club, 1 sword, 2 axe, 3 spear, 4 hammer, 5 bow, 6 staff,
# 7 shield, 8 daggers, 9 flail, 10 sickle, 11 double axe
BODY = {'blade': 1, 'spear': 3, 'sickles': 10, 'hammer': 4, 'staff': 6}
BY_ID = {'stick': 0, 'berdysh': 11, 'flail': 9, 'thornmace': 0, 'oslop': 0, 'koromyslo': 6, 'batog': 6,
         'bow': 5, 'crossbow': 5, 'axes': 2, 'javelin': 3, 'spikes': 8}


def main():
    os.makedirs(OUT, exist_ok=True)
    weapons = json.load(open(os.path.join(REPO, 'assets', 'data', 'weapons.json')))
    subs = json.load(open(os.path.join(REPO, 'assets', 'data', 'subweapons.json')))
    pick = {k: BY_ID.get(k, BODY.get(v.get('body', ''))) for k, v in weapons.items() if not k.startswith('_')}
    pick.update({k: BY_ID[k] for k in subs if k in BY_ID})
    meta = {'_note': 'Weapon id -> painted icon (tools/asset-pipeline/navart/icons.py).'}
    done = {}
    for wid, i in sorted(pick.items()):
        if i is None:
            continue
        if i not in done:
            im = Image.open(os.path.join(SRC, '%02d.webp' % i)).convert('RGBA')
            im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())
            im.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, 'icon_%02d.webp' % i), 'WEBP', quality=90)
            done[i] = 'res://assets/art/icons/weapons/icon_%02d.webp' % i
        meta[wid] = done[i]
    with open(os.path.join(OUT, 'weapon_icons.json'), 'w') as f:
        json.dump(meta, f, indent=1)
    print('weapon icons:', len(meta) - 1)


if __name__ == '__main__':
    main()
