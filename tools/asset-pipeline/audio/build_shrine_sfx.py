#!/usr/bin/env python3
"""Soft approach sounds of «Chur: Last Light of Nav»: the reward pillars and the spring.

The player heard the old cues at the money pillar and the spring as «a door
creaking» and «a fart»: the shrine raised the embers, so the hard 1 ms blip and
hiss of ember_pickup played, and the lair door by the spring played the ringing
ui_door_near. These replace them with quiet, rounded sounds, no hard attack:

  shrine_coins  the money pillar gives its embers: a few coins settle into a
                pouch, small bell partials with a 12 ms attack, low-passed
  spring_water  the spring and the water pillar heal: water bubbles (rising sine chirps) over a
                soft low-passed trickle, 30 ms fade-in

ui_door_near (sfx_pass2.py) and ember_pickup (build_sfx.py) were softened in
their own builders the same day. numpy, fixed seeds, byte-identical rebuilds.

Run from the repo root:
    python3 tools/asset-pipeline/audio/build_shrine_sfx.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_sfx import write  # noqa: E402
from sfx_pass2 import SR, at, env, mix, modes, n_of, noise, osc, rng_of, svf, sweep, t_of, tail, band  # noqa: E402


def _soft(sig, attack):
    """A raised-cosine fade-in of `attack` s on top of whatever the layers do."""
    k = min(len(sig), n_of(attack))
    sig = sig.copy()
    sig[:k] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(k) / k)
    return sig


def _coin(r, f, sec=0.45):
    """One small coin: inharmonic bell partials, a 12 ms attack, short decays."""
    return modes(sec, r, [(f, 1.0, 0.11), (f * 1.52, 0.45, 0.07), (f * 2.31, 0.22, 0.05)], attack=0.012, detune=0.004)


def shrine_coins():
    r = rng_of(7101)
    hits = [(2093, 0.0, 1.0), (2489, 0.07, 0.7), (1865, 0.15, 0.55), (2349, 0.24, 0.4)]
    coins = mix(*[at(_coin(r, f) * a, t) for f, t, a in hits])
    n = len(coins)
    pouch = svf(noise(n, r), 1400, 0.8, "lp") * env(n, 0.03, 0.06) * 0.08  # cloth, felt not heard
    sig = band(mix(coins, pouch), 300, 5200)
    return _soft(tail(sig, r, 0.4, 0.12, 0.16, 400, 4500), 0.012)


def _bubble(r, f0, sec):
    """A bubble: a sine whose pitch rises as it shrinks, fast exponential decay."""
    n = n_of(sec)
    f = f0 * (1.0 + 0.9 * t_of(n) / sec)
    return osc(f, n, phase=r.uniform()) * env(n, 0.006, sec * 0.35)


def spring_water():
    r = rng_of(7103)
    sec = 0.9
    n = n_of(sec)
    trickle = svf(noise(n, r), 900 + 500 * np.sin(2 * np.pi * 7 * t_of(n)) ** 2, 1.2, "bp")
    trickle *= np.sin(np.pi * np.arange(n) / n) ** 1.5 * 0.18
    bubbles = np.zeros(n)
    for i in range(9):
        t = 0.03 + i * 0.075 + r.uniform(-0.02, 0.02)
        b = _bubble(r, r.uniform(420, 980), r.uniform(0.05, 0.09)) * r.uniform(0.35, 0.8)
        p = n_of(t)
        bubbles[p:p + len(b)] += b[:max(0, n - p)]
    sig = band(mix(trickle, bubbles * 0.6), 200, 3500)
    return _soft(tail(sig, r, 0.4, 0.12, 0.2, 250, 3000), 0.03)


SOUNDS = {"shrine_coins": shrine_coins, "spring_water": spring_water}


def main():
    for name, fn in SOUNDS.items():
        path, dur = write(name, [float(x) for x in fn()])
        print("%-14s %5.2f s  %s" % (name, dur, path))


if __name__ == "__main__":
    main()
