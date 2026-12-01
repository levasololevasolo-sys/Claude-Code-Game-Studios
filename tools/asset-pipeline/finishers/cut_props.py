"""Cut the boss finisher prop sheets (OpenCode/Quanteex, flat #FF00FF) into
assets/art/fx/finishers/*.png.

Per sheet: chroma key with despill, the magenta fringe removed (edge pixels take
the colour of the nearest opaque pixel, alpha eroded 1 px), objects split
left to right, each cropped and scaled so its long side is `size` px (about
2.5 texels per world px at its in-game size, so outlines match the hero's),
then an optional value/saturation pass (art bible §4: props no brighter than
the hero's clothes).

Usage: python3 cut_props.py <sheets_dir> <out_dir>
Sheets: see SHEETS below. Design: design/narrative/boss-finishers.md.
"""
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

# sheet file -> [(name or None to skip, long side px, adjust)], left to right.
# adjust = (value mult, saturation mult) or None; an optional 4th = degrees to
# turn the cut piece (PIL, counter-clockwise).
SHEETS = {
    "v2_koschei.png": [("koschei_egg_whole", 64, None), ("koschei_egg", 72, None), ("koschei_needle_whole", 128, None),
                       ("koschei_needle_broken", 128, None), ("koschei_dust", 160, None)],
    "v2_handprops.png": [("kikimora_stone", 80, None), ("likho_stake", 300, None), (None, 0, None)],
    "v2_gorynych_heads.png": [("gorynych_head1", 170, None), ("gorynych_head2", 170, None), ("gorynych_head3", 170, None)],
    "v2_morena_effigy.png": [("morena_effigy", 260, (0.9, 0.85)), ("morena_effigy_burn", 260, (0.9, 0.85))],
    # first-batch sheets kept for the pieces the new ones do not replace
    "fin_kikimora.png": [(None, 0, None), ("kikimora_slime", 220, (0.55, 0.55)), ("kikimora_reeds", 240, (0.7, 0.7))],
    "fin_gorynych.png": [(None, 0, None), ("gorynych_torch", 160, (0.8, 0.8)), (None, 0, None)],
    "fin_morena.png": [(None, 0, None), (None, 0, None), ("morena_sprouts", 120, (0.75, 0.6))],
    # Яга «Сама в печь» (art-requests/boss-intro-finishers, PC 2026-12-01): the oven
    # stands 150 px in game, the brand 55 px
    "yaga_oven.png": [("yaga_oven", 380, (0.9, 0.9))],
    "yaga_oven_cold.png": [("yaga_oven_cold", 380, (0.9, 0.9))],  # after the brand is taken
    # drawn upright; turned to lie flame forward (+x) like the other held props
    "yaga_brand.png": [("yaga_brand", 150, None, -90)],
}


def key_alpha(rgb: np.ndarray) -> np.ndarray:
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    key = np.minimum(r, b) - g
    return np.clip(1.0 - (key - 50.0) / 130.0, 0.0, 1.0)


def dehalo(rgb: np.ndarray, a: np.ndarray) -> tuple:
    """Edge pixels take the colour of the nearest solid pixel; alpha eroded 1 px."""
    solid = a > 0.97
    out = rgb.copy()
    filled = solid.copy()
    for _ in range(6):
        if filled.all():
            break
        acc = np.zeros_like(out)
        cnt = np.zeros(a.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            sh = np.roll(np.roll(filled, dy, 0), dx, 1)
            col = np.roll(np.roll(out, dy, 0), dx, 1)
            acc += col * sh[..., None]
            cnt += sh
        grow = (~filled) & (cnt > 0)
        out[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    am = Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))
    return out, np.asarray(am).astype(np.float32) / 255.0


def components(a: np.ndarray, scale: int = 4, merge: int = 11) -> list:
    m = Image.fromarray(((a > 0.5) * 255).astype(np.uint8))
    small = m.resize((m.width // scale, m.height // scale), Image.BILINEAR).point(lambda v: 255 if v > 20 else 0)
    small = small.filter(ImageFilter.MaxFilter(merge))
    sm = np.asarray(small) > 0
    h, w = sm.shape
    lab = np.zeros((h, w), int)
    n = 0
    out = []
    for y in range(h):
        for x in range(w):
            if sm[y, x] and not lab[y, x]:
                n += 1
                q = deque([(y, x)])
                lab[y, x] = n
                x0 = x1 = x
                cnt = 0
                while q:
                    cy, cx = q.popleft()
                    cnt += 1
                    x0, x1 = min(x0, cx), max(x1, cx)
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < h and 0 <= nx < w and sm[ny, nx] and not lab[ny, nx]:
                            lab[ny, nx] = n
                            q.append((ny, nx))
                if cnt > 150:
                    out.append((x0, n))
    out.sort()
    full = np.asarray(Image.fromarray(lab.astype(np.int32)).resize((m.width, m.height), Image.NEAREST))
    return [full == k for _, k in out]


def adjust(img: Image.Image, v: float, s: float) -> Image.Image:
    a = img.getchannel("A")
    hsv = np.asarray(img.convert("RGB").convert("HSV")).astype(np.float32)
    hsv[..., 1] *= s
    hsv[..., 2] *= v
    rgb = Image.fromarray(np.clip(hsv, 0, 255).astype(np.uint8), "HSV").convert("RGB")
    rgb.putalpha(a)
    return rgb


def main(src: str, out: str) -> None:
    for sheet, items in SHEETS.items():
        try:
            im = Image.open(f"{src}/{sheet}").convert("RGB")
        except FileNotFoundError:
            print("skip (missing)", sheet)
            continue
        rgb = np.asarray(im).astype(np.float32)
        a = key_alpha(rgb)
        # despill what stays: pull red/blue down toward green on keyed edges
        spill = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1], 0, None) * (1.0 - a)
        rgb[..., 0] -= spill
        rgb[..., 2] -= spill
        rgb, a = dehalo(np.clip(rgb, 0, 255), a)
        comps = components(a)
        print(sheet, "objects", len(comps))
        for mask, it in zip(comps, items):
            name, size, adj = it[:3]
            turn = it[3] if len(it) > 3 else 0
            if name is None:
                continue
            rgba = np.dstack([rgb, np.where(mask, a, 0.0) * 255.0]).clip(0, 255).astype(np.uint8)
            img = Image.fromarray(rgba, "RGBA")
            img = img.crop(img.getbbox())
            k = size / max(img.size)
            img = img.resize((max(1, round(img.width * k)), max(1, round(img.height * k))), Image.LANCZOS)
            if adj:
                img = adjust(img, *adj)
            if turn:
                img = img.rotate(turn, expand=True)
            img.save(f"{out}/{name}.png")
            print("  ", name, img.size)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
