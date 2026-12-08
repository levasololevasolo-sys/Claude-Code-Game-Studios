"""One moon per location (thread «Дорисовать фоны локаций до уровня эталона»,
ТЗ level-review-2026-11-30 LR-30): the far backdrop layers each had a moon
painted in, so two tiles on screen showed two moons and none could carry a halo
or light the darkness. This script

1. finds the painted moon of every far_*.webp (the brightest round blob in the
   upper half; a blood-red pass for Калинов мост),
2. cuts one moon per location into assets/art/backgrounds/<loc>/moon.webp
   (RGBA, soft round edge), from the source named in MOON_SRC, recoloured for
   the locations that ask for their own tone (Кощей: lilac, waning; Морена:
   icy, small, behind the aurora),
3. paints the moon out of every far_*.webp (OpenCV Telea inpainting over the
   disc and its glow), so the game lays the single moon of moon.webp on its
   own slow parallax layer (Backdrop "moon" layer, visuals.json).

Run once on the original art (it is in git history before this change):
    python3 tools/asset-pipeline/navart/moon_layer.py
A far image without a moon is left as it is. To re-cut the moons after the
far art is painted out, put the original far images in <dir>/<loc>/ and run
    python3 tools/asset-pipeline/navart/moon_layer.py --cut-only <dir> Needs numpy, scipy, Pillow, opencv-python-headless.
"""
import glob
import os

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
BG = os.path.join(ROOT, "assets", "art", "backgrounds")

# Location -> (far image the moon is cut from, recolour). Recolour None keeps
# the painted colours; else (rgb multiplier, waning shadow share 0..1).
MOON_SRC = {
    "swamp": ("swamp/far_1.webp", None),
    "forest": ("forest/far_1.webp", ((0.84, 1.0, 1.02), 0.0)),
    "bridge": ("bridge/far_2.webp", None),
    "koschei": ("swamp/far_1.webp", ((0.9, 0.84, 1.12), 0.55)),
    "frost": ("forest/far_2.webp", ((1.08, 1.22, 1.36), 0.0)),
}


# Mid layers that have a painted moon of their own (alpha art: the moon is
# cut out of the alpha too).
MID_MOONS = ["bridge/mid_1.webp"]


def find(rgb, red_top=0.35):
    """(cx, cy, r) in px of the painted moon of `rgb` (H x W x 3, 0..1), or None.
    red_top: share of the height the red-moon pass searches."""
    h, w, _ = rgb.shape
    top = rgb[: int(h * 0.5)]
    lum = top @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    sat = top.max(axis=2) - top.min(axis=2)
    thr = max(0.55, float(np.percentile(lum, 99.7)) * 0.85)
    window = (sat > 0.45) & (top[..., 0] > top[..., 2]) & (top[..., 1] > top[..., 2]) & (lum < 0.8)
    mask = ndimage.binary_closing((lum > thr) & ~window, iterations=3)
    best = _best_disc(mask, h, 0.05, 0.2)
    if best is None:
        red = top[..., 0] - 0.5 * (top[..., 1] + top[..., 2])
        m = (red > 0.35) & (top[..., 0] > 0.6)
        m[int(h * red_top):] = False
        best = _best_disc(ndimage.binary_closing(m, iterations=3), h, 0.04, 0.15, round_min=0.0, fill_min=0.0)
    return best


def _best_disc(mask, h, r_min, r_max, round_min=0.6, fill_min=0.5):
    lab, n = ndimage.label(mask)
    best = None
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab == i)
        bw = np.ptp(xs) + 1
        bh = np.ptp(ys) + 1
        r = 0.5 * max(bw, bh)
        if r < h * r_min or r > h * r_max:
            continue
        if min(bw, bh) / max(bw, bh) < round_min or len(xs) / (bw * bh) < fill_min:
            continue
        if best is None or len(xs) > best[3]:
            best = (float(xs.mean()), float(ys.mean()), float(r), len(xs))
    return None if best is None else best[:3]


def cut(path, recolour):
    im = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0
    m = find(im)
    if m is None:
        raise SystemExit("no moon in " + path)
    cx, cy, r = m
    pad = int(r * 1.15)
    x0, y0 = int(cx) - pad, int(cy) - pad
    crop = im[max(y0, 0): y0 + 2 * pad, max(x0, 0): x0 + 2 * pad].copy()
    hh, ww, _ = crop.shape
    yy, xx = np.mgrid[0:hh, 0:ww]
    d = np.hypot(xx - (cx - max(x0, 0)), yy - (cy - max(y0, 0))) / r
    alpha = np.clip((1.04 - d) / 0.08, 0.0, 1.0)
    if recolour is not None:
        mul, wane = recolour
        lum = crop @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
        crop = np.clip(lum[..., None] * np.array(mul, dtype=np.float32) * 1.05, 0.0, 1.0)
        if wane > 0.0:
            # A darker disc slid over the right side: a waning moon.
            d2 = np.hypot(xx - (cx - max(x0, 0)) - r * (2.0 - 2.0 * wane), yy - (cy - max(y0, 0))) / r
            shade = np.clip((1.0 - d2) / 0.1, 0.0, 1.0)
            alpha = alpha * (1.0 - shade)
    rgba = np.dstack([crop, alpha])
    return Image.fromarray((rgba * 255.0 + 0.5).astype(np.uint8), "RGBA")


def paint_out(path):
    src = Image.open(path).convert("RGBA")
    rgba = np.asarray(src)
    rgb = rgba[..., :3].astype(np.float32) / 255.0
    m = find(rgb)
    if m is None:
        return False
    cx, cy, r = m
    mask = np.zeros(rgb.shape[:2], np.uint8)
    cv2.circle(mask, (int(round(cx)), int(round(cy))), int(r * 1.45), 255, -1)
    bgr = cv2.cvtColor(rgba[..., :3], cv2.COLOR_RGB2BGR)
    out = cv2.inpaint(bgr, mask, int(r * 0.6), cv2.INPAINT_TELEA)
    # Soften the filled disc into its surroundings.
    soft = cv2.GaussianBlur(out, (0, 0), r * 0.25)
    k = cv2.GaussianBlur(mask.astype(np.float32) / 255.0, (0, 0), r * 0.2)[..., None]
    out = (out * (1.0 - k) + soft * k).astype(np.uint8)
    res = np.dstack([cv2.cvtColor(out, cv2.COLOR_BGR2RGB), rgba[..., 3]])
    Image.fromarray(res, "RGBA").save(path, "WEBP", quality=92, method=6)
    return True


def paint_out_alpha(path):
    """Paints the moon out of an alpha layer: colour and alpha both inpainted."""
    src = Image.open(path).convert("RGBA")
    rgba = np.asarray(src)
    rgb = rgba[..., :3].astype(np.float32) / 255.0
    lum_ok = rgba[..., 3] > 128
    m = find(rgb * lum_ok[..., None], red_top=0.5)
    if m is None:
        return False
    cx, cy, r = m
    mask = np.zeros(rgb.shape[:2], np.uint8)
    cv2.circle(mask, (int(round(cx)), int(round(cy))), int(r * 1.3), 255, -1)
    bgr = cv2.cvtColor(np.ascontiguousarray(rgba[..., :3]), cv2.COLOR_RGB2BGR)
    out = cv2.inpaint(bgr, mask, int(r * 0.6), cv2.INPAINT_TELEA)
    a = cv2.inpaint(np.ascontiguousarray(rgba[..., 3]), mask, int(r * 0.6), cv2.INPAINT_TELEA)
    res = np.dstack([cv2.cvtColor(out, cv2.COLOR_BGR2RGB), a])
    Image.fromarray(res, "RGBA").save(path, "WEBP", quality=92, method=6)
    return True


def main(src_dir=BG, cut_only=False):
    for loc, (src, recolour) in MOON_SRC.items():
        p = os.path.join(src_dir, src)
        dst = os.path.join(BG, loc, "moon.webp")
        cut(p, recolour).save(dst, "WEBP", quality=95, method=6)
        print("moon", loc, "<-", src)
    if cut_only:
        return
    for p in sorted(glob.glob(os.path.join(BG, "*", "far_*.webp"))):
        if os.path.basename(os.path.dirname(p)) == "hub":
            continue  # Застава keeps its sunset sky
        print("painted out" if paint_out(p) else "no moon   ", os.path.relpath(p, ROOT))
    for rel in MID_MOONS:
        p = os.path.join(BG, rel)
        print("painted out" if paint_out_alpha(p) else "no moon   ", os.path.relpath(p, ROOT))


if __name__ == "__main__":
    import sys
    # --cut-only <dir>: re-cut the moons from far images that still have their
    # painted moon (e.g. `git show` of the original art into <dir>/<loc>/).
    if len(sys.argv) == 3 and sys.argv[1] == "--cut-only":
        main(sys.argv[2], True)
    else:
        main()
