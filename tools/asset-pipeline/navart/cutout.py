"""Cut-out puppet renderer for the approved «Навь» character sheets: the parts
cut by prepare.py (head, torso, arms, hands, legs, cape) are pinned on the
drawn hero's skeleton (tools/asset-pipeline/hero2d/rig.py: same joints, same
two-bone IK, same poses.py animations) and composited per frame.

A character is a dict of parts; every part names its piece of the sheet
(assets/art/navart/<group>/<sheet>/NN.webp) and its joints as fractions of the
piece's box (x, y; 0..1). A limb piece is split at `split` into an upper and a
lower segment (the lower one drawn over the upper, so the elbow / knee bends
without a gap). The scale comes from the legs: hip-to-ankle in the art equals
THIGH + SHIN of the rig.

    render(char, pose) -> (RGBA 320x288 cell, hand px, amulet px)

Used by hero.py (hero and skins); deterministic.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, os.path.join(REPO, 'tools', 'asset-pipeline', 'hero2d'))
from rig import (AMU, BASE_POSE, FIST, HIP_F, HIP_N, NECK, SH_F, SH_N, SHIN, THIGH, X0, X1, Y0, Y1,  # noqa: E402
                 ik, rot)

SRC = os.path.join(REPO, 'assets', 'art', 'navart')
PROFILE = os.path.join(SRC, 'hero_profile')  # profile_parts.py
PX = 100.0  # render px per unit (2x the 50 px/unit cell)
CELL = (320, 288)
_cache = {}


def piece(group, sheet, i):
    k = (group, sheet, i)
    if k not in _cache:
        f = (os.path.join(SRC, group, '%s_%d.webp' % (sheet, i)) if group == 'hero_profile'
             else os.path.join(SRC, group, sheet, '%02d.webp' % i))
        _cache[k] = Image.open(f).convert('RGBA')
    return _cache[k]


def _pt(im, f):
    return np.array([f[0] * im.width, f[1] * im.height], float)


class Part:
    """An image with two joints in its own px (a = root, b = tip)."""

    def __init__(self, im, a, b):
        self.im, self.a, self.b = im, np.asarray(a, float), np.asarray(b, float)


def split_limb(im, top, bot, split, overlap=0.06):
    """(upper, lower) Parts of a straight limb piece cut at `split` of its height."""
    h = im.height
    ys = int(h * split)
    o = int(h * overlap)
    a, b = _pt(im, top), _pt(im, bot)
    mid = a + (b - a) * ((ys - a[1]) / max(b[1] - a[1], 1e-6))
    up = im.crop((0, 0, im.width, min(h, ys + o)))
    lo = im.crop((0, max(0, ys - o), im.width, h))
    # feather the upper segment's cut so the seam under the lower one is soft
    ua = np.asarray(up).astype(np.float32)
    ramp = np.clip((up.height - np.arange(up.height)) / max(o, 1), 0, 1)
    ua[..., 3] *= ramp[:, None]
    up = Image.fromarray(ua.astype(np.uint8), 'RGBA')
    return Part(up, a, mid), Part(lo, mid - (0, max(0, ys - o)), b - (0, max(0, ys - o)))


def place(canvas, part, j0, j1, g, stretch=(0.82, 1.22)):
    """Draws `part` so its root sits on unit point j0 and it points at j1:
    scale g across, along fitted to the bone (clamped to `stretch` x g)."""
    ds = part.b - part.a
    dt = (np.asarray(j1, float) - np.asarray(j0, float)) * PX
    ls, lt = max(np.hypot(*ds), 1e-6), np.hypot(*dt)
    sa = np.clip(lt / ls, stretch[0] * g, stretch[1] * g) if lt > 1e-6 else g
    ang = (np.arctan2(dt[1], dt[0]) if lt > 1e-6 else np.arctan2(ds[1], ds[0])) - np.arctan2(ds[1], ds[0])
    # source frame: u along the bone, v across
    us = ds / ls
    vs = np.array([-us[1], us[0]])
    c, s = np.cos(ang), np.sin(ang)
    ut = np.array([us[0] * c - us[1] * s, us[0] * s + us[1] * c])
    vt = np.array([-ut[1], ut[0]])
    o = (np.asarray(j0, float) - (X0, Y0)) * PX
    # forward map: p_t = o + ut * sa * dot(p - a, us) + vt * g * dot(p - a, vs)
    M = np.column_stack([ut * sa, vt * g]) @ np.vstack([us, vs])
    Mi = np.linalg.inv(M)
    t = part.a - Mi @ o
    coeffs = (Mi[0, 0], Mi[0, 1], t[0], Mi[1, 0], Mi[1, 1], t[1])
    im = part.im.transform(canvas.size, Image.AFFINE, coeffs, resample=Image.BICUBIC)
    canvas.alpha_composite(im)
    return o + (M @ (part.b - part.a))


def place_rigid(canvas, part, j0, ang, g):
    """Draws `part` with its root on j0, turned by `ang` (radians), scale g."""
    d = rot(np.array([0.0, 1.0]), ang)
    return place(canvas, Part(part.im, part.a, part.a + (0, 100.0)), j0, np.asarray(j0) + d * (100.0 * g / PX), g,
                 stretch=(1.0, 1.0))


def darken_hair(im, k):
    """Dark-brown pixels (hair, beard) darkened by `k` (0..1); skin and the
    lighter fur keep their colour."""
    a = np.asarray(im).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255.0
    hair = np.clip((0.42 - lum) / 0.1, 0, 1) * (r >= b)
    a[..., :3] *= (1.0 - k * hair)[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGBA')


def feather_rect(im, rect, f=0.06):
    """`im` kept only inside rect (x0, y0, x1, y1 fractions), soft-edged."""
    a = np.asarray(im).astype(np.float32).copy()
    h, w = a.shape[:2]
    x = np.arange(w) / w
    y = np.arange(h) / h
    kx = np.clip(np.minimum(x - rect[0], rect[2] - x) / f, 0, 1)
    ky = np.clip(np.minimum(y - rect[1], rect[3] - y) / f, 0, 1)
    a[..., 3] *= ky[:, None] * kx[None, :]
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


def profile_boot(lo, cfg):
    """(shin without its boot, the boot turned to profile): the boot below the
    ankle is cut off the lower leg, stretched forward from the heel (`long`,
    toe to +x, the facing side) and flattened (`flat`), pivot on the ankle, so
    the foot steps along the ground and pitches with the pose (pN / pF)."""
    im = lo.im
    w, h = im.size
    ay = float(lo.b[1])
    cut = int(max(0, ay - h * float(cfg.get('above', 0.05))))
    a = np.asarray(im).astype(np.float32)
    boot = Image.fromarray(a[cut:].astype(np.uint8), 'RGBA')
    ba = np.asarray(boot)[..., 3]
    cols = np.where(ba.max(axis=0) > 60)[0]
    rows = np.where(ba.max(axis=1) > 60)[0]
    if len(cols) < 2 or len(rows) < 2:
        return lo, None
    x0, x1 = int(cols.min()), int(cols.max()) + 1
    boot = boot.crop((x0, 0, x1, int(rows.max()) + 1))
    long_k, flat_k = float(cfg.get('long', 1.45)), float(cfg.get('flat', 0.9))
    bw, bh = boot.size
    prof = boot.resize((max(1, round(bw * long_k)), max(1, round(bh * flat_k))), Image.LANCZOS)
    heel = float(cfg.get('heel', 0.32))  # the ankle over the back third of the boot
    pivot = (prof.width * heel, (ay - cut) * flat_k)
    foot = Part(prof, pivot, (pivot[0], pivot[1] + 100.0))
    # the shin keeps its boot top under the foot's cut (a soft 4 px seam)
    feather = 4
    keep = np.clip((cut + feather - np.arange(h)) / feather, 0, 1)
    a[..., 3] *= keep[:, None]
    shin = Part(Image.fromarray(a.astype(np.uint8), 'RGBA'), lo.a, lo.b)
    return shin, foot


def profile_piece(kind, look, i):
    """A cut profile part (profile_parts.py) or None."""
    f = os.path.join(PROFILE, '%s_%s_%d.webp' % (kind, look, i))
    k = ('profile', f)
    if k not in _cache:
        _cache[k] = Image.open(f).convert('RGBA') if os.path.exists(f) else None
    return _cache[k]


def _crop_alpha(im):
    bb = im.getchannel('A').point(lambda v: 255 if v > 30 else 0).getbbox()
    return im.crop(bb) if bb else im


def grip_hand(src, width, fill):
    """(open, filled) Parts of a gripping fist from the profile sheet (forearm
    to the left, fist to the right, a through hole for the handle): cut at the
    wrist, scaled so the fist is `width` px across, turned to point down (the
    rigid-part convention), pivot = the hole (the grip point)."""
    im = _crop_alpha(src)
    a = np.asarray(im)[..., 3] > 60
    solid = ndimage.binary_fill_holes(a)
    hole = solid & ~a
    lab, n = ndimage.label(hole)
    if n:
        sizes = ndimage.sum(hole, lab, range(1, n + 1))
        hole = lab == (int(np.argmax(sizes)) + 1)
    ys, xs = np.where(hole)
    cy, cx = (float(ys.mean()), float(xs.mean())) if len(xs) else (im.height * 0.55, im.width * 0.75)
    col = solid[:, int(cx)]
    rows = np.where(col)[0]
    fh = float(rows.max() - rows.min() + 1) if len(rows) else im.height * 0.6
    x0 = int(max(0, cx - 1.0 * fh))
    im = im.crop((x0, 0, im.width, im.height))
    hole = hole[:, x0:]
    cx -= x0
    arr = np.asarray(im).astype(np.float32)
    filled = arr.copy()
    if hole.any():  # a shadowed inside of the fist where no handle shows
        ring = ndimage.binary_dilation(hole, iterations=6) & ~hole & (arr[..., 3] > 200)
        base = arr[ring][:, :3].mean(axis=0) if ring.any() else np.array([90.0, 60.0, 45.0])
        soft = ndimage.gaussian_filter(hole.astype(np.float32), 1.2)
        for c in range(3):
            filled[..., c] = filled[..., c] * (1 - soft) + base[c] * 0.42 * soft
        filled[..., 3] = np.maximum(filled[..., 3], soft * 255)
    k = width / fh
    out = []
    for arr_ in (arr, filled):
        img = Image.fromarray(arr_.astype(np.uint8), 'RGBA')
        img = img.resize((max(1, round(img.width * k)), max(1, round(img.height * k))), Image.LANCZOS)
        H = img.height
        img = img.rotate(-90, expand=True, resample=Image.BICUBIC)
        piv = np.array([H - 1 - cy * k, cx * k])
        out.append(Part(img, piv, piv + (0, 100.0)))
    return out


def cut_at_wrist(lo, feather=6):
    """The forearm Part with everything below its wrist (lo.b) faded out, and
    its width at the wrist, px."""
    a = np.asarray(lo.im).astype(np.float32).copy()
    h = a.shape[0]
    wy = int(lo.b[1])
    keep = np.clip((wy + feather - np.arange(h)) / feather, 0, 1)
    a[..., 3] *= keep[:, None]
    row = np.asarray(lo.im)[max(0, min(h - 1, wy - 8)), :, 3] > 60
    xs = np.where(row)[0]
    w = float(xs.max() - xs.min() + 1) if len(xs) else lo.im.width * 0.5
    return Part(Image.fromarray(a.astype(np.uint8), 'RGBA'), lo.a, lo.b), w


FIST_W = 0.36  # units: the gripping fist across (knuckles to heel of the hand)
FOOT_L = 0.62  # units: a profile boot heel to toe, for looks without a foot piece
ANKLE_H = 0.11  # units: the ankle over the sole (poses put feet at y -0.11)


def profile_foot(src, width, ankle_px):
    """The boot of the profile sheet below its fur cuff, `width` px long,
    pivot on the ankle (over the back third, `ankle_px` over the sole)."""
    im = _crop_alpha(src)
    top = int(im.height * 0.4)
    im = _crop_alpha(im.crop((0, top, im.width, im.height)))
    k = width / im.width
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    piv = np.array([im.width * 0.3, max(0.0, im.height - ankle_px)])
    return Part(im, piv, piv + (0, 100.0))


class Char:
    """A biped built from a sheet config (see hero.py CHARS)."""

    def __init__(self, cfg):
        self.cfg = cfg
        grp, sh = cfg['sheet']
        P = lambda i: piece(grp, sh, i)  # noqa: E731
        self.limbs = {}
        for k in ('armN', 'armF', 'legN', 'legF'):
            c = cfg[k]
            if 'pieces' in c:  # already separate segments
                up, lo = c['pieces']
                self.limbs[k] = (Part(P(up[0]), _pt(P(up[0]), up[1]), _pt(P(up[0]), up[2])),
                                 Part(P(lo[0]), _pt(P(lo[0]), lo[1]), _pt(P(lo[0]), lo[2])))
            else:
                self.limbs[k] = split_limb(P(c['piece']), c['top'], c['bot'], c['split'])
        self.hands = {}
        for k in ('handN', 'handF'):
            c = cfg.get(k)
            if c:
                im = P(c['piece'])
                self.hands[k] = Part(im, _pt(im, c['pivot']), _pt(im, c['pivot']) + (0, 100.0))
        self.feet = {}
        for k in ('footN', 'footF'):
            c = cfg.get(k)
            if c:
                im = P(c['piece'])
                self.feet[k] = Part(im, _pt(im, c['pivot']), _pt(im, c['pivot']) + (0, 100.0))
        # Front-facing boots read as a crab walk (developer report 2026-11-28):
        # looks without separate feet get profile boots cut from the shin.
        for side in 'NF':
            if 'foot' + side not in self.feet and cfg.get('profile_feet', True):
                lo, foot = profile_boot(self.limbs['leg' + side][1], cfg.get('boot', {}))
                self.limbs['leg' + side] = (self.limbs['leg' + side][0], lo)
                self.feet['foot' + side] = foot
        self.held = {}
        for side in 'NF':
            c = cfg.get('held' + side)
            if c:
                im = P(c['piece'])
                self.held[side] = Part(im, _pt(im, c['pivot']), _pt(im, c['pivot']) + (0, 100.0))
        # Profile parts (developer report 2026-11-28): boots stepping along the
        # ground and fists that wrap the grip, from the generated sheets.
        look = cfg.get('profile')
        self.grips = {}
        self._grip_src = {}
        if look:
            for i, side in enumerate('NF'):
                gp = profile_piece('grip', look, i)
                if gp is not None:
                    up, lo = self.limbs['arm' + side]
                    if 'hand' + side not in self.hands:
                        lo, _ = cut_at_wrist(lo)
                        self.limbs['arm' + side] = (up, lo)
                    else:
                        self.hands.pop('hand' + side)
                    self._grip_src[side] = gp
        h = cfg['head']
        im = P(h['piece'])
        if h.get('hair_dark'):  # hair darker than a fur hood, so the hood's edge reads
            im = darken_hair(im, h['hair_dark'])
        self.head = Part(im, _pt(im, h['pivot']), _pt(im, h['pivot']) - (0, 100.0))
        t = cfg['torso']
        im = P(t['piece'])
        self.torso = Part(im, _pt(im, t['hip']), _pt(im, t['neck']))
        # The pelvis (belt and apron) cut off the chest so it swings with the
        # stride while the chest counters it (developer report 2026-11-28: the
        # belt looked wooden).
        self.pelvis = None
        pc = cfg.get('pelvis')
        if pc:
            pim = P(pc['piece'])
            self.pelvis = Part(pim, _pt(pim, pc['hip']), _pt(pim, pc['hip']) + (0, 100.0))
        if t.get('belt'):
            by = int(im.height * t['belt'])
            hip = _pt(im, t['hip'])
            pel = im.crop((0, by, im.width, im.height))
            self.pelvis = Part(pel, hip - (0, by), hip - (0, by) + (0, 100.0))
            ch = np.asarray(im).astype(np.float32).copy()
            cut = by + int(im.height * 0.05)
            ch[cut:, :, 3] = 0
            self.torso = Part(Image.fromarray(ch.astype(np.uint8), 'RGBA'), self.torso.a, self.torso.b)
        self.mantle = None
        mc = cfg.get('mantle')
        if mc:
            mi = profile_piece(mc['kind'], mc['look'], mc['i'])
            if mi is not None:
                mi = _crop_alpha(mi)
                self.mantle = (Part(mi, _pt(mi, mc['anchor']), _pt(mi, mc['anchor']) + (0, 100.0)), mc)
        self.cape = None
        if cfg.get('cape'):
            c = cfg['cape']
            im = P(c['piece'])
            self.cape = (Part(im, _pt(im, c['anchor']), _pt(im, c['anchor']) + (0, 100.0)), c)
        # scale: hip-to-ankle in the art = THIGH + SHIN
        up, lo = self.limbs['legN']
        leg_px = np.hypot(*(up.b - up.a)) + np.hypot(*(lo.b - lo.a))
        self.g = (THIGH + SHIN) / leg_px * PX * cfg.get('scale', 1.0)
        for side, gp in self._grip_src.items():  # FIST_W units across, any look
            self.grips[side] = grip_hand(gp, FIST_W * cfg.get('fist_w', 1.0) * PX / self.g, side == 'F')
        if look:  # profile boots, sole on the ground under the ankle
            for i, side in enumerate('NF'):
                bt = profile_piece('feet', look, i)
                old = self.feet.get('foot' + side)
                if bt is not None:
                    w = old.im.width if old is not None else FOOT_L * PX / self.g
                    self.feet['foot' + side] = profile_foot(bt, w * cfg.get('boot_w', 1.0), ANKLE_H * PX / self.g)

    def joints(self, pose):
        p = dict(BASE_POSE)
        p.update(pose)
        hip = np.asarray(p['hip'], float)
        lean = p['lean']
        b = p.get('breath', 0.0)

        def T(v):
            return hip + rot(np.asarray(v, float), lean)
        J = {'hip': hip, 'lean': lean, 'tilt': p['tilt'], 'drag': p['drag'], 'p': p}
        # a look drawn in true profile sets its own shoulders and hips (both
        # sides near the body's midline, legs out of the pelvis)
        neck0 = self.cfg.get('neck_at', NECK)
        shn, shf = self.cfg.get('sh', (SH_N, SH_F))
        hipn, hipf = self.cfg.get('hips', (HIP_N, HIP_F))
        J['neck'] = T((neck0[0], neck0[1] - 0.035 * b))
        J['shN'] = T((shn[0] - 0.02 * b, shn[1] - 0.04 * b))
        J['shF'] = T((shf[0] + 0.01 * b, shf[1] - 0.04 * b))
        J['hipN'], J['hipF'] = T(hipn), T(hipf)
        J['amulet'] = T((AMU[0], AMU[1] - 0.03 * b))
        for side in 'NF':
            up, lo = self.limbs['leg' + side]
            l1, l2 = np.hypot(*(up.b - up.a)) * self.g / PX, np.hypot(*(lo.b - lo.a)) * self.g / PX
            knee, ank = ik(J['hip' + side], p['f' + side], l1, l2, (1.0, -0.15))
            J['knee' + side], J['ank' + side] = knee, ank
            up, lo = self.limbs['arm' + side]
            l1, l2 = np.hypot(*(up.b - up.a)) * self.g / PX, np.hypot(*(lo.b - lo.a)) * self.g / PX
            el, wr = ik(J['sh' + side], p['h' + side], l1, l2, p['e' + side])
            J['el' + side], J['wr' + side] = el, wr
            d = (wr - el) / max(np.hypot(*(wr - el)), 1e-6)
            J['fist' + side] = wr + d * FIST * 0.6
            J['fdir' + side] = d
        return J

    def draw(self, pose, skip=()):
        J = self.joints(pose)
        p = J['p']
        cv = Image.new('RGBA', (int((X1 - X0) * PX), int((Y1 - Y0) * PX)), (0, 0, 0, 0))
        g = self.g
        cape_front = None
        shoulder = None
        if self.cape:
            part, c = self.cape
            dx, dy = J['drag']
            ang = J['lean'] * 0.6 - 0.18 * dx + c.get('turn', 0.0)
            at = J['neck'] + rot(np.asarray(c.get('at', (0.0, 0.0)), float), J['lean'])
            place_rigid(cv, part, at, ang, g * c.get('k', 1.0))
            if c.get('front'):  # the hood over the head: drawn again after it
                im = part.im
                fy = int(im.height * c['front'])
                top = im.crop((0, 0, im.width, fy))
                ta = np.asarray(top).astype(np.float32)
                ramp = np.clip((fy - np.arange(fy)) / 18.0, 0, 1)
                ta[..., 3] *= ramp[:, None]
                cape_front = (Part(Image.fromarray(ta.astype(np.uint8), 'RGBA'), part.a, part.b), at, ang)
            if c.get('shoulder'):  # a patch of the pelt laid over the near shoulder
                shoulder = (Part(feather_rect(part.im, c['shoulder']), part.a, part.b), at, ang)

        def arm(side):
            held = self.cfg.get('held' + side)
            if 'arm' + side in skip:
                return
            up, lo = self.limbs['arm' + side]
            place(cv, up, J['sh' + side], J['el' + side], g)
            place(cv, lo, J['el' + side], J['wr' + side], g)
            gk = self.grips.get(side)
            if gk:
                d = J['fdir' + side]
                part = gk[0] if (side == 'N' and 'fill' in skip) else gk[1]
                place_rigid(cv, part, J['fist' + side], np.arctan2(d[1], d[0]) - np.pi / 2, g)
            hk = self.hands.get('hand' + side)
            if hk:
                d = J['fdir' + side]
                place_rigid(cv, hk, J['wr' + side] - d * 0.04, np.arctan2(d[1], d[0]) - np.pi / 2, g)
            if held:
                d = J['fdir' + side]
                ang = held['fixed'] if 'fixed' in held else np.arctan2(d[1], d[0]) - np.pi / 2
                place_rigid(cv, self.held[side], J['fist' + side], ang + held.get('turn', 0.0), g * held.get('scale', 1.0))

        def leg(side):
            up, lo = self.limbs['leg' + side]
            place(cv, up, J['hip' + side], J['knee' + side], g)
            place(cv, lo, J['knee' + side], J['ank' + side], g)
            fk = self.feet.get('foot' + side)
            if fk:
                place_rigid(cv, fk, J['ank' + side], p['p' + side], g)

        arm('F')
        leg('F')
        leg('N')
        sway = float(p.get('sway', 0.0))
        neck = J['hip'] + rot(J['neck'] - J['hip'], -0.35 * sway)
        tk = self.cfg['torso'].get('k', 1.0)
        place(cv, self.torso, J['hip'], neck, g * tk, stretch=(0.92, 1.08))
        torso_at = (neck, g * tk)
        if self.pelvis:
            pk = self.cfg.get('pelvis', {})
            place_rigid(cv, self.pelvis, J['hip'] + rot(np.asarray(pk.get('at', (0.0, 0.0)), float), J['lean']),
                        J['lean'] * 0.7 + sway, g * pk.get('k', 1.0))
        over = J['fistN'][1] < J['shN'][1] - 0.55
        if over:
            arm('N')
        if 'head' not in skip:
            place_rigid(cv, self.head, J['neck'], J['lean'] * 0.5 + p['tilt'] + self.cfg['head'].get('turn', 0.0),
                        g * self.cfg['head'].get('k', 1.0))
        if shoulder and 'armN' not in skip:
            place_rigid(cv, shoulder[0], shoulder[1], shoulder[2], g)
        if cape_front and 'head' not in skip:
            place_rigid(cv, cape_front[0], cape_front[1], cape_front[2], g)
        if not over:
            arm('N')
        ov = self.cfg['torso'].get('over')
        if ov and 'armN' not in skip:  # the pelt on the near shoulder, over the arm
            if not hasattr(self, '_torso_over'):
                self._torso_over = Part(feather_rect(self.torso.im, ov, 0.05), self.torso.a, self.torso.b)
            place(cv, self._torso_over, J['hip'], torso_at[0], torso_at[1], stretch=(0.92, 1.08))
        if self.mantle and 'armN' not in skip:
            m, c = self.mantle
            place_rigid(cv, m, J['shN'] + rot(np.asarray(c.get('at', (0.0, 0.0)), float), J['lean']),
                        J['lean'] + c.get('turn', 0.0) - 0.35 * sway, g * c.get('scale', 1.0))
        return cv, J


def to_px(pt):
    return ((pt[0] - X0) * PX / 2, (pt[1] - Y0) * PX / 2)


def render(char, pose, skip=()):
    """RGBA cell image, the near fist and the amulet in cell px (like rig.render);
    `skip` leaves out parts ("armN", "head") for severed variants."""
    cv, J = char.draw(pose, skip)
    img = cv.resize(CELL, Image.LANCZOS)
    hand, amu = to_px(J['fistN']), to_px(J['amulet'])
    p = dict(BASE_POSE)
    p.update(pose)
    ang = p['rot']
    if ang:
        P = 160
        big = Image.new('RGBA', (img.size[0] + 2 * P, img.size[1] + 2 * P), (0, 0, 0, 0))
        big.paste(img, (P, P))
        piv = to_px(p['pivot'])
        big = big.rotate(ang, resample=Image.BICUBIC, center=(piv[0] + P, piv[1] + P))
        th = np.radians(ang)

        def rp(q):
            dx, dy = q[0] - piv[0], q[1] - piv[1]
            return (piv[0] + dx * np.cos(th) + dy * np.sin(th), piv[1] - dx * np.sin(th) + dy * np.cos(th))
        hand, amu = rp(hand), rp(amu)
        dy = 0
        if p.get('rest'):
            a = np.asarray(big)[..., 3]
            ys = np.where(a.max(axis=1) > 128)[0]
            if len(ys):
                dy = int(round(to_px((0.0, 0.0))[1] + P - ys.max() - 1))
        img = big.crop((P, P - dy, P + img.size[0], P - dy + img.size[1]))
        hand, amu = (hand[0], hand[1] + dy), (amu[0], amu[1] + dy)
    grow = float(char.cfg.get('grow', 1.0))
    if grow != 1.0:  # the whole figure scaled about its ground point (a look drawn smaller)
        ox, oy = to_px((0.0, 0.0))
        inv = 1.0 / grow
        img = img.transform(img.size, Image.AFFINE, (inv, 0, ox - ox * inv, 0, inv, oy - oy * inv), resample=Image.BICUBIC)
        hand = (ox + (hand[0] - ox) * grow, oy + (hand[1] - oy) * grow)
        amu = (ox + (amu[0] - ox) * grow, oy + (amu[1] - oy) * grow)
    return img, [round(float(hand[0]), 1), round(float(hand[1]), 1)], [round(float(amu[0]), 1), round(float(amu[1]), 1)]


FIST_R = 17.0  # cell px: the near fist and a bit of the wrist


def render_fist(char, pose):
    """The near fist alone (RGBA cell, like render): the pixels the near arm adds
    to the frame within FIST_R of the fist. The game draws it over the weapon,
    so the grip sits in the hand, not in front of it."""
    full, hand, _ = render(char, pose, skip=('fill',))  # the grip hole open
    bare, _, _ = render(char, pose, skip=('armN',))
    a = np.asarray(full).astype(np.int16)
    b = np.asarray(bare).astype(np.int16)
    arm = (np.abs(a - b).max(axis=2) > 10)
    h, w = arm.shape
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.hypot(xx - hand[0], yy - hand[1])
    r = FIST_R * float(char.cfg.get('grow', 1.0))
    k = np.clip((r + 3.0 - d) / 3.0, 0.0, 1.0) * arm
    out = np.asarray(full).astype(np.float32).copy()
    out[..., 3] *= k
    return Image.fromarray(out.astype(np.uint8), 'RGBA')


def fist_dir(char, pose):
    """Direction of the near forearm at the fist (radians, cell space, y down),
    after the pose's whole-body rotation: the game lays the weapon across it."""
    J = char.joints(pose)
    d = J['fdirN']
    p = dict(BASE_POSE)
    p.update(pose)
    return round(float(np.arctan2(d[1], d[0]) - np.radians(p['rot'] or 0.0)), 3)
