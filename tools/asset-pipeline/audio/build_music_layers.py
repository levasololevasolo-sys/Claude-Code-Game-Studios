"""Music layers of «Навь» (status/tz/audio-director.md A-03..A-06): the battle
stems, the second-phase stems of the boss themes, the stingers and the rest-stop
theme. Built on the instruments of build_music.py, same rules: synthesised, fixed
seeds, no samples. These are procedural PLACEHOLDERS: a human or a better
generator may replace any file under the same name (design/audio/music.md,
«Слои и стингеры»); the game works with or without each file.

- `<file>_fight` (A-03) for every location theme of audio.json music.tracks
  (keys other than title / base / haven / boss_*) whose Ogg exists: frame drum
  and toms on the beats, jingles on the off-beats, gusli sixteenths on the
  tonic, fifth, octave and third, the drone of the tonic +3 dB. No melody.
- `<file>_p2` (A-04) for every boss theme `boss_<id>`: choir an octave up,
  doubled toms and one instrument of the boss (BOSS_EXTRA).
  Both are cut to the exact sample length of the main file (AudioStreamSynchronized
  needs it); key and tempo come from dark_audio.json keys.<track key>, the loop
  length from the decoded main Ogg, so a theme rebuilt or added later (A-01,
  A-02) only needs this script run again.
- stingers (A-05, A-06): stg_*. Tonal ones are written in C (root 0) and the game
  transposes them by keys.<track>.root via pitch_scale, as the god motifs.
- mus_haven (A-05): D Mixolydian, 64 bpm (dotted quarter), 6/8, 60 bars = 112.5 s.

Run:
    python3 tools/asset-pipeline/audio/build_music_layers.py [--only fight,p2,stg,haven]
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_music as bm  # noqa: E402

SR = bm.SR
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
MUSIC = os.path.join(ROOT, "assets", "audio", "music")
AUDIO_JSON = os.path.join(ROOT, "assets", "data", "audio.json")
DARK_JSON = os.path.join(ROOT, "assets", "data", "dark_audio.json")
NOT_LOCATIONS = ("title", "base", "haven")

# LUFS targets (A-08): fight stem a bit louder than the theme (-18) so the sum
# rises by about +3.5 LU; p2 adds about +1.5 LU over the boss theme (-16).
FIGHT_LUFS = -17.0
P2_LUFS = -18.0
STINGER_ST = -16.0  # short-term (3 s) max
HAVEN_LUFS = -19.0


def decode_len(path):
    """Sample count of a decoded Ogg (44.1 kHz stereo)."""
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         check=True, capture_output=True).stdout
    return len(raw) // 8


def write_ogg(path, x):
    with tempfile.TemporaryDirectory() as td:
        wp = os.path.join(td, "x.wav")
        bm.write_wav(wp, x)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wp, "-c:a", "libvorbis", "-q:a", "6", path], check=True)


def soft_clip(out, peak_db=-1.5):
    lim = 10 ** (peak_db / 20)
    k = 0.7 * lim
    over = np.abs(out) > k
    out[over] = np.sign(out[over]) * (k + (lim - k) * np.tanh((np.abs(out[over]) - k) / (lim - k)))
    return out


def short_term_max(x):
    import pyloudnorm as pyln
    m = pyln.Meter(SR)
    w = 3 * SR
    if x.shape[1] <= w:
        v = m.integrated_loudness(np.pad(x, ((0, 0), (0, w - x.shape[1] + 1))).T)
        return v if np.isfinite(v) else -70.0
    best = -70.0
    for i in range(0, x.shape[1] - w, SR // 10):
        v = m.integrated_loudness(x[:, i:i + w].T)
        if np.isfinite(v):
            best = max(best, v)
    return best


class FixedMix(bm.Mix):
    """A Mix whose loop is exactly `loop_n` samples (the main file's length)."""

    def __init__(self, bpm, loop_n, seed, room=3.5, room_dark=5000, wet=0.3, bpb=4):
        super().__init__(bpm, 1, beats_per_bar=bpb, seed=seed, room=room, room_dark=room_dark, wet=wet)
        self.loop_n = loop_n
        self.n = loop_n + int(bm.TAIL * SR)
        self.dry = np.zeros((2, self.n))
        self.send = np.zeros((2, self.n))

    def bars(self):
        return int(round(self.loop_n / SR / (self.bpb * self.beat)))


def tonic(root, octave):
    """MIDI note of the tonic `root` (semitones from C) in `octave` (C4 = 60)."""
    return 12 * (octave + 1) + (root % 12)


NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]


def nn(m):
    """MIDI number -> note name for build_music's parsers ('D4', 'Bb2')."""
    return NAMES[m % 12] + str(m // 12 - 1)


def scale_tones(root, mode, octave):
    t = tonic(root, octave)
    third = 4 if mode == "major" else 3
    return [t, t + 7, t + 12, t + 12 + third, t + 7 + 12, t + 24]


# ---------------------------------------------------------------- A-03 fight

def fight_stem(key, k, loop_n, seed):
    mx = FixedMix(float(k["bpm"]), loop_n, seed, room=3.0, wet=0.25)
    root, mode = int(k["root"]), str(k.get("mode", "minor"))
    bars = mx.bars()
    # the drone of the tonic and fifth, +3 dB over the themes' own lira
    bm.bed_lira(mx, [nn(tonic(root, 1)), nn(tonic(root, 1) + 7)], 0.55 * 1.41, bright=0.7, buzz=0.25, swell=0.15, seed=seed)
    bm.drums(mx, [(0, 1.0, "lo"), (1, 0.6, "tom"), (2, 0.85, "lo"), (3, 0.7, "tom"), (3.5, 0.45, "tom")], 0, bars, gain=0.55, rev=0.2)
    bm.drums(mx, [(0.5, 0.5, "jing"), (1.5, 0.5, "jing"), (2.5, 0.5, "jing"), (3.5, 0.5, "jing")], 0, bars, gain=0.55, rev=0.15)
    tones = scale_tones(root, mode, 3)
    pat = [0, 2, 1, 2, 3, 2, 1, 2, 0, 2, 1, 4, 3, 2, 1, 2]
    vel = [1.0, 0.55, 0.7, 0.55, 0.85, 0.55, 0.7, 0.55]
    for bar in range(bars):
        for s in range(16):
            m = tones[pat[s] % len(tones)]
            x = bm.gusli(bm.hz(m), 0.25 * mx.beat * 2.0, mx.rng, bright=0.9, decay=1.1)
            mx.add(x, mx.t(bar, s * 0.25), 0.33 * vel[s % 8], ((s % 4) / 3 - 0.5) * 0.8, 0.25, human=0.004)
    return mx


# ---------------------------------------------------------------- A-04 phase 2

def _extra(mx, boss, root, mode, bars):
    t = tonic(root, 5)
    third = 4 if mode == "major" else 3
    if boss == "kikimora":  # shrill svirel
        for bar in range(2, bars, 4):
            bm.play_line(mx, f"{nn(t + 12)}:.5 {nn(t + 13)}:.5 {nn(t + 12)}:.5 {nn(t + 7)}:1.5 {nn(t + 12)}:1", bar, "flute", gain=0.35, pan=0.4, rev=0.3, breath=0.3)
    elif boss == "likho":  # «ау» nearer: louder, drier
        for bar in range(1, bars, 4):
            bm.play_line(mx, f"{nn(t + 7)}:1.5 {nn(t)}:2.5", bar, "flute", gain=0.45, pan=-0.2, rev=0.3, breath=0.2)
    elif boss == "morena":  # ice bells tremolo
        for bar in range(bars):
            for s in range(16):
                m = t + (0, 7, third + 12, 7)[s % 4]
                mx.add(bm.bell(bm.hz(m), mx.rng, "glass", 0.8), mx.t(bar, s * 0.25), 0.08, mx.rng.uniform(-0.7, 0.7), 0.5)
    elif boss == "gorynych":  # the third head, forte: a low shout on the downbeats
        for bar in range(0, bars, 2):
            mx.add(bm.choir_note(bm.hz(tonic(root, 2)), 1.2 * mx.beat, mx.rng, "a", a=0.05, r=0.6), mx.t(bar), 0.9, 0.0, 0.35)
    elif boss == "koschei":  # sixteenths of the clock
        for bar in range(bars):
            for s in range(16):
                x = bm.drum(mx.rng, 2400, 2100, 0.02, 0.6, 0.3)
                mx.add(x, mx.t(bar, s * 0.25), 0.25 if s % 4 else 0.4, 0.3, 0.2)
    else:  # yaga and any other: a whistle gliding up
        for bar in range(3, bars, 4):
            bm.play_line(mx, f"{nn(t + 12)}:1 {nn(t + 19)}:2", bar, "flute", gain=0.35, pan=0.5, rev=0.4, breath=0.25, glide=True)


def p2_stem(boss, k, loop_n, seed):
    mx = FixedMix(float(k["bpm"]), loop_n, seed, room=3.5, wet=0.32)
    root, mode = int(k["root"]), str(k.get("mode", "minor"))
    bars = mx.bars()
    kind = "M" if mode == "major" else "m"
    nm = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"][root % 12]
    bm.choir_chords(mx, [(nm, kind)] * bars, 2, 0, vowel="a", gain=0.45, octave=4, a=0.5, r=1.0, spread=0.8)
    bm.drums(mx, [(0, 0.9, "tom"), (0.5, 0.6, "tom"), (2, 0.9, "tom"), (2.5, 0.6, "tom"), (3.25, 0.5, "tom"), (3.75, 0.6, "tom")], 0, bars, gain=0.5, rev=0.25)
    _extra(mx, boss, root, mode, bars)
    return mx


# ---------------------------------------------------------------- stingers

def one_shot(build, length, seed, room=3.0, wet=0.35, bpm=60.0):
    """Renders a non-looping cue `length` s long (tail included, faded)."""
    mx = FixedMix(bpm, int((length + bm.TAIL + 4.0) * SR), seed, room=room, wet=wet)
    build(mx)
    out = mx.fold(mx.dry) + mx.wet * mx.reverb() * 3.0
    out = bm.hp(out, 28)
    n = int(length * SR)
    out = out[:, :n]
    fo = int(min(0.4, length * 0.25) * SR)
    out[:, n - fo:] *= np.linspace(1, 0, fo)
    out *= 10 ** ((STINGER_ST - short_term_max(out)) / 20)
    return soft_clip(out)


C = 60  # C4: tonal stingers are written in C


def s_room_clear(mx):  # gusli, rising fifth, the tonic
    for i, m in enumerate([C - 12, C - 5, C, C + 7, C + 12]):
        mx.add(bm.gusli(bm.hz(m), 1.2, mx.rng, decay=2.0), 0.06 * i, 0.5 if i < 4 else 0.65, (i / 4 - 0.5), 0.4)


def s_boss_phase(mx):  # tom hit + choir shout, minor
    mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), 0.0, 0.9, 0.0, 0.4)
    mx.add(bm.drum(mx.rng, 140, 85, 0.35, 0.3, 0.9), 0.0, 0.7, 0.2, 0.3)
    for j, m in enumerate([C - 12, C - 5, C, C + 3]):
        mx.add(bm.choir_note(bm.hz(m), 0.9, mx.rng, "a", a=0.04, r=0.9), 0.02, 0.9, (j / 3 - 0.5) * 0.8, 0.45)


def s_boss_down(mx):  # choir + bell, resolves to major
    for j, m in enumerate([C - 7, C - 4, C, C + 5]):  # iv (F minor) ...
        mx.add(bm.choir_note(bm.hz(m), 1.6, mx.rng, "o", a=0.4, r=0.8), 0.0, 0.7, (j / 3 - 0.5) * 0.8, 0.55)
    for j, m in enumerate([C - 12, C - 5, C + 4, C + 7]):  # ... I (C major)
        mx.add(bm.choir_note(bm.hz(m), 2.6, mx.rng, "a", a=0.5, r=1.6), 1.6, 0.8, (j / 3 - 0.5) * 0.8, 0.6)
    mx.add(bm.bell(bm.hz(C), mx.rng, "bell", 5.0), 1.6, 0.5, -0.2, 0.6)
    mx.add(bm.bell(bm.hz(C + 7), mx.rng, "bell", 4.0), 2.4, 0.3, 0.3, 0.6)


def s_hero_death(mx):  # lira gliss down, the drone dies
    n = int(3.5 * SR)
    t = np.arange(n) / SR
    f = bm.hz(C) * 2 ** (-12 * (t / 3.5) ** 0.7 / 12)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(k * ph) / k for k in range(1, 14)) * np.exp(-t / 1.6) * np.minimum(1, t / 0.05) * 0.25
    drone = sum(np.sin(2 * np.pi * bm.hz(C - 24) * k * t) / k for k in range(1, 8)) * np.exp(-t / 1.0) * 0.25
    mx.add(bm.lp(x + drone, 3500), 0.0, 1.0, 0.0, 0.5)


def s_rune_legend(mx):  # bells + choir «a»
    for i, m in enumerate([C + 12, C + 16, C + 19, C + 24]):
        mx.add(bm.bell(bm.hz(m), mx.rng, "glass", 2.5), 0.09 * i, 0.4, (i / 3 - 0.5), 0.6)
    for j, m in enumerate([C - 12, C - 5, C + 4]):
        mx.add(bm.choir_note(bm.hz(m), 1.0, mx.rng, "a", a=0.15, r=0.8), 0.05, 0.6, (j / 2 - 0.5) * 0.8, 0.6)


def s_miniboss_in(mx):  # frame drum + rising zhaleika, minor
    mx.add(bm.drum(mx.rng, 90, 50, 0.6, 0.18, 1.0), 0.0, 1.0, 0.0, 0.3)
    mx.add(bm.jingle(mx.rng, 10), 0.0, 1.0, 0.2, 0.2)
    pos = 0.15
    for m, d in [(C, 0.22), (C + 3, 0.22), (C + 5, 0.22), (C + 7, 0.9)]:
        mx.add(bm.flute(bm.hz(m + 12), d, mx.rng, breath=0.3), pos, 0.6, 0.1, 0.3)
        pos += d


def s_miniboss_down(mx):  # IV - V - I on the gusli, major
    for i, chord in enumerate([[C - 7, C - 3, C], [C - 5, C - 1, C + 2], [C - 12, C - 8, C - 5, C]]):
        for j, m in enumerate(chord):
            mx.add(bm.gusli(bm.hz(m), 0.6 if i < 2 else 1.2, mx.rng, decay=1.6), 0.3 * i + 0.02 * j, 0.45, (j / 3 - 0.5), 0.4)


def s_run_win(mx):  # the hero's theme (title) in A major, a long coda
    theme = ("E5:2 D5:1 C#5:1 B4:2 A4:2 C#5:1.5 B4:.5 A4:1 G#4:1 A4:4 "
             "E5:2 F#5:1 E5:1 D5:2 C#5:2 B4:1 C#5:1 A4:1 G#4:1 A4:4")
    bm.bed_lira(mx, ["A1", "E2"], 0.3, bright=0.5, buzz=0.05, swell=0.3, seed=12)
    prog = [("A", "M"), ("F#", "m"), ("D", "M"), ("E", "M"), ("A", "M"), ("D", "M"), ("E", "M"), ("A", "M")]
    bm.choir_chords(mx, prog, 1, 0, vowel="a", gain=0.5, octave=3, a=1.0, r=1.5)
    bm.arp(mx, prog, 1, [0, 1, 2, 4, 3, 2, 1, 2], 0, 8, octave=3, gain=0.35, step=0.5, bright=0.9)
    bm.play_line(mx, theme, 0, "flute", gain=0.55, rev=0.5, glide=True)
    mx.add(bm.bell(bm.hz(57), mx.rng, "bell", 6.0), mx.t(7), 0.4, 0.0, 0.6)
    for j, m in enumerate([45, 52, 57, 61, 64]):
        mx.add(bm.choir_note(bm.hz(m), 5.0, mx.rng, "a", a=1.0, r=2.5), mx.t(8), 0.6, (j / 4 - 0.5), 0.6)


STINGERS = {
    "stg_room_clear": (s_room_clear, 1.5),
    "stg_boss_phase": (s_boss_phase, 2.0),
    "stg_boss_down": (s_boss_down, 5.0),
    "stg_hero_death": (s_hero_death, 3.5),
    "stg_rune_legend": (s_rune_legend, 2.0),
    "stg_miniboss_in": (s_miniboss_in, 2.0),
    "stg_miniboss_down": (s_miniboss_down, 1.5),
    "stg_run_win": (s_run_win, 22.0),
}


# ---------------------------------------------------------------- A-05 haven

def crackle(mx, count):
    for _ in range(count):
        n = int(0.03 * SR)
        t = np.arange(n) / SR
        x = bm.bp(mx.rng.uniform(-1, 1, n), 1500, 7000) * np.exp(-t / 0.004)
        mx.add(x, mx.rng.random() * mx.loop_n / SR, 0.25 * (0.3 + mx.rng.random()), mx.rng.uniform(-0.3, 0.3), 0.15)


def t_haven():
    """Lullaby of the rest stop: D Mixolydian, 6/8 (2 dotted-quarter beats a bar)."""
    mx = bm.Mix(64, 60, beats_per_bar=2, seed=91, room=3.0, room_dark=5000, wet=0.35)
    prog = [("D", "M"), ("C", "M"), ("G", "M"), ("D", "M"), ("D", "M"), ("A", "m"), ("C", "M"), ("D", "M")]
    bm.bed_lira(mx, ["D2", "A2"], 0.18, bright=0.35, buzz=0.0, swell=0.4, seed=13)
    e = 1 / 3  # an eighth in dotted-quarter beats
    bm.arp(mx, prog, 2, [0, 2, 3, 4, 3, 2], 0, 60, octave=3, gain=0.4, step=e, bright=0.7, decay=2.8,
           vel=[1.0, 0.6, 0.7, 0.85, 0.65, 0.6])
    # svirel lullaby (stands in for the «м-м» choir until a live voice, A-09)
    eighths = [("F#5", 2), ("E5", 1), ("D5", 2), ("A4", 1), ("B4", 2), ("C5", 1), ("D5", 3), ("E5", 2), ("D5", 1), ("C5", 2), ("A4", 1),
               ("G4", 3), ("A4", 3), ("F#4", 2), ("G4", 1), ("A4", 2), ("C5", 1), ("B4", 2), ("A4", 1), ("G4", 2), ("E4", 1), ("D4", 6), ("r", 6)]
    line = " ".join(f"{n}:{d * e:.4f}" for n, d in eighths)
    for bar in (4, 20, 40):
        bm.play_line(mx, line, bar, "flute", gain=0.4, pan=-0.1, rev=0.5, breath=0.14, glide=True)
    crackle(mx, 260)
    return mx


# ---------------------------------------------------------------- main

def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="fight,p2,stg,haven")
    a = ap.parse_args()
    only = set(a.only.split(","))
    tracks = load(AUDIO_JSON)["music"]["tracks"]
    keys = load(DARK_JSON)["keys"]
    jobs = []
    for i, (key, row) in enumerate(sorted(tracks.items())):
        main_path = os.path.join(MUSIC, row["file"] + ".ogg")
        if not os.path.exists(main_path) or key not in keys:
            continue
        if key.startswith("boss_") and "p2" in only:
            jobs.append((row["file"] + "_p2", lambda k=key, p=main_path, s=200 + i: p2_stem(k[5:], keys[k], decode_len(p), s).render(P2_LUFS)))
        elif key not in NOT_LOCATIONS and not key.startswith("boss_") and "fight" in only:
            jobs.append((row["file"] + "_fight", lambda k=key, p=main_path, s=100 + i: fight_stem(k, keys[k], decode_len(p), s).render(FIGHT_LUFS)))
    if "stg" in only:
        for sid, (fn, ln) in STINGERS.items():
            jobs.append((sid, lambda fn=fn, ln=ln, s=300 + len(jobs): one_shot(fn, ln, s)))
    if "haven" in only:
        jobs.append(("mus_haven", lambda: t_haven().render(HAVEN_LUFS)))
    for name, fn in jobs:
        x = fn()
        write_ogg(os.path.join(MUSIC, name + ".ogg"), x)
        print(f"{name}: {x.shape[1]} samples, {x.shape[1] / SR:.2f} s, peak {20 * np.log10(np.abs(x).max() + 1e-12):.1f} dBFS")


if __name__ == "__main__":
    main()
