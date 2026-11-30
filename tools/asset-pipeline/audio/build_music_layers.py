"""Music layers of «Навь» (status/tz/audio-director.md A-03..A-06): the battle
stems, the second-phase stems of the boss themes, the stingers and the rest-stop
theme. Built on the instruments of build_music.py, same rules: synthesised, fixed
seeds, no samples. Second pass (thread «Доделать звук»): every stem follows its
theme's chord progression bar by bar (THEMES, copied from build_music.py) and
its metre (3/4 Кощей, 5/4 Яга), each location and boss has its own arrangement
(FIGHT, P2). A composer may still replace any file under the same name
(design/audio/music.md, «Слои и стингеры»); the game works with or without each file.

- `<file>_fight` (A-03) for every location theme of audio.json music.tracks
  (keys other than title / base / haven / boss_*) whose Ogg exists: rhythm, an
  ostinato on the bar's chord tones and accents in the theme's own instruments
  (FIGHT: a bog march, the hunt, ice drums, war drums at the fire river, a march
  in three). No melody.
- `<file>_p2` (A-04) for every boss theme `boss_<id>`: the choir «а» an octave up
  in short shouts on the chord, toms doubled in eighths and one voice of the boss (P2).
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


# ---------------------------------------------------------------- harmony of the themes
# Every stem follows the chord of its theme bar by bar (the progressions of
# build_music.py), so a stem summed onto its theme never rubs against it.
# each = bars per chord; bpb = beats per bar (the theme's metre).

THEMES = {
    "swamp": dict(prog=bm.SWAMP["prog"], each=2, bpb=4),
    "forest": dict(prog=bm.FOREST["prog"], each=4, bpb=4),
    "frost": dict(prog=bm.FROST["prog"], each=2, bpb=4),
    "bridge": dict(prog=bm.BRIDGE["prog"], each=2, bpb=4),
    "koschei": dict(prog=bm.KOSCHEI["prog"], each=2, bpb=3),
    "boss_kikimora": dict(prog=[("D", "m"), ("D", "m"), ("Eb", "M"), ("D", "m"), ("C", "m"), ("Bb", "M"), ("Eb", "M"), ("A", "sus4")], each=4, bpb=4),
    "boss_likho": dict(prog=[("E", "m"), ("E", "m"), ("C", "M"), ("B", "m"), ("E", "m"), ("D", "M"), ("C", "M"), ("B", "M")], each=4, bpb=4),
    "boss_morena": dict(prog=[("B", "m"), ("G", "M"), ("E", "m"), ("F#", "M")], each=2, bpb=4),
    "boss_gorynych": dict(prog=[("F", "m"), ("F", "m"), ("Db", "M"), ("C", "M"), ("F", "m"), ("Ab", "M"), ("Db", "M"), ("C", "M"),
                                ("F", "m"), ("Bb", "m"), ("Db", "M"), ("C", "M")], each=4, bpb=4),
    "boss_koschei": dict(prog=[("C", "m"), ("C", "m"), ("Db", "M"), ("C", "m"), ("Ab", "M"), ("F", "m"), ("Db", "M"), ("G", "sus4")], each=2, bpb=3),
    "boss_yaga": dict(prog=([("A", "m"), ("D", "M"), ("A", "m"), ("G", "M"), ("C", "M"), ("D", "M"), ("E", "m"), ("A", "m")] * 2
                            + [("A", "m"), ("D", "M")]), each=2, bpb=5),
}


def chord_at(th, bar):
    return th["prog"][(bar // th["each"]) % len(th["prog"])]


def tones_at(th, bar, octave):
    """Chord tones of the bar in `octave`, plus the root and fifth an octave up."""
    root, kind = chord_at(th, bar)
    t = bm.chord_notes(root, kind, octave)
    return t + [t[0] + 12, t[-1] + 12]


def changes(th, bar):
    return bar % th["each"] == 0


def stab(mx, kind, m, at, gain, pan=0.0, rev=0.3, dur=0.6, **kw):
    """A short accent on one note: 'lira' (bowed, buzzing), 'choir' (vowel kw), 'gusli'."""
    if kind == "lira":
        x = bm.lira_note(bm.hz(m), dur, mx.rng, buzz=kw.get("buzz", 0.45), bright=kw.get("bright", 0.8), a=0.02, r=0.3, creak=kw.get("creak", 0.0))
    elif kind == "choir":
        x = bm.choir_note(bm.hz(m), dur, mx.rng, kw.get("vowel", "a"), a=kw.get("a", 0.03), r=kw.get("r", 0.5), voices=kw.get("voices", 3))
    else:
        x = bm.gusli(bm.hz(m), dur, mx.rng, bright=kw.get("bright", 0.9), decay=kw.get("decay", 1.2))
    mx.add(x, at, gain, pan, rev, human=0.003)


def crack(mx, at, gain, pan=0.0):
    """An ice crack: a bright noise snap with a short glassy ring."""
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    x = bm.bp(mx.rng.uniform(-1, 1, n), 2500, 9000) * np.exp(-t / 0.012)
    x += bm.bell(bm.hz(96 + int(mx.rng.integers(0, 5))), mx.rng, "glass", 0.4)[:n] * 0.3
    mx.add(x, at, gain, pan, 0.5)


def fill(mx, bar, beats, gain, kinds=("tom", "tom", "hi", "tom")):
    """A tom ruff over the last `beats` beats of `bar` in sixteenths, growing."""
    k = int(beats * 4)
    for i in range(k):
        x = bm.drum(mx.rng, 140, 85, 0.35, 0.3, 0.9) if kinds[i % len(kinds)] == "tom" else bm.drum(mx.rng, 220, 160, 0.18, 0.45, 0.6)
        mx.add(x, mx.t(bar, mx.bpb - beats + i * 0.25), gain * (0.45 + 0.55 * i / max(1, k - 1)), 0.3 - 0.6 * i / max(1, k - 1), 0.25, human=0.003)


# ---------------------------------------------------------------- A-03 fight
# The battle stem of a location theme: rhythm, an ostinato on the chord tones and
# accents in the theme's own instruments. No melody: the tune stays the theme's.

def _fight_swamp(mx, th, bars):
    """Топь: a heavy bog march, half-time; low gusli tremolo, buzzing lira stabs,
    a low «у» on every chord change, rattles (the dry reeds) on the off-beats."""
    for bar in range(bars):
        lo = tones_at(th, bar, 2)
        mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), mx.t(bar), 0.85, 0.0, 0.35)
        bm.drums(mx, [(1.5, 0.55, "tom"), (2, 0.9, "lo"), (3, 0.5, "tom"), (3.5, 0.65, "tom")], bar, bar + 1, gain=0.55, rev=0.25)
        bm.drums(mx, [(0.5, 0.35, "jing"), (2.5, 0.35, "jing")], bar, bar + 1, gain=0.5, rev=0.2)
        for s in range(16):  # tremolo on root and fifth, swelling to the bar's end
            m = lo[0] if s % 2 == 0 else lo[2]
            mx.add(bm.gusli(bm.hz(m), 0.5, mx.rng, bright=0.55, decay=0.7), mx.t(bar, s * 0.25), 0.16 + 0.12 * s / 15, -0.3 + 0.6 * (s % 2), 0.25, human=0.003)
        stab(mx, "lira", lo[0], mx.t(bar), 0.5, -0.2, dur=1.6 * mx.beat, buzz=0.5, bright=0.6)
        if changes(th, bar):
            for j, m in enumerate(bm.chord_notes(*chord_at(th, bar), 2)):
                stab(mx, "choir", m, mx.t(bar), 0.45, (j - 1) * 0.5, rev=0.45, dur=1.2 * mx.beat, vowel="u", a=0.06, r=0.8)
        if bar % 4 == 3:
            fill(mx, bar, 1.0, 0.5)


def _fight_forest(mx, th, bars):
    """Тёмный бор: the hunt. A running gusli ostinato in sixteenths, frame drum and
    toms, hunters' sticks on 2 and 4, a lira stab on every chord change."""
    pat = [0, 2, 1, 2, 3, 2, 1, 2, 0, 2, 1, 4, 3, 2, 1, 2]
    vel = [1.0, 0.55, 0.7, 0.55, 0.85, 0.55, 0.7, 0.55]
    for bar in range(bars):
        tn = tones_at(th, bar, 3)
        bm.drums(mx, [(0, 1.0, "lo"), (0.75, 0.55, "lo"), (1, 0.6, "tom"), (2, 0.85, "lo"), (2.5, 0.6, "lo"), (3, 0.65, "tom"), (3.5, 0.4, "hi")],
                 bar, bar + 1, gain=0.55, rev=0.22)
        for b in (1, 3):  # sticks
            mx.add(bm.woodblock(mx.rng, 1500 if b == 1 else 1350, 0.03), mx.t(bar, b), 0.4, 0.45 if b == 1 else -0.45, 0.2, human=0.003)
        if (bar // 8) % 2 == 1:  # jingles in the second half of every 8 bars
            bm.drums(mx, [(k * 0.5 + 0.5, 0.3, "jing") for k in range(4)], bar, bar + 1, gain=0.45, rev=0.15)
        for s in range(16):
            m = tn[pat[s] % len(tn)]
            x = bm.gusli(bm.hz(m), 0.6, mx.rng, bright=0.95, decay=1.0)
            mx.add(x, mx.t(bar, s * 0.25), 0.3 * vel[s % 8], ((s % 4) / 3 - 0.5) * 0.8, 0.22, human=0.003)
        if changes(th, bar):
            stab(mx, "lira", bm.chord_notes(*chord_at(th, bar), 2)[0], mx.t(bar), 0.55, 0.25, dur=2 * mx.beat, buzz=0.35)
        if bar % 4 == 3:
            fill(mx, bar, 0.75, 0.45)


def _fight_frost(mx, th, bars):
    """Царство Морены: big slow drums like ice breaking, a glass-bell ostinato in
    eighths on the chord tones, the high choir «и» in short pulses, ice cracks."""
    for bar in range(bars):
        hi = tones_at(th, bar, 5)
        mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), mx.t(bar), 0.9, 0.0, 0.45)
        mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), mx.t(bar, 2.5), 0.55, 0.0, 0.45)
        bm.drums(mx, [(1.5, 0.45, "tom"), (3, 0.6, "tom"), (3.5, 0.45, "tom"), (3.75, 0.5, "tom")], bar, bar + 1, gain=0.5, rev=0.3)
        for s in range(8):
            m = hi[(0, 2, 1, 3, 2, 1, 4, 2)[s] % len(hi)]
            mx.add(bm.bell(bm.hz(m), mx.rng, "glass", 1.4), mx.t(bar, s * 0.5), 0.14 if s % 2 else 0.2, -0.6 + 1.2 * (s % 4) / 3, 0.45, human=0.003)
        for b in (0, 2):
            for j, m in enumerate(bm.chord_notes(*chord_at(th, bar), 4)):
                stab(mx, "choir", m, mx.t(bar, b), 0.28, (j - 1) * 0.7, rev=0.6, dur=0.7 * mx.beat, vowel="i", a=0.05, r=0.6)
        if bar % 2 == 1:
            crack(mx, mx.t(bar, 3.5), 0.35, mx.rng.uniform(-0.6, 0.6))
        stab(mx, "lira", tones_at(th, bar, 1)[0], mx.t(bar), 0.45, 0.0, dur=3.5 * mx.beat, buzz=0.1, bright=0.4)


def _fight_bridge(mx, th, bars):
    """Калинов мост: war drums at the fire river. A galloping low gusli (eighth +
    two sixteenths) on root and fifth, buzzing lira stabs, the augmented-second run
    C-D♭-E-F of the harmonic minor leading the C chord home, embers."""
    for bar in range(bars):
        lo = tones_at(th, bar, 2)
        bm.drums(mx, [(0, 1.0, "boom"), (1, 0.7, "lo"), (1.5, 0.5, "lo"), (2, 0.8, "tom"), (3, 0.85, "lo"), (3.5, 0.6, "tom"), (3.75, 0.55, "tom")],
                 bar, bar + 1, gain=0.55, rev=0.25)
        bm.drums(mx, [(k * 0.5 + 0.5, 0.3, "jing") for k in range(4)], bar, bar + 1, gain=0.4, rev=0.15)
        for b in range(4):  # gallop
            for k, (off, v) in enumerate([(0.0, 1.0), (0.5, 0.6), (0.75, 0.7)]):
                m = lo[0] if b % 2 == 0 else lo[2]
                mx.add(bm.gusli(bm.hz(m), 0.5, mx.rng, bright=0.7, decay=0.6), mx.t(bar, b + off), 0.34 * v, -0.25 + 0.5 * k / 2, 0.2, human=0.003)
        if changes(th, bar):
            stab(mx, "lira", lo[0] + 12, mx.t(bar), 0.55, -0.3, dur=1.5 * mx.beat, buzz=0.55, creak=0.3)
        root, kind = chord_at(th, bar)
        if root == "C" and bar % th["each"] == th["each"] - 1:  # the run into the next F minor
            bm.play_line(mx, "r:3 C4:.25 Db4:.25 E4:.25 F4:.25", bar, "lira", gain=0.5, pan=0.3, rev=0.3, buzz=0.5, bright=0.85)
        if bar % 4 == 3:
            fill(mx, bar, 1.0, 0.5)
    bm.layer(mx, lambda sub: sub.add_raw(bm.embers(sub.loop_n, sub.rng, 14.0), 0, 0.7, 0.7, 0.1), -26.0, seed=97)


def _fight_koschei(mx, th, bars):
    """Кощеево царство: a march in three. The pendulum doubled to eighths, a boom on
    one, a low bell every second bar, muted gusli eighths on the chord, the men's
    choir «у» stabbing each chord change."""
    for bar in range(bars):
        tn = tones_at(th, bar, 3)
        mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), mx.t(bar), 0.9, 0.0, 0.4)
        bm.drums(mx, [(1, 0.6, "tom"), (1.5, 0.45, "tom"), (2, 0.75, "lo"), (2.5, 0.5, "tom")], bar, bar + 1, gain=0.5, rev=0.25)
        for k in range(6):
            mx.add(bm.woodblock(mx.rng, 1300 if k % 2 == 0 else 1100, 0.025), mx.t(bar, k * 0.5), 0.35 if k else 0.5, 0.35 if k % 2 else -0.35, 0.15, human=0.002)
            m = tn[(0, 2, 1, 2, 0, 2)[k]]
            mx.add(bm.gusli(bm.hz(m), 0.6, mx.rng, bright=0.35, decay=0.45), mx.t(bar, k * 0.5), 0.36 if k % 3 == 0 else 0.24, -0.3 + 0.6 * (k % 2), 0.2, human=0.003)
        if bar % 2 == 0:
            mx.add(bm.bell(bm.hz(tones_at(th, bar, 3)[0]), mx.rng, "bell", 3.0), mx.t(bar), 0.18, 0.0, 0.55)
        if changes(th, bar):
            for j, m in enumerate(bm.chord_notes(*chord_at(th, bar), 2)):
                stab(mx, "choir", m, mx.t(bar), 0.5, (j - 1) * 0.5, rev=0.4, dur=1.0 * mx.beat, vowel="u", a=0.04, r=0.6)
        if bar % 4 == 3:
            fill(mx, bar, 0.5, 0.45)


FIGHT = {"swamp": _fight_swamp, "forest": _fight_forest, "frost": _fight_frost, "bridge": _fight_bridge, "koschei": _fight_koschei}


def fight_stem(key, k, loop_n, seed):
    th = THEMES[key]
    mx = FixedMix(float(k["bpm"]), loop_n, seed, room=3.0, wet=0.25, bpb=th["bpb"])
    FIGHT[key](mx, th, mx.bars())
    return mx


# ---------------------------------------------------------------- A-04 phase 2
# The second-phase stem of a boss theme: the choir «а» an octave up in short
# shouts on the chord, toms doubled in eighths, and one voice of the boss.

def _p2_kikimora(mx, th, bars):  # the shrill svirel, her riff an octave up, where the theme rests
    riff = "D6:.5 Eb6:.5 D6:.5 C6:.5 D6:1 A5:1 Bb5:.5 A5:.5 G5:.5 F5:.5 Eb5:1 D5:1"
    for bar in (4, 8, 16, 24):
        bm.play_line(mx, riff, bar, "flute", gain=0.32, pan=-0.35, rev=0.3, breath=0.32)
    for bar in range(bars):  # the bog bubbling: rattles in sixteenths on beat 4
        for s in range(4):
            mx.add(bm.jingle(mx.rng, 4), mx.t(bar, 3 + s * 0.25), 0.25, 0.4, 0.15)


def _p2_likho(mx, th, bars):  # «ау» nearer and answered; the 3+3+2 boom
    for bar in range(bars):
        for b, v in ((0, 1.0), (1.5, 0.75), (3, 0.75)):
            mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), mx.t(bar, b), 0.6 * v, 0.0, 0.35)
    for bar in range(1, bars, 4):
        bm.play_line(mx, "B5:1.5 E5:2.5", bar, "flute", gain=0.42, pan=-0.3, rev=0.3, breath=0.22)
        bm.play_line(mx, "r:2 B4:1 E4:1", bar + 1, "voice", gain=0.4, pan=0.4, rev=0.5, vowel="a", a=0.05, r=0.6, voices=2)


def _p2_morena(mx, th, bars):  # the ice bells in a sixteenth tremolo on the chord
    for bar in range(bars):
        t = tones_at(th, bar, 5)
        for s in range(16):
            mx.add(bm.bell(bm.hz(t[(0, 2, 1, 3)[s % 4]]), mx.rng, "glass", 0.8), mx.t(bar, s * 0.25), 0.075 + 0.03 * (s % 4 == 0),
                   mx.rng.uniform(-0.7, 0.7), 0.5)
        if bar % 4 == 3:
            crack(mx, mx.t(bar, 3), 0.3, mx.rng.uniform(-0.5, 0.5))


def _p2_gorynych(mx, th, bars):  # the third head joins: a low shout on the downbeats, the zhaleika motif high
    for bar in range(0, bars, 2):
        mx.add(bm.choir_note(bm.hz(bm.chord_notes(*chord_at(th, bar), 2)[0]), 1.2 * mx.beat, mx.rng, "a", a=0.05, r=0.6), mx.t(bar), 0.8, 0.0, 0.35)
    for bar in range(2, bars, 4):
        bm.play_line(mx, "F5:1.5 Ab5:1.5 C6:1", bar, "reed", gain=0.42, pan=0.35, rev=0.35)
    for bar in range(bars):  # 3+3+2 hi-toms doubling the accents
        bm.drums(mx, [(0, 0.5, "hi"), (1.5, 0.5, "hi"), (3, 0.5, "hi")], bar, bar + 1, gain=0.5, rev=0.2)


def _p2_koschei(mx, th, bars):  # the clock in sixteenths, the D♭ threat doubled, a low bell
    for bar in range(bars):
        for s in range(th["bpb"] * 4):
            x = bm.drum(mx.rng, 2400, 2100, 0.02, 0.6, 0.3)
            mx.add(x, mx.t(bar, s * 0.25), 0.25 if s % 4 else 0.4, 0.3, 0.2)
        if bar % 2 == 0:
            mx.add(bm.bell(bm.f_of("C3"), mx.rng, "bell", 4.0), mx.t(bar), 0.22, -0.2, 0.5)
        else:
            stab(mx, "lira", bm.midi("Db3"), mx.t(bar, 1.5), 0.45, 0.25, dur=1.4 * mx.beat, buzz=0.35)


def _p2_yaga(mx, th, bars):  # the mortar flies: a gliding whistle, the «ха» laugh, jingles in eighths
    for bar in range(3, bars, 4):
        bm.play_line(mx, "A5:1 E6:2", bar, "flute", gain=0.32, pan=0.5, rev=0.4, breath=0.25, glide=True)
    cackle = ["A4", "G4", "E4", "D4"]
    for bar in range(1, bars, 4):
        for k, nt in enumerate(cackle):
            mx.add(bm.ha(bm.f_of(nt), mx.rng), mx.t(bar, 3 + k * 0.5), 0.45, -0.25 + 0.15 * k, 0.35, human=0.005)
    for bar in range(bars):
        bm.drums(mx, [(k * 0.5, 0.3, "jing") for k in range(10)], bar, bar + 1, gain=0.35, rev=0.15)


P2 = {"kikimora": _p2_kikimora, "likho": _p2_likho, "morena": _p2_morena, "gorynych": _p2_gorynych, "koschei": _p2_koschei, "yaga": _p2_yaga}


def p2_stem(boss, k, loop_n, seed):
    th = THEMES["boss_" + boss]
    mx = FixedMix(float(k["bpm"]), loop_n, seed, room=3.5, wet=0.32, bpb=th["bpb"])
    bars = mx.bars()
    half = th["bpb"] // 2 if th["bpb"] % 2 == 0 else (3 if th["bpb"] == 5 else 1.5)
    for bar in range(bars):
        for b in (0, half):
            for j, m in enumerate(bm.chord_notes(*chord_at(th, bar), 4)):
                stab(mx, "choir", m, mx.t(bar, b), 0.32, (j - 1) * 0.8, rev=0.45, dur=0.9 * mx.beat, vowel="a", a=0.03, r=0.5)
        for s in range(th["bpb"] * 2):  # doubled toms, accent on the beats of the metre
            acc = s == 0 or s == int(half * 2)
            mx.add(bm.drum(mx.rng, 140, 85, 0.35, 0.3, 0.9), mx.t(bar, s * 0.5), 0.5 if acc else 0.28, 0.2 if s % 2 else -0.2, 0.22, human=0.003)
        if bar % 8 == 7:
            fill(mx, bar, 1.0, 0.45)
    P2[boss](mx, th, bars)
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


def s_room_clear(mx):  # gusli, rising fifth, the tonic; jingles and a soft «о» under the last note
    for i, m in enumerate([C - 12, C - 5, C, C + 7, C + 12]):
        mx.add(bm.gusli(bm.hz(m), 1.2, mx.rng, decay=2.0), 0.06 * i, 0.5 if i < 4 else 0.65, (i / 4 - 0.5), 0.4)
    mx.add(bm.jingle(mx.rng, 8), 0.24, 0.35, 0.3, 0.3)
    for j, m in enumerate([C - 12, C - 5, C + 4]):
        mx.add(bm.choir_note(bm.hz(m), 0.7, mx.rng, "o", a=0.08, r=0.6), 0.24, 0.35, (j - 1) * 0.6, 0.55)


def s_boss_phase(mx):  # a big hit on the beat, choir shout, a lira snarl, two toms answering; minor
    mx.add(bm.drum(mx.rng, 70, 34, 1.2, 0.12, 1.3), 0.0, 0.9, 0.0, 0.4)
    mx.add(bm.drum(mx.rng, 140, 85, 0.35, 0.3, 0.9), 0.0, 0.7, 0.2, 0.3)
    mx.add(bm.lira_note(bm.hz(C - 24), 1.0, mx.rng, buzz=0.7, bright=0.9, a=0.01, r=0.5, creak=0.6), 0.0, 0.5, -0.2, 0.3)
    for j, m in enumerate([C - 12, C - 5, C, C + 3]):
        mx.add(bm.choir_note(bm.hz(m), 0.9, mx.rng, "a", a=0.04, r=0.9), 0.02, 0.9, (j / 3 - 0.5) * 0.8, 0.45)
    for i, at in enumerate((0.75, 0.9)):
        mx.add(bm.drum(mx.rng, 140, 85, 0.35, 0.3, 0.9), at, 0.45 + 0.1 * i, 0.35 - 0.7 * i, 0.3)


def s_boss_down(mx):  # choir + bell, resolves to major
    for j, m in enumerate([C - 7, C - 4, C, C + 5]):  # iv (F minor) ...
        mx.add(bm.choir_note(bm.hz(m), 1.6, mx.rng, "o", a=0.4, r=0.8), 0.0, 0.7, (j / 3 - 0.5) * 0.8, 0.55)
    for j, m in enumerate([C - 12, C - 5, C + 4, C + 7]):  # ... I (C major)
        mx.add(bm.choir_note(bm.hz(m), 2.6, mx.rng, "a", a=0.5, r=1.6), 1.6, 0.8, (j / 3 - 0.5) * 0.8, 0.6)
    mx.add(bm.bell(bm.hz(C), mx.rng, "bell", 5.0), 1.6, 0.5, -0.2, 0.6)
    mx.add(bm.bell(bm.hz(C + 7), mx.rng, "bell", 4.0), 2.4, 0.3, 0.3, 0.6)


def s_hero_death(mx):  # lira gliss down, the drone dies, the choir sighs «у»
    n = int(3.5 * SR)
    t = np.arange(n) / SR
    f = bm.hz(C) * 2 ** (-12 * (t / 3.5) ** 0.7 / 12)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(k * ph) / k for k in range(1, 14)) * np.exp(-t / 1.6) * np.minimum(1, t / 0.05) * 0.25
    drone = sum(np.sin(2 * np.pi * bm.hz(C - 24) * k * t) / k for k in range(1, 8)) * np.exp(-t / 1.0) * 0.25
    mx.add(bm.lp(x + drone, 3500), 0.0, 1.0, 0.0, 0.5)
    for j, m in enumerate([C - 12, C - 9, C - 5]):
        mx.add(bm.lp(bm.choir_note(bm.hz(m), 1.6, mx.rng, "u", a=0.5, r=1.4), 1800), 0.6, 0.45, (j - 1) * 0.6, 0.65)


def s_rune_legend(mx):  # bells + choir «a»
    for i, m in enumerate([C + 12, C + 16, C + 19, C + 24]):
        mx.add(bm.bell(bm.hz(m), mx.rng, "glass", 2.5), 0.09 * i, 0.4, (i / 3 - 0.5), 0.6)
    for j, m in enumerate([C - 12, C - 5, C + 4]):
        mx.add(bm.choir_note(bm.hz(m), 1.0, mx.rng, "a", a=0.15, r=0.8), 0.05, 0.6, (j / 2 - 0.5) * 0.8, 0.6)


def s_miniboss_in(mx):  # frame drum + rising zhaleika over a lira drone, minor
    mx.add(bm.drum(mx.rng, 90, 50, 0.6, 0.18, 1.0), 0.0, 1.0, 0.0, 0.3)
    mx.add(bm.lira_note(bm.hz(C - 24), 1.7, mx.rng, buzz=0.5, bright=0.6, a=0.05, r=0.4), 0.0, 0.35, -0.3, 0.3)
    mx.add(bm.drum(mx.rng, 140, 85, 0.35, 0.3, 0.9), 0.81, 0.6, 0.3, 0.3)
    mx.add(bm.jingle(mx.rng, 10), 0.0, 1.0, 0.2, 0.2)
    pos = 0.15
    for m, d in [(C, 0.22), (C + 3, 0.22), (C + 5, 0.22), (C + 7, 0.9)]:
        mx.add(bm.flute(bm.hz(m + 12), d, mx.rng, breath=0.3), pos, 0.6, 0.1, 0.3)
        pos += d


def s_miniboss_down(mx):  # IV - V - I on the gusli, major, a bell on the I
    for i, chord in enumerate([[C - 7, C - 3, C], [C - 5, C - 1, C + 2], [C - 12, C - 8, C - 5, C]]):
        for j, m in enumerate(chord):
            mx.add(bm.gusli(bm.hz(m), 0.6 if i < 2 else 1.2, mx.rng, decay=1.6), 0.3 * i + 0.02 * j, 0.45, (j / 3 - 0.5), 0.4)
    mx.add(bm.bell(bm.hz(C + 12), mx.rng, "bell", 2.0), 0.6, 0.25, 0.2, 0.5)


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
    # the lullaby hummed «м-м» (a closed «у», one voice), the svirel takes it the third time;
    # a live voice may replace the hum later (A-09)
    eighths = [("F#5", 2), ("E5", 1), ("D5", 2), ("A4", 1), ("B4", 2), ("C5", 1), ("D5", 3), ("E5", 2), ("D5", 1), ("C5", 2), ("A4", 1),
               ("G4", 3), ("A4", 3), ("F#4", 2), ("G4", 1), ("A4", 2), ("C5", 1), ("B4", 2), ("A4", 1), ("G4", 2), ("E4", 1), ("D4", 6), ("r", 6)]
    line = " ".join(f"{n}:{d * e:.4f}" for n, d in eighths)
    for bar in (4, 20):
        bm.play_line(mx, line, bar, "voice", gain=0.42, pan=-0.1, rev=0.55, vowel="u", a=0.12, r=0.6, voices=1, vib=0.007)
    bm.play_line(mx, line, 40, "flute", gain=0.36, pan=0.1, rev=0.5, breath=0.14, glide=True)
    for bar in range(4, 60, 8):  # a far bell of the rest stop, every eight bars, off the loop seam
        mx.add(bm.bell(bm.f_of("D4"), mx.rng, "bell", 6.0), mx.t(bar), 0.12, 0.4, 0.75)
    # loop seam: a hummed A3 holds over the last bar into the first, and the svirel's last phrase
    # rests there, so the restart on the gusli downbeat comes out of sound, not out of silence
    bm.play_line(mx, "A3:3", 59, "voice", gain=0.32, pan=0.0, rev=0.55, vowel="u", a=0.6, r=1.2, voices=2, vib=0.006)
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
