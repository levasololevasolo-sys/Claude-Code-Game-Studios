"""Loudness report of every game sound (status/tz/audio-director.md A-08).

For each assets/audio/**/*.ogg and *.wav: integrated loudness (LUFS, EBU R128),
loudness range (LU), true peak (dBTP) and LRA via ffmpeg `ebur128=peak=true`,
the sample peak (dBFS) and the short-term (3 s) max loudness via pyloudnorm,
length (s). Each file gets the category and the A-08 target of that category,
and `delta` = measured - target on the category's metric. The script reports
numbers only; it does not judge (CLAUDE.md: helpers emit observations).

Categories (A-08 §2): music_loc (location / title / base / haven themes) -18 LUFS, music_boss
(boss themes) -16 LUFS, music_stem (_cave / _fight / _p2 layers, heard on top
of their theme) -18 LUFS, stinger (stg_*)
-16 short-term max, ambient (sfx/amb_*) -28 LUFS, sfx_ui (ui_* files) and sfx
(the rest) by sample peak: -12..-9 and -6..-3 dBFS (target = the middle).

With --music-db it also prints, for audio.json music.tracks, the `db` that puts
every theme at the same effective loudness on the bus (file LUFS + db): the
location themes on the level of the anchor theme (--anchor, default swamp),
the boss themes +2 LU over it, the haven --haven-offset LU under it.

Run:
    python3 tools/asset-pipeline/audio/loudness_report.py [--csv out.csv] [--md out.md] [--music-db]
"""
import argparse
import csv
import datetime
import glob
import json
import os
import re
import subprocess

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SR = 44100
TARGETS = {
    "music_loc": ("lufs", -18.0, 1.0),
    "music_boss": ("lufs", -16.0, 1.0),
    "music_stem": ("lufs", -18.0, 1.0),
    "stinger": ("st_max", -16.0, 2.0),
    "ambient": ("lufs", -28.0, 2.0),
    "sfx": ("peak", -4.5, 1.5),
    "sfx_ui": ("peak", -10.5, 1.5),
}
TP_MAX = -1.0


def category(rel):
    name = os.path.basename(rel)
    if "/music/" in rel:
        if name.startswith("stg_"):
            return "stinger"
        if re.search(r"_(cave|fight|p2)\.(ogg|wav)$", name):
            return "music_stem"
        if name.startswith("mus_boss_"):
            return "music_boss"
        return "music_loc"
    if name.startswith("amb_"):
        return "ambient"
    if name.startswith("ui_"):
        return "sfx_ui"
    return "sfx"


def ebur128(path):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True)
    tail = r.stderr[r.stderr.rfind("Summary:"):]

    def grab(label):
        m = re.search(label + r":\s+(-?[\d.]+|-inf)", tail)
        return float(m.group(1)) if m and m.group(1) != "-inf" else -70.0
    return grab("I"), grab("LRA"), grab("Peak")


def decode(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype="<f4").reshape(-1, 2)


def short_term_max(x):
    import pyloudnorm as pyln
    m = pyln.Meter(SR)
    w = 3 * SR
    if len(x) < w:
        x = np.concatenate([x, np.zeros((w - len(x) + 1, 2), dtype=x.dtype)])
    best = -70.0
    for i in range(0, len(x) - w + 1, SR // 2):
        v = m.integrated_loudness(x[i:i + w])
        if np.isfinite(v):
            best = max(best, v)
    return best


def measure(path):
    i, lra, tp = ebur128(path)
    x = decode(path)
    pk = float(20 * np.log10(max(np.abs(x).max(), 1e-9))) if len(x) else -120.0
    return {"lufs": i, "lra": lra, "true_peak": tp, "peak": pk, "st_max": short_term_max(x), "len": len(x) / SR}


def music_db(rows, tracks, anchor, haven_offset):
    """Suggested tracks.<key>.db: same effective loudness (LUFS + db) per category."""
    lufs = {os.path.splitext(os.path.basename(r["file"]))[0]: r["lufs"] for r in rows}
    a = tracks.get(anchor, {})
    if a.get("file") not in lufs:
        return {}
    eff = lufs[a["file"]] + float(a.get("db", -10.0))
    out = {}
    for k, row in tracks.items():
        f = row.get("file")
        if f not in lufs:
            continue
        off = 2.0 if k.startswith("boss_") else (-haven_offset if k == "haven" else 0.0)
        out[k] = {"file_lufs": lufs[f], "db_now": float(row.get("db", -10.0)), "db": round(eff + off - lufs[f], 1)}
    return out


def main():
    today = datetime.date.today().isoformat()
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv", default=os.path.join(ROOT, "production", "qa", "evidence", f"loudness-{today}.csv"))
    ap.add_argument("--md", default="")
    ap.add_argument("--music-db", action="store_true")
    ap.add_argument("--anchor", default="swamp")
    ap.add_argument("--haven-offset", type=float, default=2.0)
    a = ap.parse_args()
    files = sorted(glob.glob(os.path.join(ROOT, "assets", "audio", "**", "*.ogg"), recursive=True)
                   + glob.glob(os.path.join(ROOT, "assets", "audio", "**", "*.wav"), recursive=True))
    rows = []
    for p in files:
        rel = os.path.relpath(p, ROOT)
        cat = category("/" + rel)
        m = measure(p)
        metric, target, tol = TARGETS[cat]
        rows.append({"file": rel, "category": cat, **{k: round(v, 2) for k, v in m.items()},
                     "metric": metric, "target": target, "tol": tol, "delta": round(m[metric] - target, 2)})
    os.makedirs(os.path.dirname(a.csv), exist_ok=True)
    with open(a.csv, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    print(f"{len(rows)} files -> {a.csv}")
    sugg = {}
    if a.music_db:
        with open(os.path.join(ROOT, "assets", "data", "audio.json"), encoding="utf-8") as f:
            tracks = json.load(f)["music"]["tracks"]
        sugg = music_db(rows, tracks, a.anchor, a.haven_offset)
        for k, v in sugg.items():
            print(f"music db {k}: file {v['file_lufs']:.1f} LUFS, db now {v['db_now']:.1f}, db {v['db']:.1f}")
    if a.md:
        with open(a.md, "w", encoding="utf-8") as f:
            f.write(f"| file | category | LUFS I | LRA | true peak dBTP | sample peak dBFS | short-term max | len s | metric | target | delta |\n")
            f.write("|---|---|---|---|---|---|---|---|---|---|---|\n")
            for r in rows:
                f.write(f"| {r['file']} | {r['category']} | {r['lufs']} | {r['lra']} | {r['true_peak']} | {r['peak']} | {r['st_max']} | {r['len']} | {r['metric']} | {r['target']}±{r['tol']} | {r['delta']} |\n")
            if sugg:
                f.write("\n| track | file LUFS | db before | db (equal effective loudness) |\n|---|---|---|---|\n")
                for k, v in sugg.items():
                    f.write(f"| {k} | {v['file_lufs']:.1f} | {v['db_now']:.1f} | {v['db']:.1f} |\n")


if __name__ == "__main__":
    main()
