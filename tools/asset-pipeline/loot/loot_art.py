"""Floor art of every weapon drop (bug 13, location bugs 2026-12-08).

A WeaponDrop drew the hero's held body (weapons_drawn/): a subweapon has no
body, so every bow, bomb or trap lay on the floor as the ink stick, and the
staff body is a bare pole. This script lays out one painted piece per weapon
id in assets/art/props/loot/<id>.webp and the map loot_art.json:

  - the approved weapon sheets (assets/art/navart/weapons/, art drop 091-094:
    three tiers of each kind, plain / iron / glowing), the tier picked by the
    weapon's rarity (c -> 0, r -> 1, e / l -> 2);
  - Midjourney renders keyed off their flat background (MJ map: the bomb);
  - the framed subweapon icons (assets/art/icons/weapons/sub_*.webp) for the
    kinds the sheets do not hold: the frame is cut off and the dark plate
    behind the object is keyed out (flood fill from the border).

Run from the repo root: python3 tools/asset-pipeline/loot/loot_art.py
"""
import json
import os
from collections import deque

from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
NAV = os.path.join(ROOT, "assets/art/navart/weapons")
ICONS = os.path.join(ROOT, "assets/art/icons/weapons")
OUT = os.path.join(ROOT, "assets/art/props/loot")

# weapon id -> (sheet, piece) for the painted sheets
SHEET = {
    # main weapons (weapons.json)
    "stick": ("weapons_main_1", 0), "thornmace": ("weapons_main_1", 1), "oslop": ("weapons_main_1", 2),
    "flail": ("weapons_main_1", 4),
    "chekan": ("weapons_main_1", 7),
    "berdysh": ("weapons_main_1", 10),
    "blade": ("weapons_main_2", 0), "ringsword": ("weapons_main_2", 1), "perunsword": ("weapons_main_2", 2),
    "ragesword": ("weapons_main_2", 4),
    "spear": ("weapons_main_2", 6), "arrowspear": ("weapons_main_2", 7), "velesspear": ("weapons_main_2", 8),
    "thunderpike": ("weapons_main_2", 8),
    "hammer": ("weapons_main_2", 9), "jumphammer": ("weapons_main_2", 10),
    "staff": ("weapons_secondary_2", 2), "koromyslo": ("weapons_secondary_2", 2), "batog": ("weapons_secondary_2", 3),
    # subweapons (subweapons.json)
    "bow": ("weapons_secondary_1", 0), "crossbow": ("weapons_secondary_1", 4),
    "axes": ("weapons_secondary_1", 7), "spikes": ("weapons_secondary_1", 10),
    "javelin": ("weapons_main_2", 6), "sling": ("weapons_secondary_2", 7),
}
# weapon id -> framed icon (the plate keyed out)
ICON = {k: "sub_%s.webp" % k for k in ["beartrap", "totem", "boltwand", "windflute", "navbell"]}
# weapon id -> Midjourney render on a flat key colour (assets/art/incoming/mj/,
# owner 2026-12-08: the bomb read as a set-dressing pot), keyed by mj/mj_key.py
MJ = {"bomb": "bomb.png"}
# icons whose plate also shows through holes in the object
HOLES = {"beartrap"}
# The sickles keep the drawn body the hero holds (weapons_drawn/sickles.png).

FRAME = 17      # icon frame width, px (128 px icon)
KEY_DIST = 24   # colour distance that still counts as the plate


def _dist(a, b):
    return sum((int(x) - int(y)) ** 2 for x, y in zip(a[:3], b[:3])) ** 0.5


def _plate(c, plate):
    """True for a pixel of the dark purple plate: near its median colour, or
    any dark violet (the plate is painted with a mottled texture)."""
    r, g, b = int(c[0]), int(c[1]), int(c[2])
    return _dist(c, plate) <= KEY_DIST or (b >= r + 8 and b >= g + 18 and b < 140)


def key_icon(path, holes=False):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    im = im.crop((FRAME, FRAME, w - FRAME, h - FRAME))
    w, h = im.size
    px = im.load()
    seen = [[False] * h for _ in range(w)]
    q = deque()
    for x in range(w):
        q.append((x, 0)); q.append((x, h - 1))
    for y in range(h):
        q.append((0, y)); q.append((w - 1, y))
    border = [px[x, y] for x, y in list(q)]
    border.sort(key=lambda c: c[0] + c[1] + c[2])
    plate = border[len(border) // 2]
    while q:
        x, y = q.popleft()
        if x < 0 or y < 0 or x >= w or y >= h or seen[x][y]:
            continue
        seen[x][y] = True
        if not _plate(px[x, y], plate):
            continue
        px[x, y] = (0, 0, 0, 0)
        q.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    if holes:  # plate seen through the object (the open trap's jaws)
        for x in range(w):
            for y in range(h):
                if _plate(px[x, y], plate):
                    px[x, y] = (0, 0, 0, 0)
    # soften the cut edge by one px
    a = im.split()[3].filter(ImageFilter.GaussianBlur(0.6))
    im.putalpha(a)
    return im.crop(im.getbbox())


def main():
    os.makedirs(OUT, exist_ok=True)
    out = {"_note": "Weapon id -> floor art of its drop (tools/asset-pipeline/loot/loot_art.py); a missing id draws its held body."}
    for wid, (sheet, i) in sorted(SHEET.items()):
        im = Image.open(os.path.join(NAV, sheet, "%02d.webp" % i)).convert("RGBA")
        im = im.crop(im.getbbox())
        # a long piece fits 160 px wide, a tall one 120 px tall (2x the drawn size)
        k = min(160.0 / im.width, 120.0 / im.height, 1.0)
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
        im.save(os.path.join(OUT, "%s.webp" % wid), lossless=False, quality=92)
        out[wid] = "res://assets/art/props/loot/%s.webp" % wid
    for wid, f in sorted(ICON.items()):
        im = key_icon(os.path.join(ICONS, f), wid in HOLES)
        im.save(os.path.join(OUT, "%s.webp" % wid), lossless=False, quality=92)
        out[wid] = "res://assets/art/props/loot/%s.webp" % wid
    import sys
    sys.path.insert(0, os.path.join(ROOT, "tools/asset-pipeline/mj"))
    import mj_key
    for wid, f in sorted(MJ.items()):
        rgba = mj_key.trim(mj_key.key(Image.open(os.path.join(ROOT, "assets/art/incoming/mj", f)), min_blob=30))
        im = mj_key.fit(rgba, 160, 120)
        im.save(os.path.join(OUT, "%s.webp" % wid), lossless=False, quality=92)
        out[wid] = "res://assets/art/props/loot/%s.webp" % wid
    with open(os.path.join(OUT, "loot_art.json"), "w", encoding="utf-8") as fh:
        json.dump(out, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    print("wrote %d pieces" % (len(out) - 1))


if __name__ == "__main__":
    main()
