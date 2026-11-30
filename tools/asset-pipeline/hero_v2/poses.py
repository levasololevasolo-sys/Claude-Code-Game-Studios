"""Key poses of the redrawn hero (Ждан v2, design/art/hero-v2-order.md).

One function per animation; each returns a list of frame dicts. Units are hero
heights (H = 1): x forward (the hero faces right), y down, the ground at y = 0.
A frame gives the pelvis `p`, the torso `lean` (radians, + = forward), the
near fist `hN` and the weapon angle `wa` (0 = forward, + = down, pointing to
the weapon's head), the far fist `hF` (None = on the handle behind the near
fist, a two-handed grip), the feet `fN`/`fF`, a whole-body turn `rot` (roll)
and the layer of the weapon (`front`: over the body, `back`: under it).

The names and frame counts are what HeroSprite and HeroVisual.choose() ask for
(src/player/hero_sprite.gd). Deterministic, no randomness.
"""
import math

TAU = 2 * math.pi
PI = math.pi

# Body measures, hero heights (a stocky hero, about four heads tall).
HIP_Y = -0.41      # pelvis over the ground, standing
TORSO = 0.30       # pelvis to the shoulders
NECK = 0.05
HEAD_R = 0.115     # the bear hood makes the head big
UPPER_ARM = 0.18
FOREARM = 0.165
THIGH = 0.205
SHIN = 0.195
ANKLE_Y = -0.035
GRIP_GAP = 0.11    # near fist to far fist along the handle (two-handed)


def lerp(a, b, k):
    if isinstance(a, tuple):
        return tuple(lerp(x, y, k) for x, y in zip(a, b))
    return a + (b - a) * k


def ease_in(k):
    return k * k


def ease_out(k):
    return 1 - (1 - k) ** 2


def ease_io(k):
    return k * k * (3 - 2 * k)


BASE = dict(p=(0.0, HIP_Y), lean=0.08, head=0.0, hN=(0.12, -0.40), wa=0.35, hF=None, wa2=None,
            fN=(0.10, ANKLE_Y), fF=(-0.09, ANKLE_Y), kN=1.0, kF=1.0, rot=0.0, layer='front',
            cape=0.0, breath=0.0, weapon=True, pivot=None, ground=False, note='')


def F(**kw):
    d = dict(BASE)
    d.update(kw)
    return d


def mix(a, b, k):
    """Pose between two frame dicts (numbers and points lerped, the rest from a)."""
    out = dict(a)
    for key, v in a.items():
        w = b.get(key)
        if w is None or v is None:
            out[key] = v if k < 0.5 else w
        elif isinstance(v, (int, float)) and not isinstance(v, bool):
            out[key] = lerp(v, w, k)
        elif isinstance(v, tuple):
            out[key] = lerp(v, w, k)
        else:
            out[key] = v if k < 0.5 else w
    return out


# ---------------------------------------------------------------- locomotion

def idle(n=6):
    """Breath with the club held low across the body in both hands (the
    owner's reference): inhale lifts the chest and the club head a little."""
    out = []
    for i in range(n):
        s = math.sin(TAU * i / n)
        out.append(F(p=(0.0, HIP_Y + 0.012 * s), lean=0.10 - 0.03 * s, breath=0.5 - 0.5 * s,
                     hN=(0.13, -0.385 + 0.014 * s), wa=0.30 - 0.07 * s, head=0.05 * s,
                     fN=(0.11, ANKLE_Y), fF=(-0.10, ANKLE_Y), cape=0.06 * s,
                     note='breath: chest up' if s < -0.5 else ('breath: chest down' if s > 0.5 else 'breath')))
    return out


def run(n=8):
    """Heavy run, club carried two-handed at the chest, head up-back over the
    near shoulder; the cape streams."""
    out = []
    for i in range(n):
        q = TAU * i / n

        def foot(ph):
            x = 0.04 + 0.20 * math.cos(ph)
            lift = 0.11 * max(0.0, -math.sin(ph)) ** 0.9
            return (x, ANKLE_Y - lift)
        bob = 0.04 * abs(math.sin(q))   # contact (0, 4) low, passing (2, 6) high
        out.append(F(p=(0.03, HIP_Y + 0.015 - bob), lean=0.30, head=-0.12,
                     hN=(0.16 + 0.015 * math.cos(q), -0.60 - 0.01 * math.sin(q)), wa=-2.05,
                     fN=foot(q), fF=foot(q + PI), kN=1.0, kF=1.0, cape=0.35 + 0.05 * math.sin(2 * q),
                     note='contact' if i in (0, 4) else ('passing' if i in (2, 6) else 'push')))
    return out


def jump(n=4):
    k0 = F(p=(0.0, HIP_Y + 0.08), lean=0.32, hN=(0.12, -0.34), wa=0.9, fN=(0.10, ANKLE_Y), fF=(-0.08, ANKLE_Y),
           note='anticipation: deep crouch')
    k1 = F(p=(0.02, HIP_Y - 0.06), lean=0.12, hN=(0.12, -0.70), wa=-1.9, fN=(0.06, -0.02), fF=(-0.10, -0.06),
           note='push-off: body fully stretched')
    k2 = F(p=(0.02, HIP_Y - 0.16), lean=0.10, hN=(0.14, -0.78), wa=-1.7, fN=(0.12, -0.20), fF=(-0.06, -0.14),
           cape=0.3, note='rise: knees tuck')
    k3 = F(p=(0.02, HIP_Y - 0.20), lean=0.06, hN=(0.16, -0.76), wa=-1.4, fN=(0.13, -0.24), fF=(-0.02, -0.20),
           cape=0.15, note='apex')
    return [k0, k1, k2, k3][:n]


def fall(n=3):
    out = []
    for i in range(n):
        s = math.sin(TAU * i / n)
        out.append(F(p=(0.0, HIP_Y - 0.16), lean=0.0, head=-0.08, hN=(0.17, -0.80 + 0.01 * s), wa=-1.3 - 0.05 * s,
                     fN=(0.10, -0.10 + 0.01 * s), fF=(-0.08, -0.06 - 0.01 * s), cape=-0.35 + 0.05 * s,
                     note='falling, cape lifts up'))
    return out


def land(n=3):
    k0 = F(p=(0.0, HIP_Y + 0.12), lean=0.38, hN=(0.16, -0.30), wa=0.95, fN=(0.13, ANKLE_Y), fF=(-0.10, ANKLE_Y),
           cape=-0.1, note='impact: deepest squash')
    k1 = F(p=(0.0, HIP_Y + 0.06), lean=0.24, hN=(0.14, -0.36), wa=0.6, fN=(0.12, ANKLE_Y), fF=(-0.10, ANKLE_Y),
           note='absorb')
    k2 = mix(k1, idle()[0], 0.7)
    k2['note'] = 'recover to idle'
    return [k0, k1, k2][:n]


def roll(n=8):
    """Tucked roll forward over the near shoulder, club pressed along the body:
    the tuck is held and turns once round the ball's centre, which rolls along
    the ground (the body never sinks below it)."""
    out = []
    for i in range(n):
        k = i / (n - 1)
        a = ease_io(k) * TAU
        cx = -0.02 + 0.30 * k
        cy = -0.21
        px, py = cx - 0.08, cy + 0.08
        out.append(F(p=(px, py), pivot=(cx, cy), ground=True, lean=1.2, head=0.6, rot=a, hN=(px + 0.16, py - 0.10), wa=-0.42,
                     fN=(px + 0.10, py + 0.10), fF=(px + 0.04, py + 0.11), cape=0.6,
                     layer='front', note='tuck, knees to the chest, turned %d deg' % round(math.degrees(a))))
    out[0].update(p=(-0.03, HIP_Y + 0.07), pivot=None, ground=False, rot=0.0, lean=0.75, head=0.2, hN=(0.16, -0.34), fN=(0.14, ANKLE_Y),
                  fF=(-0.12, ANKLE_Y), note='dive start: low, leaning in')
    out[-1].update(p=(0.27, HIP_Y + 0.08), pivot=None, ground=False, rot=0.0, lean=0.35, head=0.0, hN=(0.42, -0.36), fN=(0.38, ANKLE_Y),
                   fF=(0.18, ANKLE_Y), note='come up in a crouch')
    return out


def dash(n=5):
    """Low shoulder-charge burst, club trailing behind."""
    k0 = F(p=(0.0, HIP_Y + 0.06), lean=0.55, hN=(0.02, -0.40), wa=PI - 0.35, layer='back',
           fN=(0.14, ANKLE_Y), fF=(-0.14, ANKLE_Y), cape=0.2, note='lean in')
    k1 = F(p=(0.10, HIP_Y + 0.05), lean=0.85, hN=(0.02, -0.38), wa=PI - 0.15, layer='back',
           fN=(0.28, -0.06), fF=(-0.18, -0.02), cape=0.7, note='burst: body almost flat, shoulder first')
    k2 = dict(k1, p=(0.12, HIP_Y + 0.05), cape=0.8, note='hold (afterimage frame)')
    k3 = F(p=(0.10, HIP_Y + 0.06), lean=0.6, hN=(0.10, -0.42), wa=PI - 0.6, layer='back',
           fN=(0.30, ANKLE_Y), fF=(-0.04, ANKLE_Y), cape=0.5, note='brake: front foot plants')
    k4 = mix(k3, idle()[0], 0.6)
    k4['note'] = 'recover'
    return [k0, k1, k2, k3, k4][:n]


# ---------------------------------------------------------------- strikes

def _swing(keys, n):
    """Frames over swing keys [(t, frame)], t in 0..1 (eased between keys)."""
    out = []
    for i in range(n):
        t = i / (n - 1)
        for j in range(len(keys) - 1):
            t0, a = keys[j]
            t1, b = keys[j + 1]
            if t0 <= t <= t1:
                k = (t - t0) / max(t1 - t0, 1e-6)
                f = mix(a, b, ease_io(k))
                f['note'] = a['note'] if k < 0.5 else b['note']
                out.append(f)
                break
    return out


def strike_1(n=7):
    """Forehand: weight back with the club cocked over the back shoulder, a wide
    step and a diagonal blow down-forward, the club dropped low after it."""
    ready = F(p=(-0.04, HIP_Y + 0.03), lean=-0.18, hN=(0.0, -0.72), wa=-2.5, layer='back',
              fN=(0.06, -0.02), fF=(-0.14, ANKLE_Y), head=-0.1,
              note='anticipation: weight on the back leg, front heel up, club over the back shoulder')
    swing = F(p=(0.05, HIP_Y + 0.04), lean=0.2, hN=(0.18, -0.66), wa=-0.9, layer='front',
              fN=(0.22, -0.03), fF=(-0.12, ANKLE_Y), note='swing: front foot steps, smear frame')
    hit = F(p=(0.12, HIP_Y + 0.08), lean=0.52, hN=(0.34, -0.42), wa=0.45, layer='front',
            fN=(0.34, ANKLE_Y), fF=(-0.12, ANKLE_Y), cape=0.3, note='impact: wide step, knee bent, arms straight')
    thru = F(p=(0.12, HIP_Y + 0.10), lean=0.62, hN=(0.30, -0.24), wa=1.35, layer='front',
             fN=(0.34, ANKLE_Y), fF=(-0.10, ANKLE_Y), cape=0.4, head=0.15,
             note='follow-through: club head on the ground, shoulders slump')
    back = F(p=(0.08, HIP_Y + 0.04), lean=0.3, hN=(0.20, -0.36), wa=0.7, layer='front',
             fN=(0.24, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='recover: pull the club up')
    return _swing([(0.0, ready), (0.25, swing), (0.42, hit), (0.68, thru), (1.0, back)], n)


def strike_2(n=7):
    """Backhand: from low-forward rip the club up and back across."""
    low = F(p=(0.06, HIP_Y + 0.06), lean=0.40, hN=(0.22, -0.34), wa=1.3, layer='front',
            fN=(0.24, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='anticipation: from the low follow-through')
    rise = F(p=(0.10, HIP_Y + 0.02), lean=0.15, hN=(0.30, -0.60), wa=-0.2, layer='front',
             fN=(0.26, ANKLE_Y), fF=(-0.04, ANKLE_Y), note='swing up: smear frame')
    hit = F(p=(0.12, HIP_Y - 0.01), lean=-0.05, hN=(0.26, -0.80), wa=-1.15, layer='front',
            fN=(0.26, ANKLE_Y), fF=(0.0, ANKLE_Y), head=-0.15, note='impact: weapon up-forward')
    thru = F(p=(0.10, HIP_Y + 0.0), lean=-0.15, hN=(0.12, -0.84), wa=-2.2, layer='back',
             fN=(0.24, ANKLE_Y), fF=(-0.02, ANKLE_Y), head=-0.15, note='follow-through over the head')
    back = mix(thru, idle()[0], 0.6)
    back['note'] = 'recover'
    return _swing([(0.0, low), (0.28, rise), (0.45, hit), (0.7, thru), (1.0, back)], n)


def strike_3(n=9):
    """Combo finisher: a two-handed overhead slam that cracks the ground."""
    k0 = F(p=(-0.02, HIP_Y + 0.08), lean=0.25, hN=(0.08, -0.36), wa=2.6, layer='back',
           fN=(0.10, ANKLE_Y), fF=(-0.14, ANKLE_Y), note='gather: crouch, club drawn back low')
    k1 = F(p=(-0.04, HIP_Y - 0.03), lean=-0.30, hN=(-0.02, -0.90), wa=-2.6, layer='back',
           fN=(0.12, -0.02), fF=(-0.14, ANKLE_Y), head=-0.2, note='anticipation: rear back, club behind the head, on the toes')
    k2 = F(p=(0.02, HIP_Y - 0.12), lean=-0.32, hN=(0.02, -1.0), wa=-2.9, layer='back',
           fN=(0.12, -0.09), fF=(-0.10, -0.07), head=-0.2, cape=0.3, note='peak: hop, feet off the ground, back arched')
    k3 = F(p=(0.10, HIP_Y - 0.06), lean=0.5, hN=(0.30, -0.78), wa=-0.78, layer='front',
           fN=(0.24, -0.04), fF=(-0.06, -0.05), cape=0.5, note='slam: body folds forward, club up-forward at 45 deg, smear')
    k4 = F(p=(0.14, HIP_Y + 0.12), lean=0.68, hN=(0.36, -0.26), wa=0.95, layer='front',
           fN=(0.30, ANKLE_Y), fF=(-0.10, ANKLE_Y), cape=0.6, note='impact: club head on the ground, deep squash')
    k5 = dict(k4, note='impact hold (shake)')
    k6 = F(p=(0.12, HIP_Y + 0.07), lean=0.45, hN=(0.30, -0.36), wa=0.7, layer='front',
           fN=(0.30, ANKLE_Y), fF=(-0.06, ANKLE_Y), cape=0.4, note='rise halfway, club lifted')
    k7 = F(p=(0.08, HIP_Y + 0.02), lean=0.18, hN=(0.18, -0.38), wa=0.4, layer='front',
           fN=(0.22, ANKLE_Y), fF=(-0.08, ANKLE_Y), note='almost upright')
    return _swing([(0.0, k0), (0.125, k1), (0.25, k2), (0.375, k3), (0.5, k4), (0.625, k5), (0.75, k6), (1.0, k7)], n)


def strike_up(n=7):
    low = F(p=(0.02, HIP_Y + 0.08), lean=0.35, hN=(0.16, -0.32), wa=1.1, layer='front',
            fN=(0.14, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='anticipation: crouch, club low-forward')
    mid = F(p=(0.04, HIP_Y - 0.02), lean=0.0, hN=(0.20, -0.72), wa=-0.6, layer='front',
            fN=(0.12, ANKLE_Y), fF=(-0.08, ANKLE_Y), head=-0.2, note='swing up: smear frame')
    top = F(p=(0.04, HIP_Y - 0.06), lean=-0.12, hN=(0.10, -1.0), wa=-1.62, layer='front',
            fN=(0.12, -0.02), fF=(-0.08, -0.04), head=-0.35, note='impact: club straight up, body stretched')
    thru = F(p=(0.02, HIP_Y - 0.02), lean=-0.2, hN=(0.0, -0.96), wa=-2.15, layer='back',
             fN=(0.12, ANKLE_Y), fF=(-0.10, ANKLE_Y), head=-0.3, note='follow-through behind the head')
    back = mix(thru, idle()[0], 0.6)
    back['note'] = 'recover'
    return _swing([(0.0, low), (0.3, mid), (0.48, top), (0.72, thru), (1.0, back)], n)


def strike_down(n=6):
    """In the air: club driven straight down under the feet (pogo blow)."""
    up = F(p=(0.0, HIP_Y - 0.18), lean=0.0, hN=(0.12, -0.86), wa=-1.5, layer='front',
           fN=(0.10, -0.24), fF=(-0.06, -0.20), cape=-0.2, note='anticipation: club raised, knees tucked')
    mid = F(p=(0.0, HIP_Y - 0.18), lean=0.15, hN=(0.12, -0.55), wa=0.6, layer='front',
            fN=(0.08, -0.26), fF=(-0.06, -0.22), cape=-0.3, note='drive: smear frame')
    hit = F(p=(0.0, HIP_Y - 0.18), lean=0.2, hN=(0.08, -0.40), wa=1.57, layer='front',
            fN=(0.10, -0.28), fF=(-0.08, -0.24), cape=-0.35, note='impact: club points straight down below the boots')
    hold = dict(hit, note='hold')
    back = F(p=(0.0, HIP_Y - 0.18), lean=0.08, hN=(0.12, -0.50), wa=1.0, layer='front',
             fN=(0.10, -0.20), fF=(-0.06, -0.18), cape=-0.25, note='recover in the air')
    return _swing([(0.0, up), (0.3, mid), (0.5, hit), (0.75, hold), (1.0, back)], n)


# ---------------------------------------------------------------- reactions

def hurt(n=3):
    k0 = F(p=(-0.04, HIP_Y + 0.02), lean=-0.30, head=-0.35, hN=(0.06, -0.50), wa=0.9,
           fN=(0.10, ANKLE_Y), fF=(-0.14, ANKLE_Y), cape=0.2, note='hit: thrown back, head snaps back')
    k1 = F(p=(-0.06, HIP_Y + 0.04), lean=-0.15, head=-0.15, hN=(0.08, -0.44), wa=0.7,
           fN=(0.08, ANKLE_Y), fF=(-0.16, ANKLE_Y), cape=0.1, note='stagger')
    k2 = mix(k1, idle()[0], 0.6)
    k2['note'] = 'recover'
    return [k0, k1, k2][:n]


def death(n=10):
    """Stagger, the club drops, sink onto the knees, sway, then face-down."""
    keys = [
        (0.0, F(p=(-0.04, HIP_Y + 0.02), lean=-0.38, head=-0.45, hN=(0.08, -0.50), wa=0.9,
                fN=(0.08, ANKLE_Y), fF=(-0.16, ANKLE_Y), note='mortal blow: thrown back')),
        (0.12, F(p=(-0.07, HIP_Y + 0.05), lean=-0.12, head=-0.1, hN=(0.16, -0.30), wa=1.4,
                 fN=(0.04, ANKLE_Y), fF=(-0.20, ANKLE_Y), note='stagger back, the club slips')),
        (0.24, F(p=(-0.04, HIP_Y + 0.12), lean=0.2, head=0.3, hN=(0.20, -0.18), wa=1.5, weapon=False,
                 fN=(0.10, ANKLE_Y), fF=(-0.14, ANKLE_Y), note='club falls away (no rod from here), knees buckle')),
        (0.4, F(p=(-0.06, -0.21), lean=0.25, head=0.35, hN=(0.12, -0.08), wa=1.5, weapon=False,
                fN=(0.17, ANKLE_Y), fF=(-0.24, ANKLE_Y), note='drops onto the knees, body settles')),
        (0.55, F(p=(-0.06, -0.22), lean=-0.05, head=0.1, hN=(0.06, -0.14), wa=1.5, weapon=False,
                 fN=(0.17, ANKLE_Y), fF=(-0.24, ANKLE_Y), note='on the knees, sways back, head lolls')),
        (0.72, F(p=(0.0, -0.20), lean=0.9, head=0.5, hN=(0.28, -0.06), wa=1.5, weapon=False,
                 fN=(-0.10, ANKLE_Y), fF=(-0.22, ANKLE_Y), note='topples forward')),
        (0.86, F(p=(0.05, -0.13), lean=1.35, head=0.4, hN=(0.40, -0.04), wa=1.5, weapon=False,
                 fN=(-0.26, ANKLE_Y), fF=(-0.32, ANKLE_Y), cape=0.5, note='hits the ground')),
        (1.0, F(p=(0.06, -0.10), lean=1.52, head=0.3, hN=(0.42, -0.03), wa=1.5, weapon=False,
                fN=(-0.31, ANKLE_Y), fF=(-0.37, ANKLE_Y), cape=0.65, note='face-down, still, the pelt over him')),
    ]
    return _swing(keys, n)


def flare(n=8):
    """Вспышка: plant the club, the far hand presses the amulet, a roar of light."""
    keys = [
        (0.0, F(p=(0.0, HIP_Y + 0.02), lean=0.15, hN=(0.12, -0.42), wa=0.4, fN=(0.11, ANKLE_Y), fF=(-0.10, ANKLE_Y),
                note='gather')),
        (0.25, F(p=(0.0, HIP_Y + 0.08), lean=0.35, hN=(0.22, -0.40), wa=PI / 2, hF=(0.06, -0.66), wa2=None,
                 fN=(0.13, ANKLE_Y), fF=(-0.12, ANKLE_Y), note='plant: club head down into the ground, far fist to the amulet')),
        (0.5, F(p=(0.0, HIP_Y + 0.02), lean=-0.25, head=-0.35, hN=(0.22, -0.40), wa=PI / 2, hF=(0.07, -0.70),
                fN=(0.13, ANKLE_Y), fF=(-0.12, ANKLE_Y), cape=0.4, breath=1.0, note='roar: chest out, head back, light bursts')),
        (0.75, F(p=(0.0, HIP_Y + 0.02), lean=-0.2, head=-0.3, hN=(0.22, -0.40), wa=PI / 2, hF=(0.07, -0.70),
                 fN=(0.13, ANKLE_Y), fF=(-0.12, ANKLE_Y), cape=0.5, breath=1.0, note='hold the roar')),
        (1.0, F(p=(0.0, HIP_Y + 0.0), lean=0.1, hN=(0.13, -0.42), wa=0.4, fN=(0.11, ANKLE_Y), fF=(-0.10, ANKLE_Y),
                note='pull the club up, back to the stance')),
    ]
    return _swing(keys, n)


def parry(n=5):
    """Guard (frames 0-2 raise and hold), 3 = recoil after a catch, 4 = the
    guard knocked open after a whiff (HeroVisual.parry_k)."""
    g0 = F(p=(0.0, HIP_Y + 0.04), lean=0.15, hN=(0.20, -0.56), wa=-1.2, fN=(0.12, ANKLE_Y), fF=(-0.12, ANKLE_Y),
           note='raise the guard')
    g1 = F(p=(0.0, HIP_Y + 0.06), lean=0.2, hN=(0.24, -0.66), wa=-1.45, fN=(0.14, ANKLE_Y), fF=(-0.13, ANKLE_Y),
           note='guard: handle upright before the face, braced')
    g2 = dict(g1, p=(0.0, HIP_Y + 0.07), note='guard held')
    rec = F(p=(-0.09, HIP_Y + 0.05), lean=-0.28, hN=(0.12, -0.68), wa=-1.85, fN=(0.06, ANKLE_Y), fF=(-0.26, ANKLE_Y),
            head=-0.15, cape=0.25, note='catch: torso pushed back, back foot slides, sparks at the handle')
    opn = F(p=(-0.05, HIP_Y + 0.0), lean=-0.38, hN=(0.06, -0.80), wa=-2.4, layer='back', fN=(0.13, -0.07),
            fF=(-0.17, ANKLE_Y), head=-0.25, note='whiff: guard knocked up and open, back arched, front foot up')
    return [g0, g1, g2, rec, opn][:n]


# ---------------------------------------------------------------- new moves

def charge(n=4):
    """Held charged strike: club cocked far back over the shoulder, trembling."""
    out = []
    for i in range(n):
        s = math.sin(TAU * i / n)
        out.append(F(p=(-0.03 + 0.004 * s, HIP_Y + 0.07), lean=-0.05, hN=(-0.02, -0.72 + 0.006 * s), wa=-2.7 + 0.03 * s,
                     layer='back', fN=(0.16, ANKLE_Y), fF=(-0.16, ANKLE_Y), head=0.05, cape=0.1,
                     note='charging: wide stance, club far back (loop, tremble)'))
    return out


def spin(n=6):
    """Whirl: the club swept round at chest height (side view: in front,
    toward the viewer, behind, away)."""
    out = []
    for i in range(n):
        a = TAU * i / n
        fwd = math.cos(a)
        out.append(F(p=(0.0, HIP_Y + 0.05), lean=0.1, hN=(0.10 + 0.14 * fwd, -0.58), wa=0.0 if fwd >= 0 else PI,
                     layer='front' if math.sin(a) >= -0.2 else 'back', fN=(0.14, ANKLE_Y), fF=(-0.14, ANKLE_Y), cape=0.6,
                     note='whirl %d deg (%s)' % (round(math.degrees(a)), 'club forward' if fwd > 0.3 else ('club behind' if fwd < -0.3 else 'club across'))))
    return out


def throw(n=6):
    """Sub-weapon throw with the far hand; the near hand keeps the club low."""
    keys = [
        (0.0, F(p=(0.0, HIP_Y + 0.02), lean=0.1, hN=(0.14, -0.40), wa=0.5, hF=(-0.02, -0.52), wa2=None,
                fN=(0.11, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='reach for the throw')),
        (0.35, F(p=(-0.03, HIP_Y + 0.03), lean=-0.15, hN=(0.12, -0.40), wa=0.6, hF=(-0.16, -0.78), wa2=None,
                 fN=(0.13, ANKLE_Y), fF=(-0.14, ANKLE_Y), head=-0.1, note='wind-up: far arm back and up')),
        (0.6, F(p=(0.06, HIP_Y + 0.04), lean=0.35, hN=(0.12, -0.40), wa=0.8, hF=(0.40, -0.64), wa2=None,
                fN=(0.22, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='release: far arm thrown forward')),
        (1.0, F(p=(0.04, HIP_Y + 0.02), lean=0.15, hN=(0.14, -0.40), wa=0.5, hF=(0.10, -0.46), wa2=None,
                fN=(0.16, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='recover')),
    ]
    return _swing(keys, n)


def fin_raise(n=6):
    """Boss finisher: the folk prop raised high in the near fist (look through
    the hen-god stone, hold up the torch); the far fist free."""
    keys = [
        (0.0, F(p=(0.0, HIP_Y + 0.02), lean=0.1, hN=(0.16, -0.46), wa=-1.0, hF=(0.02, -0.46), wa2=None,
                fN=(0.11, ANKLE_Y), fF=(-0.10, ANKLE_Y), note='prop in the near fist')),
        (0.4, F(p=(0.0, HIP_Y - 0.01), lean=-0.05, hN=(0.20, -0.96), wa=-1.45, hF=(0.0, -0.50), wa2=None,
                fN=(0.12, ANKLE_Y), fF=(-0.10, ANKLE_Y), head=-0.3, note='raise it high over the head')),
        (1.0, F(p=(0.0, HIP_Y - 0.01), lean=-0.08, hN=(0.22, -0.98), wa=-1.5, hF=(-0.02, -0.52), wa2=None,
                fN=(0.12, ANKLE_Y), fF=(-0.10, ANKLE_Y), head=-0.35, cape=0.2, note='hold it up, looking at it')),
    ]
    return _swing(keys, n)


def fin_thrust(n=8):
    """Boss finisher: a two-handed thrust up-forward (the stake into the eye,
    the needle snapped), hold, twist, pull back."""
    keys = [
        (0.0, F(p=(-0.02, HIP_Y + 0.04), lean=0.0, hN=(0.02, -0.56), wa=-0.35, fN=(0.12, ANKLE_Y), fF=(-0.14, ANKLE_Y),
                note='aim: point back at the chest')),
        (0.2, F(p=(-0.06, HIP_Y + 0.07), lean=-0.15, hN=(-0.06, -0.60), wa=-0.45, fN=(0.12, ANKLE_Y), fF=(-0.18, ANKLE_Y),
                note='anticipation: draw back')),
        (0.4, F(p=(0.12, HIP_Y + 0.02), lean=0.35, hN=(0.40, -0.70), wa=-0.45, fN=(0.30, ANKLE_Y), fF=(-0.10, ANKLE_Y),
                cape=0.4, note='thrust: arms full length, lunge')),
        (0.65, F(p=(0.12, HIP_Y + 0.02), lean=0.4, hN=(0.40, -0.70), wa=-0.40, fN=(0.30, ANKLE_Y), fF=(-0.10, ANKLE_Y),
                 cape=0.4, note='hold, twist')),
        (1.0, F(p=(0.04, HIP_Y + 0.03), lean=0.1, hN=(0.16, -0.52), wa=-0.3, fN=(0.18, ANKLE_Y), fF=(-0.10, ANKLE_Y),
                note='pull back')),
    ]
    return _swing(keys, n)


# name -> (function, fps, loop, durations or None)
ANIMS = {
    'idle': (idle, 6, True, [0.5, 0.35, 0.45, 0.5, 0.35, 0.45]),
    'run': (run, 14, True, None),
    'jump': (jump, 12, False, None),
    'fall': (fall, 9, True, None),
    'land': (land, 18, False, None),
    'roll': (roll, 26, False, None),
    'dash': (dash, 26, False, None),
    'strike_1': (strike_1, 24, False, None),
    'strike_2': (strike_2, 24, False, None),
    'strike_3': (strike_3, 24, False, None),
    'strike_up': (strike_up, 24, False, None),
    'strike_down': (strike_down, 24, False, None),
    'hurt': (hurt, 12, False, None),
    'death': (death, 10, False, None),
    'flare': (flare, 16, False, None),
    'parry': (parry, 12, False, None),
    'charge': (charge, 10, True, None),
    'spin': (spin, 20, True, None),
    'throw': (throw, 18, False, None),
    'fin_raise': (fin_raise, 10, False, None),
    'fin_thrust': (fin_thrust, 14, False, None),
}

# Required for the new look to replace the old one (the rest fall back).
REQUIRED = ['idle', 'run', 'jump', 'fall', 'roll', 'dash', 'strike_1', 'strike_2', 'strike_3',
            'strike_up', 'strike_down', 'hurt', 'death', 'flare', 'parry']
