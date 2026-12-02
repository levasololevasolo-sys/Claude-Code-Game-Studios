"""The hero's secondary weapons: painted shots, held items, effect sheets and the
missing HUD icons (user 2026-12-01 «анимации и снаряды доп оружия все
переделать и убрать затычки»; style rules: the boss-attack ones, solid props
keep their ink, light and air get soft edges and glow).

    python3 tools/asset-pipeline/navart/sub_fx.py [--preview DIR]

Most pieces are cut from the approved «Навь» sheets (assets/art/navart): the
arrows, the stone, the axe, the pot and its shards, the bow, the crossbow, the
sling, the wand, the idol, the spikes. Four things have no painted piece and
are painted here in the same ink style (4x supersampled, outline #0e0a08,
three-tone fill, a highlight): the bear trap (open, shut), the bell, the
flute, and the lightning strips. Light textures (the trail streak, the ring
glow) are soft white, tinted and added in the game.

Writes assets/art/fx/hero_sub/<name>.png and hero_sub.json
{name: {path, size: [w, h], ...}} read by SubFx (src/combat/sub_fx.gd), and
assets/art/icons/weapons/sub_<id>.webp for the seven sub-weapons that had no
icon, added to weapon_icons.json. Deterministic (seeded).
"""
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
NAV = os.path.join(REPO, 'assets', 'art', 'navart')
OUT = os.path.join(REPO, 'assets', 'art', 'fx', 'hero_sub')
ICONS = os.path.join(REPO, 'assets', 'art', 'icons', 'weapons')
RES = 'res://assets/art/fx/hero_sub/'
INK = (14, 10, 8, 255)
SS = 4  # supersampling of the pieces painted here


def piece(group, sheet, i):
    im = Image.open(os.path.join(NAV, group, sheet, '%02d.webp' % i)).convert('RGBA')
    return im.crop(im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox())


def crop_a(im):
    return im.crop(im.getchannel('A').point(lambda v: 255 if v > 12 else 0).getbbox())


def fit(im, long_side):
    k = long_side / max(im.size)
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def down(im):
    return im.resize((im.width // SS, im.height // SS), Image.LANCZOS)


def recolor(im, hue_from, hue_to, sat_min=0.25):
    """Turns the pixels near hue `hue_from` (0..1) to `hue_to`, keeps value."""
    a = np.asarray(im.convert('RGBA')).astype(np.float32) / 255.0
    rgb = a[..., :3]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    d = mx - mn + 1e-6
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6.0
    s = d / (mx + 1e-6)
    near = (np.abs(((h - hue_from + 0.5) % 1.0) - 0.5) < 0.09) & (s > sat_min)
    hn = np.full_like(h, hue_to) * 6.0
    c = mx * s
    x = c * (1 - np.abs(hn % 2 - 1))
    z = np.zeros_like(c)
    i = np.floor(hn).astype(int) % 6
    out = np.stack([
        np.choose(i, [c, x, z, z, x, c]), np.choose(i, [x, c, c, x, z, z]), np.choose(i, [z, z, x, c, c, x])], -1)
    out += (mx - c)[..., None]
    rgb2 = np.where(near[..., None], out, rgb)
    a[..., :3] = rgb2
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), 'RGBA')


def soft_edge(im, px):
    """Feathers the alpha edge of a light effect by `px`."""
    a = im.getchannel('A').filter(ImageFilter.GaussianBlur(px))
    a = Image.fromarray(np.minimum(np.asarray(a), np.asarray(im.getchannel('A'))))
    im = im.copy()
    im.putalpha(a)
    return im


def poly(d, pts, fill, w):
    d.polygon(pts, fill=fill)
    d.line(pts + [pts[0]], fill=INK, width=w, joint='curve')


def arc_pts(cx, cy, rx, ry, a0, a1, n=24):
    return [(cx + rx * math.cos(a0 + (a1 - a0) * t / n), cy + ry * math.sin(a0 + (a1 - a0) * t / n)) for t in range(n + 1)]


# ---------------- painted here: the bear trap ----------------

def trap(shut):
    """A bear trap seen from the side a little from above: open, the jaw ring
    lies on the ground with its teeth up; shut, the two jaws stand up and bite."""
    W, H = 320 * SS, 190 * SS
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = 7 * SS
    cx, base = W / 2, H - 40 * SS
    steel, steel_d, steel_l = (112, 118, 124, 255), (58, 62, 70, 255), (196, 204, 206, 255)
    rust = (132, 78, 44, 255)
    # chain and stake
    for i in range(4):
        x = 12 * SS + i * 17 * SS
        d.ellipse((x, base + 4 * SS, x + 22 * SS, base + 18 * SS), outline=INK, width=6 * SS)
        d.ellipse((x + 3 * SS, base + 7 * SS, x + 19 * SS, base + 15 * SS), outline=steel_d, width=2 * SS)
    poly(d, [(4 * SS, base - 14 * SS), (18 * SS, base - 14 * SS), (15 * SS, base + 30 * SS), (8 * SS, base + 30 * SS)], (110, 74, 42, 255), 5 * SS)
    # leaf springs, left and right
    for sx in (-1, 1):
        x0 = cx + sx * 112 * SS
        poly(d, [(x0 - 34 * SS, base + 2 * SS), (x0 + 34 * SS, base + 2 * SS), (x0 + 30 * SS, base + 20 * SS), (x0 - 30 * SS, base + 20 * SS)], steel_d, w)
        d.line([(x0 - 26 * SS, base + 6 * SS), (x0 + 26 * SS, base + 6 * SS)], fill=steel_l, width=3 * SS)
    # the base cross and the pan
    poly(d, [(cx - 84 * SS, base + 4 * SS), (cx + 84 * SS, base + 4 * SS), (cx + 78 * SS, base + 22 * SS), (cx - 78 * SS, base + 22 * SS)], steel, w)
    rx, ry = 76 * SS, 28 * SS
    if not shut:
        # the jaw ring lying open: outer ellipse, inner ellipse, teeth up
        d.ellipse((cx - rx, base - ry, cx + rx, base + ry), fill=steel, outline=INK, width=w)
        d.ellipse((cx - rx + 16 * SS, base - ry + 9 * SS, cx + rx - 16 * SS, base + ry - 9 * SS), fill=steel_d, outline=INK, width=4 * SS)
        d.ellipse((cx - 24 * SS, base - 9 * SS, cx + 24 * SS, base + 9 * SS), fill=rust, outline=INK, width=4 * SS)
        d.ellipse((cx - 14 * SS, base - 6 * SS, cx + 6 * SS, base - 1 * SS), fill=(186, 120, 70, 255))
        d.arc((cx - rx + 6 * SS, base - ry + 4 * SS, cx + rx - 6 * SS, base + ry - 4 * SS), 190, 340, fill=steel_l, width=5 * SS)
        for t in range(13):
            a = math.pi + math.pi * 2 * t / 13 + 0.2
            px = cx + (rx - 14 * SS) * math.cos(a)
            py = base + (ry - 8 * SS) * math.sin(a)
            hgt = 22 * SS if math.sin(a) < 0 else 16 * SS
            poly(d, [(px - 7 * SS, py), (px + 7 * SS, py), (px, py - hgt)], steel_l, 3 * SS)
    else:
        for sx in (-1, 1):
            # one jaw: a half ring standing up, seen edge on
            outer = arc_pts(cx, base, rx * 0.95, 112 * SS, math.pi if sx < 0 else math.pi * 1.5, math.pi * 1.5 if sx < 0 else math.pi * 2)
            inner = arc_pts(cx, base, rx * 0.95 - 18 * SS, 112 * SS - 18 * SS, math.pi * 1.5 if sx < 0 else math.pi * 2, math.pi if sx < 0 else math.pi * 1.5)
            poly(d, outer + inner, steel if sx < 0 else steel_d, w)
        for t in range(1, 10):
            a = math.pi + math.pi * t / 10
            px = cx + (rx * 0.95 - 18 * SS) * math.cos(a)
            py = base + (112 * SS - 18 * SS) * math.sin(a)
            nx, ny = -math.cos(a), -math.sin(a)
            poly(d, [(px - ny * 6 * SS, py + nx * 6 * SS), (px + ny * 6 * SS, py - nx * 6 * SS), (px + nx * 18 * SS, py + ny * 18 * SS)], steel_l, 3 * SS)
        d.arc((cx - rx * 0.95 + 5 * SS, base - 107 * SS, cx + rx * 0.95 - 5 * SS, base + 107 * SS), 195, 255, fill=steel_l, width=5 * SS)
        d.ellipse((cx - 24 * SS, base - 8 * SS, cx + 24 * SS, base + 10 * SS), fill=rust, outline=INK, width=4 * SS)
    return crop_a(down(im))


# ---------------- painted here: the bell, the flute ----------------

def bell():
    W, H = 220 * SS, 250 * SS
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = 6 * SS
    cx = W / 2
    bronze, bronze_d, bronze_l = (150, 112, 62, 255), (96, 66, 38, 255), (226, 190, 118, 255)
    patina = (78, 150, 140, 255)
    # crown loop
    d.ellipse((cx - 24 * SS, 10 * SS, cx + 24 * SS, 58 * SS), outline=INK, width=16 * SS)
    d.ellipse((cx - 22 * SS, 12 * SS, cx + 22 * SS, 56 * SS), outline=bronze_d, width=9 * SS)
    # the body: shoulder, waist, flared lip
    left = [(cx - 40 * SS, 50 * SS), (cx - 56 * SS, 70 * SS), (cx - 62 * SS, 120 * SS), (cx - 70 * SS, 170 * SS), (cx - 96 * SS, 205 * SS), (cx - 100 * SS, 214 * SS)]
    right = [(2 * cx - x, y) for x, y in reversed(left)]
    body = left + [(cx - 90 * SS, 222 * SS), (cx + 90 * SS, 222 * SS)] + right
    poly(d, body, bronze, w)
    # shade the right half, light the left
    shade = [(cx + 10 * SS, 52 * SS)] + right[1:] + [(cx + 90 * SS, 220 * SS), (cx + 30 * SS, 220 * SS), (cx + 22 * SS, 120 * SS)]
    d.polygon(shade, fill=bronze_d)
    d.line([(cx - 40 * SS, 72 * SS), (cx - 46 * SS, 120 * SS), (cx - 56 * SS, 170 * SS), (cx - 78 * SS, 204 * SS)], fill=bronze_l, width=7 * SS, joint='curve')
    # patina streaks and the rim band
    for x, y, r in ((-34, 120, 9), (-6, 92, 7), (30, 140, 11), (52, 178, 8)):
        d.ellipse((cx + (x - r) * SS, (y - r * 0.6) * SS, cx + (x + r) * SS, (y + r * 0.6) * SS), fill=patina)
    d.line([(cx - 92 * SS, 206 * SS), (cx + 92 * SS, 206 * SS)], fill=INK, width=4 * SS)
    d.line([(cx - 66 * SS, 168 * SS), (cx + 66 * SS, 168 * SS)], fill=INK, width=3 * SS)
    # the glowing «коловрат» rune band
    for k in range(5):
        x = cx + (k - 2) * 24 * SS
        d.line([(x - 7 * SS, 186 * SS), (x + 7 * SS, 194 * SS)], fill=(150, 255, 214, 255), width=4 * SS)
        d.line([(x - 7 * SS, 194 * SS), (x + 7 * SS, 186 * SS)], fill=(150, 255, 214, 255), width=4 * SS)
    poly(d, body, None, w) if False else d.line(body + [body[0]], fill=INK, width=w, joint='curve')
    # clapper
    d.ellipse((cx - 14 * SS, 214 * SS, cx + 14 * SS, 242 * SS), fill=bronze_d, outline=INK, width=w)
    return crop_a(down(im))


def flute():
    W, H = 300 * SS, 80 * SS
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = 5 * SS
    wood, wood_d, wood_l = (156, 104, 58, 255), (98, 62, 34, 255), (210, 160, 98, 255)
    y0, y1 = 26 * SS, 50 * SS
    poly(d, [(14 * SS, y0), (270 * SS, y0 + 2 * SS), (284 * SS, (y0 + y1) / 2), (270 * SS, y1 - 2 * SS), (14 * SS, y1)], wood, w)
    d.line([(20 * SS, y1 - 5 * SS), (268 * SS, y1 - 6 * SS)], fill=wood_d, width=6 * SS)
    d.line([(20 * SS, y0 + 5 * SS), (262 * SS, y0 + 6 * SS)], fill=wood_l, width=4 * SS)
    for k in range(6):
        x = (70 + k * 30) * SS
        d.ellipse((x - 6 * SS, y0 + 5 * SS, x + 6 * SS, y0 + 15 * SS), fill=INK)
    for x in (40, 250):
        d.rectangle((x * SS, y0 - 2 * SS, (x + 10) * SS, y1 + 2 * SS), fill=(160, 40, 36, 255), outline=INK, width=3 * SS)
    # cord and a feather (Стрибог)
    d.line([(46 * SS, y1), (30 * SS, 70 * SS), (16 * SS, 74 * SS)], fill=INK, width=7 * SS)
    d.line([(46 * SS, y1), (30 * SS, 70 * SS), (16 * SS, 74 * SS)], fill=(160, 40, 36, 255), width=4 * SS)
    d.ellipse((8 * SS, 68 * SS, 22 * SS, 80 * SS), fill=(160, 40, 36, 255), outline=INK, width=2 * SS)
    return crop_a(down(im))


# ---------------- painted on the PC (art-requests/sub-weapons/ORDER.md) ----------------

INCOMING = os.path.join(REPO, 'assets', 'art', 'incoming', 'sub-weapons')


def keyed(p):
    from time_of_day_art import key_magenta
    a = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32) / 255.0
    return Image.fromarray((key_magenta(a) * 255.0 + 0.5).astype(np.uint8), 'RGBA')


def ordered(name, long_side, fallback):
    """The PC-painted piece sub_<name>.png (magenta keyed out, cropped, fitted
    to long_side) when it has arrived; else the piece painted here."""
    p = os.path.join(INCOMING, 'sub_%s.png' % name)
    if not os.path.exists(p):
        return fallback()
    return fit(crop_a(keyed(p)), long_side)


def ordered_pair(a, b, width, fallback):
    """Two PC-painted states of one model (the trap open and shut), cropped by
    one shared box so the bar and the foot line up when drawn at one width.
    Falls back to fallback(False), fallback(True) until both have arrived."""
    pa, pb = (os.path.join(INCOMING, 'sub_%s.png' % n) for n in (a, b))
    if not (os.path.exists(pa) and os.path.exists(pb)):
        return fallback(False), fallback(True)
    ia, ib = keyed(pa), keyed(pb)
    m = lambda im: im.getchannel('A').point(lambda v: 255 if v > 12 else 0).getbbox()
    ba, bb = m(ia), m(ib)
    box = (min(ba[0], bb[0]), min(ba[1], bb[1]), max(ba[2], bb[2]), max(ba[3], bb[3]))
    k = width / (box[2] - box[0])
    size = (width, max(1, round((box[3] - box[1]) * k)))
    return tuple(im.crop(box).resize(size, Image.LANCZOS) for im in (ia, ib))


# ---------------- light: lightning, streak, ring, swirl ----------------

def lightning(seed):
    rnd = random.Random(seed)
    W, H = 512, 112
    cy = H / 2
    pts = [(0.0, cy)]
    n = 12
    for i in range(1, n):
        pts.append((W * i / n + rnd.uniform(-10, 10), cy + rnd.uniform(-30, 30)))
    pts.append((W - 1.0, cy))
    branches = []
    for _ in range(3):
        i = rnd.randrange(2, n - 2)
        x, y = pts[i]
        b = [(x, y)]
        for k in range(3):
            x += rnd.uniform(18, 34)
            y += rnd.choice((-1, 1)) * rnd.uniform(8, 18)
            b.append((x, max(4, min(H - 4, y))))
        branches.append(b)
    glow = Image.new('L', (W, H), 0)
    gd = ImageDraw.Draw(glow)
    gd.line(pts, fill=255, width=18, joint='curve')
    for b in branches:
        gd.line(b, fill=170, width=10, joint='curve')
    glow = glow.filter(ImageFilter.GaussianBlur(9))
    mid = Image.new('L', (W, H), 0)
    md = ImageDraw.Draw(mid)
    md.line(pts, fill=255, width=7, joint='curve')
    for b in branches:
        md.line(b, fill=220, width=4, joint='curve')
    mid = mid.filter(ImageFilter.GaussianBlur(1.2))
    core = Image.new('L', (W, H), 0)
    cd = ImageDraw.Draw(core)
    cd.line(pts, fill=255, width=3, joint='curve')
    g = np.asarray(glow).astype(np.float32) / 255
    m = np.asarray(mid).astype(np.float32) / 255
    c = np.asarray(core).astype(np.float32) / 255
    col_g = np.array([90, 160, 255], np.float32) / 255
    col_m = np.array([178, 226, 255], np.float32) / 255
    rgb = col_g * g[..., None] * 0.8
    rgb = rgb * (1 - m[..., None]) + col_m * m[..., None]
    rgb = rgb * (1 - c[..., None]) + c[..., None]
    a = np.clip(np.maximum(g * 0.75, m), 0, 1)
    # ends fade into the source and the target
    ramp = np.clip(np.minimum(np.arange(W) / 24.0, (W - 1 - np.arange(W)) / 24.0), 0, 1)
    a *= ramp[None, :]
    out = np.dstack([np.clip(rgb / np.maximum(a[..., None], 1e-3), 0, 1), a])
    return Image.fromarray((out * 255).astype(np.uint8), 'RGBA')


def lightning_ordered(k, seed):
    """The PC-painted strip sub_lightning_<k+1>.png (1536x300, left to right,
    magenta keyed) brought to the 512x100 strip with a soft blue halo and ends
    that fade into the source and the target; else the strip painted here."""
    p = os.path.join(INCOMING, 'sub_lightning_%d.png' % (k + 1))
    if not os.path.exists(p):
        return lightning(seed)
    im = keyed(p).resize((512, 100), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255
    halo = np.asarray(im.getchannel('A').filter(ImageFilter.GaussianBlur(6))).astype(np.float32) / 255
    col_g = np.array([90, 160, 255], np.float32) / 255
    h = np.clip(halo * 0.7, 0, 1)
    al = a[..., 3]
    out_a = al + h * (1 - al)
    rgb = (a[..., :3] * al[..., None] + col_g * (h * (1 - al))[..., None]) / np.maximum(out_a[..., None], 1e-3)
    W = a.shape[1]
    ramp = np.clip(np.minimum(np.arange(W) / 24.0, (W - 1 - np.arange(W)) / 24.0), 0, 1)
    out_a = out_a * ramp[None, :]
    return Image.fromarray((np.dstack([np.clip(rgb, 0, 1), out_a]) * 255 + 0.5).astype(np.uint8), 'RGBA')


def streak():
    W, H = 256, 48
    x = np.linspace(0, 1, W)[None, :]
    y = np.linspace(-1, 1, H)[:, None]
    width = 0.15 + 0.85 * x ** 0.8
    a = np.exp(-(y / (0.42 * width)) ** 2) * x ** 1.6
    a[:, -6:] *= np.linspace(1, 0.4, 6)[None, :]
    out = np.dstack([np.ones((H, W, 3)), a])
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), 'RGBA')


def ring_glow():
    S = 256
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    r = np.hypot(xx - S / 2 + 0.5, yy - S / 2 + 0.5) / (S / 2)
    a = np.exp(-((r - 0.86) / 0.07) ** 2) + 0.35 * np.exp(-((r - 0.86) / 0.18) ** 2)
    a *= r < 1.0
    out = np.dstack([np.ones((S, S, 3)), np.clip(a, 0, 1)])
    return Image.fromarray((out * 255).astype(np.uint8), 'RGBA')


# ---------------- icons for the seven sub-weapons without one ----------------

def icon_frame():
    """The stone frame of the painted icons with its middle cleared to the
    dark violet ground (icon 07, the shield, is not used by any weapon)."""
    src = Image.open(os.path.join(ICONS, 'icon_05.webp')).convert('RGBA')
    q = np.asarray(src)[:src.height // 2, :src.width // 2]  # the bow keeps out of the top-left corner
    top = np.concatenate([q, q[:, ::-1]], 1)
    a = np.concatenate([top, top[::-1]], 0).astype(np.float32)
    S = src.width
    inner = int(S * 0.13)
    ground = a[inner + 4:S - inner - 4, inner + 4:inner + 12, :3].reshape(-1, 3)
    base = np.median(ground, 0)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    rnd = np.random.default_rng(7)
    noise = rnd.normal(0, 1, (S // 8, S // 8)).astype(np.float32)
    noise = np.asarray(Image.fromarray(((noise + 3) * 40).clip(0, 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)).astype(np.float32) / 120 - 1
    vign = 1 - 0.35 * (np.hypot(xx - S / 2, yy - S / 2) / (S / 2)) ** 2
    fill = base[None, None, :] * (vign[..., None] + 0.12 * noise[..., None])
    m = (xx > inner) & (xx < S - inner) & (yy > inner) & (yy < S - inner)
    a[..., :3] = np.where(m[..., None], fill, a[..., :3])
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), 'RGBA')


def icon(item, rot=-35):
    fr = icon_frame()
    S = fr.width
    it = item.rotate(rot, resample=Image.BICUBIC, expand=True)
    it = crop_a(it)
    it = fit(it, int(S * 0.74))
    sh = Image.new('RGBA', it.size, (0, 0, 0, 0))
    sh.putalpha(it.getchannel('A').point(lambda v: int(v * 0.5)).filter(ImageFilter.GaussianBlur(2)))
    fr.alpha_composite(sh, ((S - it.width) // 2 + 3, (S - it.height) // 2 + 4))
    fr.alpha_composite(it, ((S - it.width) // 2, (S - it.height) // 2))
    return fr


def main():
    os.makedirs(OUT, exist_ok=True)
    reg = {'_note': 'Hero secondary-weapon art (tools/asset-pipeline/navart/sub_fx.py), read by SubFx. '
                    'Flying pieces face right; size = px of the file.'}

    def save(name, im, **extra):
        im.save(os.path.join(OUT, name + '.png'))
        row = {'path': RES + name + '.png', 'size': [im.width, im.height]}
        row.update(extra)
        reg[name] = row

    # shots and thrown things (flying to the right)
    save('arrow', fit(piece('fx', 'projectiles', 0), 220))
    bolt = piece('fx', 'projectiles', 1)
    bolt = crop_a(bolt.crop((int(bolt.width * 0.38), 0, bolt.width, bolt.height)))
    save('bolt', fit(bolt, 160))
    spear = Image.open(os.path.join(REPO, 'assets', 'art', 'sprites', 'weapons_drawn', 'spear.png')).convert('RGBA')
    save('javelin', crop_a(spear))
    save('stone', fit(piece('props', 'props_breakables', 16), 72))
    save('axe', fit(piece('weapons', 'weapons_secondary_1', 6), 180))
    save('pot', fit(piece('props', 'props_breakables', 2), 120))
    for k, i in enumerate((4, 5, 11)):
        save('shard_%d' % k, fit(piece('props', 'props_breakables', i), 64))
    idol = Image.open(os.path.join(REPO, 'assets', 'art', 'rooms', 'swamp', 'idol_veles_cut.webp')).convert('RGBA')
    save('idol', crop_a(idol), eye=[0.5, 0.53])
    save('ember', fit(recolor(piece('fx', 'projectiles', 9), 0.0, 0.12, 0.2), 96))
    save('blast', soft_edge(fit(piece('fx', 'vfx_slashes', 16), 260), 2))
    for k, i in enumerate((19, 20)):
        save('smoke_%d' % k, soft_edge(fit(piece('fx', 'vfx_slashes', i), 220), 3))
    for k, i in enumerate((0, 2, 4)):
        save('spark_%d' % k, soft_edge(fit(piece('fx', 'vfx_sparks', i), 160), 1.5))
    save('dust', soft_edge(fit(piece('fx', 'vfx_slashes', 18), 220), 3))
    save('leaf', fit(piece('fx', 'projectiles', 16), 64))
    save('wind', soft_edge(fit(piece('fx', 'projectiles', 15), 220), 2))
    save('spikes_low', crop_a(piece('props', 'props_interactive', 9)))
    save('spikes_high', crop_a(piece('props', 'props_interactive', 10)))
    # held in the throwing hand (and the icons)
    save('bow', fit(piece('weapons', 'weapons_secondary_1', 0), 200))
    save('crossbow', fit(piece('weapons', 'weapons_secondary_1', 3), 200))
    save('sling', fit(piece('weapons', 'weapons_secondary_2', 7), 160))
    wand = recolor(piece('weapons', 'weapons_secondary_2', 2), 0.33, 0.58)
    save('wand', fit(wand, 220))
    t_open, t_shut = ordered_pair('trap_open', 'trap_shut', 309, trap)
    save('trap_open', t_open)
    save('trap_shut', t_shut)
    save('bell', ordered('bell', 234, bell))
    save('flute', ordered('flute', 280, flute))
    # light
    for k in range(4):
        save('lightning_%d' % k, lightning_ordered(k, 11 + k * 7))
    save('streak', streak())
    save('ring_glow', ring_glow())
    with open(os.path.join(OUT, 'hero_sub.json'), 'w') as f:
        json.dump(reg, f, indent=1, ensure_ascii=False)
    # icons for the sub-weapons that had none
    meta_p = os.path.join(ICONS, 'weapon_icons.json')
    meta = json.load(open(meta_p))
    made = {
        'bomb': (Image.open(os.path.join(OUT, 'pot.png')), 0),
        'beartrap': (crop_a(Image.open(os.path.join(OUT, 'trap_open.png')).convert('RGBA')), 0),
        'sling': (Image.open(os.path.join(OUT, 'sling.png')), -20),
        'totem': (Image.open(os.path.join(OUT, 'idol.png')), 0),
        'boltwand': (Image.open(os.path.join(OUT, 'wand.png')), -35),
        'windflute': (Image.open(os.path.join(OUT, 'flute.png')), 35),
        'navbell': (Image.open(os.path.join(OUT, 'bell.png')), 0),
    }
    for wid, (im, rot) in made.items():
        icon(im.convert('RGBA'), rot).save(os.path.join(ICONS, 'sub_%s.webp' % wid), 'WEBP', quality=90)
        meta[wid] = 'res://assets/art/icons/weapons/sub_%s.webp' % wid
    with open(meta_p, 'w') as f:
        json.dump(meta, f, indent=1)
    print('hero sub art:', len(reg) - 1, 'pieces;', len(made), 'icons')
    if '--preview' in sys.argv:
        dst = sys.argv[sys.argv.index('--preview') + 1]
        os.makedirs(dst, exist_ok=True)
        sheet = Image.new('RGBA', (1400, 900), (70, 86, 96, 255))
        x = y = 10
        rowh = 0
        names = [k for k in reg if not k.startswith('_')]
        for n in names:
            im = Image.open(os.path.join(OUT, n + '.png')).convert('RGBA')
            im.thumbnail((200, 140))
            if x + im.width > 1390:
                x, y, rowh = 10, y + rowh + 24, 0
            sheet.alpha_composite(im, (x, y + 14))
            ImageDraw.Draw(sheet).text((x, y), n, fill=(255, 255, 0, 255))
            x += max(im.width, 70) + 14
            rowh = max(rowh, im.height + 14)
        for k, wid in enumerate(made):
            ic = Image.open(os.path.join(ICONS, 'sub_%s.webp' % wid)).convert('RGBA')
            sheet.alpha_composite(ic, (10 + k * 140, y + rowh + 30))
        sheet.save(os.path.join(dst, 'hero_sub_sheet.png'))


if __name__ == '__main__':
    main()
