"""Splits the painted haven campfire (assets/art/props/campfire_lit.webp) into
the parts CampFire animates (owner 2026-12-01: the fire looked like a sticker):
campfire_base.webp (stones, logs and embers, the flame above the logs taken
out) and campfire_flame.webp (the flame and its glow alone, padded so the
shader's sway never clips it). Both share the lit art's box, the flame padded
by PAD px on every side.

    python3 tools/asset-pipeline/navart/campfire_split.py

Deterministic.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
PROPS = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props')
PAD = 16
LOG_TOP = 128   # px: the flame layer fades out from here ...
LOG_FULL = 152  # ... to here, where the logs take over
CLEAR = 118     # px: above this only fire, no logs

im = np.asarray(Image.open(os.path.join(PROPS, 'campfire_lit.webp')).convert('RGBA')).astype(np.float32)
r, g, b, a = (im[..., i] for i in range(4))
warm = (r > 150) & (g > 55) & (r - b > 60)
pink = (r > 110) & (b > 80) & (g < 120)
mask = ((warm | pink) & (a > 8)).astype(np.float32)
mask = ndimage.binary_closing(mask > 0, iterations=2).astype(np.float32)
mask = ndimage.gaussian_filter(mask, 1.2)
h = im.shape[0]
ys = np.arange(h)[:, None].astype(np.float32)
fade = np.clip((LOG_FULL - ys) / (LOG_FULL - LOG_TOP), 0.0, 1.0)
fm = np.clip(mask * fade * 1.4, 0.0, 1.0)
# above the logs everything is the fire (its dark outline too)
above = np.clip((CLEAR - ys) / 18.0, 0.0, 1.0)
fm = np.maximum(fm, np.broadcast_to(above, fm.shape))

flame = im.copy()
flame[..., 3] = a * fm
base = im.copy()
base[..., 3] = a * (1.0 - fm)

fl = Image.fromarray(flame.astype(np.uint8), 'RGBA')
padded = Image.new('RGBA', (fl.width + PAD * 2, fl.height + PAD * 2), (0, 0, 0, 0))
padded.paste(fl, (PAD, PAD))
padded.save(os.path.join(PROPS, 'campfire_flame.webp'), 'WEBP', quality=92, method=6)
Image.fromarray(base.astype(np.uint8), 'RGBA').save(os.path.join(PROPS, 'campfire_base.webp'), 'WEBP', quality=92, method=6)
prev = Image.new('RGBA', (im.shape[1] * 2 + PAD * 2, h + PAD * 2), (40, 40, 70, 255))
prev.alpha_composite(Image.fromarray(base.astype(np.uint8), 'RGBA'), (0, PAD))
prev.alpha_composite(padded, (im.shape[1], 0))
prev.convert('RGB').save('/tmp/campfire_split_preview.jpg')
print('ok', padded.size)
