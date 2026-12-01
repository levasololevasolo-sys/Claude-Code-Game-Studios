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
HERE = os.path.dirname(os.path.abspath(__file__))
# Кикимора's full Былина hp (the target anchor); the logged boss_hp is the novice-eased one
KIK_FULL = float(json.load(open(os.path.join(HERE, "..", "..", "assets", "data", "bosses.json")))["kikimora"]["hp"])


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
    khp = []
    for r in god:
        for e in r["evs"]:
            if e.get("ev") == "boss_end" and e.get("run_idx") == 1:
                b = e["boss"]
                s = e["fight_ms"] / 1000.0
                per[b][r["seed"]] = s
                if b == "kikimora":
                    khp.append(e.get("boss_hp", 0))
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
        kik_hp = st.median(e_hp for e_hp in khp) if khp else KIK_FULL
        k890 = meds["kikimora"] * KIK_FULL / kik_hp
        print("targets from Кикимора at full %.0f hp (%.1f s; fought at %.0f): threshold each within ±10 %%" % (KIK_FULL, k890, kik_hp))
        prev = None
        for b in ORDER:
            if b not in meds:
                continue
            tgt = k890 * RAMP[b] / 70.0
            if b == "kikimora":
                print("  %-9s %5.1f at %.0f hp (novice); full-hp equivalent %.1f" % (b, meds[b], kik_hp, k890))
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
    l5_lt_l2 = sum(1 for s in {r["seed"] for r in god} if per["koschei"].get(s) and per["likho"].get(s) and per["koschei"][s] < per["likho"][s])
    print("seeds with Кощей shorter than Лихо: %d (threshold 0)" % l5_lt_l2)
    if per["koschei"]:
        print("Кощей min %.1f s, median %.1f (threshold min ≥ 40, median 55-65)" % (min(per["koschei"].values()), st.median(per["koschei"].values())))
    # L.2 / G.4: per weapon on the late bosses, STRIKE share in Кощей fights
    for b in ("gorynych", "koschei"):
        if b not in meds:
            continue
        byw = defaultdict(list)
        for r in god:
            for e in r["evs"]:
                if e.get("ev") == "boss_end" and e.get("run_idx") == 1 and e["boss"] == b:
                    byw[e.get("weapon", {}).get("id", "?")].append(e["fight_ms"] / 1000.0)
        worst = min(((min(v) / meds[b], w) for w, v in byw.items() if len(v) >= 2), default=None)
        print("%s by weapon (n≥2): %s; lowest min/median %s (threshold ≥ 0.65)" % (b, {w: [round(x) for x in v] for w, v in byw.items()}, "%.2f (%s)" % worst if worst else "-"))
    ks = []
    for r in god:
        for e in r["evs"]:
            if e.get("ev") == "boss_end" and e.get("run_idx") == 1 and e["boss"] == "koschei":
                ds = e.get("dmg_src", {})
                ks.append(sum(v for k, v in ds.items() if k.startswith("STRIKE")) / (sum(ds.values()) or 1.0))
    if ks:
        print("STRIKE share vs Кощей: %s (threshold each 0.30-0.55)" % [round(x, 2) for x in sorted(ks)])
    pr = [e.get("phase_reached") for r in god for e in r["evs"] if e.get("ev") == "boss_end" and e.get("run_idx") == 1]
    print("phase_reached values:", dict(Counter(pr)))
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
            top = Counter(e.get("killer_id") for e in deaths).most_common(1)[0]
            print("largest killer share: %s %.0f%% (threshold ≤ 30 %%)" % (top[0], 100 * top[1] / len(deaths)))
            nowind = [e for e in deaths if (e.get("windup_ms") is not None and e.get("windup_ms") < 0) and e.get("killer_id") not in ("trap",)]
            print("deaths with windup_ms < 0 (enemies): %d (%.0f%%; threshold ≤ 10 %%)" % (len(nowind), 100 * len(nowind) / len(deaths)))
            big = [e for e in deaths if e.get("damage", 0) >= 40]
            print("deaths to one hit ≥ 40 hp: %d (threshold 0)" % len(big))
            byloc = Counter(e.get("loc") for e in deaths)
            print("deaths by location:", dict(sorted(byloc.items())), "L1:L2 %.2f (threshold ≤ 2.0); share at L4-L5 %.0f%% (threshold ≥ 20 %%)" % (byloc[1] / max(byloc[2], 1), 100 * (byloc[4] + byloc[5]) / len(deaths)))
            print("deaths: %d (threshold ≥ 40)" % len(deaths))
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
        print("honest fights: Горыныч %d (threshold ≥ 6), Кощей %d (threshold ≥ 4)" % (len(late.get("gorynych", [])), len(late.get("koschei", []))))
        kw = len(late.get("koschei", []))
        kd = sum(1 for r in hon for e in r["evs"] if e.get("ev") == "death" and e.get("killer_id") == "koschei")
        if kw + kd:
            print("honest Кощей win rate %.0f%% (threshold 30-70 %%)" % (100 * kw / (kw + kd)))
        hin = defaultdict(list)
        for r in hon:
            for e in r["evs"]:
                if e.get("ev") == "lair_enter":
                    hin[e.get("loc")].append(100.0 * e.get("hp_in", 0) / max(e.get("max_hp", 100), 1))
        print("honest hp at lair entry (%% of max) by location:", {k: (len(v), round(st.median(v))) for k, v in sorted(hin.items())}, "(threshold ≥ 55 at L2-L3, ≥ 45 at L4-L5)")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    main(sys.argv[1:])
