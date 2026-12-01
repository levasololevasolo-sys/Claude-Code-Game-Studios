"""One-way platform art from a location's floor edge strip (owner 2026-11-30:
hanging platforms were flat grey bars; they should read as real ledges with the
same edge as the floor). Takes backgrounds/<loc>/edge_1 source (2048 wide,
seamless in x, its ground line at `surface` px) and builds plat.webp in the
TerrainArt._plat_tex layout: left cap | middle (the whole 2048 strip, so it
repeats seamlessly) | right cap. The caps continue the strip (wrap) and are
cut round, the body is cut `depth` px under the ground line with a ragged,
tapering underside, then an ink outline and a downward shade. Prints the
tiles.json numbers (plat, plat_cap, plat_surface).

usage: plat_from_edge.py <edge.webp> <out.webp> <surface> [depth] [seed]
"""
import sys, math, random
import numpy as np
from PIL import Image, ImageFilter

CAP = 150
INK = (18, 14, 20)

def main():
    src, out, surface = sys.argv[1], sys.argv[2], int(sys.argv[3])
    depth = int(sys.argv[4]) if len(sys.argv) > 4 else 110
    rnd = random.Random(int(sys.argv[5]) if len(sys.argv) > 5 else 7)
    e = np.array(Image.open(src).convert("RGBA")).astype(float)
    h, w = e.shape[:2]
    full = np.concatenate([e[:, w - CAP:], e, e[:, :CAP]], axis=1)
    W = full.shape[1]
    # underside profile: periodic over the strip, so the middle still tiles
    prof = np.zeros(W)
    for k in (3, 7, 13, 29):
        a, ph = rnd.uniform(4, 14) * 6 / k ** 0.5, rnd.uniform(0, 2 * math.pi)
        xs = (np.arange(W) - CAP) / w * 2 * math.pi * k
        prof += a * np.sin(xs + ph)
    bottom = surface + depth + prof
    # caps: round the ends and taper the underside toward them
    for x in range(W):
        d = min(x, W - 1 - x)
        if d < CAP:
            t = d / CAP
            bottom[x] = surface + 10 + (bottom[x] - surface - 10) * (1 - (1 - t) ** 2) ** 0.5
    yy = np.arange(h)[:, None]
    mask = (yy <= bottom[None, :]).astype(float)
    # ends: a ragged vertical cut a few px in
    for x in range(W):
        d = min(x, W - 1 - x)
        if d < 6:
            mask[:, x] = 0
    a = full[:, :, 3] / 255.0 * mask
    rgb = full[:, :, :3].copy()
    # shade: darker toward the underside, a touch darker at the caps
    shade = np.clip((yy - surface) / max(depth, 1), 0, 1)
    rgb *= (1 - 0.45 * shade)[:, :, None] if shade.ndim == 2 else 1
    img = np.dstack([rgb, a * 255]).clip(0, 255).astype(np.uint8)
    pil = Image.fromarray(img, "RGBA")
    # ink outline 5 px round the whole shape
    al = pil.split()[3].point(lambda v: 255 if v > 100 else 0)
    ring = al.filter(ImageFilter.MaxFilter(11))
    ink = Image.new("RGBA", pil.size, INK + (0,))
    ink.putalpha(ring)
    ink.alpha_composite(pil)
    bb = ink.getbbox()
    top = max(bb[1] - 2, 0)
    bot = min(bb[3] + 2, h)
    ink = ink.crop((0, top, W, bot))
    ink.save(out, quality=90, method=6)
    print(f'"plat": [{W}, {bot - top}], "plat_cap": {CAP}, "plat_surface": {surface - top}')

main()
