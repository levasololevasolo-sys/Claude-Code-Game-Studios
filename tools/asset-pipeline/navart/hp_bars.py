"""Painted health bars of the enemies and bosses from the approved «Навь» HUD
art (sheets ui_panels 05, ui_hud 05, ui_hud_v3 09):

    python3 tools/asset-pipeline/navart/hp_bars.py

Each bar becomes three layers, drawn back to front by HpBarArt
(src/ui/hp_bar_art.gd):

  * <name>_back.webp   the whole frame, its trough painted dark (empty bar);
  * <name>_fill.webp   the painted fill strip in grey (tinted in game by the
                       bar colour; light ghost of the part just lost the same);
  * <name>_front.webp  the frame with the fill cut out (rails, skulls and
                       ornaments over the fill's ends).

Writes assets/art/ui/hpbar/ and hpbar.json {name: {back, fill, front,
size [w, h], fill_rect [x, y, w, h] px of the texture, centre [x0, x1] px of
the centre ornament}}. The ends and the centre ornament keep their shape; the
rails between them stretch to any bar length. Bars:

  * mob   the hero's carved log bar with the diamond caps, small (rank and file
          and elites, over the head in the world);
  * mini  the stone bar with the skull ends and the crest (mini bosses);
  * boss  the long mossy bar with the skulls and the knot clasps (bosses).

Deterministic.
"""
import json
import os

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
SRC = os.path.join(REPO, 'assets', 'art', 'navart', 'ui')
OUT = os.path.join(REPO, 'assets', 'art', 'ui', 'hpbar')

# name: (sheet, piece, row of a stacked piece or None, out width px,
#        fill rect in source px (x0, y0, x1, y1), clean red span x0..x1 for the strip,
#        dark trough already painted in the rect (taken as fill too),
#        centre ornament x0..x1 in OUT px that is never stretched, or None)
BARS = {
    'mob': ('ui_panels', 5, 0, 288, (104, 27, 778, 80), (118, 766), False, None),
    'mini': ('ui_hud', 5, None, 960, (100, 66, 553, 114), (112, 540), False, (350, 612)),
    'boss': ('ui_hud_v3', 9, None, 1280, (204, 78, 1317, 157), (236, 770), True, (598, 682)),
}


def load(sheet, i, row):
    """The source piece; the fill rects of BARS are in its px (a stacked piece:
    in px of its row as the menu skin's splitter cuts it)."""
    im = Image.open(os.path.join(SRC, sheet, '%02d.webp' % i)).convert('RGBA')
    if row is None:
        return im
    import ui  # the stacked-piece splitter of the menu skin
    return ui.rows(ui.load(sheet, i))[row]


def fill_mask(a, rect, dark_trough):
    """Bool mask of the fill pixels inside rect (the painted red, plus the dark
    painted trough when the bar has one), grown 1 px so no red rim is left on
    the frame layer."""
    x0, y0, x1, y1 = rect
    r, g, b, al = (a[..., i].astype(int) for i in range(4))
    red = (r > 70) & (r > g * 1.3) & (r > b * 1.3) & (al > 160)
    m = red.copy()
    if dark_trough:
        lum = 0.3 * r + 0.59 * g + 0.11 * b
        m |= (lum < 70) & (r >= b) & (al > 200)
    inside = np.zeros_like(m)
    inside[y0:y1, x0:x1] = True
    m &= inside
    # close small holes (specks of light paint in the fill)
    img = Image.fromarray((m * 255).astype(np.uint8))
    img = img.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(3))
    m = (np.asarray(img) > 127) & inside
    return m


def strip(a, rect, span):
    """The painted fill as a grey strip of the rect's size: the clean red span
    of the source (no ornament over it), mirror-tiled to the rect width,
    brightness kept, hue dropped."""
    x0, y0, x1, y1 = rect
    seg = a[y0:y1, span[0]:span[1], :3].astype(float)
    parts, n, flip = [], 0, False
    while n < x1 - x0:
        parts.append(seg[:, ::-1] if flip else seg)
        n += seg.shape[1]
        flip = not flip
    s = np.concatenate(parts, axis=1)[:, :x1 - x0]
    lum = s[..., 0] * 0.75 + s[..., 1] * 0.2 + s[..., 2] * 0.05
    # the brightest paint goes to white, the mean to ~0.72: the tint keeps
    # the painted shading (top light, darker lower lip, brush streaks)
    hi = np.percentile(lum, 99.5)
    g = np.clip(lum / max(hi, 1.0), 0.0, 1.0)
    g = np.clip(0.72 + (g - g.mean()) * 1.6, 0.0, 1.0) * 255.0
    im = Image.fromarray(g.astype(np.uint8))
    return Image.merge('RGB', (im, im, im))


def build(name, spec):
    sheet, piece, row, out_w, rect, span, dark, centre = spec
    src = load(sheet, piece, row)
    a = np.asarray(src).copy()
    m = fill_mask(a, rect, dark)
    x0, y0, x1, y1 = rect
    fill = strip(a, rect, span)
    fa = np.asarray(fill).astype(float)
    # back: the fill pixels become the dark trough (the strip, dimmed and warmed)
    back = a.copy()
    trough = np.zeros((y1 - y0, x1 - x0, 3))
    g = fa[..., 0] / 255.0
    trough[..., 0] = 26 + 30 * g
    trough[..., 1] = 14 + 16 * g
    trough[..., 2] = 12 + 12 * g
    sub = back[y0:y1, x0:x1]
    mm = m[y0:y1, x0:x1]
    sub[mm, :3] = trough[mm].astype(np.uint8)
    sub[mm, 3] = 255
    # front: the frame without the fill (soft 1 px edge)
    front = a.copy()
    fm = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
    front[..., 3] = (front[..., 3].astype(float) * (1.0 - np.asarray(fm) / 255.0)).astype(np.uint8)
    k = out_w / src.width
    out_h = max(1, round(src.height * k))
    os.makedirs(OUT, exist_ok=True)
    files = {}
    for part, im in (('back', Image.fromarray(back)), ('front', Image.fromarray(front)), ('fill', fill)):
        if part == 'fill':
            im = im.resize((max(1, round((x1 - x0) * k)), max(1, round((y1 - y0) * k))), Image.LANCZOS)
        else:
            im = im.resize((out_w, out_h), Image.LANCZOS)
        p = os.path.join(OUT, '%s_%s.webp' % (name, part))
        im.save(p, 'WEBP', quality=92)
        files[part] = 'res://assets/art/ui/hpbar/%s_%s.webp' % (name, part)
    files['size'] = [out_w, out_h]
    mid = round((x0 + x1) * 0.5 * k)
    files['centre'] = list(centre) if centre else [mid, mid]
    files['fill_rect'] = [round(x0 * k, 2), round(y0 * k, 2), round((x1 - x0) * k, 2), round((y1 - y0) * k, 2)]
    return files


def main():
    import sys
    sys.path.insert(0, HERE)
    meta = {'_note': 'Painted health bars (tools/asset-pipeline/navart/hp_bars.py): back / fill / front layers, '
                     'fill_rect in px of the back texture. Read by HpBarArt (src/ui/hp_bar_art.gd).'}
    for name, spec in BARS.items():
        meta[name] = build(name, spec)
    with open(os.path.join(OUT, 'hpbar.json'), 'w') as f:
        json.dump(meta, f, indent=1)
    print('hp bars:', ' '.join('%s %dx%d' % (n, *meta[n]['size']) for n in BARS))


if __name__ == '__main__':
    main()
