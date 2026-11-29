#!/usr/bin/env python3
"""Summarise bot run logs (run-log.jsonl, schema 1) into tables.

Observations only, no verdicts (CLAUDE.md: helpers emit observations).
Usage: run_log_report.py LOG [LOG ...] > report.md
Death tags follow qa-lead QA-04: offscreen, dark (killer not lit),
no_windup (wind-up shorter than 250 ms or none).
"""
import json
import statistics
import sys
from collections import defaultdict

WINDUP_MIN_MS = 250


def load(paths):
    for p in paths:
        with open(p, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line:
                    ev = json.loads(line)
                    ev["_src"] = p
                    yield ev


def med(xs):
    return statistics.median(xs) if xs else None


def p90(xs):
    if not xs:
        return None
    s = sorted(xs)
    return s[min(len(s) - 1, int(round(0.9 * (len(s) - 1))))]


def fmt(x, d=1):
    return "—" if x is None else f"{x:.{d}f}"


def death_tags(ev):
    tags = []
    if ev.get("killer_on_screen") is False:
        tags.append("offscreen")
    if ev.get("killer_lit") is False:
        tags.append("dark")
    w = ev.get("windup_ms")
    if w is None or w < WINDUP_MIN_MS:
        tags.append("no_windup")
    return tags


def main(paths):
    evs = list(load(paths))
    runs = [e for e in evs if e["ev"] == "run_end"]
    deaths = [e for e in evs if e["ev"] == "death"]
    rooms = [e for e in evs if e["ev"] == "room_end"]
    bosses = [e for e in evs if e["ev"] == "boss_end"]
    lairs = [e for e in evs if e["ev"] == "lair_enter"]
    anomalies = [e for e in evs if e["ev"] == "anomaly"]
    out = []
    out.append(f"# Run log report\n\nLogs: {len(paths)}. Runs ended: {len(runs)}. "
               f"Deaths: {len(deaths)}. Anomalies: {len(anomalies)}.\n")

    kinds = defaultdict(int)
    for a in anomalies:
        kinds[a.get("kind", "?")] += 1
    if kinds:
        out.append("## Anomalies\n\n| kind | count |\n|---|---|")
        out += [f"| {k} | {v} |" for k, v in sorted(kinds.items())]
        out.append("")

    out.append("## Deaths\n\n| loc | room | killer | hit | dmg | windup ms | tags | assist |\n|---|---|---|---|---|---|---|---|")
    tagc = defaultdict(int)
    natural = 0
    for d in deaths:
        t = death_tags(d)
        for x in t:
            tagc[x] += 1
        if not d.get("assist") and not d.get("god"):
            natural += 1
        out.append(f"| {d.get('loc')} | {d.get('room_k')} | {d.get('killer_id')} | {d.get('hit_kind')} | "
                   f"{fmt(d.get('damage'))} | {d.get('windup_ms')} | {' '.join(t) or '—'} | {d.get('assist')} |")
    out.append(f"\nNatural deaths (no assist, no god): {natural}. Tags: "
               + (", ".join(f"{k} {v}" for k, v in sorted(tagc.items())) or "none") + "\n")

    out.append("## Rooms by location\n\n| loc | stage | n | ttk med s | hp lost med | fps avg med | frame p95 med ms |\n|---|---|---|---|---|---|---|")
    grp = defaultdict(list)
    for r in rooms:
        grp[(r.get("loc"), r.get("stage"))].append(r)
    for (loc, st), rs in sorted(grp.items(), key=lambda kv: (kv[0][0] or 0, str(kv[0][1]))):
        out.append(f"| {loc} | {st} | {len(rs)} | {fmt(med([r['ttk_ms'] / 1000 for r in rs]))} | "
                   f"{fmt(med([r['hp_in'] - r['hp_out'] for r in rs]))} | "
                   f"{fmt(med([r['fps_avg'] for r in rs if r.get('fps_avg') is not None]))} | "
                   f"{fmt(med([r['frame_p95_ms'] for r in rs if r.get('frame_p95_ms') is not None]))} |")
    out.append("")

    out.append("## Lair entry hp\n\n| loc | n | hp med | hp min |\n|---|---|---|---|")
    lg = defaultdict(list)
    for l in lairs:
        lg[l.get("loc")].append(100.0 * l["hp_in"] / max(l.get("max_hp", 100.0), 1.0))
    for loc, xs in sorted(lg.items()):
        out.append(f"| {loc} | {len(xs)} | {fmt(med(xs))}% | {fmt(min(xs))}% |")
    out.append("")

    out.append("## Bosses\n\n| boss | n | fight med s | fight p90 s | in-reach share med |\n|---|---|---|---|---|")
    bg = defaultdict(list)
    for b in bosses:
        bg[b.get("boss")].append(b)
    for name, bs in sorted(bg.items()):
        out.append(f"| {name} | {len(bs)} | {fmt(med([b['fight_ms'] / 1000 for b in bs if 'fight_ms' in b]))} | "
                   f"{fmt(p90([b['fight_ms'] / 1000 for b in bs if 'fight_ms' in b]))} | "
                   f"{fmt(med([b['boss_uptime'] for b in bs if b.get('boss_uptime') is not None]), 2)} |")
    out.append("")

    out.append("## Runs\n\n| log | run | outcome | loc | rooms | min | assist |\n|---|---|---|---|---|---|---|")
    for r in runs:
        out.append(f"| {r['_src'].split('/')[-2]} | {r.get('run_idx')} | {r.get('outcome')} | {r.get('loc')} | "
                   f"{r.get('rooms')} | {fmt(r.get('run_ms', 0) / 60000)} | {r.get('assist')} |")
    print("\n".join(out))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
