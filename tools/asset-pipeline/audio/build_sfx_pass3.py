#!/usr/bin/env python3
"""Third SFX pass of «Навь»: boss telegraphs and hit layers (audit 2026-11-30).

ТЗ-SN-02: the bosses and the хозяева мест that had no wind-up sound get their
own telegraph clips (Кощей's bone rattle and egg crack, Яга's mortar, the
Змей's inhale, Соловей's whistle, Вий's lids). ТЗ-SN-03: a hit is two layers,
a body by the target's material (wood / metal / bone / ice; flesh keeps `hit`)
and a weight by the weapon (mid / heavy). Same primitives as build_sfx.py, so
everything is synthesised in-house with a fixed seed per file (byte-identical
rebuild, CC0-equivalent, see assets/provenance.yaml). Writes only its own files:
    python3 tools/asset-pipeline/audio/build_sfx_pass3.py
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_sfx import (  # noqa: E402
    SR, n_of, noise, env_exp, sweep, svf, osc, mul, scale, mix, delay, drive, thump, burst, whoosh, write,
)


def clicks(sec, rng, count, accel, band, q=4.0, grain=0.004):
    """Sparse dry clicks (bones, grit) through a band-pass; `accel` > 1 bunches them at the end."""
    out = [0.0] * n_of(sec)
    g = n_of(grain)
    for _ in range(count):
        at = int((rng.random() ** (1.0 / accel)) * (len(out) - g - 1))
        amp = rng.uniform(0.4, 1.0)
        for j in range(g):
            out[at + j] += amp * rng.uniform(-1, 1) * (1 - j / g)
    return svf(out, band, q, "bp")


def rise_env(n, p=1.4):
    return [(i / max(1, n - 1)) ** p for i in range(n)]


def koschei_bone_rattle(v):
    rng = random.Random(901 + v)
    sec = 0.75 + 0.1 * v
    rattle = clicks(sec, rng, 70 + 10 * v, 1.6, 2600 + 400 * v)
    knock = clicks(sec, rng, 18, 1.2, 700, q=2.0, grain=0.01)
    return drive(mix(mul(rattle, rise_env(n_of(sec), 0.6)), scale(knock, 0.6)), 1.6)


def koschei_egg_crack(v):
    rng = random.Random(911 + v)
    snap = burst(0.06, rng, 7000, 2500, 0.012, q=1.2, mode="hp")
    crack = clicks(0.35, rng, 22, 0.8, 3500, q=3.0, grain=0.003)
    hollow = thump(0.3, 420 - 40 * v, 180, 0.05)
    return drive(mix(snap, delay(scale(crack, 0.7), 0.02), scale(hollow, 0.5)), 1.8)


def yaga_mortar_wind(v):
    rng = random.Random(921 + v)
    sec = 0.9
    n = n_of(sec)
    rise = mul(svf(noise(sec, rng), sweep(n, 200, 1600 + 300 * v), 1.4, "bp"), rise_env(n, 1.8))
    knocks = mix(*[delay(thump(0.12, 220, 90, 0.03), t) for t in (0.0, 0.32, 0.56, 0.72)])
    return drive(mix(scale(rise, 0.8), scale(knocks, 0.7)), 1.5)


def gorynych_inhale(v):
    rng = random.Random(931 + v)
    sec = 1.1 + 0.1 * v
    n = n_of(sec)
    breath = mul(svf(noise(sec, rng), sweep(n, 250, 2400, 1.3), 0.9, "lp"), rise_env(n, 1.2))
    rumble = mul(osc(sweep(n, 45, 70)), rise_env(n, 0.8))
    return drive(mix(breath, scale(rumble, 0.5)), 1.4)


def solovey_whistle(v):
    rng = random.Random(941 + v)
    sec = 0.95
    n = n_of(sec)
    base = sweep(n, 1500 + 200 * v, 3300 + 200 * v, 0.7)
    vib = [f * (1 + 0.025 * math.sin(2 * math.pi * 7.5 * i / SR)) for i, f in enumerate(base)]
    tone = mul(osc(vib), [math.sin(math.pi * min(1.0, i / n)) ** 0.5 for i in range(n)])
    air = mul(svf(noise(sec, rng), base, 3.0, "bp"), env_exp(n, 0.05, 0.6))
    return mix(scale(tone, 0.8), scale(air, 0.5))


def viy_lid(v):
    rng = random.Random(951 + v)
    sec = 1.25
    n = n_of(sec)
    creak = mul(svf(osc(sweep(n, 38 + 4 * v, 55), "saw"), sweep(n, 500, 1400), 6.0, "bp"), rise_env(n, 0.9))
    groan = mul(osc(sweep(n, 70, 92)), [math.sin(math.pi * i / n) for i in range(n)])
    grit = clicks(sec, rng, 30, 1.0, 1800, q=2.5)
    return drive(mix(creak, scale(groan, 0.7), scale(grit, 0.3)), 1.7)


def hit_wood(v):
    rng = random.Random(961 + v)
    knock = burst(0.12, rng, 1400 - 120 * v, 700, 0.03, q=2.5, mode="bp")
    body = thump(0.14, 240 - 15 * v, 95, 0.035)
    return drive(mix(knock, scale(body, 0.8)), 1.6)


def hit_metal(v):
    rng = random.Random(971 + v)
    n = n_of(0.22)
    ring = mix(*[scale(mul(osc([f] * n), env_exp(n, 0.001, d)), a)
                 for f, d, a in ((1180 + 60 * v, 0.09, 1.0), (1870 + 80 * v, 0.06, 0.7), (2650 + 90 * v, 0.04, 0.5))])
    click = burst(0.03, rng, 8000, 3000, 0.006, q=0.9, mode="hp")
    body = thump(0.1, 200, 80, 0.025)
    return mix(scale(ring, 0.7), click, scale(body, 0.6))


def hit_bone(v):
    rng = random.Random(981 + v)
    snap = burst(0.05, rng, 5200 - 300 * v, 2000, 0.01, q=1.1, mode="hp")
    crack = clicks(0.09, rng, 8, 0.7, 2800, q=2.0, grain=0.003)
    body = thump(0.08, 300, 120, 0.02)
    return drive(mix(snap, scale(crack, 0.8), scale(body, 0.5)), 1.9)


def hit_ice(v):
    rng = random.Random(991 + v)
    n = n_of(0.16)
    glass = mix(*[scale(mul(osc([f] * n), env_exp(n, 0.001, 0.035)), 0.5) for f in (3100 + 150 * v, 4400 + 120 * v)])
    shatter = clicks(0.14, rng, 16, 0.6, 5200, q=2.2, grain=0.002)
    smack = burst(0.06, rng, 6000, 2500, 0.012, q=1.0)
    return mix(glass, shatter, scale(smack, 0.6))


def hit_weight_mid(v):
    rng = random.Random(1001 + v)
    return mix(thump(0.2, 115 - 8 * v, 45, 0.06), scale(burst(0.12, rng, 600, 150, 0.03), 0.4))


def hit_weight_heavy(v):
    rng = random.Random(1011 + v)
    return drive(mix(thump(0.38, 85 - 5 * v, 30, 0.12), scale(burst(0.25, rng, 450, 80, 0.07), 0.5)), 1.5)


SOUNDS = {
    "koschei_bone_rattle": (koschei_bone_rattle, 2),
    "koschei_egg_crack": (koschei_egg_crack, 2),
    "yaga_mortar_wind": (yaga_mortar_wind, 2),
    "gorynych_inhale": (gorynych_inhale, 2),
    "solovey_whistle": (solovey_whistle, 2),
    "viy_lid": (viy_lid, 2),
    "hit_wood": (hit_wood, 3),
    "hit_metal": (hit_metal, 3),
    "hit_bone": (hit_bone, 3),
    "hit_ice": (hit_ice, 3),
    "hit_weight_mid": (hit_weight_mid, 2),
    "hit_weight_heavy": (hit_weight_heavy, 2),
}


def files_of(name):
    return ["%s_%d" % (name, v + 1) for v in range(SOUNDS[name][1])]


def main():
    for name, (fn, count) in SOUNDS.items():
        for v in range(count):
            path, sec = write("%s_%d" % (name, v + 1), fn(v))
            print("%-28s %.2f s" % (os.path.basename(path), sec))


if __name__ == "__main__":
    main()
