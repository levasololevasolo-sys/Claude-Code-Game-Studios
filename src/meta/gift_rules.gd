## «Гостинцы» (redesign-plan С-11): gifts of the base folk (Баюн, Потап, Сова,
## Доля, Офеня, Чур) earned by an errand. The hero carries one into the run
## (meta.story.gift, chosen at Ведунья Сова); it grows a level every
## rooms_per_level rooms cleared and gives Перекрёсток-style mods (crossroads
## mod keys) that RunDirector._fate() combines with the run's other mods.
## Errands read save counters until the поручения of Н-4 exist. Pure: the meta
## and the table (assets/data/gifts.json) are parameters.
class_name GiftRules
extends RefCounted

## The shipped gifts table.
static func table() -> Dictionary:
	return Tune.table("gifts")

## Gift ids of `tbl` in file order (no "_" keys).
static func ids(tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in tbl:
		if not id.begins_with("_") and tbl[id] is Dictionary:
			out.append(id)
	return out

## The gift ids shown at Сова now: ids(tbl) without the captives' gifts
## ("ransom": true) until the ransom opens (ransom-captives.md §3.12).
static func visible_ids(meta: MetaState, tbl: Dictionary) -> Array[String]:
	var open := RansomRules.open(meta, RansomRules.table())
	var out: Array[String] = []
	for id in ids(tbl):
		if open or not bool((tbl[id] as Dictionary).get("ransom", false)):
			out.append(id)
	return out

static func row(id: String, tbl: Dictionary) -> Dictionary:
	var r: Variant = tbl.get(id, {})
	return r if r is Dictionary and not id.begins_with("_") else {}

static func cfg(tbl: Dictionary) -> Dictionary:
	var c: Variant = tbl.get("_cfg", {})
	return c if c is Dictionary else {}

## Save counter `stat` of an errand: runs, wins, rooms (best rooms in a run),
## bosses, kills, deaths, embers_spent, places, threads, ransom:<captive>.
## 0 when unknown.
static func stat(meta: MetaState, key: String) -> int:
	var st := meta.story
	match key:
		"runs":
			return meta.runs
		"wins":
			return meta.wins
		"rooms":
			return meta.best_rooms
		"bosses":
			return meta.bosses_beaten()
		"kills":
			return _sum(st.get("met", {}))
		"deaths":
			return maxi(0, int(st.get("deaths", 0)))
		"embers_spent":
			return int(st.get("embers_spent_total", 0))
		"places":
			return (st.get("places", {}) as Dictionary).size()
		"threads":
			return _sum(st.get("threads", {}))
	if key.begins_with("ransom:"):  # ransom-captives.md §3.12: the captive is ransomed
		var r: Variant = st.get("ransom", {})
		return 1 if r is Dictionary and (r as Dictionary).has(key.trim_prefix("ransom:")) else 0
	return 0

static func _sum(d: Variant) -> int:
	var n := 0
	if d is Dictionary:
		for k: Variant in d:
			n += int(d[k])
	return n

## [done, need] of the errand of gift `id`.
static func progress(meta: MetaState, id: String, tbl: Dictionary) -> Array[int]:
	var e: Dictionary = row(id, tbl).get("errand", {})
	var need := int(e.get("n", 1))
	var out: Array[int] = [mini(stat(meta, String(e.get("stat", ""))), need), need]
	return out

## True when the errand of gift `id` is done.
static func earned(meta: MetaState, id: String, tbl: Dictionary) -> bool:
	if row(id, tbl).is_empty():
		return false
	var p := progress(meta, id, tbl)
	return p[0] >= p[1]

## Earned gift ids in file order.
static func earned_list(meta: MetaState, tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id in ids(tbl):
		if earned(meta, id, tbl):
			out.append(id)
	return out

## The gift the hero carries: the chosen one while it is earned, "" otherwise.
static func carried(meta: MetaState, tbl: Dictionary) -> String:
	var id := String(meta.story.get("gift", ""))
	return id if earned(meta, id, tbl) else ""

## Chooses gift `id` to carry (an earned one; the carried one again = take
## nothing). Returns true when the choice changed.
static func choose(meta: MetaState, id: String, tbl: Dictionary) -> bool:
	if not earned(meta, id, tbl):
		return false
	meta.story["gift"] = "" if String(meta.story.get("gift", "")) == id else id
	return true

## Level after `rooms` cleared rooms: 1 + rooms / rooms_per_level, at most max_level.
static func level(rooms: int, c: Dictionary) -> int:
	var per := maxi(1, int(c.get("rooms_per_level", 4)))
	return clampi(1 + maxi(0, rooms) / per, 1, maxi(1, int(c.get("max_level", 3))))

## Mods of gift `id` at the level of `rooms` cleared rooms ({} for "").
static func mods(id: String, rooms: int, tbl: Dictionary) -> Dictionary:
	var r := row(id, tbl)
	var out := {}
	if r.is_empty():
		return out
	var lvl := level(rooms, cfg(tbl))
	var m: Dictionary = r.get("mods", {})
	for k: String in m:
		var v: Variant = m[k]
		out[k] = float((v as Array)[clampi(lvl, 1, (v as Array).size()) - 1]) if v is Array and not (v as Array).is_empty() else float(v)
	return out

## True when clearing room number `rooms` raised the level (rooms - 1 -> rooms).
static func grew(rooms: int, c: Dictionary) -> bool:
	return rooms > 0 and level(rooms, c) > level(rooms - 1, c)

## Short line «Клубок Баюна, ур. 2» ("" for no gift).
static func label(id: String, rooms: int, tbl: Dictionary) -> String:
	var r := row(id, tbl)
	return "" if r.is_empty() else "%s, ур. %d" % [String(r.get("name", id)), level(rooms, cfg(tbl))]
