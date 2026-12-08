"""Observations on generated sheets before review (art-director TZ VD-10).

    python3 tools/asset-pipeline/navart/sheet_report.py DIR [OUT.md]

For every <prefix>_<id>_<anim>.png under DIR (magenta #FF00FF background, the
frames left to right) writes one table row:
- figures: how many figures the sheet cuts into;
- height vs idle: the median figure height against the median figure height of
  the same character's idle sheet in the same folder (1.00 = same size);
- inner magenta: share of figure pixels 3 px or more inside the outline that
  are magenta-hued (290-320 degrees), in percent;
- edge magenta: the same for the half-transparent pixels (alpha 0.1-0.9);
- min gap: the smallest gap between neighbouring figures, in px at a sheet
  width of 1774.
It emits observations, never a verdict (CLAUDE.md, helpers). The thresholds a
reviewer checks against are printed at the top of the report: scale within
±10% of idle, magenta under 0.1%, gap at least 40 px. Deterministic.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from frames import key_sheet, figures  # noqa: E402

REF_W = 1774.0
HEADER = """# Sheet observations

Written by `tools/asset-pipeline/navart/sheet_report.py`. Observations only.
Reviewer thresholds (art-director TZ VD-10): height vs idle within 0.90-1.10,
magenta inside the figure (3 px in from the outline) under 0.1%, min gap at least 40 px (at a sheet width of 1774).
Anims that change the figure's height on purpose (death, dive, intro, hang,
stun, down) are compared too; judge them by eye. "edge magenta" counts the
half-transparent outline band, which holds 0.3-0.6% on clean sheets
(anti-aliasing against the key colour): a despill concern, not a redo.

| sheet | figures | height vs idle | inner magenta % | edge magenta % | min gap px |
|---|---|---|---|---|---|
"""


def magenta_share(rgba, inner=False):
    """Percent of figure pixels that are magenta-hued: half transparent ones
    (alpha 0.1-0.9), or with inner=True any pixel 3 px or more inside the
    outline (the edge band always holds some anti-aliasing against #FF00FF;
    a pink patch inside the figure is a real defect)."""
    a = rgba[..., 3] / 255.0
    fig = a > 0.1
    if inner:
        soft = ndimage.binary_erosion(a > 0.5, iterations=3)
    else:
        soft = fig & (a < 0.9)
    if not fig.any():
        return 0.0
    px = rgba[soft][:, :3] / 255.0
    if not len(px):
        return 0.0
    r, g, b = px[:, 0], px[:, 1], px[:, 2]
    mx, mn = px.max(1), px.min(1)
    d = np.where(mx - mn == 0, 1e-6, mx - mn)
    h = np.where(mx == r, ((g - b) / d) % 6.0, np.where(mx == g, (b - r) / d + 2.0, (r - g) / d + 4.0)) * 60.0
    s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0.0)
    n = int(((h >= 290.0) & (h <= 320.0) & (s > 0.25)).sum())
    return 100.0 * n / float(fig.sum())


def measure(path):
    rgba, _ = key_sheet(Image.open(path))
    alpha = rgba[..., 3]
    sl = figures(alpha)
    hs = []
    for s in sl:
        rows = np.where((alpha[s] > 128).any(1))[0]
        if len(rows):
            hs.append(rows.max() - rows.min())
    spans = []
    for s in sl:
        cols = np.where((alpha[s] > 60).any(0))[0]
        if len(cols):
            spans.append((s[1].start + cols.min(), s[1].start + cols.max()))
    gaps = [b[0] - a[1] for a, b in zip(spans, spans[1:])]
    k = REF_W / alpha.shape[1]
    return {
        'n': len(sl),
        'h': float(np.median(hs)) if hs else 0.0,
        'mag': magenta_share(rgba),
        'inner': magenta_share(rgba, True),
        'gap': min(gaps) * k if gaps else None,
    }


def idle_of(name, names):
    """The idle sheet of the longest character prefix of `name`, or None."""
    base = name[:-4]
    parts = base.split('_')
    for i in range(len(parts) - 1, 0, -1):
        cand = '_'.join(parts[:i]) + '_idle.png'
        if cand in names:
            return cand
    return None


def report(src):
    lines = [HEADER]
    for root, _dirs, files in sorted(os.walk(src)):
        names = set(f for f in files if f.endswith('.png'))
        cache = {}
        for f in sorted(names):
            p = os.path.join(root, f)
            if f not in cache:
                cache[f] = measure(p)
            m = cache[f]
            idle = idle_of(f, names)
            rel = '-'
            if idle:
                if idle not in cache:
                    cache[idle] = measure(os.path.join(root, idle))
                ih = cache[idle]['h']
                rel = '%.2f' % (m['h'] / ih) if ih else '-'
            gap = '%d' % m['gap'] if m['gap'] is not None else '-'
            lines.append('| %s | %d | %s | %.3f | %.3f | %s |\n' % (
                os.path.relpath(p, src).replace(os.sep, '/'), m['n'], rel, m['inner'], m['mag'], gap))
    return ''.join(lines)


def main():
    src = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(src, 'sheet-report.md')
    text = report(src)
    with open(out, 'w', encoding='utf-8') as fh:
        fh.write(text)
    print('%s: %d sheets' % (out, text.count('\n') - HEADER.count('\n')))


if __name__ == '__main__':
    main()
