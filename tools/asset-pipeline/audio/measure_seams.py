"""Loop seam check for the music (audio-director TZ, «Общие правила»): splices the
end of each Ogg onto its start and reports, per track, the RMS of the 50 ms
window just before the seam and just after it and their difference in dB
(the TZ criterion is <= 1.5 dB), plus the sample jump at the seam relative to
the track's own 99.9th-percentile sample-to-sample step (a click would stand out
far above 1). Given `file:bpm:beats_per_bar`, it also measures the same 50 ms
before/after difference at every bar line inside the loop: the loop starts on a
downbeat, so in percussive music the seam is compared with the track's own bar
lines (median and max). Observations only, no verdict. Also prints length,
codec, rate, channels and bit rate.

    python3 tools/asset-pipeline/audio/measure_seams.py assets/audio/music/mus_bridge.ogg:66:4 [...]
"""
import subprocess
import sys

import numpy as np

SR = 44100
WIN = int(0.05 * SR)


def decode(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype="<f4").reshape(-1, 2).T


def rms_db(x):
    return 20 * np.log10(max(np.sqrt((x ** 2).mean()), 1e-9))


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                          "stream=codec_name,sample_rate,channels:format=bit_rate", "-of", "default=nw=1", path],
                         check=True, capture_output=True, text=True).stdout
    return dict(line.split("=", 1) for line in out.split())


def main():
    print("| file | length s | codec | Hz | ch | kbit/s | RMS end dB | RMS start dB | seam diff dB | bar lines inside: median / max dB | jump / p99.9 step |")
    print("|---|---|---|---|---|---|---|---|---|---|---|")
    for arg in sys.argv[1:]:
        p, *grid = arg.split(":")
        x = decode(p)
        bars = "-"
        if len(grid) == 2:
            bar_n = 60.0 / float(grid[0]) * float(grid[1]) * SR
            d = []
            k = 1
            while int(round(k * bar_n)) + WIN < x.shape[1]:
                i = int(round(k * bar_n))
                d.append(abs(rms_db(x[:, i - WIN:i]) - rms_db(x[:, i:i + WIN])))
                k += 1
            bars = f"{np.median(d):.2f} / {max(d):.2f}"
        info = probe(p)
        end, start = x[:, -WIN:], x[:, :WIN]
        a, b = rms_db(end), rms_db(start)
        step = np.abs(np.diff(x, axis=1))
        jump = np.abs(x[:, 0] - x[:, -1]).max() / max(np.percentile(step, 99.9), 1e-9)
        kb = int(info.get("bit_rate", "0") or 0) // 1000
        name = p.rsplit("/", 1)[-1]
        print(f"| {name} | {x.shape[1] / SR:.2f} | {info.get('codec_name')} | {info.get('sample_rate')} | {info.get('channels')} "
              f"| {kb} | {a:.2f} | {b:.2f} | {abs(a - b):.2f} | {bars} | {jump:.2f} |")


if __name__ == "__main__":
    main()
