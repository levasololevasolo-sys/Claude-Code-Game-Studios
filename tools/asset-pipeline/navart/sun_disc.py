"""The sun of the day locations (time of day, thread «Убрать тьму»): one warm
disc with a soft limb, no rays (Backdrop._moon adds the additive halo rings,
the forest god-rays are a shader of their own). Writes
assets/art/backgrounds/sun.webp (RGBA 512 px). Needs numpy, Pillow.
    python3 tools/asset-pipeline/navart/sun_disc.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "art", "backgrounds", "sun.webp")
N = 512


def main():
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    d = np.hypot(xx - N / 2 + 0.5, yy - N / 2 + 0.5) / (N * 0.5 / 1.15)
    alpha = np.clip((1.0 - d) / 0.03, 0.0, 1.0)
    # Limb darkening: white-gold core to a warmer amber rim.
    k = np.clip(d, 0.0, 1.0) ** 2.2
    core = np.array([1.0, 0.985, 0.93], np.float32)
    rim = np.array([1.0, 0.80, 0.46], np.float32)
    rgb = core * (1.0 - k[..., None]) + rim * k[..., None]
    # A faint painted mottle so it is not a flat vector disc.
    rng = np.random.default_rng(7)
    noise = rng.normal(0.0, 1.0, (N // 32, N // 32)).astype(np.float32)
    noise = np.asarray(Image.fromarray(noise).resize((N, N), Image.BICUBIC))
    rgb = np.clip(rgb * (1.0 - 0.025 * noise[..., None]), 0.0, 1.0)
    img = np.dstack([rgb, alpha])
    Image.fromarray((img * 255.0 + 0.5).astype(np.uint8), "RGBA").save(OUT, "WEBP", quality=95, method=6)
    print("sun ->", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
