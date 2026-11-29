## Коробейник — Офеня в забеге (redesign-plan С-10, НД-4): once per location he
## lays out `count` goods at the Привал for run embers; each sells once; some
## carry a catch. Pure: table, tier and the random stream come in. Effects are
## applied by RunDirector._peddler_buy. Data: assets/data/peddler.json.
class_name PeddlerRules
extends RefCounted

## The table (peddler.json), empty argument -> Tune.
static func table(tbl: Dictionary = {}) -> Dictionary:
	return tbl if not tbl.is_empty() else Tune.table("peddler")

## The `count` goods of one location: sorted ids shuffled on `rng`.
static func pick_goods(rng: RandomNumberGenerator, tbl: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for id: String in (tbl.get("goods", {}) as Dictionary):
		ids.append(id)
	ids.sort()
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := ids[i]
		ids[i] = ids[j]
		ids[j] = t
	return ids.slice(0, mini(int(tbl.get("count", 3)), ids.size()))

## Row of good `id`.
static func good(id: String, tbl: Dictionary) -> Dictionary:
	return (tbl.get("goods", {}) as Dictionary).get(id, {})

## Price at location `tier`: round(price × (1 + per_tier × (tier − 1))).
static func price(id: String, tier: int, tbl: Dictionary) -> int:
	return roundi(float(good(id, tbl).get("price", 0)) * (1.0 + float(tbl.get("per_tier", 0.25)) * maxi(tier - 1, 0)))

## May good `id` be bought: not sold yet, embers enough, and its effect can
## apply (`can_raise` = the hero holds a rune that can level up).
static func can_buy(id: String, embers: int, tier: int, sold: Array, can_raise: bool, tbl: Dictionary) -> bool:
	if id in sold or embers < price(id, tier, tbl):
		return false
	return can_raise or not (good(id, tbl).get("effect", {}) as Dictionary).has("raise")

## HP the catch takes: hp_frac × max hp, never leaving less than 1 hp.
static func catch_hp(id: String, hp: float, max_hp: float, tbl: Dictionary) -> float:
	var f := float((good(id, tbl).get("effect", {}) as Dictionary).get("hp_frac", 0.0))
	return clampf(roundf(max_hp * f), 0.0, maxf(0.0, hp - 1.0))

## Embers the catch takes from what is left after paying.
static func catch_embers(id: String, left: int, tbl: Dictionary) -> int:
	return roundi(float(left) * float((good(id, tbl).get("effect", {}) as Dictionary).get("embers_frac", 0.0)))

## Shop row text for good `id`: {text, sub, enabled, note}.
static func row_of(id: String, tier: int, embers: int, sold: Array, can_raise: bool, tbl: Dictionary) -> Dictionary:
	var g := good(id, tbl)
	var p := price(id, tier, tbl)
	var c := String(g.get("catch", ""))
	var ok := can_buy(id, embers, tier, sold, can_raise, tbl)
	var note := "Продано" if id in sold else ("Не хватает углей" if embers < p else "Нечего поднять")
	return { "text": "%s — %d углей" % [g.get("name", id), p], "sub": String(g.get("desc", "")) + ((" · " + c) if c != "" else ""),
		"enabled": ok, "note": "" if ok else note }
