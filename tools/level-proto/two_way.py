#!/usr/bin/env python3
"""Two-way rooms (owner's note 2026-11-30: «все комнаты должны быть проходимы,
чтобы я мог спокойно возвращаться назад»): every socket of a template reaches
every other socket, so any way the generator lays through a room can be walked
back, up through a top hole too.

fix_file(path, lib) reads a template library JSON, and for every template where
a socket pair is missing in the jump model (lib_build.Lib._analyse, rise 3, gap
5) adds one-way platforms ('='):
  * to a top hole T: a staircase under the hole, 4-cell platforms every 3 rows,
    beside the hole (never in the hole's columns, so a fall through stays free);
  * to a side door L/R: a ledge under the door and a staircase down from it.
The reach table (and reach_dark with light grates) is recomputed. Templates it
cannot fix are returned. Idempotent: a two-way template is left as it is.

Usage (a check, no writes): python3 tools/level-proto/two_way.py <repo_root>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_build import Lib, MW, MH  # noqa: E402

PLAT = "="


def _sockets(grid):
    H, W = len(grid), len(grid[0])
    out = []
    for m in range(H // MH):
        for side, col in (("L", 0), ("R", W - 1)):
            if grid[m * MH + 4][col] == "D":
                out.append(f"{side}{m}")
    for k in range(W // MW):
        for side, row in (("T", 0), ("B", H - 1)):
            if grid[row][k * MW + 6] == "D":
                out.append(f"{side}{k}")
    return out


def _reach(lib, tpl, gate_open=True):
    socks, info, marks, bad = lib._analyse(tpl, gate_open)
    return {f"{i['side']}{i['module']}": i["reaches"] for i in info}


def missing(lib, tpl):
    """Socket pairs (a, b) where b cannot be reached from a. A socket that reaches
    nothing and that nothing reaches is dead (the generator never links it) and
    is left out."""
    reach = _reach(lib, tpl)
    socks = [s for s in reach if reach[s] or any(s in v for v in reach.values())]
    return [(a, b) for a in socks for b in socks if a != b and b not in reach[a]]


import gen_map as gm  # noqa: E402
from collections import deque  # noqa: E402

SKY_ROWS = 4  # rows 0..3 of a sky room: nobody stands there (validate_templates)


class _Model:
    """The jump model of lib_build.Lib._analyse for one template, with platforms
    added one at a time and the reach of one socket grown incrementally."""

    def __init__(self, lib, tpl):
        self.lib = lib
        self.tpl = tpl
        self.orig = [list(r) for r in tpl["grid"]]
        self.g = [list(r) for r in tpl["grid"]]
        self.H, self.W = len(self.g), len(self.g[0])
        self.sky = bool(tpl.get("sky"))
        self.socks = gm.sockets_of(tpl["grid"], tpl["w"], tpl["h"])
        self.holes = [range(k * MW + 6, k * MW + 10) for s, k in self.socks if s in "TB"]

    def model_grid(self):
        sub = {q: "." for q in self.lib.gates}
        for m in __import__("lib_build").MARKERS - set("ECHGLPS"):
            sub[m] = "."
        out = []
        for r in self.g:
            row = []
            for c in r:
                c = sub.get(c, c)
                if c in "DS":
                    c = "."
                row.append(c)
            out.append(row)
        return out

    # --- sockets as in gen_map.analyse
    def entry(self, mg, s):
        side, m = s
        H = self.H
        if side == "T":
            spots = set()
            for x in range(m * MW + 2, m * MW + 14):
                for r in range(H):
                    if gm.standable(mg, r, x):
                        spots.add((r, x))
                        break
            return spots
        if side == "B":
            return {(r, x) for r in range(H - 1 - gm.RISE_MAX - 1, H) for x in range(m * MW + 2, m * MW + 14)
                    if gm.standable(mg, r, x)}
        return {p for p in gm.socket_cells(mg, self.tpl["w"], self.tpl["h"], s) if gm.standable(mg, *p)}

    def goal(self, s):
        side, m = s
        H = self.H
        if side in "LR":
            return set(gm.socket_cells(self.g, self.tpl["w"], self.tpl["h"], s))
        if side == "B":
            return {(r, x) for r in range(H - 1 - gm.RISE_MAX - 1, H) for x in range(m * MW + 2, m * MW + 14)}
        return {(r, x) for r in (0, 1) for x in range(m * MW + 2, m * MW + 14)}

    @staticmethod
    def grow(mg, seen, starts):
        dq = deque(p for p in starts if p not in seen)
        seen |= set(dq)
        while dq:
            p = dq.popleft()
            for q in gm.neighbours(mg, *p):
                if q not in seen:
                    seen.add(q)
                    dq.append(q)
        return seen

    def cost(self, region, goal):
        if region & goal:
            return 0.0
        best = 1e9
        for r, x in region:
            for gr, gx in goal:
                d = max(0, r - gr) * 1.0 + max(0, gr - r) * 0.2 + abs(x - gx) * 0.35
                if d < best:
                    best = d
        return best

    def ok_span(self, y, x0, x1):
        g, o, H, W = self.g, self.orig, self.H, self.W
        if y < 2 or y > H - 2 or x0 < 1 or x1 > W - 2:
            return False
        if self.sky and y - 1 < SKY_ROWS:
            return False
        for x in range(x0, x1 + 1):
            if g[y][x] != "." or o[y][x] != ".":
                return False
            for yy in (y - 1, y - 2):
                if g[yy][x] in "#S" or g[yy][x] in self.lib.hazard:
                    return False
            if g[y + 1][x] in "#S=" or g[y + 1][x] in self.lib.oneway:
                return False
            if g[y - 1][x] in self.lib.oneway:
                return False
        for m in range(H // MH):
            if m * MH + 3 <= y <= m * MH + 7 and (x0 < 4 or x1 > W - 5):
                return False
        for hc in self.holes:
            if sum(1 for x in range(x0, x1 + 1) if x in hc) > 2:
                return False
        return True

    def stand_kind(self, mg, r, x):
        """0: the hero stands here now; 1: he would on a new platform under it; None: never."""
        if gm.standable(mg, r, x):
            return 0
        H, W = self.H, self.W
        if not (1 <= r <= H - 3 and 1 <= x <= W - 2):
            return None
        if self.sky and r < SKY_ROWS:
            return None
        if mg[r][x] != "." or mg[r - 1][x] in gm.SOLID or mg[r][x] in gm.HAZARD:
            return None
        y = r + 1
        if self.g[y][x] != "." or self.orig[y][x] != ".":
            return None
        if self.g[y + 1][x] in "#S" or self.g[y + 1][x] in self.lib.oneway:
            return None
        for m in range(H // MH):
            if m * MH + 3 <= y <= m * MH + 7 and (x < 4 or x > W - 5):
                return None
        return 1

    def path_stands(self, a, b):
        """Cheapest way from socket a to socket b when any free cell may get a
        platform: Dijkstra over stand cells, a new platform costs 1. Platforms are
        one-way, so they never block a jump or a fall: the jump checks only
        look at solid cells, and the edges do not depend on where platforms go."""
        import heapq
        mg = self.model_grid()
        goal = self.goal(b)
        kind = {}

        def k(p):
            if p not in kind:
                kind[p] = self.stand_kind(mg, *p)
            return kind[p]

        H, W = self.H, self.W
        start = set(a) if isinstance(a, (set, frozenset)) else self.entry(mg, a)
        dist = {p: 0.0 for p in start}
        prev = {}
        pq = [(0.0, p) for p in start]
        heapq.heapify(pq)
        end = None
        while pq:
            d, p = heapq.heappop(pq)
            if d > dist.get(p, 1e9):
                continue
            if p in goal and (b[0] != "T" or p[1] in range(b[1] * MW + 6, b[1] * MW + 10) or True):
                end = p
                break
            r, x = p
            rise = gm.WATER_RISE if mg[r][x] == "~" else gm.RISE_MAX
            for dx in range(-gm.GAP_MAX - 4, gm.GAP_MAX + 5):
                for dr in range(-rise, H):
                    r2, x2 = r + dr, x + dx
                    if (dx, dr) == (0, 0) or not (0 <= r2 < H and 0 <= x2 < W):
                        continue
                    kk = k((r2, x2))
                    if kk is None:
                        continue
                    if dr <= 0:
                        if abs(dx) > gm.GAP_MAX:
                            continue
                        apex = min(r, r2) - 1
                        if not (gm.clear_col(mg, x, r, apex) and gm.clear_row(mg, apex, x, x2)
                                and gm.clear_row(mg, apex + 1, x, x2)):
                            continue
                    else:
                        if abs(dx) > gm.GAP_MAX + dr // 2:
                            continue
                        if not (gm.clear_row(mg, r - 1, x, x2) and gm.clear_col(mg, x2, r, r2)):
                            continue
                    step = 0.0 if kk == 0 else (0.15 if (k(p) == 1 and r2 == r and abs(dx) == 1) else 1.0)
                    step += 0.001 * (abs(dx) + abs(dr))
                    nd = d + step
                    if nd < dist.get((r2, x2), 1e9):
                        dist[(r2, x2)] = nd
                        prev[(r2, x2)] = p
                        heapq.heappush(pq, (nd, (r2, x2)))
        if end is None:
            return None
        out = []
        p = end
        while p in prev:
            if k(p) == 1:
                out.append(p)
            p = prev[p]
        return out[::-1]

    def traps(self):
        """Stand cells the hero can get to from a socket but cannot leave the room
        from (a pit with no way up). Returns (cells, socket to aim at)."""
        mg = self.model_grid()
        stands = {(r, x) for r in range(self.H) for x in range(self.W) if gm.standable(mg, r, x)}
        adj = {p: gm.neighbours(mg, *p) for p in stands}
        seen = set()
        for s_ in self.socks:
            seen |= self.grow(mg, set(), self.entry(mg, s_))
        radj = {}
        for p, qs in adj.items():
            for q in qs:
                radj.setdefault(q, []).append(p)
        ok = set()
        # A fall into a bottom hole counts as a way out only in a room with no
        # other door: an unused hole is sealed in the level, and the pit stays.
        outs = [s_ for s_ in self.socks if s_[0] != "B"] or self.socks
        for s_ in outs:
            goal = self.goal(s_)
            if s_[0] == "T":
                goal = {(r, x) for r, x in goal if r <= 1}
            ok |= {p for p in stands if p in goal and (s_[0] != "T" or p[0] <= 1)}
        dq = deque(ok)
        while dq:
            p = dq.popleft()
            for q in radj.get(p, []):
                if q not in ok:
                    ok.add(q)
                    dq.append(q)
        return seen - ok

    def fix_pair(self, a, b):
        """Lays the platforms of the cheapest path from a to b. Returns them or None."""
        stands = self.path_stands(a, b)
        if stands is None:
            return None
        added = []
        for r, x in stands:
            y = r + 1
            if self.g[y][x] in self.lib.oneway:
                continue
            best = None
            for wdt in (4, 3, 2):
                for x0 in range(x - wdt + 1, x + 1):
                    x1 = x0 + wdt - 1
                    if not self.ok_span(y, x0, x1):
                        continue
                    cover = sum(1 for hc in self.holes for xx in range(x0, x1 + 1) if xx in hc)
                    key = (cover, -wdt, abs((x0 + x1) / 2 - x))
                    if best is None or key < best[0]:
                        best = (key, x0, x1)
            if best is None:
                x0 = x1 = x
            else:
                _k, x0, x1 = best
            for xx in range(x0, x1 + 1):
                self.g[y][xx] = PLAT
            added.append((y, x0, x1))
        return added


def fix_template(lib, tpl, max_add=24):
    """Adds platforms until the template is two-way. Returns (grid rows, added, left)."""
    keep = (set(gm.ONEWAY), set(gm.HAZARD))
    try:
        return _fix_template(lib, tpl, max_add)
    finally:
        gm.ONEWAY.clear()
        gm.ONEWAY.update(keep[0])
        gm.HAZARD.clear()
        gm.HAZARD.update(keep[1])


def _set_model(lib):
    gm.ONEWAY.clear()
    gm.ONEWAY.update(lib.oneway)
    gm.HAZARD.clear()
    gm.HAZARD.update(lib.hazard)


def _fix_template(lib, tpl, max_add):
    mdl = _Model(lib, tpl)
    added = 0
    left = missing(lib, tpl)
    tried = set()
    while left and added < max_add:
        pair = next((p for p in left if p not in tried), None)
        if pair is None:
            break
        tried.add(pair)
        snap = [r[:] for r in mdl.g]
        _set_model(lib)
        got = mdl.fix_pair((pair[0][0], int(pair[0][1:])), (pair[1][0], int(pair[1][1:])))
        if got is None:
            mdl.g = snap
            continue
        added += len(got)
        left = missing(lib, dict(tpl, grid=["".join(r) for r in mdl.g]))
    # Pits: every cell the hero can get to must lead back to a door (owner
    # 2026-11-30: "I fell down and could not come back").
    for _ in range(8):
        if left or added >= max_add:
            break
        _set_model(lib)
        trap = mdl.traps()
        if not trap:
            break
        cell = min(trap)
        side_socks = [s_ for s_ in mdl.socks if s_[0] in "LRT"] or mdl.socks
        best = None
        for s_ in side_socks:
            snap = [r[:] for r in mdl.g]
            got = mdl.fix_pair(frozenset(trap), s_)
            if got is not None and (best is None or len(got) < len(best[1])):
                best = ([r[:] for r in mdl.g], got)
            mdl.g = snap
        if best is None:
            left = [("trap@%d,%d" % (cell[1], cell[0]), "exit")]
            break
        mdl.g = best[0]
        added += len(best[1])
        left = missing(lib, dict(tpl, grid=["".join(r) for r in mdl.g]))
    return ["".join(r) for r in mdl.g], added, left


def fix_file(path, lib, skip_kinds=("seal",), log=print):
    """Fixes every template of the JSON library at `path` in place. Returns the
    list of (id, missing pairs) it could not fix."""
    raw = json.load(open(path, encoding="utf-8"))
    left_all = []
    changed = 0
    for t in raw["templates"]:
        if t.get("kind") in skip_kinds:
            continue
        tpl = {"id": t["id"], "grid": t["grid"], "w": t["w"], "h": t["h"], "sky": t.get("sky")}
        _set_model(lib)
        if not missing(lib, tpl) and not _Model(lib, tpl).traps():
            live = _reach(lib, tpl)
            if live != t.get("reach"):
                t["reach"] = live  # a stale table (hand-edited grid): the generator reads this one
                changed += 1
            continue
        rows, added, left = fix_template(lib, tpl)
        if added:
            changed += 1
            t["grid"] = rows
            tpl["grid"] = rows
            t["reach"] = _reach(lib, tpl)
            if "reach_dark" in t:
                t["reach_dark"] = _reach(lib, tpl, False)
                _s, _i, _m, bad_d = lib._analyse(tpl, False)
                t["dark_cut"] = sorted(set(b.split("@")[0] for b in bad_d))
        if left:
            left_all.append((t["id"], left))
    with open(path, "w", encoding="utf-8") as f:
        json.dump(raw, f, ensure_ascii=False, indent=1)
        f.write("\n")
    log(f"two-way: {os.path.basename(path)}: {changed} templates fixed, {len(left_all)} still one-way")
    for tid, left in left_all:
        log(f"  ONE-WAY {tid}: {left[:6]}")
    return left_all


LIBS = {
    "swamp": dict(prefix="sw", oneway="=Br", hazard="^"),
    "forest": dict(prefix="fo", oneway="=Br", hazard="^"),
    "frost": dict(prefix="fr", oneway="=Br", hazard="^"),
    "bridge": dict(prefix="br", oneway="=Rr", hazard="^f"),
    "koschei": dict(prefix="ko", oneway="=r", hazard="^", gates="Q"),
}


def lib_for(loc):
    return Lib(**LIBS[loc])


def check(repo):
    bad = 0
    for loc in LIBS:
        raw = json.load(open(os.path.join(repo, f"assets/data/room_templates_{loc}.json"), encoding="utf-8"))
        lib = lib_for(loc)
        for t in raw["templates"]:
            if t.get("kind") == "seal":
                continue
            tpl = {"id": t["id"], "grid": t["grid"], "w": t["w"], "h": t["h"], "sky": t.get("sky")}
            m = missing(lib, tpl)
            _set_model(lib)
            tr = _Model(lib, tpl).traps()
            gm.ONEWAY.clear(); gm.ONEWAY.update("=B"); gm.HAZARD.clear(); gm.HAZARD.update("^")
            if tr:
                m = m + [("pit", "%d cells" % len(tr))]
            st = t.get("reach", {})
            live = [k for k in st if st[k] or any(k in v for v in st.values())]
            m = m + [(a, b, "stored") for a in live for b in live if a != b and b not in st[a]]
            if m:
                bad += 1
                print(f"ONE-WAY {t['id']}: {m[:6]}")
    print("two-way check:", "ok" if not bad else f"{bad} one-way templates")
    return bad


if __name__ == "__main__":
    sys.exit(1 if check(sys.argv[1] if len(sys.argv) > 1 else ".") else 0)
