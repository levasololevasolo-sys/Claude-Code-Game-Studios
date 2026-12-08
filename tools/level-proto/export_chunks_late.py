#!/usr/bin/env python3
"""Writes assets/data/chunks_bridge.json and chunks_koschei.json (GD-06): the
chunk libraries of Калинов мост (tier 4) and Кощеево царство (tier 5) for the
legacy `rooms` level mode (RoomGen), so those tiers no longer play the
Forest's chunks.

Sockets and climb layouts follow the forest's proven chunks (AC 1
reachability); each library has its own geometry and the late-location letters
read by RoomGen.hazards_of() / LateHazards.spawn_chunks():
  bridge:  R [x, row, w] crumbling span, f [x, w] floor fire, j [x, row] vent
  koschei: Y [x, row] svetets, Q [x, row, h] light grate, T [x, row] Истукан,
           M [x, row] chain pendulum hang point
Rows count up from the ground, as in plats. Run from the repo root:
  python3 tools/level-proto/export_chunks_late.py
"""
import json
import os

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))


def lr(lm=0, rm=0, extra=None):
    s = [{"side": "L", "module": lm, "offset": 8, "size": 4}, {"side": "R", "module": rm, "offset": 8, "size": 4}]
    if extra:
        s.append(extra)
    return s


RS = [{"side": "R", "module": 0, "offset": 8, "size": 4}]
LS = [{"side": "L", "module": 0, "offset": 8, "size": 4}]
TOP = {"side": "T", "module": 0, "offset": 6, "size": 4}
BOT = {"side": "B", "module": 0, "offset": 9, "size": 4}
S1 = [[2, 0, False], [3, 0, True], [5, 0, False], [7, 0, True], [8, 0, False], [10, 0, False], [12, 0, True], [14, 0, False]]
S1B = [[1, 0, False], [3, 0, True], [4, 0, False], [6, 0, True], [9, 0, False], [10, 0, False], [12, 0, True], [14, 0, False]]
S1C = [[1, 0, False], [3, 0, True], [5, 0, False], [7, 0, True], [8, 0, False], [10, 0, False], [12, 0, True], [14, 0, False]]
S2 = S1 + [[18, 1, False], [19, 1, True], [21, 1, False], [23, 1, True], [24, 1, False], [26, 1, False], [28, 1, True], [30, 1, False]]
SECRET = {"traps": [["spikes", 3, 0, 3], ["log", 8, 0, 2]], "solids": [[0, -1, 14, 1], [0, 5, 14, 1], [13, 0, 1, 5]], "C": [[11, 0, 1.0]]}


def chunk(cid, kind, w, h, sockets, weight=1.0, tier_min=1, **kw):
    d = {"id": cid, "kind": kind, "w": w, "h": h, "weight": weight, "tier_min": tier_min, "sockets": sockets}
    d.update(kw)
    return d


BRIDGE = [
    chunk("bridge_entry_01", "entry", 1, 1, RS, P=4, plats=[[8, 3, 6]]),
    chunk("bridge_entry_02", "entry", 2, 1, RS, weight=0.7, P=3, plats=[[6, 3, 8], [16, 4, 8], [26, 3, 4]]),
    chunk("bridge_pass_01", "pass", 1, 1, lr(), plats=[[1, 3, 5], [10, 3, 5]], R=[[6, 3, 4]], f=[[6, 4]], C=[[12, 3, 0.5]]),
    chunk("bridge_pass_02", "pass", 2, 1, lr(), plats=[[1, 3, 4], [12, 4, 8], [26, 3, 5]], R=[[5, 4, 6], [20, 4, 6]], f=[[6, 4], [21, 4]], j=[[16, 0]], C=[[15, 4, 0.4]]),
    chunk("bridge_pass_03", "pass", 1, 2, lr(1, 0), solids=[[0, 0, 6, 9]], plats=[[7, 6, 3], [10, 3, 4], [12, 9, 3]], f=[[7, 3]], C=[[2, 9, 0.5]]),
    chunk("bridge_pass_04", "pass", 1, 1, lr(), weight=0.9, plats=[[1, 3, 4], [7, 5, 3], [12, 3, 3]], j=[[5, 0], [10, 0]], C=[[8, 5, 0.5]]),
    chunk("bridge_pass_05", "pass", 2, 2, lr(), weight=0.8, plats=[[2, 3, 4], [6, 6, 4], [10, 9, 4], [24, 3, 5], [2, 12, 4], [6, 15, 4]], R=[[14, 4, 8]], f=[[15, 4]],
          B=[[14, 9, "R"]], C=[[7, 15, 0.5]]),
    chunk("bridge_arena_01", "arena", 1, 1, lr(), plats=[[2, 3, 4], [10, 3, 4]], R=[[6, 6, 4]], j=[[8, 0]], S=S1),
    chunk("bridge_arena_02", "arena", 2, 1, lr(), weight=1.2, plats=[[3, 3, 5], [24, 3, 5]], R=[[12, 5, 8]], j=[[10, 0], [22, 0]], K=16, S=S2),
    chunk("bridge_arena_03", "arena", 1, 2, lr(), plats=[[1, 3, 4], [11, 3, 4], [1, 9, 4], [11, 9, 4], [6, 12, 4]], R=[[5, 6, 6]], S=S1B),
    chunk("bridge_arena_04", "arena", 1, 1, lr(), weight=0.8, tier_min=2, plats=[[2, 4, 5], [9, 4, 5]], R=[[6, 7, 4]], j=[[13, 0]], S=S1C),
    chunk("bridge_arena_05", "arena", 2, 2, lr(), plats=[[2, 3, 4], [7, 6, 4], [2, 9, 4], [22, 6, 4], [27, 3, 4], [25, 9, 4], [13, 10, 6]], R=[[14, 4, 6]], j=[[12, 0], [20, 0]], K=16, S=S2),
    chunk("bridge_shaft_01", "shaft", 1, 2, lr(0, 0, TOP), solids=[[6, 0, 4, 8]], plats=[[1, 3, 3], [2, 6, 3], [11, 5, 3], [12, 2, 3], [5, 11, 6]], j=[[13, 0]]),
    chunk("bridge_shaft_02", "shaft", 1, 2, lr(0, 1), solids=[[10, 0, 6, 9]], plats=[[1, 3, 4], [5, 6, 4], [1, 9, 3], [6, 12, 3]], f=[[5, 4]], C=[[13, 9, 0.5]]),
    chunk("bridge_shaft_03", "shaft", 1, 2, lr(1, 0, BOT), weight=0.8, solids=[[0, 0, 5, 9]], plats=[[6, 7, 3], [6, 3, 3], [11, 11, 3]], R=[[10, 5, 3]], j=[[9, 0]]),
    chunk("bridge_exit_01", "exit", 1, 1, LS, D=[3, 8, 13], W=1, plats=[[5, 5, 6]]),
    chunk("bridge_exit_02", "exit", 2, 1, LS, weight=0.6, D=[18, 23, 28], W=14, plats=[[2, 3, 5], [9, 5, 4]]),
    chunk("bridge_secret_01", "secret", 1, 1, LS, **SECRET),
]

KOSCHEI = [
    chunk("koschei_entry_01", "entry", 1, 1, RS, P=4, plats=[[5, 3, 6]], solids=[[1, 0, 1, 3], [14, 0, 1, 3]], Y=[[3, 0]]),
    chunk("koschei_entry_02", "entry", 2, 2, RS, weight=0.7, P=3, solids=[[15, 0, 2, 10]], plats=[[7, 3, 4], [11, 6, 4], [12, 9, 3], [18, 7, 4], [22, 4, 5]], Y=[[4, 0]]),
    chunk("koschei_pass_01", "pass", 1, 1, lr(), plats=[[2, 3, 4], [10, 3, 4]], solids=[[7, 0, 2, 2]], M=[[8, 9]], C=[[3, 3, 0.5]]),
    chunk("koschei_pass_02", "pass", 2, 1, lr(), plats=[[1, 3, 3], [14, 3, 4], [20, 3, 4], [26, 3, 4]], Y=[[2, 3]],
          solids=[[4, 5, 7, 1], [4, 9, 7, 1], [10, 6, 1, 3], [16, 0, 1, 2], [23, 0, 1, 2]], Q=[[6, 6, 3]], C=[[8, 6, 0.9]], M=[[19, 9]]),
    chunk("koschei_pass_03", "pass", 1, 2, lr(1, 0), solids=[[0, 0, 6, 9]], plats=[[7, 6, 3], [10, 3, 4], [12, 9, 3]], Y=[[2, 9]], M=[[10, 18]], C=[[13, 9, 0.5]]),
    chunk("koschei_pass_04", "pass", 1, 2, lr(), weight=0.9, solids=[[3, 0, 2, 7], [11, 0, 2, 7]], plats=[[0, 3, 3], [5, 5, 6], [13, 3, 3], [6, 9, 4]], Y=[[7, 5]], C=[[7, 9, 0.5]]),
    chunk("koschei_pass_05", "pass", 2, 2, lr(), weight=0.8, plats=[[2, 3, 4], [6, 6, 4], [10, 9, 4], [22, 3, 5], [2, 12, 4], [6, 15, 4]],
          solids=[[18, 0, 1, 2], [27, 0, 1, 2]], B=[[14, 9, "R"]], M=[[20, 8]], C=[[7, 15, 0.5]]),
    chunk("koschei_arena_01", "arena", 1, 1, lr(), plats=[[2, 3, 4], [10, 3, 4], [6, 6, 4]], solids=[[0, 0, 1, 2], [15, 0, 1, 2]], Y=[[11, 3]], T=[[12, 0]], S=S1),
    chunk("koschei_arena_02", "arena", 2, 1, lr(), weight=1.2, plats=[[3, 3, 5], [12, 5, 8], [24, 3, 5]], solids=[[9, 0, 1, 3], [22, 0, 1, 3]], Y=[[15, 5]], K=16, S=S2),
    chunk("koschei_arena_03", "arena", 1, 2, lr(), plats=[[1, 3, 4], [11, 3, 4], [5, 6, 6], [1, 9, 4], [11, 9, 4], [6, 12, 4]], Y=[[7, 6]], M=[[8, 18]], S=S1B),
    chunk("koschei_arena_04", "arena", 1, 1, lr(), weight=0.8, tier_min=2, plats=[[2, 4, 5], [9, 4, 5]], solids=[[7, 0, 2, 2]], Y=[[4, 4]], T=[[3, 0]], S=S1C),
    chunk("koschei_arena_05", "arena", 2, 2, lr(), plats=[[2, 3, 4], [7, 6, 4], [2, 9, 4], [14, 4, 5], [22, 6, 4], [27, 3, 4], [25, 9, 4], [13, 10, 6]], solids=[[9, 0, 1, 2], [22, 0, 1, 2]], Y=[[16, 4]], K=16, S=S2),
    chunk("koschei_shaft_01", "shaft", 1, 2, lr(0, 0, TOP), solids=[[6, 0, 4, 8]], plats=[[1, 3, 3], [2, 6, 3], [11, 5, 3], [12, 2, 3], [5, 11, 6]], Y=[[7, 8]]),
    chunk("koschei_shaft_02", "shaft", 1, 2, lr(0, 1), solids=[[10, 0, 6, 9]], plats=[[1, 3, 4], [5, 6, 4], [1, 9, 3], [6, 12, 3]], Y=[[2, 9]], C=[[13, 9, 0.5]]),
    chunk("koschei_shaft_03", "shaft", 1, 2, lr(1, 0, BOT), weight=0.8, solids=[[0, 0, 5, 9]], plats=[[6, 7, 3], [10, 5, 3], [6, 3, 3], [11, 11, 3]], Y=[[7, 3]], M=[[12, 18]]),
    chunk("koschei_exit_01", "exit", 1, 1, LS, D=[3, 8, 13], W=1, plats=[[5, 5, 6]]),
    chunk("koschei_exit_02", "exit", 2, 1, LS, weight=0.6, D=[18, 23, 28], W=14, plats=[[2, 3, 5], [9, 5, 4]]),
    chunk("koschei_secret_01", "secret", 1, 1, LS, **SECRET),
]

NOTES = {
    "bridge": "Chunk library of location 4 (Калинов мост) for the legacy `rooms` level mode (GD-06), GDD room-generation-and-doors §3.3-3.4, §3.10; same format as chunks_swamp.json. Written by tools/level-proto/export_chunks_late.py. Sockets and climb layouts follow the forest's proven chunks (AC 1 reachability); the bridge's own geometry is long planks and crumbling spans over the fire of Смородина. Late-location letters (LD-1 legend; RoomGen.hazards_of, LateHazards.spawn_chunks): R [x, row, w] crumbling span (holds like a plank, cracks bridge_crack s after a touch, falls, returns), f [x, w] fire of Смородина on the floor (fire_dmg_frac of max hp, back to the last safe floor), j [x, row] fire vent. Entry, exit and secret chunks carry no hazards; every fire strip is at most 4 cells wide with a plank or span over it.",
    "koschei": "Chunk library of location 5 (Кощеево царство) for the legacy `rooms` level mode (GD-06), GDD room-generation-and-doors §3.3-3.4, §3.10; same format as chunks_swamp.json. Written by tools/level-proto/export_chunks_late.py. Sockets and climb layouts follow the forest's proven chunks (AC 1 reachability); the koschei's own geometry is symmetric bone towers and plinths and a crypt pocket behind a light grate. Late-location letters (LD-2 legend; RoomGen.hazards_of, LateHazards.spawn_chunks): Y [x, row] svetets (a hit or a Flare lights it), Q [x, row, h] light grate (solid in the dark, open in a lit svetets' light; only on side pockets, never on the main way), T [x, row] Истукан spot (frozen in the light), M [x, row] chain pendulum hang point.",
}

FALLBACK = ["entry_01", "arena_01", "shaft_01", "arena_02", "exit_01"]


def write(name, chunks):
    lines = ["{", '  "_note": %s,' % json.dumps(NOTES[name], ensure_ascii=False), '  "loc": "%s",' % name,
             '  "fallback": %s,' % json.dumps(["%s_%s" % (name, f) for f in FALLBACK]), '  "chunks": [']
    lines.append(",\n".join("    " + json.dumps(c, ensure_ascii=False) for c in chunks))
    lines += ["  ]", "}", ""]
    path = os.path.join(ROOT, "assets", "data", "chunks_%s.json" % name)
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("%s: %d chunks" % (path, len(chunks)))


if __name__ == "__main__":
    write("bridge", BRIDGE)
    write("koschei", KOSCHEI)
