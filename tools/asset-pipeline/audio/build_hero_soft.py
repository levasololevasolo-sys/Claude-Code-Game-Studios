"""Soft hero movement sounds: jump, double jump, dash, air dash, roll, landings, footsteps.

The player called both the synthesized and the recorded movement sets harsh
(«текущие звуки прыжков, дешей, бега невероятно ужастные»). The target is the
Hollow Knight approach: footsteps and jumps are barely there, short, low and
soft, with no hiss and no sharp transient. Three variants for the player to pick:

  a  «мягкая ткань»: the recorded Kenney cloth and footsteps (foley_src/),
     muffled under 700-1500 Hz and cut short
  b  «глухие шлепки»: synthesized soft pats and smooth air, nothing above ~1.5 kHz
  c  «почти без звука»: b, shorter and quieter still

  python3 build_hero_soft.py a            build variant a (the player's pick) into assets/audio/sfx/
  python3 build_hero_soft.py a --out DIR  build into DIR instead

The audio.json `db` for each id comes with the variant (LEVELS); --out prints them.
Needs numpy and scipy.
"""
import os
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfiltfilt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from build_hero_foley import src  # noqa: E402  (recorded Kenney takes, foley_src/)

SR = 44100
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "audio", "sfx"))
SURFACES = ["mud", "dirt", "snow", "wood", "stone", "bone"]

# audio.json db per id and variant (the steps share one row per surface)
LEVELS = {
    "a": {"step": -24.0, "jump": -20.0, "jump_air": -22.0, "dash": -17.0, "dash_air": -18.0, "roll": -18.0,
          "land_light": -22.0, "land": -16.0},
    "b": {"step": -24.0, "jump": -20.0, "jump_air": -22.0, "dash": -17.0, "dash_air": -18.0, "roll": -18.0,
          "land_light": -22.0, "land": -16.0},
    "c": {"step": -30.0, "jump": -26.0, "jump_air": -28.0, "dash": -22.0, "dash_air": -23.0, "roll": -23.0,
          "land_light": -28.0, "land": -21.0},
}


def n_of(sec):
    return int(sec * SR)


def lp(x, hz, order=2):
    return sosfiltfilt(butter(order, hz, "lowpass", fs=SR, output="sos"), x)


def hp(x, hz, order=2):
    return sosfiltfilt(butter(order, hz, "highpass", fs=SR, output="sos"), x)


def hann_env(n, attack):
    """A rounded rise over `attack` of the length and a rounded fall over the rest: no clicks."""
    a = max(1, int(n * attack))
    e = np.ones(n)
    e[:a] = 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    b = n - a
    e[a:] = 0.5 + 0.5 * np.cos(np.pi * np.arange(b) / b)
    return e


def noise(n, seed):
    return np.random.default_rng(seed).standard_normal(n)


def pat(sec, seed, cut=500.0, f0=95.0, body=0.6):
    """A soft sole: low-passed noise and a low sine, both with a rounded 4-6 ms onset."""
    n = n_of(sec)
    t = np.arange(n) / SR
    e = np.exp(-t / (sec * 0.28)) * np.minimum(1.0, t / 0.005) ** 2
    dirt = lp(noise(n, seed), cut, 4) * e
    dirt /= np.abs(dirt).max()
    thud = np.sin(2 * np.pi * f0 * t * (1 - 0.25 * t / sec)) * e
    return dirt * (1 - body) + thud * body


def air(sec, seed, cut=1000.0, attack=0.45):
    """A smooth puff of air: low-passed noise under a rounded swell."""
    n = n_of(sec)
    x = lp(hp(noise(n, seed), 120), cut, 4) * hann_env(n, attack)
    return x / np.abs(x).max()


def lay(*parts):
    n = max(n_of(o) + len(s) for s, o in parts)
    out = np.zeros(n)
    for s, o in parts:
        out[n_of(o):n_of(o) + len(s)] += s
    return out


def cut(x, sec, fade=0.03):
    x = x[:n_of(sec)].copy()
    f = min(len(x), n_of(fade))
    x[-f:] *= np.linspace(1, 0, f) ** 2
    return x


def muffle(name, sec, hz):
    """A recorded take, low-passed hard and cut short (variant a)."""
    x = lp(src(name), hz, 4)
    return cut(x / np.abs(x).max(), sec)


# ---------------------------------------------------------------- variant a: muffled recorded foley

def a_sounds():
    s = {
        "jump": lay((muffle("step1", 0.07, 900), 0.0), (muffle("cloth4", 0.09, 1200) * 0.5, 0.015)),
        "jump_air": muffle("cloth2", 0.13, 1100),
        "dash": lay((muffle("step3", 0.07, 800) * 0.6, 0.0), (muffle("cloth1", 0.18, 1400), 0.01)),
        "dash_air": muffle("cloth3", 0.18, 1300),
        "roll": lay((muffle("cloth1", 0.26, 1200), 0.0), (muffle("step6", 0.08, 600) * 0.6, 0.05)),
        "land_light": lay((muffle("step2", 0.07, 800), 0.0), (muffle("step8", 0.06, 800) * 0.5, 0.02)),
        "land": lay((muffle("step0", 0.1, 700), 0.0), (muffle("step5", 0.09, 700) * 0.7, 0.02),
                    (muffle("cloth4", 0.1, 1000) * 0.3, 0.03)),
    }
    for k, surf in enumerate(SURFACES):
        hz = {"mud": 500, "dirt": 700, "snow": 1100, "wood": 800, "stone": 900, "bone": 900}[surf]
        for v in range(3):
            s["step_%s_%d" % (surf, v + 1)] = muffle("step%d" % ((k * 3 + v) % 10), 0.07, hz)
    return s


# ---------------------------------------------------------------- variant b: soft synthesized pats and air

def step_b(surf, v, short=1.0):
    seed = 7000 + SURFACES.index(surf) * 10 + v
    sec = 0.06 * short
    if surf == "mud":
        return pat(sec * 1.2, seed, cut=350, f0=80 + v * 6, body=0.5)
    if surf == "snow":  # a soft press, a touch brighter, still no crunch
        return pat(sec, seed, cut=1300, f0=110, body=0.3)
    if surf == "wood":  # a hollow tap on boards
        return pat(sec, seed, cut=700, f0=170 + v * 12, body=0.75)
    if surf == "stone":
        return pat(sec * 0.8, seed, cut=900, f0=130 + v * 8, body=0.55)
    if surf == "bone":  # a dry, hollow knock
        return lay((pat(sec * 0.8, seed, cut=800, f0=120, body=0.5), 0.0),
                   (pat(0.03, seed + 5, cut=1200, f0=420 + v * 30, body=0.8) * 0.35, 0.012))
    return pat(sec, seed, cut=600, f0=95 + v * 8, body=0.55)  # dirt and forest floor


def b_sounds(short=1.0):
    s = {
        "jump": lay((pat(0.06 * short, 7101, cut=600, f0=110), 0.0), (air(0.08 * short, 7102, 900) * 0.4, 0.01)),
        "jump_air": air(0.12 * short, 7103, 1000, 0.35),
        "dash": lay((pat(0.05 * short, 7104, cut=500, f0=95) * 0.6, 0.0), (air(0.18 * short, 7105, 1300, 0.25), 0.01)),
        "dash_air": air(0.17 * short, 7106, 1500, 0.2),
        "roll": lay((air(0.26 * short, 7107, 900, 0.3), 0.0), (pat(0.07 * short, 7108, cut=450, f0=85) * 0.7, 0.05),
                    (pat(0.06 * short, 7109, cut=450, f0=90) * 0.5, 0.17 * short)),
        "land_light": pat(0.07 * short, 7110, cut=550, f0=100, body=0.5),
        "land": lay((pat(0.12 * short, 7111, cut=450, f0=75, body=0.7), 0.0),
                    (pat(0.07 * short, 7112, cut=600, f0=100) * 0.5, 0.02 * short)),
    }
    for surf in SURFACES:
        for v in range(3):
            s["step_%s_%d" % (surf, v + 1)] = step_b(surf, v, short)
    return s


VARIANTS = {"a": a_sounds, "b": b_sounds, "c": lambda: b_sounds(0.75)}


def write(path, x, peak_db=-1.0):
    x = x / max(np.abs(x).max(), 1e-9) * 10 ** (peak_db / 20)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def build(variant, out):
    os.makedirs(out, exist_ok=True)
    for name, sig in VARIANTS[variant]().items():
        write(os.path.join(out, name + ".wav"), sig)
    return LEVELS[variant]


if __name__ == "__main__":
    v = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else "a"
    out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else OUT
    print(build(v, out))
