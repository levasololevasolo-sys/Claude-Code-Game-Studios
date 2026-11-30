#!/usr/bin/env python3
"""Writes the Калинов мост template library assets/data/room_templates_bridge.json
(LD-1, level-designer TZ 2026-11-29; GD-06).

New rooms drawn with lib_build's kit, not a recolour of the Swamp: stone piers
over the fire river Смородина, crumbling spans and fire vents. New legend:

  R  рушащийся пролёт: holds like `=`, cracks bridge_crack s after a touch,
     falls bridge_fall s later, is back bridge_return s after (tuning.json level.bridge_*).
     In the reach model it is a platform.
  f  огонь Смородины on the bottom edge: fire_dmg_frac of max hp and the hero
     is put back on the last solid ledge (like falling on thorns). Void in the reach model.
  j  жаровая отдушина (a marker on the floor): a fire column vent_h_cells tall,
     cycle vent_cycle s with a vent_warn s telegraph. Passable in the reach model.
  U  ориентир «Щит героя» (background prop, no mechanic; the hall landmark,
     at most once a level, tier_min 4).

Safe nodes (entry, fork, altar, lairgate, junction) hold no R, f or j.
Every room is checked with the gen_map jump model and its `need` reach.

Usage: python3 tools/level-proto/export_bridge.py <repo_root>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_build import Lib, canvas, door, rect, row, put, ceiling, ledge, MW, MH  # noqa: E402

L = Lib("br", oneway="=Rr", hazard="^f")

LEGEND = {
    "#": "твердь (камень опор)", ".": "пусто", "=": "настил (ловит сверху, вниз+прыжок сквозь)",
    "R": "рушащийся пролёт (держит как настил, трещит и падает, потом возвращается)",
    "f": "огонь Смородины (нижняя кромка: урон и возврат на уступ)",
    "j": "жаровая отдушина (столб огня по циклу, с телеграфом)",
    "U": "ориентир «Щит героя» (фон-предмет)",
    "^": "шипы", "D": "гнездо (проём на краю)", "E": "стая (центр на полу)", "F": "летун",
    "C": "сундук", "S": "ломкая стена", "H": "капище / родник / идол", "G": "врата тропы (только fork)",
    "K": "место витязя", "P": "старт героя (только entry)", "L": "дверь логова (только lairgate)",
    "O": "крюк для аркана", "Z": "печать (где стоит герой)", "X": "заслон печати (твердь, пока закрыта)",
    "W": "будущий настил (пусто, пока печать закрыта)", "V": "закрома (богатый сундук)",
}


def deck(g, top, x0, x1, pits, bottom=None):
    """Stone piers from row `top` down to `bottom` (default the room's last inner
    row) over x0..x1, broken by pits [(a, b, span)]: air down to the fire row,
    `f` on the bottom row, `span` ('R', '=' or None) across the top row."""
    H = len(g)
    bottom = H - 2 if bottom is None else bottom
    rect(g, x0, top, x1, bottom, "#")
    for a, b, span in pits:
        rect(g, a, top, b, bottom, ".")
        row(g, bottom, a, b, "f")
        if span:
            row(g, top, a, b, span)


def both(a, b):
    return {a: [b], b: [a]}


# ================================================================ entry (safe)
g = canvas(2, 1)
door(g, "R", 0)
rect(g, 1, 1, 6, 2)
rect(g, 10, 6, 14, 7)
row(g, 4, 17, 21, "=")
rect(g, 24, 7, 26, 7)
put(g, 3, 7, "P")
L.add("entry_01", "Вход: обломок перил", "entry", g, notes="тихий старт у края моста, обломок перил — первая ступень")

g = canvas(2, 1)
door(g, "R", 0)
rect(g, 1, 6, 11, 7)
ceiling(g, 2, 1, 9)
rect(g, 15, 7, 17, 7)
row(g, 4, 20, 24, "=")
put(g, 4, 5, "P")
L.add("entry_02", "Вход: опорный камень", "entry", g, notes="старт на камне опоры; спуск на настил моста")

# ================================================================ corr
g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 6, 3, 28, [(9, 13, "R"), (19, 22, None)])
put(g, 6, 5, "E")
put(g, 25, 5, "E")
put(g, 16, 2, "F")
L.add("corr_01", "Обгорелый настил", "corr", g, need=both("L0", "R0"),
      notes="пролёт R над огнём и короткий провал — прыжком")

g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
ceiling(g, 2)
deck(g, 6, 3, 28, [(8, 11, None), (20, 23, None)])
put(g, 15, 5, "j")
put(g, 5, 5, "E")
put(g, 26, 5, "E")
L.add("corr_02", "Под цепями", "corr", g, need=both("L0", "R0"),
      notes="низкий свод в цепях, отдушина посреди опоры")

g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 6, 3, 28, [(7, 24, "=")])
rect(g, 13, 6, 17, 7)
row(g, 6, 13, 17, "#")
row(g, 3, 9, 12, "=")
row(g, 3, 19, 22, "=")
put(g, 15, 5, "E")
put(g, 5, 5, "E")
L.add("corr_03", "Настил на сваях", "corr", g, need=both("L0", "R0"),
      notes="длинный настил над Смородиной, свая посредине, полки над головой")

# ================================================================ bridge (main kind)
g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 6, 3, 44, [(9, 15, "R"), (23, 29, "R"), (37, 41, "=")])
put(g, 19, 5, "j")
put(g, 6, 5, "E")
put(g, 33, 5, "E")
put(g, 26, 2, "F")
L.add("bridge_01", "Пролёты над Смородиной", "bridge", g, weight=1.3, need=both("L0", "R0"),
      notes="три пролёта: два рушатся, отдушина на средней опоре")

g = canvas(3, 2)
door(g, "L", 0)
door(g, "R", 0)
door(g, "B", 1)
ledge(g, "L", 0, 3)
ledge(g, "R", 0, 3)
row(g, 8, 4, 6, "#")
row(g, 8, 7, 14, "R")
rect(g, 15, 8, 18, 15)
row(g, 8, 19, 28, "R")
rect(g, 29, 8, 32, 15)
row(g, 8, 33, 40, "=")
row(g, 8, 41, 43, "#")
row(g, 16, 1, 14, "f")
row(g, 16, 33, 46, "f")
rect(g, 29, 16, 32, 16)
rect(g, 15, 16, 18, 16)
row(g, 12, 35, 39, "=")
put(g, 10, 7, "E")
put(g, 36, 7, "E")
put(g, 24, 4, "F")
L.add("bridge_02", "Провал пролёта", "bridge", g, weight=1.1,
      need={"L0": ["R0", "B1"], "R0": ["L0", "B1"]},
      notes="верхний настил с рушащимися пролётами; провалишься между опорами — в пролом вниз, мимо — в огонь")

g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 6, 3, 44, [(6, 12, "R"), (15, 20, "R"), (27, 32, "R"), (35, 41, "R")])
put(g, 24, 5, "j")
row(g, 3, 13, 15, "=")
row(g, 3, 32, 34, "=")
put(g, 23, 5, "E")
put(g, 14, 2, "F")
L.add("bridge_03", "Рассыпной мост", "bridge", g, need=both("L0", "R0"),
      notes="узкие каменные островки, между ними рушащиеся звенья; бег без остановки")

g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
deck(g, 15, 3, 44, [(8, 14, "R"), (20, 27, "="), (33, 39, "R")])
row(g, 11, 4, 8, "=")
row(g, 11, 39, 43, "=")
row(g, 6, 14, 19, "=")
row(g, 6, 28, 33, "=")
put(g, 17, 14, "j")
put(g, 30, 14, "j")
put(g, 5, 14, "E")
put(g, 42, 14, "E")
put(g, 23, 9, "F")
L.add("bridge_04", "Опоры под дымом", "bridge", g, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="падение сверху на средний настил; две отдушины на опорах")

g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 6, 3, 44, [(7, 40, "R")])
rect(g, 16, 6, 18, 7)
rect(g, 29, 6, 31, 7)
row(g, 6, 16, 18, "#")
row(g, 6, 29, 31, "#")
row(g, 3, 9, 14, "=")
row(g, 3, 21, 26, "=")
row(g, 3, 33, 38, "=")
put(g, 24, 2, "E")
put(g, 4, 5, "E")
L.add("bridge_05", "Цепи Горыныча", "bridge", g, need=both("L0", "R0"),
      notes="низ: рушащийся пролёт меж свай; верх: настил на цепях — две дороги")

# ================================================================ shaft
g = canvas(1, 3)
door(g, "T", 0)
door(g, "L", 1)
door(g, "B", 0)
ledge(g, "L", 1, 4)
row(g, 3, 1, 4, "=")
row(g, 6, 9, 14, "=")
row(g, 10, 1, 5, "=")
row(g, 13, 10, 14, "=")
row(g, 20, 1, 5, "R")
row(g, 23, 10, 14, "=")
row(g, 16, 10, 14, "R")
put(g, 12, 12, "F")
L.add("shaft_01", "Пролом в опоре", "shaft", g, need={"T0": ["L1", "B0"], "L1": ["B0"]},
      notes="колодец внутри опоры; часть уступов — рушащиеся обломки")

g = canvas(1, 3)
door(g, "T", 0)
door(g, "L", 1)
door(g, "B", 0)
ledge(g, "L", 1, 4)
row(g, 2, 4, 8, "=")
for y, x0 in ((5, 7), (8, 2), (11, 10), (14, 2), (17, 10), (20, 2), (23, 10)):
    row(g, y, x0, x0 + 4, "=")
put(g, 12, 16, "E")
L.add("shaft_02", "Дымоход", "shaft", g, need={"T0": ["L1", "B0"], "L1": ["B0"], "B0": ["L1", "T0"]},
      notes="зигзаг полок: вверх и вниз")

# ================================================================ arena
g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
deck(g, 15, 3, 44, [(10, 15, "R"), (32, 37, "R")])
row(g, 11, 6, 10, "=")
row(g, 11, 20, 27, "=")
row(g, 11, 37, 41, "=")
row(g, 7, 13, 17, "=")
row(g, 7, 30, 34, "=")
put(g, 23, 14, "j")
put(g, 6, 14, "E")
put(g, 41, 14, "E")
put(g, 24, 4, "F")
put(g, 24, 10, "K")
L.add("arena_01", "Площадь у отдушины", "arena", g, weight=1.2, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="главная арена моста: пролёты по краям, отдушина в центре")

g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
rect(g, 3, 15, 44, 16)
row(g, 16, 18, 29, "f")
rect(g, 18, 15, 29, 15, ".")
row(g, 15, 18, 29, "R")
row(g, 12, 6, 11, "=")
row(g, 12, 36, 41, "=")
row(g, 9, 14, 19, "=")
row(g, 9, 28, 33, "=")
put(g, 8, 14, "j")
put(g, 39, 14, "j")
put(g, 12, 14, "E")
put(g, 35, 14, "E")
put(g, 23, 6, "F")
L.add("arena_02", "Обрушенный круг", "arena", g, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="середина арены — рушащийся пролёт над огнём, по краям отдушины")

g = canvas(3, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 1)
row(g, 13, 8, 14, "=")
row(g, 13, 33, 39, "=")
row(g, 10, 18, 29, "=")
rect(g, 22, 14, 25, 16)
put(g, 16, 16, "j")
put(g, 31, 16, "j")
put(g, 10, 16, "E")
put(g, 37, 16, "E")
put(g, 23, 6, "F")
L.add("arena_03", "Сторожевая площадка", "arena", g, need={"L1": ["R1"], "R1": ["L1"], "T1": ["L1", "R1"]},
      notes="целая площадка на опоре: тумба посредине, настилы ярусом")

# ================================================================ hall
g = canvas(2, 2)
door(g, "R", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 0)
ledge(g, "R", 0, 10)
row(g, 8, 12, 20, "R")
rect(g, 3, 15, 28, 16)
rect(g, 12, 15, 18, 15, ".")
row(g, 16, 12, 18, "f")
row(g, 15, 12, 18, "R")
row(g, 12, 4, 8, "=")
row(g, 10, 9, 11, "=")
row(g, 12, 22, 27, "=")
row(g, 4, 3, 8, "=")
put(g, 25, 7, "C")
put(g, 6, 14, "E")
put(g, 24, 14, "E")
L.add("hall_01", "Караульня под мостом", "hall", g, need={"R0": ["L1", "R1"], "L1": ["R0", "R1"], "R1": ["R0", "L1"], "T0": ["L1", "R1"]},
      notes="верхняя полка с сундуком у бокового выхода; пол с рушащейся вставкой")

g = canvas(2, 2)
door(g, "L", 0)
door(g, "R", 1)
door(g, "B", 0)
door(g, "T", 1)
ledge(g, "L", 0, 6)
row(g, 8, 7, 12, "=")
row(g, 11, 14, 19, "=")
row(g, 13, 22, 27, "=")
row(g, 5, 20, 25, "=")
rect(g, 13, 16, 18, 16, "#")
put(g, 21, 16, "j")
put(g, 4, 16, "E")
put(g, 26, 16, "E")
put(g, 23, 4, "C")
L.add("hall_02", "Пороховой погреб", "hall", g, need={"L0": ["R1", "B0"], "R1": ["L0", "B0"], "B0": ["R1"], "T1": ["R1", "B0"]},
      notes="два яруса, отдушина на нижнем полу")

g = canvas(2, 2)
door(g, "L", 1)
door(g, "R", 1)
door(g, "T", 0)
row(g, 12, 4, 9, "=")
row(g, 12, 22, 27, "=")
row(g, 9, 11, 20, "=")
rect(g, 13, 14, 18, 16)
put(g, 15, 8, "U")
put(g, 5, 16, "E")
put(g, 26, 16, "E")
L.add("hall_hero", "Щит героя", "hall", g, tier_min=4, weight=2.0,
      need={"L1": ["R1"], "R1": ["L1"], "T0": ["L1", "R1"]},
      notes="ориентир: в стене зала — щит богатыря, что бился с Горынычем (библия §2.4); один на уровень",
      extra={"unique": True, "landmark": "hero_shield"})

# ================================================================ climb
g = canvas(1, 2)
door(g, "L", 0)
door(g, "R", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "B", 0)
ledge(g, "L", 0, 3)
ledge(g, "R", 0, 3)
row(g, 8, 6, 9, "=")
row(g, 11, 10, 13, "R")
row(g, 14, 3, 6, "=")
L.add("climb_01", "Лестница опоры", "climb", g,
      need={"L1": ["L0", "R0"], "R1": ["L0", "R0"], "L0": ["R0", "L1", "R1"], "R0": ["L0", "L1", "R1"]},
      notes="подъём на модуль вверх по уступам опоры")

# ================================================================ nook / secret
g = canvas(1, 1)
door(g, "L", 0)
ceiling(g, 1, 8, 14)
rect(g, 9, 6, 14, 7)
put(g, 12, 5, "C")
row(g, 4, 4, 6, "=")
L.add("nook_01", "Ниша в опоре", "nook", g, notes="тупик ветки, сундук на камне")

g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 2)
for y in range(3, 8):
    put(g, 11, y, "S")
row(g, 7, 5, 8, "f")
rect(g, 1, 6, 4, 7)
put(g, 2, 5, "C")
L.add("secret_01", "Тайник за кладкой", "secret", g, notes="за ломкой кладкой огненная щель; сундук на уступе")

g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 1)
for y in range(2, 8):
    put(g, 12, y, "S")
row(g, 5, 3, 7, "R")
rect(g, 1, 7, 9, 7, "f")
rect(g, 1, 5, 2, 7)
put(g, 1, 4, "C")
rect(g, 10, 6, 11, 7)
L.add("secret_02", "Схрон над огнём", "secret", g, notes="за стеной — рушащаяся доска над огнём к сундуку")

# ================================================================ gauntlet
g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 6, 3, 44, [(6, 10, "R"), (13, 17, "R"), (20, 24, "R"), (27, 31, "R"), (34, 38, "R"), (41, 42, None)])
put(g, 12, 5, "j")
put(g, 26, 5, "j")
put(g, 40, 5, "j")
L.add("gauntlet_01", "Огненная гать", "gauntlet", g, need=both("L0", "R0"),
      notes="испытание: звенья рушатся, на каждой второй опоре отдушина")

g = canvas(3, 1)
door(g, "L", 0)
door(g, "R", 0)
deck(g, 7, 3, 44, [(4, 43, None)])
for x0 in (6, 14, 22, 30, 38):
    row(g, 5, x0, x0 + 3, "R")
row(g, 2, 10, 12, "=")
row(g, 2, 26, 28, "=")
L.add("gauntlet_02", "Перелёт над Смородиной", "gauntlet", g, need=both("L0", "R0"),
      notes="только огонь внизу и короткие рушащиеся доски")

# ================================================================ fork (safe)
g = canvas(3, 2)
door(g, "T", 1)
door(g, "L", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "B", 0)
door(g, "B", 2)
ledge(g, "L", 0, 4)
row(g, 8, 5, 12, "=")
rect(g, 13, 8, 34, 8)
row(g, 8, 35, 42, "=")
row(g, 12, 6, 11, "=")
row(g, 12, 36, 41, "=")
row(g, 13, 20, 27, "=")
put(g, 23, 7, "H")
put(g, 2, 16, "G")
put(g, 5, 16, "G")
put(g, 36, 16, "G")
put(g, 45, 16, "G")
L.add("fork_01", "Распутье у вехи", "fork", g,
      need={"T1": ["L1", "R1", "B0", "B2"], "L0": ["L1", "R1", "B0", "B2"]},
      notes="веха-столб на верхней площадке; G = врата троп")

g = canvas(3, 2)
door(g, "T", 1)
door(g, "L", 0)
door(g, "R", 0)
door(g, "L", 1)
door(g, "R", 1)
door(g, "B", 1)
ledge(g, "L", 0, 5)
ledge(g, "R", 0, 5)
row(g, 8, 6, 15, "=")
rect(g, 16, 8, 31, 8)
row(g, 8, 32, 41, "=")
row(g, 12, 10, 14, "=")
row(g, 12, 33, 37, "=")
put(g, 23, 7, "H")
put(g, 3, 16, "G")
put(g, 19, 16, "G")
put(g, 44, 16, "G")
L.add("fork_02", "Развилка у сваи", "fork", g,
      need={"T1": ["L1", "R1", "B1"], "L0": ["L1", "R1", "B1"], "R0": ["L1", "R1", "B1"]},
      notes="выходы врозь: влево, вниз, вправо")

# ================================================================ altar (safe)
g = canvas(2, 1)
door(g, "L", 0)
door(g, "R", 0)
door(g, "B", 1)
rect(g, 10, 7, 19, 7)
row(g, 4, 4, 8, "=")
put(g, 15, 6, "H")
L.add("altar_01", "Капище на пролёте", "altar", g,
      need={"L0": ["R0", "B1"], "R0": ["L0", "B1"], "B1": ["L0", "R0"]},
      notes="конец тропы: награда на каменной плите")

# ================================================================ junction (safe, not mirrored)
g = canvas(4, 1)
for m in range(4):
    door(g, "T", m)
door(g, "L", 0)
door(g, "R", 0)
door(g, "B", 1)
door(g, "B", 2)
rect(g, 4, 7, 12, 7)
rect(g, 52, 7, 59, 7)
row(g, 4, 28, 35, "=")
L.add("junction_01", "Сход опор", "junction", g, mirror=False,
      need={"T0": ["L0", "R0", "B1", "B2"], "T1": ["L0", "R0", "B1", "B2"], "T2": ["L0", "R0", "B1", "B2"],
            "T3": ["L0", "R0", "B1", "B2"], "L0": ["R0", "B1", "B2"], "R0": ["L0", "B1", "B2"]},
      notes="узел: сюда падают тропы; передышка без огня")

# ================================================================ lairgate (safe)
g = canvas(2, 2)
door(g, "T", 0)
door(g, "L", 0)
ledge(g, "L", 0, 7)
rect(g, 8, 8, 8, 8)
row(g, 11, 12, 17, "=")
row(g, 14, 20, 25, "=")
put(g, 7, 16, "H")
put(g, 24, 16, "L")
L.add("lairgate_01", "Ворота Горыныча", "lairgate", g, need={"T0": ["L0"]},
      notes="глубже некуда; L — логово Змея, H — последний родник")

# ================================================================ seals (hand-checked like the Swamp ones)
g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 1)
for y in range(2, 8):
    put(g, 6, y, "X")
put(g, 2, 7, "V")
put(g, 10, 7, "Z")
row(g, 4, 9, 12, "=")
L.add("seal_moroc_01", "Печать Мороки на опоре", "seal", g, extra={"seal": "moroc"})

g = canvas(1, 2)
door(g, "R", 1)
rect(g, 1, 1, 14, 1)
rect(g, 8, 2, 14, 2)
put(g, 8, 3, "O")
put(g, 2, 4, "V")
rect(g, 1, 5, 6, 5)
row(g, 16, 2, 9, "f")
rect(g, 10, 15, 14, 16)
put(g, 12, 14, "Z")
L.add("seal_hook_01", "Крюк над огнём", "seal", g, extra={"seal": "hook"})

g = canvas(1, 1)
door(g, "R", 0)
rect(g, 1, 1, 14, 1)
for y in range(2, 8):
    put(g, 5, y, "X")
put(g, 2, 7, "V")
put(g, 9, 7, "Z")
L.add("seal_still_water_01", "Тихая вода под мостом", "seal", g, extra={"seal": "still_water"})


def main():
    repo = sys.argv[1] if len(sys.argv) > 1 else "."
    path = os.path.join(repo, "assets/data/room_templates_bridge.json")
    note = ("Библиотека заготовок Калинова моста (LD-1, GD-06). Пишется tools/level-proto/export_bridge.py: "
            "свои комнаты (опоры над Смородиной, рушащиеся пролёты R, огонь f, отдушины j), не перекраска Топи; "
            "reach посчитан моделью прыжка gen_map.py (подъём <= 3, яма <= 5; R — платформа, f — пустота). "
            "Клетка 40 px, модуль 16x9 клеток, grid: строка 0 сверху.")
    # LR-50/51: rooms under the open sky from tools/level-proto/room_kit.py.
    import export_world as EW
    kit_problems = EW.build(EW.BR, EW.BRIDGE_OPEN, L)
    LEGEND.update({k: v for k, v in EW.NEW_LEGEND.items() if k not in LEGEND})
    out, problems = L.export(path, note, LEGEND)
    problems += kit_problems
    # Two-way rooms (owner 2026-11-30): every socket reaches every other one.
    import two_way
    problems += [f"{tid}: one-way {left[:4]}" for tid, left in two_way.fix_file(path, two_way.lib_for("bridge"))]
    import mob_marks
    mob_marks.apply(path)  # LR-14: lone mobs on the ledges of the older cave rooms
    out = json.load(open(path, encoding="utf-8"))
    core = [t for t in out["templates"] if t["kind"] != "seal"]
    haz = [t for t in out["templates"] if any(c in "".join(t["grid"]) for c in "Rj")]
    print(f"hazard share (R or j): {len(haz)}/{len(out['templates'])}")
    for t in out["templates"]:
        if t["kind"] in ("entry", "fork", "altar", "lairgate", "junction") and any(c in "".join(t["grid"]) for c in "Rfj"):
            problems.append(f"{t['id']}: hazard in a safe node")
    if len(haz) * 2 < len(out["templates"]):
        problems.append("hazard share below 50%")
    for p in problems:
        print("PROBLEM", p)
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
