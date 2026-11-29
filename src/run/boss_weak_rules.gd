## Слабость хозяина как цель сборки (redesign-plan С-14). The Привал names the
## folk weakness of the next location's boss; rune and secondary-weapon offer
## cards whose god / lore_tag matches carry «против X» (or «X стоек» for a
## resisted one); when the boss spawns the hero's build gives it the damage
## multiplier M_weak = clamp(1 + weak_step·n_weak − resist_step·n_resist, lo, hi).
## Pure apart from `target` (the boss id of the current location, set by the
## RunDirector for the offer cards to read). Data: assets/data/boss_weak.json.
class_name BossWeakRules
extends RefCounted

## Boss id the hero is heading to now ("" = none: base, tests).
static var target: String = ""

## The table (boss_weak.json), empty argument -> Tune.
static func table(tbl: Dictionary = {}) -> Dictionary:
	return tbl if not tbl.is_empty() else Tune.table("boss_weak")

## Row of boss `id` ({} when it has none).
static func row(id: String, tbl: Dictionary) -> Dictionary:
	return (tbl.get("bosses", {}) as Dictionary).get(id, {})

## Tags of a rune row: its god, or its duo gods.
static func rune_tags(rune_row: Dictionary) -> Array:
	var out: Array = []
	if rune_row.has("god"):
		out.append(String(rune_row.god))
	for g: Variant in rune_row.get("gods", []):
		out.append(String(g))
	return out

## +1 when `tags` meet the boss's weak_tags, -1 when they meet its resist, else 0.
static func verdict(tags: Array, boss_row: Dictionary) -> int:
	for t: Variant in tags:
		if t in (boss_row.get("weak_tags", []) as Array):
			return 1
	for t: Variant in tags:
		if t in (boss_row.get("resist", []) as Array):
			return -1
	return 0

## Offer card mark for `tags` against boss `id`: «против Кикиморы», «Кикимора
## стойка к этому» or "".
static func mark(tags: Array, id: String, tbl: Dictionary) -> String:
	var r := row(id, tbl)
	if r.is_empty():
		return ""
	match verdict(tags, r):
		1:
			return "против " + String(r.get("against", id))
		-1:
			return "не против " + String(r.get("against", id))
	return ""

## M_weak for a build holding runes `rune_rows` and a secondary weapon of
## lore_tag `sub_tag` ("" = none) against boss `id`. 1.0 for a boss without a row.
static func dmg_mult(rune_rows: Array, sub_tag: String, id: String, tbl: Dictionary) -> float:
	var r := row(id, tbl)
	if r.is_empty():
		return 1.0
	var nw := 0
	var nr := 0
	var sets: Array = rune_rows.map(func(rr: Dictionary) -> Array: return rune_tags(rr))
	if sub_tag != "":
		sets.append([sub_tag])
	for tags: Array in sets:
		var v := verdict(tags, r)
		nw += 1 if v > 0 else 0
		nr += 1 if v < 0 else 0
	var lim: Array = tbl.get("clamp", [0.7, 1.3])
	return clampf(1.0 + float(tbl.get("weak_step", 0.06)) * nw - float(tbl.get("resist_step", 0.06)) * nr, float(lim[0]), float(lim[1]))

## The Привал line about boss `id` ("" when it has no row).
static func haven_line(id: String, boss_name: String, tbl: Dictionary) -> String:
	var r := row(id, tbl)
	return "" if r.is_empty() else "Говорят про %s: %s" % [boss_name, String(r.get("tale", ""))]
