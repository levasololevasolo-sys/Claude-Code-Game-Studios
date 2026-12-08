#!/usr/bin/env python3
"""Room template validator (redesign plan У-13, «draft-template с валидатором в CI»).

Checks every assets/data/room_templates_<loc>.json (or the files given):
  * grid size = w*module_w x h*module_h, every row the same length;
  * only legend characters (plus the generator's markers) in the grid;
  * a solid frame: border cells are '#' or door cells 'D';
  * every socket {side, module} is inside the template and its 4-cell opening
    is 'D' (the cells LevelGen.socket_cells opens);
  * reach keys and targets are sockets of the template;
  * kind is a known kind; ids are unique; tier_min 1..5;
  * sky rooms (LR-2, level review 2026-11-30): "sky": true needs sky_rows >= 4;
    no '#' in row 0 of the middle 80% of the width; the side frame may be open
    only in rows 0..3 above a module-0 side door (a fork keeps it solid); nobody
    stands in rows 0..3 (the level top above the rooms is never walked);
  * enemy marks (LR-13, LR-15): e N A m never in entry, fork, altar, junction,
    lairgate, nook, secret rooms; e N A m >= 8 cells (N >= 12) from a side door
    (an E closer than 8 is a warning: LevelGen moves the pack off the door);
  * a template's optional "mutators" list names mutators of mutators.json;
  * library coverage: every mutator of mutators.json has at least one template
    of its kinds, and the curio kinds have at least curios.max templates
    (a «Диковина» needs 1-2 rooms a level).
Prints one line per problem and exits 1 when any is an error. Warnings
(coverage) do not fail the run unless --strict.

Usage: tools/level/validate_templates.py [--strict] [file ...]
"""
import glob
import json
import os
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
KINDS = {"entry", "corr", "bridge", "arena", "hall", "shaft", "climb", "nook", "secret", "gauntlet",
         "fork", "altar", "junction", "lairgate", "seal", "secret_trail", "yard", "transition"}
MARKS = set("EFCHPGLKIZOVjUYTMoaweNAm")
NO_ENEMY_KINDS = {"entry", "fork", "altar", "junction", "lairgate", "nook", "secret"}
SOLID = set("#S")
STAND_ON = SOLID | set("=Brj")


def socket_cells(side, k, w, h, mw, mh):
    """Cells (x, y) of the 4-cell opening of socket side+k (LevelGen.socket_cells)."""
    if side == "L":
        return [(0, y) for y in range(k * mh + 4, k * mh + 8)]
    if side == "R":
        return [(w * mw - 1, y) for y in range(k * mh + 4, k * mh + 8)]
    if side == "T":
        return [(x, 0) for x in range(k * mw + 6, k * mw + 10)]
    return [(x, h * mh - 1) for x in range(k * mw + 6, k * mw + 10)]


def check_file(path, muts, errors, warns):
    name = os.path.basename(path)
    try:
        raw = json.load(open(path, encoding="utf-8"))
    except (OSError, ValueError) as e:
        errors.append(f"{name}: cannot read: {e}")
        return []
    mw = int(raw.get("module_w", 16))
    mh = int(raw.get("module_h", 9))
    legend = raw.get("legend")
    legal = set(legend.keys()) if isinstance(legend, dict) else set("#.=BCDEFGHLPS^~")
    legal |= MARKS | {"D"}
    seen = set()
    tpls = raw.get("templates", [])
    for t in tpls:
        tid = str(t.get("id", "?"))
        where = f"{name}:{tid}"
        if tid in seen:
            errors.append(f"{where}: duplicate id")
        seen.add(tid)
        kind = t.get("kind")
        if kind not in KINDS:
            errors.append(f"{where}: unknown kind {kind!r}")
        if not 1 <= int(t.get("tier_min", 1)) <= 5:
            errors.append(f"{where}: tier_min out of 1..5")
        w, h = int(t.get("w", 0)), int(t.get("h", 0))
        grid = t.get("grid", [])
        if len(grid) != h * mh:
            errors.append(f"{where}: {len(grid)} rows, want {h * mh}")
            continue
        bad_len = [i for i, r in enumerate(grid) if len(r) != w * mw]
        if bad_len:
            errors.append(f"{where}: rows {bad_len[:5]} are not {w * mw} wide")
            continue
        chars = set("".join(grid))
        if chars - legal:
            errors.append(f"{where}: characters outside the legend: {''.join(sorted(chars - legal))}")
        sky = bool(t.get("sky", False))
        W, H = w * mw, h * mh
        if sky and int(t.get("sky_rows", 0)) < 4:
            errors.append(f"{where}: sky room with sky_rows < 4")
        for y, row in enumerate(grid):
            for x, ch in enumerate(row):
                if (x in (0, W - 1) or y in (0, H - 1)) and ch not in "#D":
                    if sky and y == 0 and 0 < x < W - 1:
                        continue
                    if sky and x in (0, W - 1) and y < 4 and grid[4][x] == "D" and kind != "fork":
                        continue
                    errors.append(f"{where}: open frame cell {x},{y} ({ch!r})")
                    break
        if sky:
            if any(grid[0][x] == "#" for x in range(W // 10, W - W // 10)):
                errors.append(f"{where}: ceiling in row 0 of a sky room")
            for y in range(4):
                bad = [x for x in range(W) if grid[y][x] not in SOLID and grid[y][x] not in STAND_ON
                       and grid[y + 1][x] in STAND_ON]
                if bad:
                    errors.append(f"{where}: the hero can stand in row {y} (x {bad[0]}) of a sky room")
                    break
        sides = [side for m in range(h) for side, col in (("L", 0), ("R", W - 1)) if grid[m * mh + 4][col] == "D"]
        for y, row in enumerate(grid):
            for x, ch in enumerate(row):
                if ch not in "EeNAm":
                    continue
                if ch != "E" and kind in NO_ENEMY_KINDS:
                    errors.append(f"{where}: enemy mark {ch} in a {kind}")
                gap = 12 if ch == "N" else 8
                for side in sides:
                    dx = x if side == "L" else W - 1 - x
                    if dx < gap:
                        (warns if ch == "E" else errors).append(f"{where}: {ch}@{x},{y} {dx} cells from door {side}")
                        break
        socks = []
        for s in t.get("sockets", []):
            side, k = str(s.get("side")), int(s.get("module", -1))
            span = h if side in "LR" else w
            if side not in ("L", "R", "T", "B") or not 0 <= k < span:
                errors.append(f"{where}: socket {side}{k} outside the template")
                continue
            socks.append(f"{side}{k}")
            closed = [c for c in socket_cells(side, k, w, h, mw, mh) if grid[c[1]][c[0]] != "D"]
            if closed:
                errors.append(f"{where}: socket {side}{k} opening not 'D' at {closed[:2]}")
        for a, targets in t.get("reach", {}).items():
            if a not in socks:
                errors.append(f"{where}: reach key {a} is not a socket")
            for b in targets:
                if b not in socks:
                    errors.append(f"{where}: reach {a}->{b}: {b} is not a socket")
        for m in t.get("mutators", []):
            if m not in muts.get("mutators", {}):
                errors.append(f"{where}: unknown mutator {m!r}")
    return tpls


def coverage(name, tpls, muts, warns):
    allowed = {}
    for t in tpls:
        for m, row in muts.get("mutators", {}).items():
            if t.get("kind") in row.get("kinds", []) and ("mutators" not in t or m in t["mutators"]):
                allowed[m] = allowed.get(m, 0) + 1
    for m in muts.get("mutators", {}):
        if allowed.get(m, 0) == 0:
            warns.append(f"{name}: no template takes mutator {m}")
    cur = muts.get("curios", {})
    n = sum(1 for t in tpls if t.get("kind") in cur.get("kinds", []))
    if n < int(cur.get("max", 2)):
        warns.append(f"{name}: only {n} templates can hold a Диковина (want {cur.get('max', 2)})")


def main(argv):
    strict = "--strict" in argv
    files = [a for a in argv if not a.startswith("--")]
    if not files:
        files = sorted(glob.glob(os.path.join(ROOT, "assets", "data", "room_templates_*.json")))
    mpath = os.path.join(ROOT, "assets", "data", "mutators.json")
    muts = json.load(open(mpath, encoding="utf-8")) if os.path.exists(mpath) else {}
    errors, warns = [], []
    total = 0
    for f in files:
        tpls = check_file(f, muts, errors, warns)
        total += len(tpls)
        if not os.path.basename(f).endswith("_draft.json"):
            coverage(os.path.basename(f), tpls, muts, warns)
    for e in errors:
        print("ERROR", e)
    for w in warns:
        print("WARN ", w)
    print(f"validate_templates: {len(files)} files, {total} templates, {len(errors)} errors, {len(warns)} warnings")
    return 1 if errors or (strict and warns) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
