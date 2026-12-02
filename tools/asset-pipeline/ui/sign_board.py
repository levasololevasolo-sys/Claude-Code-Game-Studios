"""Wooden sign board for in-world door and gate signs (owner 2026-12-02:
«резная деревянная табличка» instead of the dark plate).

Draws a planed board with horizontal grain, a bevelled edge, burnt corners and
four forged nails, as a 9-slice texture at 2x: WorldText.board() draws it with
StyleBoxTexture margins MARGIN_X / MARGIN_Y at half scale. Deterministic (fixed
seed), so a re-run gives the same file.

    python3 tools/asset-pipeline/ui/sign_board.py [out.png]
"""
import sys

import numpy as np
from PIL import Image

W, H = 512, 128
MARGIN_X, MARGIN_Y = 56, 40
OUT = "assets/art/ui/sign_board.png"


def value_noise(rng, w, h, cell):
    """Smooth noise in 0..1: random grid of `cell` px, bicubic-upscaled."""
    gw, gh = w // cell + 3, h // cell + 3
    g = Image.fromarray((rng.random((gh, gw)) * 255).astype(np.uint8))
    g = g.resize((gw * cell, gh * cell), Image.BICUBIC)
    return np.asarray(g, dtype=np.float32)[:h, :w] / 255.0


def main(out):
    rng = np.random.default_rng(2026_12_02)
    ss = 2  # supersample for clean edges
    w, h = W * ss, H * ss
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)

    # grain: long horizontal fibres bent by low noise, plus fine fibres
    bend = value_noise(rng, w, h, 96 * ss) * 18 * ss + value_noise(rng, w, h, 24 * ss) * 3 * ss
    fib = np.sin((y + bend) / (2.3 * ss)) * 0.5 + 0.5
    fib2 = np.sin((y + bend * 1.7) / (0.9 * ss) + value_noise(rng, w, h, 8 * ss) * 3) * 0.5 + 0.5
    blot = value_noise(rng, w, h, 40 * ss)
    tone = 0.62 + 0.16 * (fib - 0.5) + 0.06 * (fib2 - 0.5) + 0.12 * (blot - 0.5)

    light = np.array([196, 150, 98], np.float32)   # planed birch-oak, warm
    dark = np.array([92, 58, 32], np.float32)
    rgb = dark + (light - dark) * tone[..., None]

    # board outline: a rounded rect with a chipped edge
    r = 14 * ss
    inset = 3 * ss
    edge_n = (value_noise(rng, w, h, 10 * ss) - 0.5) * 3 * ss
    dx = np.maximum(np.maximum(inset + r - x, x - (w - 1 - inset - r)), 0)
    dy = np.maximum(np.maximum(inset + r - y, y - (h - 1 - inset - r)), 0)
    sd = np.sqrt(dx * dx + dy * dy) - r + edge_n  # >0 outside
    alpha = np.clip(0.5 - sd, 0, 1)

    # distance inside the edge (approx.) for bevel and burn
    d_in = np.clip(-sd, 0, None)
    # burnt rim: darkens over the outer 14 px, stronger at the corners
    cx, cy = (x - w / 2) / (w / 2), (y - h / 2) / (h / 2)
    corner = np.clip((np.abs(cx) * 0.6 + np.abs(cy) * 0.8) - 0.55, 0, 1)
    burn = np.clip(1 - d_in / (14 * ss), 0, 1) ** 1.6 * 0.55 + corner * 0.35 * (0.6 + 0.4 * blot)
    rgb *= (1 - np.clip(burn, 0, 0.85))[..., None]

    # bevel: light on the upper inner lip, shadow on the lower
    lip = np.clip(1 - np.abs(d_in - 5 * ss) / (2.5 * ss), 0, 1)
    up = (y < h / 2).astype(np.float32)
    rgb += (lip * up * 38)[..., None]
    rgb -= (lip * (1 - up) * 30)[..., None]

    # dark ink line round the board
    ink = np.array([34, 20, 12], np.float32)
    line = np.clip(1 - np.abs(d_in - 1.2 * ss) / (1.6 * ss), 0, 1)
    rgb = rgb * (1 - line[..., None]) + ink * line[..., None]

    # nails in the four corners (inside the 9-slice margins)
    for nx, ny in [(26, 24), (W - 26, 24), (26, H - 24), (W - 26, H - 24)]:
        nx, ny = nx * ss, ny * ss
        dist = np.sqrt((x - nx) ** 2 + (y - ny) ** 2)
        ring = np.clip(1 - np.abs(dist - 6.5 * ss) / (1.5 * ss), 0, 1)  # dent round the head
        rgb *= (1 - ring * 0.35)[..., None]
        head = np.clip(5.2 * ss - dist, 0, 1)
        shade = np.clip(1 - ((x - nx + 1.6 * ss) ** 2 + (y - ny + 1.6 * ss) ** 2) / (5.5 * ss) ** 2, 0, 1)
        iron = np.array([46, 40, 38], np.float32) + (np.array([150, 138, 120], np.float32) - 46) * (shade ** 2)[..., None]
        rgb = rgb * (1 - head[..., None]) + iron * head[..., None]

    rgb = np.clip(rgb, 0, 255)
    img = np.dstack([rgb, alpha * 255]).astype(np.uint8)
    Image.fromarray(img, "RGBA").resize((W, H), Image.LANCZOS).save(out)
    print("wrote", out, W, "x", H, "margins", MARGIN_X, MARGIN_Y)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else OUT)
