#!/usr/bin/env python3
"""Synthesises the loot sounds of «Chur: Last Light of Nav» (design/gdd/loot-and-chests.md §3.5)
into assets/audio/sfx/*.wav with the primitives of build_sfx.py (standard
library, fixed seeds, byte-identical rebuilds, generated in-house).

  loot_drop     a weapon lands on the floor: soft thud and a short metal clink
  loot_rare     an epic or legendary weapon drops: a rising bright shimmer
  chest_rattle  the chest shakes before it opens: wooden knocks and a latch
  chest_burst   the lid of a better chest pops: a warm chord and sparkles
  res_pickup    a resource mote reaches the hero: a dry stone / metal tick
  heart_pickup  a heart reaches the hero: a low warm double pulse and a chime

Run from the repo root:
    python3 tools/asset-pipeline/audio/build_loot_sfx.py
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_sfx import (SR, burst, delay, env_exp, mix, mul, n_of, noise, osc,  # noqa: E402
                       scale, svf, thump, write)


def loot_drop():
    rng = random.Random(2101)
    n = n_of(0.32)
    thud = thump(0.18, 180, 70, 0.05)
    clink = mix(*[mul(scale(osc([f] * n), a), env_exp(n, 0.001, d)) for f, a, d in [(2350, 0.5, 0.06), (3710, 0.3, 0.04), (5230, 0.15, 0.03)]])
    tick = burst(0.05, rng, 6000, 3000, 0.012, q=1.5, mode="bp")
    return mix(scale(thud, 0.7), delay(scale(clink, 0.6), 0.015), scale(tick, 0.4))


def loot_rare():
    rng = random.Random(2201)
    sec = 1.1
    n = n_of(sec)
    notes = [(660, 0.0), (880, 0.07), (1100, 0.14), (1320, 0.21), (1760, 0.3)]
    layers = []
    for f, at in notes:
        m = n_of(sec - at)
        tone = mix(osc([f] * m), scale(osc([f * 2.003] * m), 0.3))
        layers.append(delay(mul(scale(tone, 0.5), env_exp(m, 0.004, 0.35)), at))
    shimmer = mul(svf(noise(sec, rng), 8000, 3.0, "bp"), [math.sin(math.pi * i / n) ** 2 for i in range(n)])
    return mix(*layers, scale(shimmer, 0.18), scale(thump(0.2, 140, 60, 0.06), 0.5))


def chest_rattle():
    rng = random.Random(2301)
    sec = 0.5
    knocks = []
    for k, at in enumerate([0.0, 0.07, 0.13, 0.2, 0.26, 0.33, 0.38, 0.43]):
        f0 = 240 + 40 * (k % 3)
        body = thump(0.07, f0, f0 * 0.6, 0.02)
        wood = burst(0.05, rng, 1800, 700, 0.012, q=2.5, mode="bp")
        knocks.append(delay(scale(mix(body, scale(wood, 0.6)), 0.5 + 0.06 * k), at))
    latch = delay(burst(0.06, rng, 4500, 2500, 0.01, q=3.0, mode="bp"), 0.46)
    return mix(*knocks, scale(latch, 0.5), [0.0] * n_of(sec))


def chest_burst():
    rng = random.Random(2401)
    sec = 1.3
    n = n_of(sec)
    chord = [(523.25, 0.5), (659.25, 0.4), (783.99, 0.35), (1046.5, 0.25)]
    layers = [mul(scale(mix(osc([f] * n), scale(osc([f * 3.0] * n), 0.08)), a), env_exp(n, 0.01, 0.55)) for f, a in chord]
    sparkle = [delay(mul(scale(osc([f] * n_of(0.2)), 0.25), env_exp(n_of(0.2), 0.001, 0.05)), at)
               for f, at in [(2637, 0.05), (3136, 0.12), (3951, 0.2), (3520, 0.29), (4186, 0.37)]]
    whoosh = mul(svf(noise(0.5, rng), 2500, 0.9, "bp"), env_exp(n_of(0.5), 0.02, 0.15))
    return mix(*layers, *sparkle, scale(whoosh, 0.35), scale(thump(0.25, 120, 50, 0.08), 0.6))


def res_pickup():
    rng = random.Random(2501)
    n = n_of(0.12)
    tick = mul(svf(noise(0.12, rng), 2600, 4.0, "bp"), env_exp(n, 0.001, 0.02))
    ping = mul(scale(osc([1480] * n), 0.4), env_exp(n, 0.001, 0.03))
    return mix(tick, ping)


def heart_pickup():
    n = n_of(0.7)
    beat = mix(thump(0.16, 110, 55, 0.05), delay(scale(thump(0.16, 100, 50, 0.05), 0.8), 0.16))
    chime = delay(mul(scale(mix(osc([880] * n_of(0.5)), scale(osc([1318.5] * n_of(0.5)), 0.6)), 0.35), env_exp(n_of(0.5), 0.005, 0.18)), 0.2)
    return mix(beat, chime, [0.0] * n)


SOUNDS = {"loot_drop": loot_drop, "loot_rare": loot_rare, "chest_rattle": chest_rattle,
          "chest_burst": chest_burst, "res_pickup": res_pickup, "heart_pickup": heart_pickup}


def main():
    for name, fn in SOUNDS.items():
        path, dur = write(name, fn())
        print("%-14s %.2f s  %s" % (name, dur, path))


if __name__ == "__main__":
    main()
