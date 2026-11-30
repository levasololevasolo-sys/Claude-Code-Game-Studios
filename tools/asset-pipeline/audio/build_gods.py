"""God motifs, charge ladder, presence loops and rune-rarity stings (redesign-plan
З-4, З-6, З-7, З-11; audio-director plan §4, §6, §7, §12).

Synthesised with the instruments of build_music.py (gusli, flute, choir, drum,
bell, lira) so the stingers share the timbre of the score. Every motif is
written in C and transposed at run time by pitch_scale to the root of the
music playing (assets/data/dark_audio.json `keys`), so it never fights it.

Output (mono 16-bit 44.1 kHz WAV, peak -3 dBFS):
  assets/audio/sfx/motifs/god_<id>.wav    rune taken / offer of that god
  assets/audio/sfx/motifs/flare_<id>.wav  the Flare of a rune of that god
  assets/audio/sfx/dark/ladder_note.wav   one charge step (gusli C5)
  assets/audio/sfx/dark/charge_full_<minor|major>.wav  chord + fading tremolo
  assets/audio/sfx/dark/presence_<kind>.wav  seamless loops (smpl chunk)
  assets/audio/sfx/loot/rune_<rarity>.wav  rune pickup by rarity

Usage: python3 tools/asset-pipeline/audio/build_gods.py [--only perun,loot]
Deterministic: every clip has its own seed.
"""
import argparse
import os
import struct
import sys
import wave

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(__file__))
from build_music import SR, adsr, bell, bp, choir_note, drum, f_of, flute, gusli, hp, lira, lp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT_MOTIF = os.path.join(ROOT, "assets/audio/sfx/motifs")
OUT_DARK = os.path.join(ROOT, "assets/audio/sfx/dark")
OUT_LOOT = os.path.join(ROOT, "assets/audio/sfx/loot")
PEAK = 10 ** (-3 / 20)


# ---------------------------------------------------------------- helpers

def place(buf, x, at, gain=1.0):
    i = int(at * SR)
    if i + len(x) > len(buf):
        buf = np.concatenate([buf, np.zeros(i + len(x) - len(buf))])
    buf[i:i + len(x)] += x * gain
    return buf


def room(x, rng, t60=1.2, wet=0.3):
    """Cheap reverb: convolution with decaying, darkened noise."""
    n = int(t60 * SR)
    t = np.arange(n) / SR
    ir = lp(rng.normal(0, 1, n), 4500) * np.exp(-6.9 * t / t60)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    y = np.concatenate([signal.fftconvolve(x, ir), [0.0]])[: len(x) + n]
    dry = np.concatenate([x, np.zeros(n)])
    return dry * (1 - wet) + y * wet


def horn(f, dur, rng, bright=0.6):
    """Wooden horn / rog: saw harmonics through an opening low-pass."""
    n = int((dur + 0.3) * SR)
    t = np.arange(n) / SR
    fi = f * (1 + 0.003 * np.sin(2 * np.pi * 5.0 * t) * np.clip(t / 0.4, 0, 1))
    ph = 2 * np.pi * np.cumsum(fi) / SR
    out = np.zeros(n)
    for k in range(1, 24):
        if f * k > 8000:
            break
        out += np.sin(k * ph) / k
    cut = 600 + 2600 * bright * np.clip(t / 0.12, 0, 1)
    out = lp(out, float(np.mean(cut)))
    return out * adsr(n, 0.06, 0.3) * 0.25


def noise_burst(rng, dur, lo, hi, a=0.01, r=0.2):
    n = int(dur * SR)
    return bp(rng.uniform(-1, 1, n), lo, hi) * adsr(n, a, r)


def crackle(rng, dur, rate=30):
    """Fire crackle: sparse high-passed clicks."""
    n = int(dur * SR)
    out = np.zeros(n)
    for _ in range(int(rate * dur)):
        i = rng.integers(0, max(1, n - 400))
        out[i:i + 300] += rng.uniform(-1, 1, 300) * np.exp(-np.arange(300) / 40) * rng.uniform(0.3, 1.0)
    return hp(out, 2500) * 0.4


def anvil(rng, f=1250):
    n = int(1.2 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for rt, a, d in ((1.0, 1.0, 0.5), (2.43, 0.6, 0.3), (3.9, 0.4, 0.2), (5.6, 0.25, 0.12)):
        out += a * np.sin(2 * np.pi * f * rt * t) * np.exp(-t / d)
    out += hp(rng.uniform(-1, 1, n), 3000) * np.exp(-t / 0.01) * 0.6
    return out * 0.3


def line(inst, seq, rng, step=0.25, **kw):
    """seq = 'C5:1 Eb5:2 r:1' in steps of `step` s."""
    buf = np.zeros(SR)
    at = 0.0
    for tok in seq.split():
        name, d = tok.split(":")
        dur = float(d) * step
        if name != "r":
            f = f_of(name)
            if inst == "gusli":
                x = gusli(f, dur, rng, **kw)
            elif inst == "flute":
                x = flute(f, dur, rng, **kw)
            elif inst == "voice":
                x = choir_note(f, dur, rng, **kw)
            elif inst == "horn":
                x = horn(f, dur, rng, **kw)
            elif inst == "bell":
                x = bell(f, rng, **kw)
            else:
                raise ValueError(inst)
            buf = place(buf, x, at)
        at += dur
    return buf


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def finish(x, fade=0.05):
    x = np.asarray(x, dtype=float)
    x = x - np.mean(x)
    # trim the silent tail
    env = np.abs(x)
    thr = env.max() * 10 ** (-60 / 20)
    idx = np.nonzero(env > thr)[0]
    if len(idx):
        x = x[: idx[-1] + 1]
    nf = min(len(x), int(fade * SR))
    x[-nf:] *= np.linspace(1, 0, nf)
    return x / (np.abs(x).max() + 1e-9) * PEAK


def write(path, x, loop=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    if not loop:
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm)
    else:
        frames = len(x)
        smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0) + struct.pack("<6I", 0, 0, 0, frames - 1, 0, 0)
        fmt = struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)
        body = b"WAVE" + b"fmt " + struct.pack("<I", len(fmt)) + fmt + b"data" + struct.pack("<I", len(pcm)) + pcm \
            + b"smpl" + struct.pack("<I", len(smpl)) + smpl
        with open(path, "wb") as f:
            f.write(b"RIFF" + struct.pack("<I", len(body)) + body)
    print(f"{os.path.relpath(path, ROOT)}: {len(x) / SR:.2f} s")


# ---------------------------------------------------------------- god motifs
# Each returns the motif (dry). Timbres per audio-director §4: Перун drum and
# thunder, Сварог anvil and horn, Велес drone and growl, Жива svirel, Мокошь
# spindle and a woman's voice, Стрибог whistle and wind...

def m_kupala(rng):
    return mix(line("flute", "G4:1 C5:1 Eb5:2 D5:3", rng, breath=0.2), crackle(rng, 1.8, 25) * 0.5)


def m_perun(rng):
    thunder = lp(rng.normal(0, 1, int(1.6 * SR)), 180) * adsr(int(1.6 * SR), 0.05, 1.2) * 0.9
    return mix(place(np.zeros(1), drum(rng, 110, 45, 0.7, 0.4, 1.3), 0.0), place(np.zeros(1), thunder, 0.05),
               place(np.zeros(1), line("gusli", "C4:1 G4:1 C5:3", rng, step=0.2, bright=1.0), 0.1) * 0.9)


def m_stribog(rng):
    gust = noise_burst(rng, 1.6, 900, 4500, a=0.4, r=1.0) * 0.5
    return mix(gust, line("flute", "C5:1 F5:1 G5:3", rng, breath=0.35, glide_from=f_of("C5") * 0.8))


def m_veles(rng):
    n = int(2.0 * SR)
    drone = lira(f_of("C2"), n, n, rng, bright=0.3, buzz=0.3, swell=0.0) * adsr(n, 0.2, 0.8) * 1.4
    growl = lp(rng.normal(0, 1, n), 260) * (0.5 + 0.5 * np.sin(2 * np.pi * 24 * np.arange(n) / SR)) * adsr(n, 0.3, 0.6) * 0.5
    return mix(drone, growl, line("voice", "C3:2 Eb3:2 C3:3", rng, vowel="u", a=0.15, r=0.5, voices=2))


def m_zhiva(rng):
    return line("flute", "G5:1 Bb5:1 C6:1 D6:3", rng, step=0.2, breath=0.25, vib=0.01)


def m_mokosh(rng):
    n = int(1.8 * SR)
    spindle = np.zeros(n)
    for k in range(14):
        i = int(k * 0.12 * SR)
        click = hp(rng.uniform(-1, 1, 500), 1500) * np.exp(-np.arange(500) / 80) * 0.5
        spindle[i:i + 500] += click[: max(0, min(500, n - i))]
    return mix(spindle * 0.5, line("voice", "C5:2 D5:2 Eb5:2 C5:3", rng, vowel="a", a=0.08, r=0.4, voices=2, vib=0.008))


def m_dazhbog(rng):
    return mix(line("bell", "C5:1 E5:1 G5:3", rng, step=0.22, kind="bell", dec=2.5),
               line("voice", "C4:3 G4:4", rng, vowel="a", a=0.3, r=0.6, voices=3) * 0.6)


def m_khors(rng):
    return mix(line("gusli", "C5:1 G5:1 C6:3", rng, step=0.18, bright=1.0),
               place(np.zeros(1), bell(f_of("G6"), rng, "glass", 2.0), 0.36) * 0.5)


def m_yarilo(rng):
    d = mix(drum(rng, 140, 70, 0.25, 0.3, 0.6), place(np.zeros(1), drum(rng, 140, 70, 0.25, 0.3, 0.6), 0.4))
    return mix(d * 0.6, line("flute", "C5:1 D5:1 F5:1 G5:3", rng, step=0.2, breath=0.15))


def m_chernobog(rng):
    return mix(line("voice", "C3:3 Gb3:3 F3:4", rng, vowel="o", a=0.1, r=0.6, voices=3),
               drum(rng, 70, 35, 0.9, 0.2, 1.4) * 0.7)


def m_semargl(rng):
    return mix(line("gusli", "G4:1 C5:1 G4:1 C5:1 Eb5:3", rng, step=0.11, bright=0.9), crackle(rng, 1.0, 40) * 0.6)


def m_svyatovit(rng):
    return line("horn", "C4:2 G4:2 C5:4", rng, step=0.2, bright=0.7)


def m_rod(rng):
    return mix(*(choir_note(f_of(nm), 1.2, rng, vowel="o", a=0.5, r=0.9, voices=3) for nm in ("C3", "G3", "C4")))


def m_svarog(rng):
    a = mix(anvil(rng), place(np.zeros(1), anvil(rng), 0.28) * 0.8)
    return mix(a * 0.8, place(np.zeros(1), line("horn", "C4:2 F4:1 G4:4", rng, step=0.2, bright=0.5), 0.5))


GODS = {
    "kupala": m_kupala, "perun": m_perun, "stribog": m_stribog, "veles": m_veles, "zhiva": m_zhiva,
    "mokosh": m_mokosh, "dazhbog": m_dazhbog, "khors": m_khors, "yarilo": m_yarilo, "chernobog": m_chernobog,
    "semargl": m_semargl, "svyatovit": m_svyatovit, "rod": m_rod, "svarog": m_svarog,
}


def flare_of(motif, rng):
    """The Flare: a rising light-swell, then the motif in a bright wide room."""
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    swell = bp(rng.uniform(-1, 1, n), 1500, 9000) * (t / t[-1]) ** 2 * 0.6
    body = np.concatenate([swell, motif * 1.0])
    return room(body, rng, 1.6, 0.4)


# ---------------------------------------------------------------- ladder (З-7)

def ladder_note(rng):
    return room(gusli(f_of("C5"), 0.6, rng, bright=0.8, decay=1.6), rng, 0.8, 0.2)


def charge_full(rng, major):
    third = "E4" if major else "Eb4"
    buf = np.zeros(SR)
    for i, nm in enumerate(("C4", third, "G4", "C5")):
        buf = place(buf, gusli(f_of(nm), 1.5, rng, bright=0.8, decay=2.4), i * 0.035)
    # quiet tonic tremolo that dies over ~4 s (replaces the flat hum)
    for k in range(int(4.0 / 0.09)):
        g = 0.35 * (1 - k * 0.09 / 4.0) ** 2
        buf = place(buf, gusli(f_of("C5"), 0.08, rng, bright=0.5, decay=0.6), 0.6 + k * 0.09, g)
    return room(buf, rng, 1.0, 0.25)


# ---------------------------------------------------------------- presence (З-6)

def loop_env(n, cycles, rng, sharp=2.0):
    t = np.arange(n) / n
    e = (0.5 - 0.5 * np.cos(2 * np.pi * cycles * t)) ** sharp
    return e


def presence_breath(rng):
    n = int(2.4 * SR)
    x = bp(np.tile(rng.uniform(-1, 1, n), 2), 250, 1400)[n:]  # filtered past the start: seamless
    return x * loop_env(n, 2, rng, 1.6)


def presence_growl(rng):
    n = int(2.0 * SR)
    t = np.arange(n) / SR
    x = lp(np.tile(rng.normal(0, 1, n), 2), 320)[n:]
    am = 0.6 + 0.4 * np.sin(2 * np.pi * 30 * t)
    return x * am * loop_env(n, 1, rng, 1.2)


def presence_rustle(rng):
    """Something moving in the dark: soft swells of low-mid noise (a body through
    grass, a wing fold), 40 ms attacks, no clicks. The first pass was 140 sharp
    noise grains in 3 s at 1.8-7 kHz: a crackle that ran on while the creature stayed
    in the dark (the player heard it as a constant crackle in the cave rooms)."""
    n = int(3.0 * SR)
    out = np.zeros(n)
    for _ in range(6):
        i = int(rng.integers(0, n))
        ln = int(rng.uniform(0.25, 0.5) * SR)
        t = np.arange(ln) / ln
        seg = rng.normal(0, 1, ln) * np.sin(np.pi * t) ** 2 * rng.uniform(0.5, 1.0)
        idx = (i + np.arange(ln)) % n
        np.add.at(out, idx, seg)
    return bp(np.tile(out, 2), 300, 1500)[n:] * (0.7 + 0.3 * loop_env(n, 3, rng, 1.0))


def presence_drip(rng):
    """Slow wet drips: a rounded 4 ms onset and a lower, softer body (the first
    pass started each drip on a hard edge)."""
    n = int(3.0 * SR)
    out = np.zeros(n)
    t = np.arange(int(0.25 * SR)) / SR
    for _ in range(4):
        i = int(rng.integers(0, n))
        f = 600 + rng.random() * 700
        fi = f * (1 + 0.8 * (1 - np.exp(-t / 0.03)))
        d = np.sin(2 * np.pi * np.cumsum(fi) / SR) * np.exp(-t / 0.05) * np.minimum(1.0, t / 0.004)
        idx = (i + np.arange(len(d))) % n
        np.add.at(out, idx, d)
    return lp(np.tile(out, 2), 2500)[n:]


PRESENCE = {"breath": presence_breath, "growl": presence_growl, "rustle": presence_rustle, "drip": presence_drip}


# ---------------------------------------------------------------- loot (З-11)

def rune_simple(rng):
    return gusli(f_of("G4"), 0.3, rng, bright=0.6, decay=1.0)


def rune_light(rng):
    return room(mix(gusli(f_of("C5"), 0.3, rng, decay=1.2), place(np.zeros(1), gusli(f_of("G5"), 0.4, rng, decay=1.4), 0.09)), rng, 0.8, 0.25)


def rune_gold(rng):
    buf = np.zeros(SR)
    for i, nm in enumerate(("C5", "E5", "G5", "C6")):
        buf = place(buf, bell(f_of(nm), rng, "bell", 2.2), i * 0.07, 0.8)
    return room(buf, rng, 1.2, 0.3)


def rune_epic(rng):
    ch = mix(*(choir_note(f_of(nm), 1.0, rng, vowel="a", a=0.15, r=1.0, voices=3) for nm in ("C4", "G4", "E5")))
    buf = ch * 1.2
    for i, nm in enumerate(("G5", "C6", "E6", "G6")):
        buf = place(buf, bell(f_of(nm), rng, "glass", 2.0), 0.05 + i * 0.06, 0.6)
    return room(buf, rng, 1.8, 0.4)


LOOT = {"simple": rune_simple, "light": rune_light, "gold": rune_gold, "epic": rune_epic}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    only = [s for s in a.only.split(",") if s]

    def want(k):
        return not only or any(o in k for o in only)

    for i, (gid, fn) in enumerate(GODS.items()):
        if not want(gid) and not want("gods"):
            continue
        m = fn(np.random.default_rng(100 + i))
        write(os.path.join(OUT_MOTIF, f"god_{gid}.wav"), finish(room(m, np.random.default_rng(200 + i), 1.0, 0.25)))
        write(os.path.join(OUT_MOTIF, f"flare_{gid}.wav"), finish(flare_of(m, np.random.default_rng(300 + i))))
    if want("ladder"):
        write(os.path.join(OUT_DARK, "ladder_note.wav"), finish(ladder_note(np.random.default_rng(400))))
        write(os.path.join(OUT_DARK, "charge_full_minor.wav"), finish(charge_full(np.random.default_rng(401), False)))
        write(os.path.join(OUT_DARK, "charge_full_major.wav"), finish(charge_full(np.random.default_rng(402), True)))
    for i, (k, fn) in enumerate(PRESENCE.items()):
        if want("presence") or want(k):
            x = fn(np.random.default_rng(500 + i))
            write(os.path.join(OUT_DARK, f"presence_{k}.wav"), x / (np.abs(x).max() + 1e-9) * PEAK, loop=True)
    for i, (k, fn) in enumerate(LOOT.items()):
        if want("loot") or want(k):
            write(os.path.join(OUT_LOOT, f"rune_{k}.wav"), finish(fn(np.random.default_rng(600 + i))))


if __name__ == "__main__":
    main()
