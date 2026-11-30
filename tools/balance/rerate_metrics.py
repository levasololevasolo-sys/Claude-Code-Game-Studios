#!/usr/bin/env python3
"""Balance metrics from QA bot series (design/balance/path-to-9-2026-11-30.md).

Usage: rerate_metrics.py DIR [DIR ...]
Each DIR holds bot runs: DIR/<name>/run-log.jsonl, where <name> is god<seed> or
honest<seed>. Prints the measured value of each path-to-9 item next to its
threshold. It is an observation, not a verdict (CLAUDE.md, helpers in
.claude/scripts and tools emit observations): the rater decides.
"""
import glob
import json
import os
import random
import statistics as st
import sys
from collections import Counter, defaultdict

ORDER = ["kikimora", "likho", "morena", "gorynych", "koschei"]
RAMP = {"kikimora": 70, "likho": 80, "morena": 88, "gorynych": 95, "koschei": 101}
NOVICE = 668.0 / 890.0  # Кикимора's hp on a fresh save (novice easing), for the target


def load(dirs):
    runs = []
    for d in dirs:
        for f in sorted(glob.glob(os.path.join(d, "*", "run-log.jsonl"))):
            name = os.path.basename(os.path.dirname(f))
            mode = "god" if name.startswith("god") else "honest"
            seed = int("".join(c for c in name if c.isdigit()) or 0)
            evs = []
            with open(f) as fh:
                for line in fh:
                    try:
                        evs.append(json.loads(line))
                    except json.JSONDecodeError:
                        pass
            runs.append({"mode": mode, "seed": seed, "evs": evs, "dir": d, "build": next((e.get("build") for e in evs if e.get("ev") == "run_start"), "?")})
    return runs


def boot(vals_a, vals_b, fn, n=20000, rng=random.Random(7)):
    out = []
    for _ in range(n):
        a = [rng.choice(vals_a) for _ in vals_a]
        b = [rng.choice(vals_b) for _ in vals_b] if vals_b is not None else None
        out.append(fn(a, b))
    out.sort()
    return out[int(0.05 * n)], out[int(0.95 * n)]


def main(dirs):
    runs = load(dirs)
    print("builds:", dict(Counter(r["build"] for r in runs)))
    god = [r for r in runs if r["mode"] == "god"]
    hon = [r for r in runs if r["mode"] == "honest"]
    print("god runs %d (seeds %s), honest runs %d" % (len(god), sorted({r["seed"] for r in god}), len(hon)))

    # --- god run 1: boss fight time by seed
    per = defaultdict(dict)
    eff = defaultdict(dict)
    stat_share = []
    ward = []
    for r in god:
        for e in r["evs"]:
            if e.get("ev") == "boss_end" and e.get("run_idx") == 1:
                b = e["boss"]
                s = e["fight_ms"] / 1000.0
                per[b][r["seed"]] = s
                eff[b][r["seed"]] = e.get("boss_hp", 0) / max(s, 0.01)
                ds = e.get("dmg_src", {})
                tot = sum(ds.values()) or 1.0
                stat_share.append(sum(v for k, v in ds.items() if k.startswith("STATUS")) / tot)
                if "ward_ms" in e:
                    ward.append(e["ward_ms"] / max(e["fight_ms"], 1))
    print("\n== God run 1, boss fight seconds (one value per seed)")
    meds = {}
    for b in ORDER:
        v = list(per[b].values())
        if not v:
            continue
        m = st.median(v)
        meds[b] = m
        cv = st.pstdev(v) / m if len(v) > 1 else 0.0
        lo, hi = boot(v, None, lambda a, _: st.median(a)) if len(v) > 2 else (m, m)
        print("%-9s n=%2d median %5.1f  90%% CI %5.1f-%5.1f (±%2.0f%%)  CV %.2f  min/median %.2f" % (b, len(v), m, lo, hi, 100 * (hi - lo) / 2 / m, cv, min(v) / m))
    if "kikimora" in meds:
        k890 = meds["kikimora"] / NOVICE
        print("targets from Кикимора at 890 hp (%.1f s): threshold each within ±10 %%" % k890)
        prev = None
        for b in ORDER:
            if b not in meds:
                continue
            tgt = k890 * RAMP[b] / 70.0
            if b == "kikimora":
                print("  %-9s %5.1f at 668 hp (novice); 890-hp equivalent %.1f" % (b, meds[b], k890))
                prev = meds[b]
                continue
            step = "" if prev is None else "step %+.0f%% (threshold ≥ +8 %%)" % (100 * (meds[b] / prev - 1))
            print("  %-9s %5.1f vs target %5.1f (%+.0f%%) %s" % (b, meds[b], tgt, 100 * (meds[b] / tgt - 1), step))
            prev = meds[b]
    longest = Counter()
    for s in {r["seed"] for r in god}:
        row = {b: per[b].get(s) for b in ORDER if per[b].get(s)}
        if len(row) == 5:
            longest[max(row, key=row.get)] += 1
    print("longest fight per seed:", dict(longest), "(threshold: koschei on ≥ 75 % of seeds)")
    if eff.get("kikimora") and eff.get("koschei"):
        print("effective dmg/s L5/L1: %.2f (threshold 2.0-3.0)" % (st.median(eff["koschei"].values()) / st.median(eff["kikimora"].values())))
    if stat_share:
        print("STATUS share of boss damage: max %.2f (threshold ≤ 0.50)" % max(stat_share))
    if ward:
        print("ward share of fight: median %.3f max %.3f (threshold ≤ 0.08)" % (st.median(ward), max(ward)))
    fa = sum(1 for r in god for e in r["evs"] if e.get("ev") == "boss_end" and e.get("fight_assist"))
    print("god fights with fight_assist:", fa)
    nav = Counter()
    for r in god:
        for e in r["evs"]:
            if e.get("ev") == "assist" and r is not None:
                nav[str(e.get("why", ""))[:40]] += 1
    print("god assist marks:", sum(nav.values()))

    # --- honest
    if hon:
        print("\n== Honest")
        deaths = [e for r in hon for e in r["evs"] if e.get("ev") == "death"]
        aborts = [e for r in hon for e in r["evs"] if e.get("ev") == "run_abort"]
        ends = [e for r in hon for e in r["evs"] if e.get("ev") == "run_end"]
        print("deaths %d, aborts %d, run ends %d" % (len(deaths), len(aborts), len(ends)))
        if deaths:
            untele = [e for e in deaths if e.get("telegraphed") is False]
            boss_untele = [e for e in untele if e.get("killer_id") in ORDER + ["yaga"]]
            print("deaths not telegraphed: %d (%.0f%%; threshold ≤ 10 %%), by a boss: %d (threshold 0)" % (len(untele), 100 * len(untele) / len(deaths), len(boss_untele)))
            off = [e for e in deaths if e.get("killer_on_screen") is False]
            print("deaths off screen: %d (threshold 0)" % len(off))
            nokiller = [e for e in deaths if not e.get("killer_id")]
            print("deaths with no killer_id: %d (threshold 0)" % len(nokiller))
            inw = [e for e in deaths if e.get("in_ward")]
            print("deaths during a boss ward: %d (threshold 0)" % len(inw))
            first = [e for e in deaths if e.get("killer_id") == "kikimora"]
            print("deaths to the first boss: %.0f%% (threshold ≤ 25 %%)" % (100 * len(first) / len(deaths)))
            print("killers:", Counter(e.get("killer_id") for e in deaths).most_common(8))
        if ends:
            mins = [e["run_ms"] / 60000.0 for e in ends]
            l3 = [e for e in ends if e.get("loc", 0) >= 3]
            print("run minutes median %.1f (threshold ≥ 8), reach L3 %.0f%% (threshold ≥ 25 %%)" % (st.median(mins), 100 * len(l3) / len(ends)))
            print("summary_matches_stats:", Counter(str(e.get("summary_matches_stats")) for e in ends))
        late = defaultdict(list)
        hp_in = None
        for r in hon:
            for e in r["evs"]:
                if e.get("ev") == "lair_enter":
                    hp_in = e.get("hp_in")
                if e.get("ev") == "boss_end" and hp_in is not None:
                    late[e["boss"]].append(hp_in - e.get("hp_out", 0))
        for b, v in late.items():
            print("  honest %-9s fights %d, hp lost median %.0f" % (b, len(v), st.median(v)))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    main(sys.argv[1:])
