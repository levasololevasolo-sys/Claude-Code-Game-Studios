#!/usr/bin/env python3
"""Room kit of the level rework (level review 2026-11-30, LR-2, LR-6, LR-14,
LR-18, LR-21…23): parametrised drawings of open rooms under the sky and of
cave rooms, shared by the Swamp, Forest and Frost libraries
(tools/level-proto/export_world.py) and usable by the late locations.

Every builder takes a theme (the location's letters: floor hazard, hummock,
platform) and a variant number and returns a Room. The Room knows its kind,
sky rows and tags; Lib.add() receives it through `extra` and the jump model of
gen_map.py / lib_build.py computes the reach as for any template.

Rules checked by check_room() (and by tools/level/validate_templates.py):
  * a sky room has no '#' in row 0 except the outer 10% of the width and its
    side frame is open only above a top-module side door (rows 0..3);
  * nobody can stand in the top 4 rows of a sky room (rows 0..3), so the level
    top above the rooms can never be walked (LevelGen._open_sky);
  * a fork keeps its side frame solid above its side doors (no jumping over a
    closed gate);
  * enemy marks (E e A m) are >= 8 cells from every side door, archer nests
    (N) >= 12 (TZ §4.5), two E in a room >= 12 cells apart (16 on a 3x2 arena);
  * no enemy mark in entry, fork, altar, junction, lairgate, nook, secret.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_build import MW, MH, canvas, door, rect  # noqa: E402

ENEMY = set("EeAmN")
NO_ENEMY_KINDS = {"entry", "fork", "altar", "junction", "lairgate", "nook", "secret"}


class Theme:
    """Letters and words of one location."""

    def __init__(self, prefix, haz="^", hum="=", water=None, ice=False, post=None):
        self.prefix = prefix
        self.post = post        # post(room): location touches after a room is drawn
        self.haz = haz          # floor hazard on the walking row (pit spikes, thorns)
        self.hum = hum          # hummock / stump platform (B on the Swamp)
        self.water = water      # standing water on the walking row ('~' on the Swamp)
        self.ice = ice

    def pool(self):
        return self.water or self.haz

    def pool_span(self, x0, x1):
        """A pool from x0 to x1 (water), or a 3-cell hazard strip in its middle."""
        if self.water:
            return x0, x1
        c = (x0 + x1) // 2
        return c - 1, c + 1


class Room:
    """A w x h module room being drawn: g[y][x], row 0 at the top."""

    def __init__(self, kind, w, h, sky_rows=0, tags=(), mirror=True, weight=1.0, tier_min=1):
        self.kind, self.w, self.h = kind, w, h
        self.W, self.H = w * MW, h * MH
        self.g = canvas(w, h)
        self.sky_rows = sky_rows
        self.tags = list(tags)
        self.mirror = mirror
        self.weight = weight
        self.tier_min = tier_min
        self.need = {}
        self.extra = {}
        self.repeat_max = None
        if sky_rows:
            self.open_sky()

    # -- drawing
    def open_sky(self):
        """No ceiling; the side frame opens only in rows 0..3 (above a top door)."""
        for x in range(1, self.W - 1):
            self.g[0][x] = "."
        for y in range(4):
            self.g[y][0] = "."
            self.g[y][self.W - 1] = "."

    def close_sides(self):
        for y in range(4):
            self.g[y][0] = "#"
            self.g[y][self.W - 1] = "#"

    def door(self, side, m):
        door(self.g, side, m)
        if side in "LR" and m > 0:
            pass
        return self

    def fill(self, x0, y0, x1, y1, ch="#"):
        rect(self.g, x0, y0, x1, y1, ch)
        return self

    def plat(self, x0, x1, y, ch="="):
        rect(self.g, x0, y, x1, y, ch)
        return self

    def put(self, x, y, ch):
        self.g[y][x] = ch
        return self

    def hill(self, x0, x1, top, base=None, step=2):
        """Stepped hill standing on row `base` (default the floor row - 1):
        each row up is `step` cells narrower on each side."""
        base = self.H - 2 if base is None else base
        y = base
        a, b = x0, x1
        while y >= top and a <= b:
            rect(self.g, a, y, b, y, "#")
            a += step
            b -= step
            y -= 1
        return self

    def ledge(self, side, m, n=5):
        """Floor under a side door of module row m (> 0 or a raised room)."""
        y = m * MH + 8
        if side == "L":
            rect(self.g, 1, y, n, y, "#")
        else:
            rect(self.g, self.W - 1 - n, y, self.W - 2, y, "#")
        return self

    def stairs(self, side, top=8, bottom=None, xs=None):
        """Platforms from the floor up to a rim ledge on `side` (rise 3 each)."""
        bottom = self.H - 2 if bottom is None else bottom
        y = bottom - 2
        i = 0
        while y > top + 1:
            x0 = (xs[i] if xs and i < len(xs) else 7 + 5 * i)
            if side == "R":
                x0 = self.W - 1 - x0 - 3
            rect(self.g, x0, y, x0 + 3, y, "=")
            y -= 3
            i += 1
        return self

    def mark(self, x, y, ch):
        self.g[y][x] = ch
        return self

    # -- export
    def finish(self):
        """A sky room's side frame stays open in rows 0..3 only above a module-0
        side door; elsewhere it is solid (no ledge to stand on at the top)."""
        if self.sky_rows and self.kind != "fork":
            for x in (0, self.W - 1):
                keep = self.g[4][x] == "D"
                for y in range(4):
                    self.g[y][x] = "." if keep else "#"
        return self

    def rows(self):
        return ["".join(r) for r in self.g]

    def extra_fields(self):
        out = dict(self.extra)
        if self.sky_rows:
            out["sky"] = True
            out["sky_rows"] = self.sky_rows
        if self.tags:
            out["tags"] = self.tags
        if self.repeat_max is not None:
            out["repeat_max"] = self.repeat_max
        return out


def doors_of(r):
    out = []
    W, H = r.W, r.H
    for m in range(r.h):
        if r.g[m * MH + 4][0] == "D":
            out.append(("L", m))
        if r.g[m * MH + 4][W - 1] == "D":
            out.append(("R", m))
    return out


def check_room(r, tid):
    """Problems of one drawn room (list of strings)."""
    bad = []
    g = r.g
    W, H = r.W, r.H
    solid = set("#S")
    stand_on = solid | set("=Br")
    if r.sky_rows:
        lo, hi = W // 10, W - W // 10
        if any(g[0][x] == "#" for x in range(lo, hi)):
            bad.append(f"{tid}: ceiling in row 0 of a sky room")
        for y in range(4):
            for x in range(W):
                if g[y][x] not in solid and g[y][x] not in "=Br" and y + 1 < H and g[y + 1][x] in stand_on:
                    bad.append(f"{tid}: standable cell ({x},{y}) in the top 4 rows of a sky room")
                    break
        if r.kind == "fork":
            for y in range(4):
                if g[y][0] != "#" or g[y][W - 1] != "#":
                    bad.append(f"{tid}: fork side frame open above a gate")
                    break
    sides = [s for s in doors_of(r)]
    es = []
    for y in range(H):
        for x in range(W):
            ch = g[y][x]
            if ch not in ENEMY:
                continue
            if r.kind in NO_ENEMY_KINDS:
                bad.append(f"{tid}: enemy mark {ch} in a {r.kind}")
            gap = 12 if ch == "N" else 8
            for side, _m in sides:
                dx = x if side == "L" else W - 1 - x
                if dx < gap:
                    bad.append(f"{tid}: {ch}@{x},{y} {dx} cells from door {side}")
            if ch in "Ee" and y + 1 < H and g[y + 1][x] not in stand_on:
                bad.append(f"{tid}: {ch}@{x},{y} not on a floor")
            if ch == "E":
                es.append(x)
    es.sort()
    need = 16 if (r.kind == "arena" and r.w >= 3) else 12
    for a, b in zip(es, es[1:]):
        if b - a < need:
            bad.append(f"{tid}: two E {b - a} cells apart (want {need})")
    return bad


# ====================================================================== open rooms
def entry_open(th, v=0):
    """«Край …»: the first frame of the game under the moon (TZ §5.2 type 1)."""
    r = Room("entry", 2, 1, sky_rows=5, tags=["surface", "vista"], mirror=False)
    r.door("R", 0)
    r.mark(3, 7, "P")
    if v == 0:
        r.hill(17, 22, 6, step=1)
        r.plat(9, 12, 5, th.hum)
        r.fill(26, 7, 27, 7)
    elif v == 1:
        r.plat(12, 16, 7, th.pool()) if th.water else r.fill(12, 7, 13, 7)
        r.fill(21, 6, 22, 7)
        r.plat(24, 27, 5)
    else:
        r.hill(8, 15, 6, step=2)
        r.fill(22, 7, 24, 7)
    return r


def corr_open(th, w=2, v=0):
    """Open corridor under the sky: «Гать», «Тропа», «Бурелом»… (type 2)."""
    r = Room("corr", w, 1, sky_rows=4, tags=["surface"])
    r.door("L", 0).door("R", 0)
    W = r.W
    if v == 0:      # hummock with a lone enemy, a pool, the pack beyond it
        r.plat(10, 13, 5, th.hum).mark(11, 4, "e")
        r.plat(*th.pool_span(15, 20), 7, th.pool())
        r.mark(W - 10, 7, "E")
        r.mark(4 + W // 3, 2, "F")
    elif v == 1:    # a low hill in the middle, enemy on top
        c = W // 2
        r.hill(c - 5, c + 4, 5, step=1)
        r.mark(c, 4, "e")
        r.mark(9, 7, "E")
        if w >= 3:
            r.mark(W - 10, 7, "E")
    elif v == 2:    # stumps / fallen logs, flyer
        for x in range(8, W - 8, 9):
            r.fill(x, 6, x + 1, 7)
        r.plat(12, 15, 4 + 1)
        r.mark(13, 4, "e")
        r.mark(W - 12, 7, "m" if w == 2 else "E")
        r.mark(W // 2, 2, "F")
    else:           # two pools and a raised bank
        r.plat(*th.pool_span(6, 11), 7, th.pool())
        r.fill(14, 6, 19, 7)
        r.plat(*th.pool_span(22, 26), 7, th.pool())
        r.mark(16, 5, "e")
        if w >= 3:
            r.plat(32, 36, 5, th.hum).mark(34, 4, "e")
            r.mark(W - 10, 7, "E")
        else:
            r.mark(W - 9, 7, "A")
    return r


def glade(th, v=0, bottom=True):
    """Glade / dell under the moon, the surface's main fight (type 3, arena 3x2)."""
    r = Room("arena", 3, 2, sky_rows=12, tags=["surface"], weight=1.2)
    r.door("L", 0).door("R", 0)
    r.ledge("L", 0, 6).ledge("R", 0, 6)
    # stairs back up to both rims (rise 3)
    r.plat(12, 16, 14).plat(7, 10, 11)
    r.plat(31, 35, 14).plat(37, 40, 11)
    if bottom:
        r.door("B", 1)
    if v == 0:      # one great tree with branches, an archer in it
        r.fill(28, 6, 29, 13)                   # trunk; the roots arch over the floor
        r.plat(23, 27, 12).mark(25, 11, "e")
        r.plat(30, 34, 9).mark(32, 8, "N")
        r.fill(16, 15, 18, 16)
        r.mark(10, 16, "E").mark(38, 16, "E")
        r.mark(20, 3, "F")
    elif v == 1:    # ring of stones, idol in the middle
        for x in (13, 19, 28, 34):
            r.fill(x, 14, x + 1, 16)
        r.fill(23, 13, 24, 16)
        r.plat(21, 26, 10).mark(26, 9, "e")
        r.mark(9, 16, "E").mark(38, 16, "E")
        r.mark(30, 4, "F")
    else:           # hummocks / tussocks: the floor is water, islands carry the fight
        if th.water:
            r.plat(1, 46, 16, th.water)
        else:
            for x in (14, 30):
                r.plat(x, x + 3, 16, th.haz)
        r.plat(18, 22, 13, th.hum).mark(20, 12, "e")
        r.plat(26, 30, 11, th.hum)
        r.fill(24, 16, 27, 16)
        r.mark(9, 16, "E").mark(38, 16, "E")
        r.mark(28, 10, "N") if False else r.mark(17, 3, "F")
    return r


def izba(r, x0, floor, inner=5, roof=4, polati=True, stove=True, chest=True, ambush=True, door_l=True, door_r=True):
    """An izba 14 cells wide standing on row `floor` (its walking row is floor-1):
    d door columns, h interior, r roof steps (walkable like '='). Returns roof top row."""
    x1 = x0 + 13
    top = floor - inner        # first interior row
    for y in range(top, floor):
        for x in range(x0 + 1, x1):
            if r.g[y][x] == ".":
                r.g[y][x] = "h"
        r.g[y][x0] = "d" if door_l else "#"
        r.g[y][x1] = "d" if door_r else "#"
    # roof: eaves one cell wider than the walls, then steps of 2 cells in
    y = top - 1
    a, b = x0 - 1, x1 + 1
    for _ in range(roof):
        for x in range(a, b + 1):
            r.g[y][x] = "r"
        a += 2
        b -= 2
        y -= 1
    if polati:
        for x in range(x0 + 2, x0 + 6):
            r.g[floor - 3][x] = "="
    if stove:
        rect(r.g, x1 - 3, floor - 2, x1 - 1, floor - 1, "#")
    if chest:
        r.g[floor - 1][x0 + 6] = "C"
    if ambush:
        r.g[floor - 1][x0 + 3] = "A"
    return y + 1


def yard(th, v=0, bottom=False):
    """Хутор: a yard with an izba you walk into (type 4, 3x2)."""
    r = Room("yard", 3, 2, sky_rows=12, tags=["surface", "village"])
    r.door("L", 0).door("R", 0)
    r.ledge("L", 0, 6).ledge("R", 0, 6)
    r.plat(7, 10, 11).plat(11, 14, 14)
    r.plat(37, 40, 11).plat(33, 36, 14)
    if bottom:
        r.door("B", 0)
    if v == 0:      # izba on the ground, well on the left, pack in the yard
        izba(r, 18, 17)
        r.mark(32, 10, "e")          # on the right eave (roof row 11)
        r.fill(8, 15, 9, 16)         # well frame (crane is decor)
        r.mark(39, 16, "E")
        r.mark(24, 3, "F")
    elif v == 1:    # izba on stilts (Swamp) / on a log base, mini-scene at a fire
        rect(r.g, 20, 14, 35, 14, "#")
        r.fill(20, 15, 20, 16).fill(35, 15, 35, 16)
        izba(r, 21, 14, inner=4, roof=3, stove=False)
        r.plat(11, 14, 14, "=")
        r.mark(10, 16, "m")
        r.mark(39, 16, "E")
        r.mark(19, 2, "F")
    else:           # izba to the left, woodpile and fence
        izba(r, 13, 17, chest=True, ambush=True)
        r.fill(31, 15, 33, 16)       # woodpile
        r.plat(36, 38, 13)
        r.mark(37, 12, "e")
        r.mark(30, 3, "F")
    return r


def village(th, v=0):
    """Деревня: the level's landmark, three izbas at different heights (type 5, 4x2)."""
    r = Room("yard", 4, 2, sky_rows=12, tags=["surface", "village", "landmark"], weight=0.6)
    r.repeat_max = 1
    r.extra["unique"] = True
    r.door("L", 0).door("R", 0)
    r.ledge("L", 0, 6).ledge("R", 0, 6)
    r.plat(7, 10, 11).plat(11, 14, 14)
    r.plat(53, 56, 11).plat(49, 52, 14)
    izba(r, 6, 17, chest=False, ambush=True)                     # low izba, ambush inside
    rect(r.g, 24, 13, 38, 13, "#")                               # raised yard / stilts
    r.fill(24, 14, 24, 16).fill(38, 14, 38, 16)
    izba(r, 25, 13, inner=4, roof=3, polati=False, stove=False, chest=True, ambush=False)
    r.put(25, 12, "S").put(25, 11, "S").put(25, 10, "S").put(25, 9, "S")  # the locked one: breakable door
    izba(r, 44, 17, chest=False, ambush=False)
    r.plat(19, 23, 10)                                           # walkways between roofs
    r.plat(40, 43, 10)
    r.mark(30, 16, "m")
    r.mark(52, 16, "E")
    r.mark(21, 9, "e")
    r.mark(34, 3, "F")
    return r


def altar_open(th, v=0):
    """Капище под небом: idol on a hill / in a ring of stones (type 6, 2x1)."""
    r = Room("altar", 2, 1, sky_rows=4, tags=["surface", "vista"])
    r.door("L", 0).door("R", 0)
    if v == 0:
        r.door("B", 1)
        r.hill(8, 19, 5, step=2)
        r.mark(13, 4, "H")
    elif v == 1:
        r.door("B", 0)
        for x in (13, 26):
            r.fill(x, 6, x, 7)
        r.fill(17, 7, 22, 7)
        r.mark(19, 6, "H")
    else:
        r.door("B", 1)
        r.fill(10, 6, 11, 7)            # birch stump with ribbons
        r.hill(13, 20, 6, step=1)
        r.mark(16, 5, "H")
    return r


def fork_open(th, v=0):
    """Распутье под небом: the idol on the surface, ways down through the ground."""
    r = Room("fork", 3, 2, sky_rows=8, tags=["surface", "transition"])
    r.close_sides()
    r.door("L", 0).door("R", 0).door("B", 0).door("B", 2)
    rect(r.g, 1, 8, 46, 8, "#")                 # the ground
    holes = [(14, 17), (30, 33)] if v == 0 else [(11, 14), (34, 37)]
    for a, b in holes:
        rect(r.g, a, 8, b, 8, ".")
    r.mark(24 if v == 0 else 23, 7, "H")
    r.mark(43, 7, "G")                          # gate of R0
    r.mark(11, 16, "G").mark(36, 16, "G")       # gates of B0 / B2
    r.plat(19, 28, 13)
    r.fill(22, 14, 25, 16) if v == 1 else None
    return r


def cave_mouth(th, v=0):
    """Вход в пещеру: meadow, then the mouth under a hill, down to B (type 7, 2x2)."""
    r = Room("transition", 2, 2, sky_rows=5, tags=["transition", "cave_mouth"])
    r.door("L", 0).door("B", 1)
    rect(r.g, 1, 8, 13, 12, "#")                # meadow ground (thick earth)
    rect(r.g, 18, 5, 30, 12, "#")               # the hill over the cave
    rect(r.g, 20, 5, 30, 5, ".")
    rect(r.g, 19, 6, 30, 6, "#")
    r.plat(12, 15, 14).plat(16, 17, 11)
    if v == 1:
        r.fill(4, 13, 6, 16)
        r.mark(9, 3, "F")
    return r


def well_drop(th, v=0):
    """Колодец-сруб: jump into the well, down the shaft (type 8, 1x2)."""
    r = Room("transition", 1, 2, sky_rows=5, tags=["transition", "well"])
    r.door("L", 0).door("R", 0).door("B", 0)
    rect(r.g, 1, 8, 14, 8, "#")
    rect(r.g, 6, 8, 9, 8, ".")
    r.fill(4, 7, 5, 7).fill(10, 7, 11, 7)       # the log frame
    rect(r.g, 1, 9, 4, 16, "#")
    rect(r.g, 11, 9, 14, 16, "#")
    r.plat(5, 6, 13)
    return r


def ravine(th, v=0):
    """Овраг: an open crack in the ground, a log across it (type 9, 2x2)."""
    r = Room("transition", 2, 2, sky_rows=5, tags=["transition", "ravine"])
    r.door("L", 0).door("R", 0).door("B", 1 if v == 0 else 0)
    rect(r.g, 1, 8, 10, 12, "#")
    rect(r.g, 21, 8, 30, 12, "#")
    r.plat(11, 20, 8)                           # the log bridge
    r.plat(11, 13, 11).plat(18, 20, 14)
    r.mark(16, 11, "F")
    return r


def barrow(th, v=0):
    """Курган: a hill with a dromos down to a burial chamber (type 10, 2x2)."""
    r = Room("transition", 2, 2, sky_rows=5, tags=["transition", "barrow"])
    r.door("L", 0).door("B", 1)
    rect(r.g, 1, 8, 30, 12, "#")
    r.hill(14, 30, 5, base=7, step=2)
    rect(r.g, 9, 8, 12, 12, ".")                # the dromos
    r.plat(9, 10, 11)
    r.fill(26, 15, 27, 16)                      # stone woman
    r.mark(5, 16, "C")
    r.mark(17, 16, "A")
    r.plat(12, 15, 14)
    return r


def cellar(th, v=0):
    """Подпол: an izba in a dip, a hatch in its floor, the cellar below (type 22)."""
    r = Room("transition", 2, 2, sky_rows=8, tags=["transition", "cellar", "village"])
    r.door("L", 0).door("R", 0).door("B", 0)
    r.ledge("L", 0, 5).ledge("R", 0, 5)
    rect(r.g, 1, 13, 30, 13, "#")               # the ground of the dip
    izba(r, 9, 13, inner=4, roof=3, polati=False, stove=False, chest=False, ambush=False)
    rect(r.g, 12, 13, 15, 13, ".")              # the hatch
    r.plat(6, 8, 11).plat(23, 25, 11)
    r.fill(20, 15, 22, 16).fill(26, 15, 27, 16) # barrels
    return r


def oak_climb(th, v=0):
    """Дуб-великан: a vertical climb under the sky, branches zigzag (type 16, 1x3)."""
    r = Room("climb", 2, 3, sky_rows=18, tags=["surface", "vista"], weight=0.8)
    r.door("L", 0).door("R", 0).door("L", 2).door("B", 1)
    r.ledge("L", 0, 4).ledge("R", 0, 4)
    rect(r.g, 15, 6, 16, 22, "#")               # the trunk (roots arch over the floor)
    for i, y in enumerate(range(9, 25, 3)):
        if i % 2 == 0:
            r.plat(9, 14, y)
        else:
            r.plat(17, 22, y)
    r.mark(20, 11, "e")
    r.mark(8, 4, "F")
    r.mark(19, 17, "C")
    return r


def skylight_hall(th, v=0):
    """Пещера с просветом: a closed hall, the vault cracked to the sky above
    (a funnel in the ceiling, light painted by the backdrop; type 21, 2x2)."""
    r = Room("hall", 2, 2, tags=["skylight"])
    r.door("L", 1).door("R", 1).door("R", 0)
    r.ledge("R", 0, 5)
    rect(r.g, 1, 1, 10, 3, "#")
    rect(r.g, 20, 1, 30, 3, "#")
    rect(r.g, 11, 1, 12, 1, "#")
    r.plat(12, 18, 12).plat(8, 12, 9)
    r.mark(15, 16, "C")
    r.mark(9, 16, "E") if v == 0 else r.mark(22, 16, "E")
    r.mark(14, 11, "e") if v == 0 else r.mark(10, 8, "e")
    return r


def pier(th, v=0):
    """Причал с ладьёй: open water on a third, the boat's mast as steps (type 14, 3x1)."""
    r = Room("bridge", 3, 1, sky_rows=4, tags=["surface", "vista"])
    r.door("L", 0).door("R", 0)
    r.plat(17, 32, 7, th.water or th.haz)
    r.plat(15, 21, 5)                           # the jetty
    r.fill(26, 6, 31, 6)                        # the boat's hull
    r.fill(28, 5, 28, 5)                        # the mast stump
    r.plat(33, 36, 5)
    r.mark(29, 5, "e")
    r.mark(24, 7, "A")
    r.mark(39, 7, "E")
    return r


def mill(th, v=0):
    """Водяная мельница: wheel blades as steps, the dam, the race down (type 13, 2x2)."""
    r = Room("hall", 2, 2, sky_rows=8, tags=["surface", "vista"])
    r.door("L", 0).door("R", 0).door("B", 1)
    r.ledge("L", 0, 6).ledge("R", 0, 6)
    for y, a in ((10, 12), (13, 15), (11, 18), (14, 9)):
        r.plat(a, a + 3, y)
    r.fill(20, 9, 21, 16)                       # the dam
    r.plat(1, 19, 16, th.water or ".") if th.water else None
    r.mark(13, 9, "e")
    r.mark(14, 16, "E")
    return r


def apiary(th, v=0):
    """Пасека: a breather, hollow logs on stumps, a mini-scene (type 12, 2x1)."""
    r = Room("corr", 2, 1, sky_rows=4, tags=["surface", "vista"], weight=0.7)
    r.door("L", 0).door("R", 0)
    for x in (9, 15, 21):
        r.fill(x, 6, x + 1, 7)
    r.mark(18, 7, "m")
    r.mark(16, 5, "C") if False else None
    return r


def palisade(th, v=0):
    """Городище / засека: fenced arena, two towers with archers (type 11, 3x2)."""
    r = Room("arena", 3, 2, sky_rows=10, tags=["surface"], weight=0.9)
    r.door("L", 0).door("R", 0)
    r.ledge("L", 0, 6).ledge("R", 0, 6)
    r.plat(7, 10, 11).plat(11, 14, 14)
    r.plat(37, 40, 11).plat(33, 36, 14)
    r.fill(17, 14, 17, 16).fill(30, 14, 30, 16) # the stakes of the fence (hop over)
    r.plat(18, 21, 11).plat(26, 29, 11)         # tower floors (inside the fence)
    r.mark(19, 10, "N").mark(28, 10, "N")
    r.plat(21, 26, 8)
    r.mark(24, 16, "E")
    return r


def ice_lake(th, v=0):
    """Ледяное озеро: a wide flat of ice, holes, frozen boats (type 17, 4x1)."""
    r = Room("arena", 4, 1, sky_rows=4, tags=["surface", "vista"])
    r.door("L", 0).door("R", 0)
    for a in (15, 31, 45):
        r.plat(a, a + 2, 7, "^")
    r.fill(22, 6, 26, 6).fill(24, 5, 24, 5)     # frozen boat and its mast stump
    r.plat(36, 40, 5)
    r.mark(11, 7, "E").mark(38, 4, "e").mark(52, 7, "E")
    r.mark(28, 7, "A")
    return r


def graveyard(th, v=0):
    """Погост: grave posts with little roofs, open graves (type 20, 3x1)."""
    r = Room("corr", 3, 1, sky_rows=4, tags=["surface"])
    r.door("L", 0).door("R", 0)
    for x in (10, 18, 30, 38):
        r.fill(x, 6, x, 7)
    for a in (13, 33):
        r.plat(a, a + 1, 7, "^")
    r.plat(22, 26, 5)
    r.mark(24, 4, "e")
    r.mark(16, 7, "A").mark(36, 7, "m")
    return r


def skete(th, v=0):
    """Скит: a hermit's cell, spring, carved charm (type 15, 2x1)."""
    r = Room("nook", 2, 1, sky_rows=4, tags=["surface", "vista"])
    r.door("L", 0)
    rect(r.g, 16, 6, 29, 6, "r")
    for y in (7,):
        for x in range(17, 29):
            r.g[y][x] = "h"
    r.g[7][16] = "d"
    r.g[7][29] = "#"
    r.mark(26, 7, "C")
    r.mark(10, 7, "H") if False else None
    return r


def icefall(th, v=0):
    """Ледопад: a frozen fall under the sky, ledges zigzag down (frost climb, 1x2)."""
    r = Room("shaft", 1, 2, sky_rows=6, tags=["surface"])
    r.door("L", 0).door("B", 0)
    r.ledge("L", 0, 4)
    for i, y in enumerate((10, 13, 16)):
        r.plat(2, 6, y) if i % 2 else r.plat(9, 13, y)
    return r


def gauntlet_open(th, v=0):
    """Open gauntlet: hazards under the sky, stumps and posts to hop (3x1)."""
    r = Room("gauntlet", 3, 1, sky_rows=4, tags=["surface"])
    r.door("L", 0).door("R", 0)
    rect(r.g, 4, 7, 43, 7, th.haz)
    for i, x in enumerate(range(4, 42, 6)):
        r.plat(x, x + 2, 6 - i % 2, "=")
    return r


def nook_open(th, v=0):
    """Open nook: a hollow under a leaning tree with a chest (1x1)."""
    r = Room("nook", 1, 1, sky_rows=4, tags=["surface"])
    r.door("L", 0)
    r.fill(12, 5, 14, 7)
    r.mark(10, 7, "C")
    return r


def bridge_open(th, v=0):
    """Open span over a pit (bridge 3x2 under the sky, the far bank lower)."""
    r = Room("bridge", 3, 2, sky_rows=10, tags=["surface"])
    r.door("L", 0).door("R", 0).door("B", 1)
    r.ledge("L", 0, 8).ledge("R", 0, 8)
    for a in (12, 20, 28, 35):
        r.plat(a, a + 3, 8 + (a // 4) % 2)
    rect(r.g, 4, 16, 43, 16, th.pool())
    r.plat(3, 6, 13).plat(41, 44, 13)
    r.mark(23, 7 + (20 // 4) % 2, "e") if False else r.mark(21, 8, "e")
    r.mark(32, 3, "F")
    return r


# ====================================================================== cave rooms
def entry_cave(th, v=0):
    r = Room("entry", 2, 1, mirror=False)
    r.door("R", 0)
    r.fill(1, 1, 6, 2).fill(1, 3, 3, 3)
    r.plat(13, 17, 5)
    r.mark(3, 7, "P")
    if v:
        r.plat(*th.pool_span(20, 23), 7, th.pool())
    return r


def corr_cave(th, w=2, v=0):
    r = Room("corr", w, 1)
    r.door("L", 0).door("R", 0)
    W = r.W
    if v % 3 == 0:
        r.fill(8, 1, 13, 2).fill(W - 12, 1, W - 6, 3)
        r.plat(11, 15, 5).mark(13, 4, "e")
        r.plat(*th.pool_span(17, 21), 7, th.pool())
        r.mark(W - 9, 7, "E")
    elif v % 3 == 1:
        r.fill(1, 1, W - 2, 1)
        r.hill(13, 20, 5, step=1)
        r.mark(16, 4, "e")
        r.mark(9, 7, "A") if w == 2 else r.mark(W - 10, 7, "E")
        r.mark(W - 9, 7, "E") if w == 2 else r.mark(9, 7, "E")
    else:
        r.fill(1, 1, 5, 3).fill(W - 6, 1, W - 2, 3)
        r.plat(9, 12, 5).plat(W - 13, W - 10, 5)
        r.mark(W - 11, 4, "e")
        r.mark(W // 2, 3, "F")
        r.mark(W // 2, 7, "E")
    if w >= 3 and v % 3 == 0:
        r.mark(9, 7, "E")
    return r


def hall_cave(th, v=0):
    r = Room("hall", 2, 2)
    socks = [("L", 0), ("R", 1), ("B", 0)] if v % 2 == 0 else [("R", 0), ("L", 1), ("T", 1)]
    for s, m in socks:
        r.door(s, m)
        if s in "LR" and m == 0:
            r.ledge(s, 0, 5)
    r.fill(1, 1, 4, 2).fill(27, 1, 30, 3)
    r.plat(8, 14, 12).plat(18, 24, 9).plat(3, 7, 14)
    r.mark(21, 8, "e")
    r.mark(12, 11, "N") if v % 3 == 2 else r.mark(23, 16, "E")
    r.mark(11, 16, "E") if v % 3 != 2 else r.mark(20, 16, "E")
    if v % 2:
        r.plat(20, 24, 13)
        r.mark(16, 4, "F")
    return r


def arena_cave(th, v=0):
    r = Room("arena", 3, 2, weight=1.2)
    if v % 2 == 0:
        r.door("L", 1).door("R", 1).door("T", 1)
    else:
        r.door("L", 0).door("R", 1).door("B", 1)
        r.ledge("L", 0, 7)
    r.plat(8, 13, 13).plat(34, 39, 13)
    r.plat(18, 29, 10)
    r.plat(4, 8, 7).plat(39, 43, 7) if v % 2 == 0 else r.plat(40, 44, 9)
    r.mark(23, 9, "e" if v % 3 else "N")
    r.mark(37, 12, "e")
    r.mark(10, 16, "E").mark(36, 16, "E")
    if v % 3 == 1:
        r.plat(*th.pool_span(19, 23), 16, th.pool())
    r.mark(24, 4, "F")
    return r


def bridge_cave(th, v=0):
    r = Room("bridge", 3, 2)
    r.door("L", 0).door("R", 0).door("B", 1)
    rect(r.g, 1, 8, 6, 8, "#")
    rect(r.g, 41, 8, 46, 8, "#")
    xs = (9, 17, 25, 33) if v == 0 else (10, 19, 28, 36)
    for a in xs:
        r.plat(a, a + 4, 8)
    rect(r.g, 4, 16, 43, 16, th.pool())
    r.plat(3, 6, 13).plat(41, 44, 13).plat(20, 26, 12)
    r.mark(xs[1] + 2, 7, "e")
    r.mark(30, 3, "F")
    r.mark(xs[2] + 2, 7, "E")
    return r


def shaft_cave(th, v=0):
    r = Room("shaft", 1, 3)
    r.door("T", 0).door("B", 0)
    side = "L" if v % 2 == 0 else "R"
    r.door(side, 1)
    r.ledge(side, 1, 4)
    for i, y in enumerate(range(4, 26, 3)):
        if i % 2 == 0:
            r.plat(2, 6, y)
        else:
            r.plat(9, 13, y)
    r.mark(8, 11 + v, "F")
    return r


def climb_cave(th, v=0):
    r = Room("climb", 1, 2)
    r.door("L", 0).door("R", 0).door("L", 1).door("R", 1).door("B", 0)
    rect(r.g, 1, 8, 4, 8, "#")
    rect(r.g, 11, 8, 14, 8, "#")
    r.plat(3, 6, 11 + v).plat(9, 12, 14)
    return r


def nook_cave(th, v=0):
    r = Room("nook", 1, 1)
    r.door("L", 0) if v % 2 == 0 else r.door("R", 0)
    r.fill(1, 1, 14, 1).fill(10, 2, 14, 3)
    r.plat(5, 8, 5)
    r.mark(12 if v % 2 == 0 else 3, 7, "C")
    return r


def secret_cave(th, v=0):
    r = Room("secret", 1, 1)
    r.door("R", 0) if v % 2 == 0 else r.door("L", 0)
    r.fill(1, 1, 14, 2)
    col = 12 if v % 2 == 0 else 3
    for y in range(3, 8):
        r.put(col, y, "S")
    r.mark(3 if v % 2 == 0 else 12, 7, "C")
    if v >= 2:
        r.plat(6, 8, 7, "^")
    return r


def gauntlet_cave(th, v=0):
    r = Room("gauntlet", 3, 1)
    r.door("L", 0).door("R", 0)
    rect(r.g, 4, 7, 43, 7, th.haz)
    r.fill(1, 1, 46, 1 + v % 2)
    for i, x in enumerate(range(4, 42, 5)):
        r.plat(x, x + 2, 5 if i % 2 == 0 else 6)
    return r


def fork_cave(th, v=0):
    r = Room("fork", 3, 2)
    if v % 2 == 0:
        socks = [("L", 0), ("R", 0), ("L", 1), ("R", 1), ("B", 1), ("T", 1)]
    else:
        socks = [("L", 0), ("L", 1), ("R", 1), ("B", 0), ("B", 2), ("T", 1)]
    for s, m in socks:
        r.door(s, m)
    rect(r.g, 1, 8, 7, 8, "#")
    rect(r.g, 40, 8, 46, 8, "#")
    rect(r.g, 15, 8, 32, 8, "#")
    r.plat(9, 13, 8).plat(34, 38, 8)
    r.mark(24, 7, "H")
    r.mark(3, 16, "G").mark(44, 16, "G").mark(22, 16, "G").mark(44, 7, "G")
    r.plat(18, 22, 13)
    return r


def altar_cave(th, v=0):
    """Closed shrine; the B is near the middle so the junction can sit right below."""
    r = Room("altar", 2, 1)
    r.door("L", 0).door("R", 0).door("B", 1 if v % 2 == 0 else 0)
    if v % 3 == 0:
        r.fill(10, 7, 20, 7)
        r.mark(15, 6, "H")
        r.fill(1, 1, 31, 1)
    elif v % 3 == 1:
        r.fill(11, 1, 20, 2)
        r.fill(14, 6, 17, 7)
        r.mark(15, 5, "H")
    else:
        r.fill(1, 1, 5, 3).fill(26, 1, 30, 3)
        r.plat(12, 19, 5)
        r.mark(15, 7, "H")
    return r


def junction_cave(th, v=0):
    r = Room("junction", 4, 1, mirror=False)
    for k in range(4):
        r.door("T", k)
    r.door("L", 0).door("R", 0).door("B", 1).door("B", 2)
    if v == 0:
        for a in (6, 25, 46):
            r.plat(*th.pool_span(a, a + 8), 7, th.pool())
    else:
        r.fill(14, 6, 17, 7).fill(46, 6, 49, 7)
        r.plat(28, 35, 4)
    return r


def lairgate_cave(th, v=0):
    r = Room("lairgate", 2, 2)
    r.door("L", 0).door("T", 0)
    r.ledge("L", 0, 7)
    r.plat(9, 13, 11).plat(17, 21, 14)
    r.mark(6, 16, "H").mark(24, 16, "L")
    if v:
        r.fill(27, 1, 30, 6)
    return r
