## «Легенды богов» (redesign-plan С-13): one legend rune per god. It shows at
## that god's door once the hero holds `needs` (2) slot runes or passives of the
## god, and it changes a rule of the build instead of adding a number: statuses
## every hit of a slot carries whatever rune sits there (`adds`), and context
## changes (jumps_plus, thread_plus, root_mult, share_mult, steam_mult,
## dash_cd_mult, yar_k; ТЗ SD-05: ring_plus, ring_k, orbit_plus, gloom_heal,
## room_cap, hurt_mult_set, dogs_plus, prey_any_status, fin_cross_k,
## cross_reach). Rows live in assets/data/runes.json (slot "legend",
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

## True when any held legend sets flag `key` (prey_any_status).
static func flag(b: RunBuild, key: String) -> bool:
	for id in b.legends:
		if bool(b.row(id).get(key, false)):
			return true
	return false

## «Небесное колесо» (khors_leg): the disk ring every Flare throws, whatever
## rune sits in the Flare slot: {n: disks (added to Колесо солнца's own ring),
## k: share of flare_dmg per disk}. n = 0 without the legend.
static func flare_ring(b: RunBuild) -> Dictionary:
	return { "n": int(plus(b, "ring_plus")), "k": plus(b, "ring_k") }

## «Небесное колесо»: extra orbit disks always circling the hero.
static func orbit_plus(b: RunBuild) -> int:
	return int(plus(b, "orbit_plus"))

## «Чёрная чаша» (chernobog_leg): hp a gloom burst that hit `hits` enemies
## heals, when `so_far` was already healed this room (room_cap per room).
static func gloom_heal(b: RunBuild, hits: int, so_far: float) -> float:
	var per := plus(b, "gloom_heal")
	if per <= 0.0 or hits <= 0:
		return 0.0
	return DuoRules.capped_heal(per * hits, plus(b, "room_cap"), so_far)

## «Стая Семаргла» (semargl_leg): how many fire dogs hunt (1 + dogs_plus).
static func dog_count(b: RunBuild) -> int:
	return 1 + int(plus(b, "dogs_plus"))

## Is `s` (an enemy's StatusSet) prey for the dogs: Semargl's mark, or with
## prey_any_status any god status.
static func dog_prey(b: RunBuild, s: StatusSet) -> bool:
	if s.prey > StatusSet.EPS:
		return true
	return flag(b, "prey_any_status") and s.has_god_status()

## «Аркона» (svyatovit_leg): the cross of the combo finisher {k: × strike_dmg,
## reach: arm length px}; {} without the legend.
static func finisher_cross(b: RunBuild) -> Dictionary:
	var k := plus(b, "fin_cross_k")
	if k <= 0.0:
		return {}
	return { "k": k, "reach": plus(b, "cross_reach") }
