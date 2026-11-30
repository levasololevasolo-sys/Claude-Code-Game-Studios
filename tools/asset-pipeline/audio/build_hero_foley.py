"""Hero move sounds from recorded CC0 foley (fourth pass, 2026-11-30).

The player rejected two synthesized sets («все еще плохо»). These sounds are
built from real recordings instead: sword, axe, dagger, seax and spear swings
(MedicineStorm, «Medieval sound effects - Weapon Textures»), Kenney's RPG Audio
cloth and footsteps and Kenney's impact punches. All are CC0; see
foley_src/CREDITS.md. The layer recipes follow design/audio/hero-moves-reference.md.

Two stages:
  python3 build_hero_foley.py --fetch   download the packs (sha256-checked) and
                                        cut the takes into foley_src/ (committed)
  python3 build_hero_foley.py           build assets/audio/sfx/<id>.wav from foley_src/

Needs numpy and scipy; --fetch also needs curl and ffmpeg.
"""
import csv
import glob
import hashlib
import io
import os
import subprocess
import sys
import urllib.parse
import wave

import numpy as np
from scipy.signal import butter, resample_poly, sosfiltfilt, stft, istft

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(HERE, "foley_src")
OUT = os.path.join(ROOT, "assets", "audio", "sfx")
SR = 44100
RAW = "https://raw.githubusercontent.com/zuujis-cc0/%s/main/%s"

# ---------------------------------------------------------------- stage 1: fetch and cut

SWINGS = {  # take name -> (mirror repo, path); every file holds several takes
    "katana": ("opengameart-sound-effect-8", "medieval-sound-effects-weapon-textures/medieval_sfx_textures_1_of_2/Katana Swing.wav"),
    "sabre": ("opengameart-sound-effect-8", "medieval-sound-effects-weapon-textures/medieval_sfx_textures_2_of_2/Sabre Swing.wav"),
    "axe": ("opengameart-sound-effect-8", "medieval-sound-effects-weapon-textures/medieval_sfx_textures_2_of_2/Axe Swing.wav"),
    "dagger": ("opengameart-sound-effect-8", "medieval-sound-effects-weapon-textures/medieval_sfx_textures_2_of_2/Dagger Swing.wav"),
    "seax": ("opengameart-sound-effect-8", "medieval-sound-effects-weapon-textures/medieval_sfx_textures_2_of_2/Seax Swing.wav"),
    "spear": ("opengameart-sound-effect-8", "medieval-sound-effects-weapon-textures/medieval_sfx_textures_2_of_2/Spear Swing.wav"),
}
KENNEY = "50-rpg-sound-effects/RPGsounds_Kenney/OGG/"
ONESHOTS = {  # name -> (mirror repo, path); one sound per file
    **{"cloth%d" % i: ("opengameart-kenney-sound-effect", KENNEY + "cloth%d.ogg" % i) for i in range(1, 5)},
    **{"step%d" % i: ("opengameart-kenney-sound-effect", KENNEY + "footstep%02d.ogg" % i) for i in range(10)},
    "metal_click": ("opengameart-kenney-sound-effect", KENNEY + "metalClick.ogg"),
    "draw_knife": ("opengameart-kenney-sound-effect", KENNEY + "drawKnife1.ogg"),
    **{"punch_med%d" % i: ("opengameart-sound-effect", "150-combat-sound-effects/150gameeffectsounds/01_combat_melee/" + f)
       for i, f in enumerate(["impact_punch_medium_000_48kHz_16bit_0.36s_bd322da3_s02.wav",
                              "impact_punch_medium_001_48kHz_16bit_0.35s_bfeb7339_s02.wav",
                              "impact_punch_medium_003_48kHz_16bit_0.36s_a434f34d_s02.wav"])},
    "punch_heavy": ("opengameart-sound-effect", "150-combat-sound-effects/150gameeffectsounds/01_combat_melee/"
                    "impact_punch_heavy_000_48kHz_16bit_0.65s_8fb58ba7_s02.wav"),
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


def pitch(x, semis):
    """Resample: lower semis = slower and darker, like a heavier object."""
    if semis == 0:
        return x
    ratio = 2 ** (semis / 12)
    up, down = int(round(1000 / ratio)), 1000
    return resample_poly(x, up, down)


def filt(x, kind, hz, order=2):
    return sosfiltfilt(butter(order, hz, kind, fs=SR, output="sos"), x)


def length(x, sec, fo=0.03):
    return _fade(x[:int(sec * SR)], 0.0, fo)


def db(x, d):
    return x * 10 ** (d / 20)


def lay(*parts):
    """parts: (signal, offset seconds). Negative offsets shift everything later."""
    lo = min(o for _, o in parts)
    n = max(int((o - lo) * SR) + len(s) for s, o in parts)
    out = np.zeros(n)
    for s, o in parts:
        i = int((o - lo) * SR)
        out[i:i + len(s)] += s
    return out


def soft(x, k=1.5):
    return np.tanh(x * k) / np.tanh(k)


CLOTH_FLICK = ["cloth2", "cloth4", "cloth3"]


def swing(family, combo):
    """combo 0, 1: the light swings; combo 2: the finisher, lower and longer, with a body push."""
    fin = combo == 2
    flick = db(length(filt(src(CLOTH_FLICK[combo]), "lowpass", 3000), 0.09), -14)
    if family == "blade":  # a sword through the air with a thin steel sheen
        w = src(["katana_2", "sabre_3", "katana_5"][combo])
        w = pitch(w, -2 if fin else 0)
        sheen = db(filt(length(src("draw_knife"), 0.12), "highpass", 3500), -16)
        body = lay((w, 0.0), (sheen, 0.02), (flick, -0.01))
    elif family == "stick":  # a wooden stick: the axe handle swish, lighter and drier
        w = filt(pitch(src(["axe_2", "axe_4", "axe_1"][combo]), 2 if not fin else 0), "lowpass", 6000)
        body = lay((w, 0.0), (flick, -0.01))
    elif family == "spear":  # a thrust: one short bright swish cut off hard
        w = pitch(src(["dagger_4", "dagger_5", "dagger_6"][combo]), -2 if not fin else -4)
        w = length(w, 0.16 if fin else 0.11, 0.008)
        body = lay((w, 0.0), (flick, -0.01))
    elif family == "staff":  # a long pole spun: two swishes overlapping
        a = src(["spear_1", "spear_3", "spear_5"][combo])
        b = db(src(["spear_2", "spear_4", "spear_6"][combo]), -4)
        body = lay((length(a, 0.22), 0.0), (length(b, 0.2), 0.09 if not fin else 0.12), (flick, -0.01))
    elif family == "sickles":  # two small curved blades, one after the other, a tick of metal
        a = pitch(src(["seax_1", "seax_3", "seax_5"][combo]), 2)
        b = db(pitch(src(["seax_2", "seax_4", "seax_6"][combo]), 3), -3)
        tick = db(filt(length(src("metal_click"), 0.05), "highpass", 2500), -18)
        body = lay((length(a, 0.1), 0.0), (length(b, 0.1), 0.045), (tick, 0.03), (flick, -0.01))
    else:  # hammer, flail, mace: the axe swing slowed, heavy and low
        w = filt(pitch(src(["axe_3", "axe_5", "axe_6"][combo]), -5 if not fin else -7), "lowpass", 4000)
        body = lay((w, 0.0), (db(flick, 2), -0.02))
    if fin:  # the finisher: a cloth wind-up and a low body push
        wind = db(length(filt(src("cloth1"), "lowpass", 2500), 0.12), -10)
        push = db(filt(length(src("punch_med1"), 0.12), "lowpass", 300), -18)
        body = lay((body, 0.0), (wind, -0.035), (push, 0.0))
    return body


def dash():
    """Ground dash: a dirt push-off, the shirt, and a body-size rush under 3 kHz."""
    push = filt(length(src("step3"), 0.12), "lowpass", 5000)
    shirt = db(length(src("cloth1"), 0.3), -4)
    rush = db(filt(pitch(length(src("sabre_1"), 0.2), -7), "lowpass", 3000), -2)
    return lay((push, 0.0), (shirt, 0.015), (rush, 0.02))


def dash_air():
    """Air dash: no foot. The shirt and hood snap, then a low rush of air."""
    snap = filt(pitch(length(src("cloth2"), 0.14), 2), "lowpass", 4000)
    billow = db(filt(length(src("cloth3"), 0.28), "lowpass", 2500), -3)
    rush = db(filt(pitch(length(src("spear_2"), 0.26), -5), "lowpass", 2500), -2)
    return lay((snap, 0.0), (billow, 0.01), (rush, 0.02))


def roll():
    """Roll: cloth tumbling, the shoulder on the earth, a foot scuff to get up."""
    tumble = length(src("cloth1"), 0.4)
    shoulder = db(filt(length(src("punch_med0"), 0.15), "lowpass", 400), -6)
    scuff = db(filt(length(src("step6"), 0.12), "lowpass", 5000), -6)
    return lay((tumble, 0.0), (shoulder, 0.06), (scuff, 0.28))


def jump():
    """Jump: a soft toe push in the dirt and a shirt flick. Felt more than heard."""
    toe = filt(length(src("step1"), 0.08), "lowpass", 5000)
    flick = db(length(filt(src("cloth4"), "lowpass", 3500), 0.1), -4)
    return lay((toe, 0.0), (flick, 0.02))


def jump_air():
    """Double jump: the shirt billows and a small puff of air, no foot."""
    billow = length(src("cloth2"), 0.18)
    puff = db(filt(pitch(length(src("katana_4"), 0.12), -9), "lowpass", 1800), -6)
    return lay((billow, 0.0), (puff, 0.0))


def land_light():
    """Light landing: two soft soles in the dirt and the cloth settling."""
    a = filt(length(src("step2"), 0.1), "lowpass", 5500)
    b = db(filt(length(src("step8"), 0.1), "lowpass", 5500), -3)
    settle = db(length(src("cloth4"), 0.1), -12)
    return lay((a, 0.0), (b, 0.025), (settle, 0.03))


def land():
    """Heavy landing: the body hits the earth, both feet stamp, the cloth settles."""
    body = soft(filt(length(src("punch_heavy"), 0.3), "lowpass", 220) * 1.4)
    a = db(filt(length(src("step0"), 0.12), "lowpass", 6000), -2)
    b = db(filt(length(src("step5"), 0.12), "lowpass", 6000), -4)
    settle = db(length(src("cloth3"), 0.2), -10)
    return lay((body, 0.0), (a, 0.0), (b, 0.02), (settle, 0.04))


SOUNDS = {"dash": dash, "dash_air": dash_air, "roll": roll, "jump": jump, "jump_air": jump_air,
          "land": land, "land_light": land_light}
for _fam in ["stick", "blade", "spear", "staff", "sickles", "hammer"]:
    for _c in range(3):
        SOUNDS["swing_%s_%d" % (_fam, _c + 1)] = (lambda f=_fam, c=_c: swing(f, c))


def build():
    for name, fn in SOUNDS.items():
        sig = _fade(fn(), 0.001, 0.02)
        _write(os.path.join(OUT, name + ".wav"), sig, peak_db=-1.0)
        print("%-18s %.2f s" % (name, len(sig) / SR))


if __name__ == "__main__":
    fetch() if "--fetch" in sys.argv else build()
