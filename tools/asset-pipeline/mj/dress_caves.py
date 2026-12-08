"""Cave set dressing of the bridge and Koschei locations, drawn in Midjourney.

Their cave lists in assets/art/dress/dress.json were copies of the surface
lists (navart/dress.py cuts both from one sheet), so a cave room showed the same
lanterns and banners as the open air. Owner 2026-12-08: add variety. Each
location now has its own underground pieces:

  assets/art/incoming/mj/dress/<loc>_<n>.png   floor props, five in a row
  assets/art/incoming/mj/dress/<loc>_ceil.png  props hanging from the ceiling

on a flat magenta background. Every separate object becomes
assets/art/dress/<loc>/cave_NN.webp (at most MAX px), and the location's
"cave" list in dress.json is replaced: floor pieces stand on floor runs,
ceiling pieces carry "place": "ceiling" (LevelDecor.place_of). Old cave_NN
files past the new count are removed. Other locations and keys of dress.json
stay as they are.

    python3 tools/asset-pipeline/mj/dress_caves.py [loc ...]

Deterministic.
"""
import glob
import json
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mj_key  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'incoming', 'mj', 'dress')
OUT = os.path.join(REPO, 'assets', 'art', 'dress')
MAX = 360
MIN_AREA = 6000      # px of a piece in the render (smaller bits are crumbs)
LOCS = ['bridge', 'koschei']
# Pieces left out, by sheet and left-to-right index after the cut: a set piece
# must not read as something the hero can use. A cauldron reads as a breakable
# pot, barrels as breakable barrels (LevelDecor.BREAK_KINDS), a stone coffin as
# a chest, a heap of round shields as a heap of coins, a glowing lava pool as a
# hazard; a cobweb keeps a magenta cast from the key.
DROP = {
    'bridge_1.png': [2],       # cauldron
    'bridge_2.png': [3],       # lava pool
    'bridge_3.png': [2],       # heap of shields
    'koschei_1.png': [0, 3],   # stone coffin, cauldron
    'koschei_2.png': [2],      # barrels
    'koschei_ceil.png': [3],   # cobweb with roots
}
NOTE = (' Cave sets of bridge and koschei (owner 2026-12-08, more variety): their own'
        ' underground pieces drawn in Midjourney (tools/asset-pipeline/mj/dress_caves.py),'
        ' no longer copies of the surface sets.')


def cut(path):
    rgba = mj_key.key(mj_key.above_ground(Image.open(path)), gradient=True, near=8.0, far=24.0, min_blob=200, holes=0.00002, hue_shadow=None)
    out = []
    for p in mj_key.pieces(rgba, min_area=0.0, join=5):
        if (p[..., 3] > 40).sum() < MIN_AREA:
            continue
        out.append(mj_key.fit(p, MAX, MAX))
    return out


def build(loc):
    floor = sorted(f for f in glob.glob(os.path.join(SRC, loc + '_*.png')) if not f.endswith('_ceil.png'))
    ceil = os.path.join(SRC, loc + '_ceil.png')
    rows = []
    n = 0
    d = os.path.join(OUT, loc)
    for path, place in [(f, None) for f in floor] + ([(ceil, 'ceiling')] if os.path.exists(ceil) else []):
        drop = DROP.get(os.path.basename(path), [])
        for i, im in enumerate(cut(path)):
            if i in drop:
                continue
            name = 'cave_%02d.webp' % n
            im.save(os.path.join(d, name), 'WEBP', quality=92, method=6)
            row = {'file': 'res://assets/art/dress/%s/%s' % (loc, name), 'w': im.width, 'h': im.height}
            if place:
                row['place'] = place
            rows.append(row)
            n += 1
    for old in glob.glob(os.path.join(d, 'cave_*.webp')):
        if int(os.path.basename(old)[5:7]) >= n:
            os.remove(old)
            if os.path.exists(old + '.import'):
                os.remove(old + '.import')
    return rows


def main(locs):
    path = os.path.join(OUT, 'dress.json')
    meta = json.load(open(path, encoding='utf-8'))
    for loc in locs or LOCS:
        meta[loc]['cave'] = build(loc)
        print(loc, len(meta[loc]['cave']), 'cave pieces')
    if NOTE.strip() not in meta.get('_note', ''):
        meta['_note'] = meta.get('_note', '') + NOTE
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
        f.write('\n')


if __name__ == '__main__':
    main(sys.argv[1:])
