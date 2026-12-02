"""The outpost NPCs' painted frames from the PC (order Н3, claude/local-art
0f475c0b) into their npc_drawn sheets.

    python3 tools/asset-pipeline/navart/npc_frames.py

In:  assets/art/incoming/npc/<id>/<id>_{idle,talk,react}.png, already in the
     registry's layout (cell x cols by rows, feet on the cell origin, facing
     right, transparent).
Out: assets/art/sprites/npc_drawn/<id>/<id>_<anim>.png, replacing the puppets
     npcs.py made from one painted figure (those ids are in npcs.FRAMED now).
     Морена gets her own sheets instead of Сова's tinted ones (БС-5 stand-in):
     her registry row drops the tint.
Checks each sheet's size against the registry row. Deterministic.
"""
import json
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'npc')
OUT = os.path.join(REPO, 'assets', 'art', 'sprites', 'npc_drawn')
REG = os.path.join(OUT, 'npc_drawn.json')
NPCS = ['dolya', 'potap', 'sova', 'bayun', 'chur', 'ofenya', 'morena']
ANIMS = ['idle', 'talk', 'react']


def main():
    reg = json.load(open(REG, encoding='utf-8'))
    for name in NPCS:
        row = reg['npcs'][name]
        cw, ch = row['cell']
        os.makedirs(os.path.join(OUT, name), exist_ok=True)
        for anim in ANIMS:
            m = row['anims'][anim]
            im = Image.open(os.path.join(SRC, name, '%s_%s.png' % (name, anim))).convert('RGBA')
            want = (cw * m['cols'], ch * m['rows'])
            assert im.size == want, '%s %s: %s, registry wants %s' % (name, anim, im.size, want)
            rel = '%s/%s_%s.png' % (name, name, anim)
            im.save(os.path.join(OUT, rel), optimize=True)
            m['sheet'] = rel
        row.pop('tint', None)
        if name == 'morena':
            row['_note'] = 'Морена at the Застава: her own painted frames (PC, npc_frames.py).'
    with open(REG, 'w', encoding='utf-8') as f:
        json.dump(reg, f, indent=1, ensure_ascii=False)
        f.write('\n')
    print('npc frames:', ' '.join(NPCS))


if __name__ == '__main__':
    main()
