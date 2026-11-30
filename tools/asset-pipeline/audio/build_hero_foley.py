"""Recorded CC0 cloth and footstep takes for the soft hero movement sounds.

Kenney's RPG Audio cloth and footsteps, cut (trimmed, high-passed, peak-normalized)
into foley_src/ (committed; see foley_src/CREDITS.md). build_hero_soft.py variant a
muffles them; the recorded weapon swings tried on 2026-11-30 were rejected by the
player and are not kept.

  python3 build_hero_foley.py --fetch   download the takes (sha256-checked) into foley_src/

Needs numpy, scipy, curl and ffmpeg.
"""
import csv
import hashlib
import io
import os
import subprocess
import sys
import urllib.parse
import wave

import numpy as np
from scipy.signal import butter, sosfiltfilt, stft, istft

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "foley_src")
SR = 44100
RAW = "https://raw.githubusercontent.com/zuujis-cc0/%s/main/%s"

# ---------------------------------------------------------------- stage 1: fetch and cut

SWINGS = {}
KENNEY = "50-rpg-sound-effects/RPGsounds_Kenney/OGG/"
ONESHOTS = {  # name -> (mirror repo, path); one sound per file
    **{"cloth%d" % i: ("opengameart-kenney-sound-effect", KENNEY + "cloth%d.ogg" % i) for i in range(1, 5)},
    **{"step%d" % i: ("opengameart-kenney-sound-effect", KENNEY + "footstep%02d.ogg" % i) for i in range(10)},
}
TAKES = 6  # loudest clean takes kept per swing file


def _manifest(repo):
    txt = subprocess.run(["curl", "-s", "-m", "60", RAW % (repo, "MANIFEST.tsv")], capture_output=True, text=True).stdout
    return {r["path"]: r["sha256"] for r in csv.DictReader(io.StringIO(txt), delimiter="\t")}


def _get(repo, path, man, cache):
    out = os.path.join(cache, repo, path)
    if not os.path.exists(out):
        os.makedirs(os.path.dirname(out), exist_ok=True)
        subprocess.run(["curl", "-s", "-m", "120", "-o", out, RAW % (repo, urllib.parse.quote(path))], check=True)
    sha = hashlib.sha256(open(out, "rb").read()).hexdigest()
    if sha != man[repo][path]:
        os.remove(out)
        sys.exit("sha256 mismatch for %s/%s: run --fetch again" % (repo, path))
    return out


def _decode(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64)


def _denoise(x, noise):
    """Spectral gate: take the noise floor of the gaps between takes out of every bin."""
    _, _, n = stft(noise, SR, nperseg=1024)
    floor = np.abs(n).mean(axis=1, keepdims=True)
    _, _, z = stft(x, SR, nperseg=1024)
    mag = np.abs(z)
    gain = np.clip((mag - 1.6 * floor) / np.maximum(mag, 1e-12), 0.06, 1.0)
    _, y = istft(z * gain, SR, nperseg=1024)
    return y[:len(x)]


def _frames_db(x, hop):
    n = len(x) // hop
    return 20 * np.log10(np.sqrt((x[:n * hop].reshape(n, hop) ** 2).mean(axis=1)) + 1e-12)


def _cut_takes(x):
    """The loudest TAKES swings of a multi-take file, each with 20 ms before its onset."""
    x = sosfiltfilt(butter(4, 120, "hp", fs=SR, output="sos"), x)
    hop = int(0.005 * SR)
    e = _frames_db(x, hop)
    quiet = np.percentile(e, 20)
    noise = np.concatenate([x[i * hop:(i + 1) * hop] for i in np.where(e < quiet + 1.0)[0]])
    x = _denoise(x, noise)
    e = _frames_db(x, hop)
    on = e > quiet + 12.0
    takes, i = [], 0
    while i < len(on):
        if not on[i]:
            i += 1
            continue
        j = i
        while j < len(on) and on[j:j + 8].any():
            j += 1
        if (j - i) * hop > 0.04 * SR:
            takes.append((e[i:j].max(), i * hop, j * hop))
        i = j
    takes = sorted(sorted(takes, reverse=True)[:TAKES], key=lambda t: t[1])
    out = []
    for _, a, b in takes:
        seg = x[max(0, a - int(0.02 * SR)):min(len(x), b + int(0.06 * SR))].copy()
        seg /= np.abs(seg).max()
        out.append(_fade(seg, 0.004, 0.04))
    return out


def _trim(x, thr_db=-45.0):
    e = np.abs(x)
    keep = np.where(e > e.max() * 10 ** (thr_db / 20))[0]
    seg = x[max(0, keep[0] - int(0.003 * SR)):keep[-1] + 1]
    return _fade(seg / np.abs(seg).max(), 0.002, 0.02)


def fetch():
    cache = os.path.join(os.environ.get("TMPDIR", "/tmp"), "navi-foley-cache")
    repos = {r for r, _ in list(SWINGS.values()) + list(ONESHOTS.values())}
    man = {r: _manifest(r) for r in repos}
    os.makedirs(SRC, exist_ok=True)
    for name, (repo, path) in SWINGS.items():
        for k, take in enumerate(_cut_takes(_decode(_get(repo, path, man, cache)))):
            _write(os.path.join(SRC, "%s_%d.wav" % (name, k + 1)), take, peak_db=-1.0)
        print("cut", name)
    for name, (repo, path) in ONESHOTS.items():
        x = sosfiltfilt(butter(2, 40, "hp", fs=SR, output="sos"), _decode(_get(repo, path, man, cache)))
        _write(os.path.join(SRC, name + ".wav"), _trim(x), peak_db=-1.0)
        print("cut", name)

# ---------------------------------------------------------------- stage 2: build


def _write(path, x, peak_db=-1.0):
    x = x / max(np.abs(x).max(), 1e-9) * 10 ** (peak_db / 20)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def _fade(x, fi, fo):
    x = x.copy()
    a, b = min(len(x), int(fi * SR)), min(len(x), int(fo * SR))
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def src(name):
    with wave.open(os.path.join(SRC, name + ".wav")) as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2") / 32768.0


if __name__ == "__main__":
    fetch()
