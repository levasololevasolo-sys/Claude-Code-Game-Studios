"""Pose guides for the redrawn hero (design/art/hero-v2-order.md).

    python3 tools/asset-pipeline/hero_v2/guides.py OUT_DIR [anim ...]

For every animation of poses.ANIMS writes into OUT_DIR:
- guide_<anim>.png    the img2img input: one row of CELL x CELL frames on
                      #FF00FF, a flat-coloured mannequin in the hero's colour
                      zones (pelt, skin, belt, red skirt, trousers, boots), the
                      fists closed round an invisible handle; no weapon;
- grips_<anim>.png    the same with the grip rods (near fist cyan #00FFFF,
                      far fist lime #00FF00, the weapon's head end marked) and
                      the frame notes: the sheet to review and to check by;
- openpose_<anim>.png OpenPose-18 skeletons on black (ControlNet OpenPose);
- pose_<anim>.png     the pose reference for an image model: the order's own
                      canvas (1536x1024) and grid (order_grid), the hero about
                      GRID_HERO_PX tall, the rods drawn, no text or frames;
- <anim>.json         per frame: near/far grip points (cell px), weapon angle
                      (radians, facing right, 0 = forward, + = down), layer
                      (front: the weapon is drawn over the body), the note.
and contact.png, all animations stacked. Deterministic.
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import poses as P  # noqa: E402

CELL = 512
SS = 2                      # supersampling
HERO_PX = 360               # hero height in a cell, px
GROUND_Y = 470
ROOT_X = 220                # the pelvis column at rest
CANVAS = (1536, 1024)       # the order's sheet (design/art/hero-v2-order.md)
GRID_HERO_PX = 300
GRID_FOOT = 34              # ground line above a grid row's bottom, px
MAGENTA = (255, 0, 255)
CYAN = (0, 255, 255)
LIME = (0, 255, 0)

COL = {
    'pelt': (107, 74, 51), 'pelt_dark': (78, 54, 38), 'skin': (217, 162, 122), 'beard': (58, 42, 32),
    'belt': (74, 48, 32), 'buckle': (176, 160, 130), 'skirt': (168, 50, 42), 'trousers': (70, 68, 78),
    'boot': (96, 62, 40), 'wrap': (190, 175, 150), 'bracer': (92, 60, 40), 'snout': (140, 110, 84),
}


def darker(c, k=0.72):
    return tuple(int(v * k) for v in c)


def rot(v, a):
    c, s = math.cos(a), math.sin(a)
    return (v[0] * c - v[1] * s, v[0] * s + v[1] * c)


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def norm(v):
    L = math.hypot(*v) or 1e-6
    return (v[0] / L, v[1] / L)


def ik(a, t, l1, l2, hint):
    d = sub(t, a)
    L0 = max(math.hypot(*d), 1e-6)
    u = (d[0] / L0, d[1] / L0)
    L = min(max(L0, abs(l1 - l2) + 1e-3), l1 + l2 - 1e-3)
    A = math.acos(max(-1.0, min(1.0, (l1 * l1 + L * L - l2 * l2) / (2 * l1 * L))))
    c1, c2 = rot(u, A), rot(u, -A)
    c = c1 if c1[0] * hint[0] + c1[1] * hint[1] >= c2[0] * hint[0] + c2[1] * hint[1] else c2
    return add(a, c, l1), add(a, u, L)


def skeleton(f):
    """Joint positions (hero units) of a frame dict."""
    p = f['p']
    up = (math.sin(f['lean']), -math.cos(f['lean']))
    sh = add(p, up, P.TORSO)
    shN, shF = add(sh, (0.015, 0.0)), add(sh, (-0.035, -0.012))
    neck = add(sh, up, P.NECK)
    hu = rot(up, f['head'])
    head = add(add(neck, hu, P.HEAD_R * 0.8), (-hu[1], hu[0]), 0.03)
    hipN, hipF = add(p, (0.025, 0.0)), add(p, (-0.025, 0.0))
    wd = (math.cos(f['wa']), math.sin(f['wa']))
    hN = f['hN']
    hF = f['hF'] if f['hF'] is not None else add(hN, wd, -P.GRIP_GAP)
    elN, hN2 = ik(shN, hN, P.UPPER_ARM, P.FOREARM, (-0.4, 1.0))
    elF, hF2 = ik(shF, hF, P.UPPER_ARM, P.FOREARM, (-0.5, 1.0))
    knN, fN = ik(hipN, f['fN'], P.THIGH, P.SHIN, (1.0, -0.15))
    knF, fF = ik(hipF, f['fF'], P.THIGH, P.SHIN, (1.0, -0.15))
    j = dict(pelvis=p, sh=sh, shN=shN, shF=shF, neck=neck, head=head, hipN=hipN, hipF=hipF,
             elN=elN, hN=hN2, elF=elF, hF=hF2, knN=knN, fN=fN, knF=knF, fF=fF, up=up, hu=hu)
    if f['rot']:
        c = f['pivot'] if f.get('pivot') else p
        for k, v in list(j.items()):
            if k in ('up', 'hu'):
                j[k] = rot(v, f['rot'])
            else:
                j[k] = add(c, rot(sub(v, c), f['rot']))
    if f.get('ground'):
        # a rolling ball: its lowest point (a joint plus the limb's half
        # width) rests on the ground
        low = max(v[1] for k, v in j.items() if k not in ('up', 'hu')) + 0.05
        for k, v in list(j.items()):
            if k not in ('up', 'hu'):
                j[k] = (v[0], v[1] - low)
    return j


def to_px(pt, scale=1):
    return ((ROOT_X + pt[0] * HERO_PX) * scale, (GROUND_Y + pt[1] * HERO_PX) * scale)


class Pen:
    def __init__(self, img, scale):
        self.d = ImageDraw.Draw(img)
        self.s = scale

    def px(self, pt):
        return to_px(pt, self.s)

    def limb(self, a, b, w, col):
        a, b = self.px(a), self.px(b)
        r = w * HERO_PX * self.s / 2
        self.d.line([a, b], fill=col, width=int(2 * r))
        for q in (a, b):
            self.d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=col)

    def disc(self, c, r, col):
        c = self.px(c)
        r = r * HERO_PX * self.s
        self.d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=col)

    def poly(self, pts, col):
        self.d.polygon([self.px(q) for q in pts], fill=col)


def draw_figure(img, f, rods=False):
    j = skeleton(f)
    pen = Pen(img, SS)
    up, hu = j['up'], j['hu']
    fwd = (-up[1], up[0])          # torso forward (perpendicular to up, facing right)
    # cape: the pelt hangs from the shoulders behind the back, streaming by `cape`
    back = add(j['sh'], fwd, -0.10)
    sweep = rot((0.0, 1.0), f['cape'] * 1.2 + f['lean'] * 0.5 + f['rot'])
    tail = add(back, sweep, 0.42)
    tail = (tail[0], min(tail[1], -0.01))   # the pelt never goes under the ground
    pen.poly([add(j['sh'], fwd, 0.02), back, add(tail, (-0.06, 0.0)), add(tail, (0.04, 0.02)), j['pelvis']],
             COL['pelt_dark'])
    far = {k: darker(v) for k, v in COL.items()}
    # far leg, far arm
    pen.limb(j['hipF'], j['knF'], 0.085, far['trousers'])
    pen.limb(j['knF'], j['fF'], 0.075, far['trousers'])
    pen.limb(add(j['fF'], sub(j['knF'], j['fF']), 0.45), j['fF'], 0.085, far['boot'])
    pen.limb(j['fF'], add(j['fF'], (0.06, 0.0)), 0.065, far['boot'])
    wa = f['wa'] + (f['rot'] or 0.0)
    wd = (math.cos(wa), math.sin(wa))
    if rods and f['weapon']:
        draw_far_rod(pen, j, f)
    if rods and f['weapon'] and f['layer'] == 'back':
        draw_rods(pen, j, f, wd)
    pen.limb(j['shF'], j['elF'], 0.07, far['skin'])
    pen.limb(j['elF'], j['hF'], 0.065, far['bracer'])
    pen.disc(j['hF'], 0.04, far['skin'])
    # torso: a barrel chest over a narrower waist
    cw, ww = 0.11, 0.085
    chest = [add(j['sh'], fwd, cw), add(j['sh'], fwd, -cw), add(j['pelvis'], fwd, -ww), add(j['pelvis'], fwd, ww)]
    pen.poly(chest, COL['skin'])
    pen.disc(add(j['sh'], up, -0.02), 0.105, COL['skin'])
    # belt + buckle, red skirt panel
    belt_c = add(j['pelvis'], up, 0.04)
    pen.limb(add(belt_c, fwd, -0.09), add(belt_c, fwd, 0.10), 0.05, COL['belt'])
    pen.disc(add(belt_c, fwd, 0.09), 0.028, COL['buckle'])
    # near leg
    pen.limb(j['hipN'], j['knN'], 0.09, COL['trousers'])
    pen.limb(j['knN'], j['fN'], 0.08, COL['trousers'])
    pen.limb(add(j['fN'], sub(j['knN'], j['fN']), 0.45), j['fN'], 0.09, COL['boot'])
    pen.limb(j['fN'], add(j['fN'], (0.065, 0.0)), 0.07, COL['boot'])
    sk_top = add(j['pelvis'], fwd, 0.08)
    pen.poly([add(sk_top, up, 0.02), add(sk_top, fwd, -0.06), add(add(sk_top, fwd, -0.05), up, -0.17),
              add(add(sk_top, fwd, 0.03), up, -0.17)], COL['skirt'])
    # head: the bear hood (skull over the brow, snout forward, ears), the face
    # under it, the beard to the chest
    hf = (-hu[1], hu[0])
    hd = j['head']
    pen.poly([add(add(hd, hf, -0.06), hu, -0.02), add(add(hd, hf, 0.075), hu, -0.03), add(add(hd, hf, 0.06), hu, -0.13),
              add(add(hd, hf, -0.03), hu, -0.11)], COL['beard'])
    pen.disc(add(hd, hf, 0.02), 0.068, COL['skin'])
    hood = add(add(hd, hu, 0.045), hf, -0.015)
    pen.disc(hood, 0.088, COL['pelt'])
    pen.poly([add(add(hood, hf, 0.02), hu, 0.04), add(add(hood, hf, 0.155), hu, 0.005), add(add(hood, hf, 0.15), hu, -0.045),
              add(add(hood, hf, 0.05), hu, -0.05)], COL['snout'])
    pen.disc(add(add(hood, hf, 0.15), hu, -0.02), 0.022, COL['beard'])
    pen.disc(add(add(hood, hf, -0.035), hu, 0.075), 0.03, COL['pelt'])
    pen.poly([add(hood, hf, -0.07), add(add(hood, hf, -0.12), hu, -0.12), add(add(hood, hf, -0.02), hu, -0.14),
              add(hood, hf, 0.02)], COL['pelt'])   # the pelt down the nape onto the cape
    if rods and f['weapon'] and f['layer'] == 'front':
        draw_rods(pen, j, f, wd)
    # near arm over everything (the fist closes over the handle)
    pen.limb(j['shN'], j['elN'], 0.08, COL['skin'])
    pen.limb(j['elN'], j['hN'], 0.075, COL['bracer'])
    pen.disc(j['hN'], 0.045, COL['skin'])
    return j


def draw_rods(pen, j, f, wd):
    """Near rod: cyan from the near fist 0.40 toward the weapon's head; far rod: a lime stub 0.10 from the far fist along the far
    weapon. The fists close over the rods' grip ends, so a rod's visible end
    at the fist is the grip (build_look.rod_grip)."""
    pen.limb(j['hN'], add(j['hN'], wd, 0.40), 0.022, CYAN)


def draw_far_rod(pen, j, f):
    """The lime stub, drawn before the far arm so the far fist closes over it."""
    w2 = (f['wa2'] if f['wa2'] is not None else f['wa']) + (f['rot'] or 0.0)
    d2 = (math.cos(w2), math.sin(w2))
    pen.limb(j['hF'], add(j['hF'], d2, 0.10), 0.022, LIME)


def openpose(img, j, scale=1):
    """OpenPose-18 (controlnet_aux colours). The hero faces right, so the
    viewer sees his right side: near = R."""
    head = j['head']
    hf = (-j['hu'][1], j['hu'][0])
    nose = add(head, hf, 0.07)
    eye = add(add(head, hf, 0.045), j['hu'], 0.02)
    ear = add(head, hf, -0.02)
    pts = [nose, j['neck'], j['shN'], j['elN'], j['hN'], j['shF'], j['elF'], j['hF'],
           j['hipN'], j['knN'], j['fN'], j['hipF'], j['knF'], j['fF'], eye, None, ear, None]
    limbs = [(2, 3), (2, 6), (3, 4), (4, 5), (6, 7), (7, 8), (2, 9), (9, 10), (10, 11), (2, 12), (12, 13), (13, 14),
             (2, 1), (1, 15), (15, 17), (1, 16), (16, 18)]
    cols = [(255, 0, 0), (255, 85, 0), (255, 170, 0), (255, 255, 0), (170, 255, 0), (85, 255, 0), (0, 255, 0),
            (0, 255, 85), (0, 255, 170), (0, 255, 255), (0, 170, 255), (0, 85, 255), (0, 0, 255), (85, 0, 255),
            (170, 0, 255), (255, 0, 255), (255, 0, 170), (255, 0, 85)]
    d = ImageDraw.Draw(img)
    for i, (a, b) in enumerate(limbs):
        pa, pb = pts[a - 1], pts[b - 1]
        if pa is None or pb is None:
            continue
        c = tuple(int(v * 0.6) for v in cols[i])
        d.line([to_px(pa, scale), to_px(pb, scale)], fill=c, width=8 * scale)
    for i, q in enumerate(pts):
        if q is None:
            continue
        x, y = to_px(q, scale)
        r = 4 * scale
        d.ellipse([x - r, y - r, x + r, y + r], fill=cols[i])


def order_grid(n):
    """(cols, rows) of an n-frame sheet on the order's canvas: up to 4 frames
    in one row, 5-8 in 4x2, 9-10 in 5x2."""
    return (n, 1) if n <= 4 else ((4, 2) if n <= 8 else (5, 2))


def render_grid(frames):
    """The pose reference on the order's canvas: each frame's figure (rods
    drawn) scaled to GRID_HERO_PX, centred in its cell, the ground GRID_FOOT
    above the row's bottom (airborne frames keep their height over it)."""
    cols, rows = order_grid(len(frames))
    cw, ch = CANVAS[0] // cols, CANVAS[1] // rows
    # 5-wide grids (death, strike_3) have narrow cells: a lying hero must fit
    k = (GRID_HERO_PX if cols <= 4 else GRID_HERO_PX * 0.9) / float(HERO_PX)
    out = Image.new('RGB', CANVAS, MAGENTA)
    for i, f in enumerate(frames):
        big = Image.new('RGB', (CELL * SS, CELL * SS), MAGENTA)
        draw_figure(big, f, True)
        im = big.resize((round(CELL * k), round(CELL * k)), Image.LANCZOS)
        px = im.load()
        xs = [x for x in range(im.width) if any(px[x, y] != MAGENTA for y in range(0, im.height, 3))]
        x_mid = (min(xs) + max(xs)) / 2.0 if xs else im.width / 2.0
        c0, r0 = (i % cols) * cw, (i // cols) * ch
        ox = round(c0 + cw / 2.0 - x_mid)
        oy = round(r0 + ch - GRID_FOOT - GROUND_Y * k)
        cell = Image.new('RGB', (cw, ch), MAGENTA)
        cell.paste(im, (ox - c0, oy - r0))
        out.paste(cell, (c0, r0))
    return out


def render_anim(name, out_dir, font):
    fn, fps, loop, dur = P.ANIMS[name]
    frames = fn()
    n = len(frames)
    guide = Image.new('RGB', (CELL * n, CELL), MAGENTA)
    grips = Image.new('RGB', (CELL * n, CELL), MAGENTA)
    op = Image.new('RGB', (CELL * n, CELL), (0, 0, 0))
    rows = []
    for i, f in enumerate(frames):
        for img, rods in ((guide, False), (grips, True)):
            big = Image.new('RGB', (CELL * SS, CELL * SS), MAGENTA)
            j = draw_figure(big, f, rods)
            img.paste(big.resize((CELL, CELL), Image.LANCZOS), (i * CELL, 0))
        cell = Image.new('RGB', (CELL, CELL), (0, 0, 0))
        openpose(cell, j)
        op.paste(cell, (i * CELL, 0))
        wd = f['wa']
        hF = j['hF']
        w2 = f['wa2'] if f['wa2'] is not None else f['wa']
        rows.append({
            'near': [round(v, 1) for v in to_px(j['hN'])], 'far': [round(v, 1) for v in to_px(hF)],
            'angle': round(wd + (f['rot'] if f['rot'] else 0.0), 4), 'far_angle': round(w2 + (f['rot'] or 0.0), 4),
            'layer': f['layer'], 'weapon': bool(f['weapon']), 'two_hand': f['hF'] is None, 'note': f['note'],
        })
    d = ImageDraw.Draw(grips)
    for i, r in enumerate(rows):
        d.text((i * CELL + 8, 6), '%s %d/%d' % (name, i + 1, n), fill=(255, 255, 255), font=font)
        d.text((i * CELL + 8, 26), r['note'][:56], fill=(255, 255, 255), font=font)
        d.line([(i * CELL, GROUND_Y), (i * CELL + CELL, GROUND_Y)], fill=(255, 255, 255), width=1)
        d.line([(i * CELL, 0), (i * CELL, CELL)], fill=(80, 0, 80), width=2)
    render_grid(frames).save(os.path.join(out_dir, 'pose_%s.png' % name))
    guide.save(os.path.join(out_dir, 'guide_%s.png' % name))
    grips.save(os.path.join(out_dir, 'grips_%s.png' % name))
    op.save(os.path.join(out_dir, 'openpose_%s.png' % name))
    meta = {'anim': name, 'frames': n, 'cell': CELL, 'hero_px': HERO_PX, 'ground_y': GROUND_Y, 'root_x': ROOT_X,
            'fps': fps, 'loop': loop, 'durations': dur, 'rows': rows}
    json.dump(meta, open(os.path.join(out_dir, '%s.json' % name), 'w'), ensure_ascii=False, indent=1)
    return grips


def main():
    out = sys.argv[1]
    names = sys.argv[2:] or list(P.ANIMS)
    os.makedirs(out, exist_ok=True)
    try:
        font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 15)
    except OSError:
        font = ImageFont.load_default()
    sheets = [render_anim(n, out, font) for n in names]
    # contact sheet at quarter size
    w = max(s.width for s in sheets) // 4
    contact = Image.new('RGB', (w, sum(s.height // 4 for s in sheets)), MAGENTA)
    y = 0
    for s in sheets:
        contact.paste(s.resize((s.width // 4, s.height // 4), Image.LANCZOS), (0, y))
        y += s.height // 4
    contact.save(os.path.join(out, 'contact.png'))
    print('%d anims, %d frames -> %s' % (len(names), sum(s.width // CELL for s in sheets), out))


if __name__ == '__main__':
    main()
