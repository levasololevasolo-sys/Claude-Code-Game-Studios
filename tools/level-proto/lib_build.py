#!/usr/bin/env python3
"""Shared builder of the late-location template libraries (LD-1 Калинов мост,
LD-2 Кощеево царство): a tiny drawing kit for 16x9-module ASCII rooms, the jump
model of gen_map.py extended with the new legend letters, and the JSON writer.

Not run by itself: tools/level-proto/export_bridge.py and export_koschei.py
import it. Rooms are drawn with code (canvas, door, rect, span...), not copied
from the Swamp: every grid is new geometry checked against the same jump model
(rise <= 3 cells, gap <= 5) and each template's required reach (`need`).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_map as gm  # noqa: E402

MW, MH = gm.MOD_W, gm.MOD_H

# Markers the generator lifts out of the grid (LevelGen.MARKS plus the new ones).
MARKERS = set("EFCHPGLKIZOVjYTMUoaweNAmhd")


# ---------------------------------------------------------------- drawing kit
def canvas(w, h):
    """Blank room w x h modules: air inside a solid frame."""
    W, H = w * MW, h * MH
    g = [["." for _ in range(W)] for _ in range(H)]
    for y in range(H):
        for x in range(W):
            if x in (0, W - 1) or y in (0, H - 1):
                g[y][x] = "#"
    return g


def door(g, side, m):
    """Opens socket side+m (4 D cells at the standard spot, LevelGen.socket_cells)."""
    H, W = len(g), len(g[0])
    if side == "L":
        for y in range(m * MH + 4, m * MH + 8):
            g[y][0] = "D"
    elif side == "R":
        for y in range(m * MH + 4, m * MH + 8):
            g[y][W - 1] = "D"
    elif side == "T":
        for x in range(m * MW + 6, m * MW + 10):
            g[0][x] = "D"
    else:
        for x in range(m * MW + 6, m * MW + 10):
            g[H - 1][x] = "D"


def rect(g, x0, y0, x1, y1, ch="#"):
    """Fills the inclusive cell rectangle, never touching the frame or doors."""
    H, W = len(g), len(g[0])
    for y in range(max(y0, 0), min(y1, H - 1) + 1):
        for x in range(max(x0, 0), min(x1, W - 1) + 1):
            if g[y][x] != "D" and not (x in (0, W - 1) or y in (0, H - 1)):
                g[y][x] = ch


def row(g, y, x0, x1, ch="="):
    rect(g, x0, y, x1, y, ch)


def put(g, x, y, ch):
    g[y][x] = ch


def ceiling(g, depth, x0=None, x1=None):
    """Lowers the ceiling of the room by `depth` rows between x0 and x1."""
    W = len(g[0])
    rect(g, 1 if x0 is None else x0, 1, W - 2 if x1 is None else x1, depth, "#")


def ledge(g, side, m, length=3):
    """Floor under a side socket of an upper module (so the door can be walked)."""
    W = len(g[0])
    y = m * MH + 8
    if side == "L":
        rect(g, 1, y, length, y, "#")
    else:
        rect(g, W - 1 - length, y, W - 2, y, "#")


def rows_of(g):
    return ["".join(r) for r in g]


# ---------------------------------------------------------------- library
class Lib:
    """Templates of one library and the legend letters' place in the jump model."""

    def __init__(self, prefix, oneway="=", hazard="^", gates=""):
        self.prefix = prefix
        self.oneway = set(oneway)
        self.hazard = set(hazard)
        # Light gates (Q): solid in the dark, open while a svetets burns nearby.
        self.gates = set(gates)
        self.T = []

    def add(self, tid, name, kind, g, need=None, weight=1.0, tier_min=1, notes="", mirror=None, extra=None):
        """Adds a drawn room. need: {sock: [socks]} the reach must include."""
        grid = rows_of(g) if isinstance(g[0], list) else list(g)
        t = dict(id=f"{self.prefix}_{tid}", name=name, kind=kind, w=len(grid[0]) // MW, h=len(grid) // MH,
                 grid=grid, weight=weight, tier_min=tier_min, notes=notes, need=need or {},
                 mirror=(kind != "junction") if mirror is None else mirror, extra=extra or {})
        self.T.append(t)
        return t

    def _analyse(self, t, gate_open):
        keep = (set(gm.SOLID), set(gm.ONEWAY), set(gm.HAZARD))
        gm.ONEWAY.clear()
        gm.ONEWAY.update(self.oneway)
        gm.HAZARD.clear()
        gm.HAZARD.update(self.hazard)
        sub = {q: ("." if gate_open else "#") for q in self.gates}
        for m in MARKERS - set("ECHGLPS"):
            sub[m] = "."
        t2 = dict(t)
        t2["grid"] = ["".join(sub.get(c, c) for c in r) for r in t["grid"]]
        try:
            return gm.analyse(t2)
        finally:
            gm.SOLID.clear()
            gm.SOLID.update(keep[0])
            gm.ONEWAY.clear()
            gm.ONEWAY.update(keep[1])
            gm.HAZARD.clear()
            gm.HAZARD.update(keep[2])

    def export(self, path, note, legend, keep_old_kinds=()):
        out = {
            "_note": note, "cell": gm.CELL_PX, "module_w": MW, "module_h": MH,
            "jump": {"rise_cells": gm.RISE_MAX, "gap_cells": gm.GAP_MAX, "water_rise_cells": gm.WATER_RISE,
                     "source": "tuning.json jump_speed 860, gravity 2300, run_speed 360, dash_speed 980 x dash_time 0.17"},
            "legend": legend, "templates": [],
        }
        problems = []
        for t in self.T:
            socks, info, marks, bad = self._analyse(t, True)
            reach = {f"{i['side']}{i['module']}": i["reaches"] for i in info}
            for a, bs in t["need"].items():
                for b in bs:
                    if b not in reach.get(a, []):
                        problems.append(f"{t['id']}: needs {a}->{b}, reach {reach}")
            if bad:
                problems.append(f"{t['id']}: unreachable markers {bad}")
            row_ = {
                "id": t["id"], "name": t["name"], "kind": t["kind"], "w": t["w"], "h": t["h"],
                "weight": t["weight"], "tier_min": t["tier_min"], "mirror": t["mirror"],
                "sockets": [{"side": s, "module": m} for s, m in socks],
                "reach": reach, "notes": t["notes"], "grid": t["grid"],
            }
            if self.gates and any(q in "".join(t["grid"]) for q in self.gates):
                _s, info_d, _m, bad_d = self._analyse(t, False)
                row_["reach_dark"] = {f"{i['side']}{i['module']}": i["reaches"] for i in info_d}
                # Lair door / markers cut off while the grates are shut.
                row_["dark_cut"] = sorted(set(b.split("@")[0] for b in bad_d))
            row_.update(t["extra"])
            out["templates"].append(row_)
            print(t["id"], " ".join(f"{k}->{','.join(v) or '-'}" for k, v in reach.items()),
                  ("BAD " + ",".join(bad)) if bad else "")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(out, f, ensure_ascii=False, indent=1)
            f.write("\n")
        for p in problems:
            print("PROBLEM", p)
        print(len(self.T), "templates ->", path, "ok" if not problems else f"{len(problems)} PROBLEMS")
        return out, problems
