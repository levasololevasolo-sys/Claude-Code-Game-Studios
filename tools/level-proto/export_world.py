#!/usr/bin/env python3
"""Writes the Swamp, Forest and Frost template libraries of the level rework
(level review 2026-11-30: LR-6, LR-14, LR-18, LR-21, LR-22, LR-23):

  room_templates_swamp.json   the stage-1 Swamp rooms of gen_map.py / export_swamp.py
                              (kept) + the open rooms, transitions, izbas and more
                              caves of room_kit.py;
  room_templates_forest.json  own rooms only (room_kit.py, Forest words and shapes);
  room_templates_frost.json   own rooms only (room_kit.py, Frost words and shapes).

The seal rooms (artifacts-and-secrets) are hand-written in each JSON and kept.
Every room is checked by room_kit.check_room() (sky rules, enemy gaps) and by the
jump model (rise <= 3, gap <= 5); a side or bottom socket that reaches nothing
is a problem. The run fails (exit 1) on any problem.

Usage: python3 tools/level-proto/export_world.py <repo_root>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import room_kit as K  # noqa: E402
from lib_build import Lib  # noqa: E402

NEW_LEGEND = {
    "e": "одиночный моб на уступе / мостках / крыше",
    "N": "гнездо стрелка (на возвышении, с укрытием)",
    "A": "засада (спит скрыто, просыпается рядом с героем)",
    "m": "мини-сцена (1–2 моба заняты делом)",
    "h": "изба изнутри (пусто, рисуется срубом, тёплый свет)",
    "r": "кровля (как мостки: ловит сверху)",
    "d": "дверной проём избы (пусто, косяк)",
}

SW = K.Theme("sw", haz="^", hum="B", water="~")
FO = K.Theme("fo", haz="^", hum="=")
FR = K.Theme("fr", haz="^", hum="=", ice=True)

# (builder, kwargs, id, name) per location. Ids get the location prefix.
SWAMP_NEW = [
    (K.entry_open, dict(v=0), "entry_open_01", "Край болота"),
    (K.corr_open, dict(w=2, v=0), "corr_open_01", "Гать под небом"),
    (K.corr_open, dict(w=3, v=3), "corr_open_02", "Гать через омуты"),
    (K.corr_open, dict(w=2, v=1), "corr_open_03", "Сухая грива"),
    (K.glade, dict(v=2), "arena_open_01", "Кочкарник под луной"),
    (K.glade, dict(v=0, bottom=False), "arena_open_02", "Плакучая ива"),
    (K.yard, dict(v=1), "yard_01", "Хутор на сваях"),
    (K.yard, dict(v=0, bottom=True), "yard_02", "Двор рыбака"),
    (K.village, dict(), "village_01", "Деревня на сваях"),
    (K.altar_open, dict(v=0), "altar_open_01", "Капище на кочке"),
    (K.altar_open, dict(v=2), "altar_open_02", "Берёза с лентами"),
    (K.fork_open, dict(v=0), "fork_open_01", "Распутье у Велесова столба"),
    (K.cave_mouth, dict(v=0), "cave_mouth_01", "Под корни дуба"),
    (K.well_drop, dict(), "well_01", "Колодец-журавль"),
    (K.ravine, dict(v=0), "ravine_01", "Промоина"),
    (K.cellar, dict(), "cellar_01", "Подпол избы"),
    (K.pier, dict(), "pier_01", "Причал с долблёнкой"),
    (K.mill, dict(), "mill_01", "Мельница на протоке"),
    (K.bridge_open, dict(), "bridge_open_01", "Мостки над трясиной"),
    (K.gauntlet_open, dict(), "gauntlet_open_01", "Зыбун"),
    (K.nook_open, dict(), "nook_open_01", "Под коряжиной"),
    (K.skylight_hall, dict(v=0), "hall_sky_01", "Провал в своде"),
    (K.hall_cave, dict(v=1), "hall_03", "Илистый грот"),
    (K.arena_cave, dict(v=1), "arena_02", "Затопленный зал"),
    (K.arena_cave, dict(v=2), "arena_03", "Корневой собор"),
    (K.corr_cave, dict(w=2, v=1), "corr_04", "Нора под кочкой"),
    (K.shaft_cave, dict(v=1), "shaft_02", "Сток"),
    (K.shaft_cave, dict(v=2), "shaft_03", "Корневой колодец"),
    (K.climb_cave, dict(v=1), "climb_02", "Уступы в торфе"),
    (K.nook_cave, dict(v=1), "nook_02", "Берлога"),
    (K.secret_cave, dict(v=1), "secret_02", "Схрон"),
    (K.gauntlet_cave, dict(v=1), "gauntlet_02", "Пиявочная яма"),
    (K.altar_cave, dict(v=0), "altar_02", "Родник в корнях"),
    (K.altar_cave, dict(v=1), "altar_03", "Кикиморина прялка"),
    (K.altar_cave, dict(v=2), "altar_04", "Идол в торфе"),
    (K.junction_cave, dict(v=1), "junction_02", "Узел под ивой"),
    (K.entry_cave, dict(v=1), "entry_02", "Сырая землянка"),
    (K.bridge_cave, dict(v=1), "bridge_02", "Гнилой настил"),
]

FOREST = [
    (K.entry_open, dict(v=1), "entry_open_01", "Опушка"),
    (K.entry_cave, dict(v=0), "entry_01", "Землянка лесника"),
    (K.corr_open, dict(w=2, v=2), "corr_open_01", "Бурелом"),
    (K.corr_open, dict(w=3, v=1), "corr_open_02", "Звериная тропа"),
    (K.corr_open, dict(w=2, v=0), "corr_open_03", "Валежник"),
    (K.corr_cave, dict(w=2, v=0), "corr_01", "Барсучий ход"),
    (K.corr_cave, dict(w=3, v=2), "corr_02", "Корневой коридор"),
    (K.corr_cave, dict(w=2, v=1), "corr_03", "Под выворотнем"),
    (K.apiary, dict(), "apiary_01", "Пасека"),
    (K.glade, dict(v=1), "arena_open_01", "Поляна с идолом"),
    (K.palisade, dict(), "arena_open_02", "Засека"),
    (K.arena_cave, dict(v=0), "arena_01", "Логово под корнями"),
    (K.arena_cave, dict(v=1), "arena_02", "Волчья яма"),
    (K.hall_cave, dict(v=0), "hall_01", "Гнилушечный зал"),
    (K.hall_cave, dict(v=1), "hall_02", "Грибной грот"),
    (K.hall_cave, dict(v=2), "hall_03", "Паучья пещера"),
    (K.skylight_hall, dict(v=1), "hall_sky_01", "Просвет в корнях"),
    (K.bridge_open, dict(), "bridge_open_01", "Овражный переход"),
    (K.bridge_cave, dict(v=0), "bridge_01", "Корни над пропастью"),
    (K.shaft_cave, dict(v=0), "shaft_01", "Дупло вниз"),
    (K.shaft_cave, dict(v=1), "shaft_02", "Колодец корней"),
    (K.shaft_cave, dict(v=2), "shaft_03", "Лисья нора"),
    (K.oak_climb, dict(), "climb_open_01", "Дуб-великан"),
    (K.climb_cave, dict(v=0), "climb_01", "Корневая лестница"),
    (K.nook_open, dict(), "nook_open_01", "Под ёлкой"),
    (K.nook_cave, dict(v=0), "nook_01", "Медвежья берлога"),
    (K.nook_cave, dict(v=1), "nook_02", "Барсучья кладовая"),
    (K.secret_cave, dict(v=0), "secret_01", "Клад разбойника"),
    (K.secret_cave, dict(v=3), "secret_02", "Тайник в пне"),
    (K.gauntlet_open, dict(), "gauntlet_open_01", "Терновник"),
    (K.gauntlet_cave, dict(v=0), "gauntlet_01", "Колючий лаз"),
    (K.fork_open, dict(v=1), "fork_open_01", "Распутье у Лешего камня"),
    (K.fork_cave, dict(v=0), "fork_01", "Корневое распутье"),
    (K.fork_cave, dict(v=1), "fork_02", "Три корня"),
    (K.altar_open, dict(v=1), "altar_open_01", "Капище в кругу камней"),
    (K.altar_open, dict(v=2), "altar_open_02", "Берёза-оберег"),
    (K.altar_cave, dict(v=0), "altar_01", "Лесной родник"),
    (K.altar_cave, dict(v=1), "altar_02", "Идол Лешего"),
    (K.junction_cave, dict(v=0), "junction_01", "Корневой узел"),
    (K.junction_cave, dict(v=1), "junction_02", "Узел у ключа"),
    (K.lairgate_cave, dict(v=0), "lairgate_01", "Спуск к логову"),
    (K.cave_mouth, dict(v=1), "cave_mouth_01", "Лаз в корнях"),
    (K.ravine, dict(v=1), "ravine_01", "Овраг"),
    (K.barrow, dict(), "barrow_01", "Курган с каменной бабой"),
    (K.well_drop, dict(), "well_01", "Колодец лесника"),
    (K.yard, dict(v=2), "yard_01", "Изба лесника"),
    (K.yard, dict(v=0, bottom=True), "yard_02", "Лесная заимка"),
    (K.village, dict(), "village_01", "Погорелая деревня"),
    (K.mill, dict(), "mill_01", "Мельница на ручье"),
]

FROST = [
    (K.entry_open, dict(v=2), "entry_open_01", "Край снегов"),
    (K.entry_cave, dict(v=0), "entry_01", "Ледяная землянка"),
    (K.corr_open, dict(w=2, v=1), "corr_open_01", "Снежная тропа"),
    (K.corr_open, dict(w=3, v=2), "corr_open_02", "Заметённый тракт"),
    (K.corr_open, dict(w=2, v=3), "corr_open_03", "Наст"),
    (K.corr_cave, dict(w=2, v=0), "corr_01", "Ледяной ход"),
    (K.corr_cave, dict(w=3, v=1), "corr_02", "Сосулечный коридор"),
    (K.corr_cave, dict(w=2, v=2), "corr_03", "Промёрзший лаз"),
    (K.graveyard, dict(), "corr_open_04", "Погост в снегу"),
    (K.glade, dict(v=1), "arena_open_01", "Снежное поле"),
    (K.ice_lake, dict(), "arena_open_02", "Ледяное озеро"),
    (K.arena_cave, dict(v=0), "arena_01", "Ледяной чертог"),
    (K.arena_cave, dict(v=2), "arena_02", "Зал вмёрзших"),
    (K.hall_cave, dict(v=0), "hall_01", "Иней-грот"),
    (K.hall_cave, dict(v=1), "hall_02", "Морозный зал"),
    (K.hall_cave, dict(v=2), "hall_03", "Пещера сосулек"),
    (K.skylight_hall, dict(v=0), "hall_sky_01", "Полынья в своде"),
    (K.bridge_open, dict(), "bridge_open_01", "Ледяной мост"),
    (K.bridge_cave, dict(v=1), "bridge_01", "Наледь над бездной"),
    (K.icefall, dict(), "shaft_open_01", "Ледопад"),
    (K.shaft_cave, dict(v=0), "shaft_01", "Ледяная шахта"),
    (K.shaft_cave, dict(v=1), "shaft_02", "Трещина"),
    (K.climb_cave, dict(v=0), "climb_01", "Ступени во льду"),
    (K.climb_cave, dict(v=1), "climb_02", "Уступы инея"),
    (K.skete, dict(), "nook_open_01", "Скит отшельника"),
    (K.nook_cave, dict(v=0), "nook_01", "Ледяная келья"),
    (K.nook_cave, dict(v=1), "nook_02", "Вмёрзший сундук"),
    (K.secret_cave, dict(v=0), "secret_01", "Схрон во льду"),
    (K.secret_cave, dict(v=3), "secret_02", "За наледью"),
    (K.gauntlet_open, dict(), "gauntlet_open_01", "Ледяные иглы"),
    (K.gauntlet_cave, dict(v=1), "gauntlet_01", "Сосулечный лаз"),
    (K.fork_open, dict(v=0), "fork_open_01", "Распутье у снежной бабы"),
    (K.fork_cave, dict(v=0), "fork_01", "Ледяное распутье"),
    (K.fork_cave, dict(v=1), "fork_02", "Три трещины"),
    (K.altar_open, dict(v=0), "altar_open_01", "Капище Морены на холме"),
    (K.altar_open, dict(v=1), "altar_open_02", "Круг ледяных камней"),
    (K.altar_cave, dict(v=1), "altar_01", "Ключ подо льдом"),
    (K.altar_cave, dict(v=2), "altar_02", "Морозный идол"),
    (K.junction_cave, dict(v=0), "junction_01", "Ледяной узел"),
    (K.junction_cave, dict(v=1), "junction_02", "Узел у полыньи"),
    (K.lairgate_cave, dict(v=1), "lairgate_01", "Спуск к чертогу"),
    (K.cave_mouth, dict(v=0), "cave_mouth_01", "Вход в ледяной грот"),
    (K.ravine, dict(v=0), "ravine_01", "Ледяная расселина"),
    (K.barrow, dict(), "barrow_01", "Курган во льду"),
    (K.well_drop, dict(), "well_01", "Вымерзший колодец"),
    (K.yard, dict(v=0), "yard_01", "Вымерзший хутор"),
    (K.yard, dict(v=2, bottom=True), "yard_02", "Заметённый двор"),
    (K.village, dict(), "village_01", "Мёртвая деревня"),
]

# LR-50: Калинов мост under the moon. Hummocks become crumbling spans (R), floor
# hazards are the Smorodina fire (f), so the open rooms keep the bridge's hazards.
def _bridge_post(r):
    """Калинов мост: a fire vent j on the floor of every fight / walk room, and
    the open span's planks crumble (R)."""
    g, H, W = r.g, r.H, r.W
    if r.kind == "bridge":
        for y in range(1, H - 3):
            x = 0
            while x < W:
                if g[y][x] != "=":
                    x += 1
                    continue
                x1 = x
                while x1 + 1 < W and g[y][x1 + 1] == "=":
                    x1 += 1
                if all(g[y - 1][xx] in ".=" for xx in range(x, x1 + 1)):  # nobody stands on it
                    for xx in range(x, x1 + 1):
                        g[y][xx] = "R"
                x = x1 + 1
    if r.kind not in ("corr", "arena", "bridge", "yard"):
        return
    marks = [(x, y) for y in range(H) for x in range(W) if g[y][x] not in "#.=Rr^fDhd~"]
    for y in range(H - 2, 0, -1):
        for dx in range(0, W // 2):
            for x in (W // 2 + dx, W // 2 - dx - 1):
                if not (6 <= x <= W - 7) or g[y][x] != "." or g[y + 1][x] != "#":
                    continue
                if g[y - 1][x] != "." or any(abs(mx - x) <= 3 and abs(my - y) <= 2 for mx, my in marks):
                    continue
                g[y][x] = "j"
                return


BR = K.Theme("br", haz="f", hum="=", post=_bridge_post)
BRIDGE_OPEN = [
    (K.entry_open, dict(v=2), "entry_open_01", "Берег Смородины"),
    (K.corr_open, dict(w=2, v=0), "corr_open_01", "Пролёт под луной"),
    (K.corr_open, dict(w=3, v=3), "corr_open_02", "Пролёты над огнём"),
    (K.corr_open, dict(w=2, v=2), "corr_open_03", "Настил у быков"),
    (K.glade, dict(v=2), "arena_open_01", "Пролёт над огненной рекой"),
    (K.glade, dict(v=0, bottom=False), "arena_open_02", "Сторожевой дуб у моста"),
    (K.bridge_open, dict(), "bridge_open_01", "Пролёт с провалом"),
    (K.yard, dict(v=0), "yard_01", "Застава-изба"),
    (K.village, dict(), "village_01", "Городище-застава"),
    (K.altar_open, dict(v=0), "altar_open_01", "Капище у моста"),
    (K.altar_open, dict(v=1), "altar_open_02", "Круг камней на берегу"),
    (K.altar_cave, dict(v=2), "altar_02", "Идол под быком"),
    (K.fork_open, dict(v=1), "fork_open_01", "Распутье на мосту"),
    (K.cave_mouth, dict(v=0), "cave_mouth_01", "Спуск в бык-опору"),
    (K.well_drop, dict(), "well_01", "Колодец заставы"),
]

# LR-51: Кощеево царство under the moon: the castle yard and walls, a graveyard,
# a dead wood, the way down through a crypt, a barrow or a cellar gate.
KO = K.Theme("ko", haz="^", hum="=")
KOSCHEI_OPEN = [
    (K.entry_open, dict(v=0), "entry_open_01", "У ворот царства"),
    (K.corr_open, dict(w=2, v=1), "corr_open_01", "Стена замка"),
    (K.corr_open, dict(w=3, v=2), "corr_open_02", "Мёртвый лес"),
    (K.graveyard, dict(), "corr_open_03", "Погост у стены"),
    (K.glade, dict(v=1), "arena_open_01", "Двор замка"),
    (K.glade, dict(v=0, bottom=False), "arena_open_02", "Сухой дуб на дворе"),
    (K.yard, dict(v=2), "yard_01", "Сторожка у ворот"),
    (K.altar_open, dict(v=0), "altar_open_01", "Чёрное капище"),
    (K.altar_open, dict(v=2), "altar_open_02", "Мёртвая берёза"),
    (K.altar_cave, dict(v=1), "altar_02", "Склеп с идолом"),
    (K.fork_open, dict(v=0), "fork_open_01", "Распутье у костяных ворот"),
    (K.cave_mouth, dict(v=1), "cave_mouth_01", "Вход в склеп"),
    (K.barrow, dict(), "barrow_01", "Курган"),
    (K.cellar, dict(), "cellar_01", "Ворота подвала"),
]

# One distinctive room a level (LR-24): the village of each location.
LANDMARK_IDS = {"village_01", "pier_01", "climb_open_01", "arena_open_02"}


def build(theme, specs, lib):
    problems = []
    for fn, kw, tid, name in specs:
        r = fn(theme, **kw)
        if theme.post:
            theme.post(r)
        r = r.finish()
        problems += K.check_room(r, f"{theme.prefix}_{tid}")
        extra = r.extra_fields()
        if tid in LANDMARK_IDS:
            extra["landmark"] = True
        if r.kind in ("yard", "transition"):
            extra["mutators"] = []
        lib.add(tid, name, r.kind, r.g, weight=r.weight, tier_min=r.tier_min,
                notes=", ".join(r.tags), mirror=r.mirror, extra=extra)
    return problems


def dead_sockets(out):
    bad = []
    for t in out["templates"]:
        if t["kind"] in ("seal", "nook", "secret", "lairgate", "entry"):
            continue
        for s, targets in t["reach"].items():
            if s[0] in "LR" and not targets:
                bad.append(f"{t['id']}: socket {s} reaches nothing")
    return bad


def write(repo, loc, theme, specs, keep=()):
    path = os.path.join(repo, f"assets/data/room_templates_{loc}.json")
    old = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {"templates": [], "legend": {}}
    lib = Lib(theme.prefix, oneway="=Br", hazard="^")
    problems = build(theme, specs, lib)
    legend = dict(old.get("legend", {}))
    legend.update(NEW_LEGEND)
    note = (f"Библиотека заготовок ({loc}), переделка локаций 2026-11-30 (level-review LR-6, LR-21…23): "
            "открытые комнаты под луной (sky, sky_rows), переходы вниз, избы (h r d), метки мобов e N A m. "
            "Пишется tools/level-proto/export_world.py (room_kit.py); печати рукописные и сохраняются.")
    out, probs = lib.export(path, note, legend)
    problems += probs
    kept = [t for t in old.get("templates", []) if t.get("kind") == "seal" or t.get("id") in keep]
    out["templates"] = kept + out["templates"]
    problems += dead_sockets(out)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
        f.write("\n")
    n_open = sum(1 for t in out["templates"] if t.get("sky"))
    print(f"{loc}: {len(out['templates'])} templates, {n_open} open")
    return problems


def main():
    repo = sys.argv[1] if len(sys.argv) > 1 else "."
    problems = []
    # Swamp: stage-1 rooms (with their landmark flags) + new rooms + seals.
    path = os.path.join(repo, "assets/data/room_templates_swamp.json")
    old = json.load(open(path, encoding="utf-8"))
    # The stage-1 rooms as they stand in the JSON (hand fixes kept, e.g. the dry
    # pit cells of sw_bridge_01), without this script's own rooms and the seals.
    new_ids = {f"sw_{tid}" for _f, _k, tid, _n in SWAMP_NEW}
    stage1 = [t for t in old["templates"] if t["kind"] != "seal" and t["id"] not in new_ids]
    problems += write(repo, "swamp", SW, SWAMP_NEW)
    out = json.load(open(path, encoding="utf-8"))
    seals = [t for t in out["templates"] if t["kind"] == "seal"]
    rest = [t for t in out["templates"] if t["kind"] != "seal"]
    out["templates"] = stage1 + rest + seals
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("swamp:", len(out["templates"]), "templates,", sum(1 for t in out["templates"] if t.get("sky")), "open")
    problems += write(repo, "forest", FO, FOREST)
    problems += write(repo, "frost", FR, FROST)
    # Two-way rooms (owner 2026-11-30): every socket reaches every other one.
    import two_way
    import mob_marks
    for loc in ("swamp", "forest", "frost"):
        p_ = os.path.join(repo, f"assets/data/room_templates_{loc}.json")
        problems += [f"{tid}: one-way {left[:4]}" for tid, left in two_way.fix_file(p_, two_way.lib_for(loc))]
        mob_marks.apply(p_)  # LR-14: lone mobs on the ledges of the older cave rooms
    for p in problems:
        print("PROBLEM", p)
    print("ok" if not problems else f"{len(problems)} PROBLEMS")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
