#!/usr/bin/env python3
"""Writes the Кощеево царство template library assets/data/room_templates_koschei.json
(LD-2 «Свет сковывает», LD-3 «Дубовая тропа», level-designer TZ 2026-11-29; GD-06).

Dry rectangles, chains and bone symmetry (bestiary §3.5); rooms drawn with
lib_build's kit, not copied from the Swamp. New legend:

  Y  светец (Svetets, a Brazier): a hit or a Flare lights it for svetets_time s,
     its light radius svetets_r px. A marker on the floor.
  Q  решётка: solid while dark, open while a lit svetets is within its radius.
     The jump model computes `reach` with Q open and `reach_dark` with Q shut;
     `dark_cut` lists markers (L) cut off while shut.
  T  место Истукана: a statue stands here; inside a lit svetets' light it is frozen.
  M  цепной маятник: a chain pendulum hung from this cell (period 2.4 s, damage x1.2).
  o, a, w  the oak trail's chest on the oak, the hare's start, the duck's pond (LD-3).

Rules checked here: every gauntlet and 2 of 3 arenas hold a Y; every Q column
has a Y on each side within svetets reach (5 cells across, 4 up or down), so
the gate can be opened from whichever side the hero comes; the lair gate is
behind a grate, so a level with no svetets lit has its lair shut.

Usage: python3 tools/level-proto/export_koschei.py <repo_root>
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_build import Lib, canvas, door, rect, row, put, ceiling, ledge  # noqa: E402

L = Lib("ko", oneway="=r", hazard="^", gates="Q")

LEGEND = {
    "#": "твердь (сухой камень)", ".": "пусто", "=": "полка (ловит сверху, вниз+прыжок сквозь)",
    "^": "костяные шипы", "D": "гнездо (проём на краю)", "E": "стая (центр на полу)", "F": "летун",
    "C": "сундук", "S": "ломкая стена", "H": "капище / родник / идол", "G": "врата тропы (только fork)",
    "K": "место витязя", "P": "старт героя (только entry)", "L": "дверь логова (только lairgate)",
    "O": "крюк для аркана", "Z": "печать (где стоит герой)", "X": "заслон печати (твердь, пока закрыта)",
    "W": "будущая полка (пусто, пока печать закрыта)", "V": "закрома (богатый сундук)",
    "Y": "светец (удар или Вспышка зажигает на время)",
    "Q": "решётка (твердь, пока светец не горит; проход, пока рядом горит светец)",
    "T": "место Истукана (в свете светца замирает)",
    "M": "цепной маятник (подвес)",
    "o": "сундук на дубе (Дубовая тропа)", "a": "заяц (Дубовая тропа)", "w": "утиный омут (Дубовая тропа)",
}


def gate(g, x, top, bottom):
    """A grate column at x: solid wall from `top` down to bottom-4, Q on the 4
    cells above the floor row `bottom`+1."""
    rect(g, x, top, x, bottom - 4, "#")
    rect(g, x, bottom - 3, x, bottom, "Q")


def both(a, b):
    return {a: [b], b: [a]}


def sym(g, y, x0, x1, ch="="):
    """Row piece and its mirror across the room's middle (bone symmetry)."""
    W = len(g[0])
    row(g, y, x0, x1, ch)
    row(g, y, W - 1 - x1, W - 1 - x0, ch)


# ================================================================ entry
g = canvas(2, 1)
door(g, "R", 0)
rect(g, 8, 1, 9, 3)
rect(g, 22, 1, 23, 3)
row(g, 5, 13, 18)
put(g, 3, 7, "P")
L.add("entry_01", "Вход: кладовые ворота", "entry", g, notes="тихий старт; две колонны свисают с потолка")

g = canvas(2, 1)
door(g, "R", 0)
rect(g, 1, 6, 10, 7)
ceiling(g, 1)
row(g, 4, 14, 17)
put(g, 4, 5, "P")
L.add("entry_02", "Вход: костяной порог", "entry", g, notes="старт на пороге, спуск в залы")

# ================================================================ corr (кладовые коридоры)
g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
ceiling(g, 2)
rect(g, 10, 3, 10, 4)
rect(g, 21, 3, 21, 4)
put(g, 15, 3, "M")
put(g, 6, 7, "E")
put(g, 25, 7, "E")
L.add("corr_01", "Кладовой коридор", "corr", g, need=both("L0", "R0"), notes="симметричные столбы, маятник посредине")

g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
gate(g, 16, 1, 7)
put(g, 12, 7, "Y")
put(g, 20, 7, "Y")
put(g, 5, 7, "E")
put(g, 27, 7, "E")
row(g, 4, 4, 8)
row(g, 4, 24, 28)
L.add("corr_02", "Решётчатый проход", "corr", g, need=both("L0", "R0"),
      notes="решётка посредине; светец по обе стороны — ударь или Вспышкой")

g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
rect(g, 13, 6, 18, 7)
put(g, 9, 1, "M")
put(g, 22, 1, "M")
put(g, 15, 5, "T")
put(g, 4, 7, "E")
L.add("corr_03", "Цепной ход", "corr", g, need=both("L0", "R0"), notes="два маятника над ходом, Истукан на возвышении")

g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
ceiling(g, 1)
gate(g, 10, 2, 7)
gate(g, 21, 2, 7)
put(g, 6, 7, "Y")
put(g, 14, 7, "Y")
put(g, 17, 7, "Y")
put(g, 25, 7, "Y")
put(g, 15, 7, "E")
L.add("corr_04", "Склеп-галерея", "corr", g, need=both("L0", "R0"), notes="две решётки, четыре светца, драка между ними")

# ================================================================ bridge
g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
rect(g, 3, 6, 44, 7)
for a, b in ((9, 14), (21, 26), (33, 38)):
    rect(g, a, 6, b, 7, ".")
    row(g, 7, a, b, "^")
    row(g, 6, a, b, "=")
put(g, 17, 5, "Y")
put(g, 30, 5, "T")
put(g, 6, 5, "E")
put(g, 41, 5, "E")
put(g, 24, 1, "M")
L.add("bridge_01", "Костяной мост", "bridge", g, need=both("L0", "R0"), notes="полки над костяными шипами, Истукан на опоре")

# ================================================================ shaft
g = canvas(1, 3)
door(g, "T", 0)
door(g, "L", 1)
door(g, "B", 0)
ledge(g, "L", 1, 4)
row(g, 2, 6, 9)
for y in (5, 11, 17, 23):
    row(g, y, 6, 9)
for y in (8, 14, 20):
    row(g, y, 1, 4)
    row(g, y, 11, 14)
put(g, 7, 12, "F")
L.add("shaft_01", "Костяной колодец", "shaft", g, need={"T0": ["L1", "B0"], "L1": ["B0"], "B0": ["L1", "T0"]},
      notes="симметричные полки: середина и края через одну")

g = canvas(1, 3)
door(g, "T", 0)
door(g, "L", 1)
door(g, "B", 0)
ledge(g, "L", 1, 4)
row(g, 2, 4, 8)
for y, x0 in ((5, 7), (8, 2), (11, 10), (14, 2), (17, 10), (20, 2), (23, 10)):
    row(g, y, x0, x0 + 4)
put(g, 3, 13, "Y")
put(g, 12, 4, "M")
L.add("shaft_02", "Цепная шахта", "shaft", g, need={"T0": ["L1", "B0"], "L1": ["B0"], "B0": ["L1", "T0"]},
      notes="зигзаг, светец у бокового входа")

# ================================================================ arena
g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
sym(g, 13, 6, 11)
sym(g, 10, 15, 19)
row(g, 7, 21, 26)
put(g, 10, 16, "Y")
put(g, 37, 16, "Y")
put(g, 16, 16, "T")
put(g, 31, 16, "T")
put(g, 23, 16, "E")
put(g, 23, 6, "F")
put(g, 23, 12, "K")
L.add("arena_01", "Зал двух светцов", "arena", g, weight=1.2, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="два Истукана у светцов: зажги — замрут")

g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
rect(g, 20, 14, 27, 16)
put(g, 23, 13, "Y")
sym(g, 11, 8, 13)
put(g, 15, 1, "M")
put(g, 32, 1, "M")
put(g, 8, 16, "E")
put(g, 39, 16, "E")
put(g, 23, 6, "F")
L.add("arena_02", "Цепная палата", "arena", g, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="светец на помосте посредине, маятники по краям")

g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
sym(g, 14, 4, 9)
sym(g, 11, 12, 17)
row(g, 8, 21, 26)
rect(g, 22, 15, 25, 16)
put(g, 12, 16, "E")
put(g, 35, 16, "E")
put(g, 23, 5, "F")
L.add("arena_03", "Темница", "arena", g, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="без светца: только оберег и Вспышка")

# ================================================================ hall
g = canvas(2, 2)
door(g, "R", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 0)
ledge(g, "R", 0, 10)
row(g, 8, 12, 20)
rect(g, 3, 15, 28, 16)
row(g, 12, 4, 8)
row(g, 10, 9, 11)
row(g, 12, 22, 27)
put(g, 25, 7, "C")
put(g, 16, 7, "Y")
put(g, 6, 14, "E")
put(g, 24, 14, "T")
L.add("hall_01", "Казна Кощея", "hall", g, need={"R0": ["L1", "R1"], "L1": ["R0", "R1"], "R1": ["R0", "L1"], "T0": ["L1", "R1"]},
      notes="полка с сундуком и светцом над нижним залом")

g = canvas(2, 2)
door(g, "L", 0)
door(g, "R", 1)
door(g, "B", 0)
door(g, "T", 1)
ledge(g, "L", 0, 6)
row(g, 8, 7, 12)
row(g, 11, 14, 19)
row(g, 13, 22, 27)
row(g, 5, 20, 25)
rect(g, 13, 16, 18, 16)
put(g, 23, 4, "C")
put(g, 15, 15, "Y")
put(g, 4, 16, "T")
put(g, 26, 16, "E")
L.add("hall_02", "Склеп ярусами", "hall", g, need={"L0": ["R1", "B0"], "R1": ["L0", "B0"], "B0": ["R1"], "T1": ["R1", "B0"]},
      notes="два яруса; светец на гробнице посредине")

g = canvas(2, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 0)
sym(g, 12, 4, 9)
row(g, 9, 11, 20)
for x in (7, 13, 19, 25):
    rect(g, x, 15, x + 1, 16)
put(g, 9, 1, "M")
put(g, 22, 1, "M")
put(g, 4, 16, "E")
put(g, 27, 16, "E")
L.add("hall_03", "Палата саркофагов", "hall", g, need={"L1": ["R1"], "R1": ["L1"], "T0": ["L1", "R1"]},
      notes="ряд саркофагов, маятники над полкой")

# ================================================================ climb
g = canvas(1, 2)
door(g, "L", 0)
door(g, "R", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "B", 0)
ledge(g, "L", 0, 3)
ledge(g, "R", 0, 3)
row(g, 11, 6, 9)
row(g, 14, 2, 4)
row(g, 14, 11, 13)
L.add("climb_01", "Костяная лестница", "climb", g,
      need={"L1": ["L0", "R0"], "R1": ["L0", "R0"], "L0": ["R0", "L1", "R1"], "R0": ["L0", "L1", "R1"]},
      notes="симметричный подъём на модуль")

# ================================================================ nook / secret
g = canvas(1, 1)
door(g, "L", 0)
ceiling(g, 2, 6, 14)
rect(g, 9, 6, 14, 7)
put(g, 12, 5, "C")
put(g, 4, 7, "Y")
L.add("nook_01", "Кладовая ниша", "nook", g, notes="тупик с сундуком и светцом")

g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 2)
for y in range(3, 8):
    put(g, 11, y, "S")
row(g, 7, 5, 8, "^")
put(g, 2, 7, "C")
L.add("secret_01", "Тайник в стене склепа", "secret", g, notes="за ломкой стеной шипы и сундук")

g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 1)
for y in range(2, 8):
    put(g, 12, y, "S")
rect(g, 1, 5, 3, 7)
put(g, 2, 4, "C")
put(g, 7, 7, "T")
L.add("secret_02", "Схрон Истукана", "secret", g, notes="сундук стережёт Истукан")

# ================================================================ gauntlet
g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
gate(g, 16, 1, 7)
gate(g, 31, 1, 7)
for x in (12, 20, 27, 35):
    put(g, x, 7, "Y")
row(g, 7, 4, 9, "^")
row(g, 7, 38, 43, "^")
row(g, 5, 4, 9)
row(g, 5, 38, 43)
put(g, 23, 1, "M")
L.add("gauntlet_01", "Две решётки", "gauntlet", g, need=both("L0", "R0"),
      notes="испытание: светцы гаснут, решётки закрываются — успей пройти")

g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
row(g, 7, 4, 43, "^")
for x0 in (5, 12, 19, 26, 33, 40):
    row(g, 5, x0, x0 + 2)
put(g, 6, 4, "Y")
put(g, 27, 4, "Y")
put(g, 20, 4, "T")
put(g, 41, 4, "T")
put(g, 16, 1, "M")
put(g, 30, 1, "M")
L.add("gauntlet_02", "Костяная гать", "gauntlet", g, need=both("L0", "R0"),
      notes="пол из шипов, прыжки по полкам; Истуканы стоят на полках")

# ================================================================ fork
g = canvas(3, 2)
door(g, "T", 1)
door(g, "L", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "B", 0)
door(g, "B", 2)
ledge(g, "L", 0, 4)
row(g, 8, 5, 12)
rect(g, 13, 8, 34, 8)
row(g, 8, 35, 42)
sym(g, 12, 6, 11)
row(g, 13, 20, 27)
put(g, 23, 7, "H")
for x in (2, 5, 36, 45):
    put(g, x, 16, "G")
L.add("fork_01", "Распутье у трона", "fork", g, need={"T1": ["L1", "R1", "B0", "B2"], "L0": ["L1", "R1", "B0", "B2"]},
      notes="пустой трон на верхней площадке; G = врата троп")

g = canvas(3, 2)
door(g, "T", 1)
door(g, "L", 0)
door(g, "R", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "B", 1)
ledge(g, "L", 0, 5)
ledge(g, "R", 0, 5)
row(g, 8, 6, 15)
rect(g, 16, 8, 31, 8)
row(g, 8, 32, 41)
sym(g, 12, 10, 14)
put(g, 23, 7, "H")
for x in (3, 19, 44):
    put(g, x, 16, "G")
L.add("fork_02", "Развилка цепей", "fork", g, need={"T1": ["L1", "R1", "B1"], "L0": ["L1", "R1", "B1"], "R0": ["L1", "R1", "B1"]},
      notes="выходы врозь, симметрия")

# ================================================================ altar
g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
door(g, "B", 1)
rect(g, 10, 7, 19, 7)
sym(g, 4, 4, 7)
put(g, 15, 6, "H")
put(g, 7, 7, "Y")
L.add("altar_01", "Капище в казне", "altar", g, need={"L0": ["R0", "B1"], "R0": ["L0", "B1"], "B1": ["L0", "R0"]},
      notes="награда на гробовой плите; светец рядом")

# ================================================================ junction (not mirrored)
g = canvas(4, 1)
for m in range(4):
    door(g, "T", m)
door(g, "L", 0)
door(g, "R", 0)
door(g, "B", 1)
door(g, "B", 2)
rect(g, 4, 7, 12, 7)
rect(g, 51, 7, 59, 7)
row(g, 4, 28, 35)
put(g, 31, 3, "Y")
L.add("junction_01", "Сход в подземелье", "junction", g, mirror=False,
      need={"T0": ["L0", "R0", "B1", "B2"], "T1": ["L0", "R0", "B1", "B2"], "T2": ["L0", "R0", "B1", "B2"],
            "T3": ["L0", "R0", "B1", "B2"], "L0": ["R0", "B1", "B2"], "R0": ["L0", "B1", "B2"]},
      notes="узел: сюда падают тропы")

# ================================================================ lairgate (behind a grate)
g = canvas(2, 2)
door(g, "T", 0)
door(g, "L", 0)
ledge(g, "L", 0, 7)
row(g, 11, 10, 14)
row(g, 14, 2, 6)
gate(g, 19, 1, 16)
put(g, 7, 16, "H")
put(g, 15, 16, "Y")
put(g, 23, 16, "Y")
put(g, 26, 16, "L")
L.add("lairgate_01", "Решётка Кощея", "lairgate", g, need={"T0": ["L0"]},
      notes="логово за решёткой: без светца дверь не открыть; H — последний родник")

# ================================================================ seals
g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 1)
for y in range(2, 8):
    put(g, 6, y, "X")
put(g, 2, 7, "V")
put(g, 10, 7, "Z")
L.add("seal_moroc_01", "Печать Мороки в склепе", "seal", g, extra={"seal": "moroc"})

g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 1)
rect(g, 1, 2, 3, 2)
for y in range(2, 8):
    put(g, 5, y, "X")
put(g, 2, 7, "V")
put(g, 9, 7, "Z")
L.add("seal_curse_stone_01", "Проклятый камень казны", "seal", g, extra={"seal": "curse_stone"})

# ================================================================ LD-3 «Дубовая тропа» (kind secret_trail, tier 5)
g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
door(g, "T", 0)
door(g, "T", 1)
rect(g, 14, 6, 17, 7)
put(g, 15, 5, "o")
row(g, 3, 4, 8)
row(g, 3, 23, 27)
L.add("trail_oak", "Дуб на цепях", "secret_trail", g, tier_min=5, need={"L0": ["R0"], "R0": ["L0"], "T0": ["L0", "R0"], "T1": ["L0", "R0"]},
      notes="сундук на дубе: шесть ударов — выпустит зайца", extra={"step": "chest"})

g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
put(g, 6, 7, "a")
row(g, 5, 12, 15)
row(g, 5, 20, 23)
L.add("trail_hare", "Заячья гоньба", "secret_trail", g, tier_min=5, need=both("L0", "R0"),
      notes="заяц бежит к дальнему краю: догони и ударь", extra={"step": "hare"})

g = canvas(2, 2)
door(g, "L", 0)
door(g, "R", 0)
door(g, "B", 0)
door(g, "B", 1)
ledge(g, "L", 0, 5)
ledge(g, "R", 0, 5)
row(g, 8, 6, 9)
row(g, 8, 22, 25)
row(g, 11, 12, 19)
row(g, 14, 4, 8)
row(g, 14, 23, 27)
put(g, 15, 16, "w")
L.add("trail_duck", "Утиный омут", "secret_trail", g, tier_min=5,
      need={"L0": ["R0", "B0", "B1"], "R0": ["L0", "B0", "B1"]},
      notes="утка летает синусом над омутом; сбитая роняет яйцо", extra={"step": "duck"})


def check_light(out):
    """Problems of the light rules (see the module doc)."""
    probs = []
    arenas_y = 0
    for t in out["templates"]:
        grid = t["grid"]
        flat = "".join(grid)
        if t["kind"] == "gauntlet" and "Y" not in flat:
            probs.append(f"{t['id']}: gauntlet without a svetets")
        if t["kind"] == "arena" and "Y" in flat:
            arenas_y += 1
        ys = [(x, y) for y, r in enumerate(grid) for x, c in enumerate(r) if c == "Y"]
        cols = {}
        for y, r in enumerate(grid):
            for x, c in enumerate(r):
                if c == "Q":
                    cols.setdefault(x, []).append(y)
        for x, rows_ in cols.items():
            yc = sum(rows_) / len(rows_)
            left = any(0 < x - yx <= 5 and abs(yy - max(rows_)) <= 4 for yx, yy in ys)
            right = any(0 < yx - x <= 5 and abs(yy - max(rows_)) <= 4 for yx, yy in ys)
            if not (left and right) and not (t["kind"] == "lairgate" and left):
                probs.append(f"{t['id']}: grate at x={x} y~{yc:.0f} lacks a svetets on both sides")
        if "Q" in flat and "reach_dark" not in t:
            probs.append(f"{t['id']}: grate without reach_dark")
    if arenas_y < 2:
        probs.append(f"only {arenas_y} arenas hold a svetets (want 2 of 3)")
    lg = [t for t in out["templates"] if t["kind"] == "lairgate"]
    if not all("L" in t.get("dark_cut", []) for t in lg):
        probs.append("a lair gate stays open in the dark")
    return probs


def main():
    repo = sys.argv[1] if len(sys.argv) > 1 else "."
    path = os.path.join(repo, "assets/data/room_templates_koschei.json")
    note = ("Библиотека заготовок Кощеева царства (LD-2, LD-3, GD-06). Пишется tools/level-proto/export_koschei.py: "
            "сухие прямоугольники, цепи, симметрия; светцы Y, решётки Q, места Истукана T, маятники M, "
            "Дубовая тропа (kind secret_trail: o, a, w). reach — решётки открыты (светцы горят), reach_dark — закрыты. "
            "Клетка 40 px, модуль 16x9 клеток, grid: строка 0 сверху.")
    # LR-50/51: rooms under the open sky from tools/level-proto/room_kit.py.
    import export_world as EW
    kit_problems = EW.build(EW.KO, EW.KOSCHEI_OPEN, L)
    LEGEND.update({k: v for k, v in EW.NEW_LEGEND.items() if k not in LEGEND})
    out, problems = L.export(path, note, LEGEND)
    problems += kit_problems
    # Two-way rooms (owner 2026-11-30): every socket reaches every other one.
    import json
    import two_way
    problems += [f"{tid}: one-way {left[:4]}" for tid, left in two_way.fix_file(path, two_way.lib_for("koschei"))]
    import mob_marks
    mob_marks.apply(path)  # LR-14: lone mobs on the ledges of the older cave rooms
    out = json.load(open(path, encoding="utf-8"))
    problems += check_light(out)
    for p in problems:
        print("PROBLEM", p)
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
