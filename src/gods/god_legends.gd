## «Легенды богов» (redesign-plan С-13): one legend rune per god. It shows at
## that god's door once the hero holds `needs` (2) slot runes or passives of the
## god, and it changes a rule of the build instead of adding a number: statuses
## every hit of a slot carries whatever rune sits there (`adds`), and context
## changes (jumps_plus, thread_plus, root_mult, share_mult, steam_mult,
## dash_cd_mult, yar_k). Rows live in assets/data/runes.json (slot "legend",
## "god", "needs"). Pure: the build and the random number are parameters.
class_name GodLegends
extends RefCounted

## Legend rows of `god` in `table` (slot "legend", that god, needs > 0), sorted.
## Цвет папоротника has no `needs`: it stays a Купальская ночь drop only.
static func of_god(table: Dictionary, god: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in table:
		var r: Variant = table[id]
		if id.begins_with("_") or not r is Dictionary:
			continue
		var d: Dictionary = r
		if String(d.get("slot", "")) == "legend" and String(d.get("god", "")) == god and int(d.get("needs", 0)) > 0 \
				and bool(d.get("implemented", true)):
			out.append(id)
	out.sort()
	return out

## Slot runes (the aura too) and passives of `god` the build holds.
static func god_runes(b: RunBuild, god: String) -> int:
	var n := 0
	for id in b.slots.values() + Array(b.passives):
		if String(id) != "" and b.god_of(String(id)) == god:
			n += 1
	return n

## The legend of `god` that may show at its door now ("" when none): not held,
## and the hero holds at least `needs` runes of that god.
static func offerable(b: RunBuild, god: String) -> String:
	if god == "" or god == "rod":
		return ""
	var have := god_runes(b, god)
	for id in of_god(b.table, god):
		if not b.has(id) and have >= int(b.row(id).get("needs", 2)):
			return id
	return ""

## Does the door show it: `roll` (0..1) below `chance`.
static func rolls(chance: float, roll: float) -> bool:
	return roll < chance

## Statuses the held legends add to every hit of `slot`: {status: amount}
## (amounts of several legends add up).
static func adds(b: RunBuild, slot: String) -> Dictionary:
	var out := {}
	for id in b.legends:
		var a: Variant = b.row(id).get("adds", {})
		if not a is Dictionary:
			continue
		var s: Variant = (a as Dictionary).get(slot, {})
		if not s is Dictionary:
			continue
		for st: String in s:
			out[st] = float(out.get(st, 0.0)) + float(s[st])
	return out

## Product of `key` over the held legends (1 when none has it).
static func mult(b: RunBuild, key: String) -> float:
	var m := 1.0
	for id in b.legends:
		m *= float(b.row(id).get(key, 1.0))
	return m

## Sum of `key` over the held legends (0 when none has it).
static func plus(b: RunBuild, key: String) -> float:
	var v := 0.0
	for id in b.legends:
		v += float(b.row(id).get(key, 0.0))
	return v
