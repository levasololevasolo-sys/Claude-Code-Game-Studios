## Перекрёсток — the one deal door with Недоля (redesign-plan С-9, СВ-6 «Чёрная
## нить»). Pure: tables, tuning, random streams and the run come in as
## parameters. A door {type: "crossroads", god: "nedolya"} replaces a non-god
## door of a fork once per location from crossroads.json door.min_loc; entering
## it costs HP and lays a curse on the next door.rooms cleared fights (заслоны);
## then the curse's gift holds until the end of that location (balance fix
## 2026-11-29: a whole-run gift outweighed a 3-fight curse; door.gift_scope =
## "run" brings the old rule back). Curses and gifts carry
## `mods` that the rest of the game reads through mod(). Data: crossroads.json.
class_name CrossroadsRules
extends RefCounted

const TYPE: String = "crossroads"
const GOD: String = "nedolya"
## Mods that replace instead of multiply / add.
const REPLACE_KEYS: Array[String] = ["over_spill"]

## The door settings (crossroads.json "door"), empty table -> Tune.
static func door_cfg(tbl: Dictionary = {}) -> Dictionary:
	var t := tbl if not tbl.is_empty() else Tune.table("crossroads")
	return t.get("door", {})

## May a crossroads door show in a fork now: not the first run (`open`), the
## location is door.min_loc or later, none showed in this location yet and no
## curse is running.
static func door_ok(open: bool, tier: int, tiers_seen: Array, curse: Dictionary, cfg: Dictionary) -> bool:
	return open and tier >= int(cfg.get("min_loc", 2)) and not tier in tiers_seen and curse.is_empty()

## Rolls door.chance; on success replaces the last non-god, non-forge door of
## `doors` with the crossroads door. Returns true when placed. Consumes one roll.
static func place(doors: Array[Dictionary], rng: RandomNumberGenerator, cfg: Dictionary) -> bool:
	if rng.randf() >= float(cfg.get("chance", 0.35)):
		return false
	for i in range(doors.size() - 1, -1, -1):
		if not String(doors[i].get("type", "")) in ["god", "svarog"]:
			doors[i] = { "type": TYPE, "god": GOD }
			return true
	return false

## HP paid on entering: hp_cost × max_hp, never leaving less than 1 hp.
static func hp_cost(hp: float, max_hp: float, cfg: Dictionary) -> float:
	return clampf(roundf(max_hp * float(cfg.get("hp_cost", 0.15))), 0.0, maxf(0.0, hp - 1.0))

## Sorted curse ids of the table.
static func curse_ids(tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in (tbl.get("curses", {}) as Dictionary):
		if not id.begins_with("_"):
			out.append(id)
	out.sort()
	return out

## A random curse id (deterministic on `rng`).
static func pick_curse(rng: RandomNumberGenerator, tbl: Dictionary) -> String:
	var ids := curse_ids(tbl)
	return ids[rng.randi_range(0, ids.size() - 1)] if not ids.is_empty() else ""

## The new run curse state {id, left} for curse `id`.
static func start_curse(id: String, cfg: Dictionary) -> Dictionary:
	return { "id": id, "left": int(cfg.get("rooms", 3)) }

## One cleared fight under a curse. Returns the curse id whose gift is earned
## now ("" while the curse goes on or there is none); `run_curse` is changed
## in place (emptied when it ends).
static func tick(run_curse: Dictionary) -> String:
	if run_curse.is_empty():
		return ""
	run_curse["left"] = int(run_curse.get("left", 0)) - 1
	if int(run_curse.left) > 0:
		return ""
	var id := String(run_curse.get("id", ""))
	run_curse.clear()
	return id

## Gifts kept when the hero goes on to the next location: none under
## door.gift_scope "location" (default), all of them under "run". Pure.
static func gifts_after_location(gifts: Array, cfg: Dictionary) -> Array:
	return gifts.duplicate() if String(cfg.get("gift_scope", "location")) == "run" else []

## Combines mod dictionaries: *_mult multiply, REPLACE_KEYS take the last one,
## everything else adds.
static func combine(list: Array) -> Dictionary:
	var out := {}
	for m: Dictionary in list:
		for k: String in m:
			var v := float(m[k])
			if k in REPLACE_KEYS or not out.has(k):
				out[k] = v
			elif k.ends_with("_mult"):
				out[k] = float(out[k]) * v
			else:
				out[k] = float(out[k]) + v
	return out

## Every mod in force: the running curse plus the gifts earned in this location.
static func active_mods(run_curse: Dictionary, gifts: Array, tbl: Dictionary) -> Dictionary:
	var curses: Dictionary = tbl.get("curses", {})
	var list: Array = []
	for g: Variant in gifts:
		list.append(((curses.get(String(g), {}) as Dictionary).get("gift", {}) as Dictionary).get("mods", {}))
	if not run_curse.is_empty():
		list.append((curses.get(String(run_curse.get("id", "")), {}) as Dictionary).get("mods", {}))
	return combine(list)

## The combined run mods held to `caps` {key: [lo, hi]} (crossroads.json
## mod_caps, balance pass 2026-11-29): Доля flaws, Перекрёсток curses and
## gifts, Пепел rule vows and the Гостинец multiply, so their total burden
## (hurt_mult, nav_mult, ...) and their embers_mult are bounded. Keys not in
## `mods` stay absent (identity). Pure; the input is not changed.
## E.g. clamp_mods({"nav_mult": 8.0}, {"nav_mult": [1, 3]}) == {"nav_mult": 3.0}.
static func clamp_mods(mods: Dictionary, caps: Dictionary) -> Dictionary:
	var out := mods.duplicate()
	for k: String in caps:
		if k.begins_with("_") or not out.has(k):
			continue
		var c: Array = caps[k]
		out[k] = clampf(float(out[k]), float(c[0]), float(c[1]))
	return out

## Mod `key` of `mods`; absent -> 1 for *_mult keys, else `fallback`.
static func mod(mods: Dictionary, key: String, fallback: float = 0.0) -> float:
	if mods.has(key):
		return float(mods[key])
	return 1.0 if key.ends_with("_mult") else fallback

## Extra twins of one Навий spawned under nav_mult (2 -> 1 twin).
static func nav_twins(mods: Dictionary) -> int:
	return maxi(0, roundi(mod(mods, "nav_mult")) - 1)

## Charge a revealed Навий kill gives: nav_kill_hits × charge_per_hit.
static func nav_kill_charge(mods: Dictionary, charge_per_hit: float) -> float:
	return mod(mods, "nav_kill_hits") * charge_per_hit

## True when a revealed Навий kill drops Цвет папоротника: roll < fern_chance
## and the hero does not hold it yet.
static func fern_drops(mods: Dictionary, roll: float, held: bool) -> bool:
	return not held and roll < mod(mods, "fern_chance")

## Player text of the running curse / earned gifts, "" when none.
static func status_text(run_curse: Dictionary, gifts: Array, tbl: Dictionary) -> String:
	var curses: Dictionary = tbl.get("curses", {})
	var parts: PackedStringArray = []
	if not run_curse.is_empty():
		var row: Dictionary = curses.get(String(run_curse.get("id", "")), {})
		parts.append("Порча: %s (ещё %d)" % [row.get("name", "?"), int(run_curse.get("left", 0))])
	for g: Variant in gifts:
		parts.append("Дар Недоли: %s" % (((curses.get(String(g), {}) as Dictionary).get("gift", {}) as Dictionary).get("name", "?")))
	return "   ".join(parts)
