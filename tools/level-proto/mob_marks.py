#!/usr/bin/env python3
"""LR-14 (level review 2026-11-30): lone mobs in the cave rooms drawn before the
e / N / A / m marks existed. For every fight template (corr, hall, arena,
bridge, gauntlet, climb) with no lone mark yet:
  * e on the highest plank or ledge the hero can stand on, at least 3 rows over
    the room's lowest floor (a mob «на возвышении»);
  * in a hall, arena or bridge also N (archer nest) on another high ledge at
    least 4 rows up and 12 cells from every side door;
  * a corridor with no mark at all gets a mini-scene m on its floor (one in
    two corridors, by the id's hash), so small fights exist (sign-off §1).
Distances follow validate_templates.py: 8 cells from a side door (12 for N),
3 cells from another mark, never in the top 4 rows of a sky room. Marks are
air in the jump model, so the reach table is unchanged. Idempotent: a template
that has a lone mark is left as it is.

apply(path) rewrites one library JSON and returns the number of templates
changed. Usage: python3 tools/level-proto/mob_marks.py <repo_root>
"""
import json
import os
import sys
import zlib

MW, MH = 16, 9
FIGHT = {"corr", "hall", "arena", "bridge", "gauntlet", "climb"}
HIGH_KINDS = {"hall", "arena", "bridge"}
LONE = set("eNAm")
MARKS = set("EFCHPGLKIZOVjUYTMoaweNAmhd")
STAND_ON = set("#S=BRr")


def _doors(grid):
    H, W = len(grid), len(grid[0])
    out = []
    for m in range(H // MH):
        for side, col in (("L", 0), ("R", W - 1)):
            if grid[m * MH + 4][col] == "D":
                out.append(side)
    return out


def _spots(grid, sky, gap, marks, min_up):
    """Free standing cells (x, y) at least min_up rows over the lowest floor."""
    H, W = len(grid), len(grid[0])
    doors = _doors(grid)
    floor = max((y for y in range(1, H - 1) for x in range(1, W - 1)
                 if grid[y][x] == "." and grid[y + 1][x] in STAND_ON), default=H - 2)
    out = []
    for y in range(1, H - 1):
        if sky and y < 4:
            continue
        if floor - y < min_up:
            continue
        for x in range(1, W - 1):
            if grid[y][x] != "." or grid[y + 1][x] not in STAND_ON or grid[y - 1][x] in "#S":
                continue
            if any((x if s == "L" else W - 1 - x) < gap for s in doors):
                continue
            if any(abs(mx - x) <= 3 and abs(my - y) <= 3 for mx, my in marks):
                continue
            # a ledge at least 2 cells wide, so the mob has room to turn
            if not ((x > 1 and grid[y][x - 1] == "." and grid[y + 1][x - 1] in STAND_ON) or
                    (x < W - 2 and grid[y][x + 1] == "." and grid[y + 1][x + 1] in STAND_ON)):
                continue
            out.append((x, y))
    out.sort(key=lambda p: (p[1], abs(p[0] - W // 2)))
    return out, floor


def mark_template(t):
    """Adds the marks to template dict t in place. True when changed."""
    if t.get("kind") not in FIGHT:
        return False
    grid = [list(r) for r in t["grid"]]
    flat = "".join(t["grid"])
    if any(c in flat for c in LONE):
        return False
    sky = bool(t.get("sky"))
    marks = [(x, y) for y, r in enumerate(grid) for x, c in enumerate(r) if c in MARKS]
    changed = False
    spots, floor = _spots(grid, sky, 8, marks, 3)
    if spots:
        x, y = spots[0]
        grid[y][x] = "e"
        marks.append((x, y))
        changed = True
    if t["kind"] in HIGH_KINDS:
        spots, _f = _spots(grid, sky, 12, marks, 4)
        if spots:
            x, y = spots[0]
            grid[y][x] = "N"
            marks.append((x, y))
            changed = True
    if t["kind"] == "corr" and "E" not in flat and not changed and zlib.crc32(t["id"].encode()) % 2 == 0:
        spots, _f = _spots(grid, sky, 8, marks, 0)
        low = [p for p in spots if p[1] == floor]
        if low:
            x, y = low[len(low) // 2]
            grid[y][x] = "m"
            changed = True
    if changed:
        t["grid"] = ["".join(r) for r in grid]
    return changed


def apply(path, log=print):
    raw = json.load(open(path, encoding="utf-8"))
    n = sum(1 for t in raw["templates"] if mark_template(t))
    with open(path, "w", encoding="utf-8") as f:
        json.dump(raw, f, ensure_ascii=False, indent=1)
        f.write("\n")
    log(f"mob marks: {os.path.basename(path)}: {n} templates got lone mobs")
    return n


if __name__ == "__main__":
    repo = sys.argv[1] if len(sys.argv) > 1 else "."
    for loc in ("swamp", "forest", "frost", "bridge", "koschei"):
        apply(os.path.join(repo, f"assets/data/room_templates_{loc}.json"))
