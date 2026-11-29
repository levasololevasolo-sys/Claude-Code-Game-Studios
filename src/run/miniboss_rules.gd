## Rules of the dangerous door to a mini-boss (redesign-plan БС-1) and of the
## knight's tiers (У-14). Pure: every function takes the table it reads
## (assets/data/mini_bosses.json), so the unit tests drive it without a world.
## The RunDirector owns the state (which tier already showed its door).
class_name MiniBossRules
extends RefCounted

## Door type of the dangerous door (doors.json row, Door look, shrine reward).
const TYPE: String = "miniboss"
## Data table.
const TABLE: String = "mini_bosses"

## Id of the mini-boss of location `tier` ("" when none).
static func id_for_tier(tbl: Dictionary, tier: int) -> String:
	for id: String in tbl:
		var r: Variant = tbl[id]
		if r is Dictionary and r.has("tier") and int(r.tier) == tier:
			return id
	return ""

## The row of mini-boss `id` merged over the table's defaults ({} when absent).
static func row(tbl: Dictionary, id: String) -> Dictionary:
	var own: Variant = tbl.get(id, null)
	if not own is Dictionary or not (own as Dictionary).has("tier"):
		return {}
	var out: Dictionary = (tbl.get("defaults", {}) as Dictionary).duplicate(true)
	out.merge((own as Dictionary).duplicate(true), true)
	return out

## True when location `tier` may show its door: it has a mini-boss and the
## door was not shown in this location yet (`shown` = tiers already shown).
static func door_ok(tbl: Dictionary, tier: int, shown: Array) -> bool:
	return id_for_tier(tbl, tier) != "" and not tier in shown

## Where the door goes: Vector2i(fork, trail), or (-1, -1) when no fork fits.
## `trails` = gate count per fork. The preferred fork (door.pref_fork, clamped
## to the last) is tried first, then the later forks, then the earlier ones.
## A fork needs 2+ gates (the door is always a choice), and the knight's trail
## (`knight` {fork, trail} from LevelGen, {} when none) is never taken.
## Inside a fork the trail is the last one that is not the knight's.
static func door_slot(tbl: Dictionary, trails: Array, knight: Dictionary) -> Vector2i:
	var nf := trails.size()
	if nf == 0:
		return Vector2i(-1, -1)
	var pref := clampi(int((tbl.get("door", {}) as Dictionary).get("pref_fork", 1)), 0, nf - 1)
	var order: Array[int] = []
	for fi in range(pref, nf):
		order.append(fi)
	for fi in range(pref - 1, -1, -1):
		order.append(fi)
	for fi in order:
		var n := int(trails[fi])
		if n < 2:
			continue
		for ti in range(n - 1, -1, -1):
			if not knight.is_empty() and int(knight.get("fork", -1)) == fi and int(knight.get("trail", -1)) == ti:
				continue
			return Vector2i(fi, ti)
	return Vector2i(-1, -1)

## У-14: true when Навий витязь guards location `tier`: one of knight.tiers,
## or any tier while a Пепел vow is taken (`ash_on`).
static func knight_on(tbl: Dictionary, tier: int, ash_on: bool) -> bool:
	if ash_on:
		return true
	var tiers: Array = (tbl.get("knight", {}) as Dictionary).get("tiers", [1, 2])
	for x: Variant in tiers:
		if int(x) == tier:
			return true
	return false

## Embers of the door's reward in location `tier` (door.embers by tier, the
## last entry past the end).
static func reward_embers(tbl: Dictionary, tier: int) -> int:
	var e: Array = (tbl.get("door", {}) as Dictionary).get("embers", [40])
	if e.is_empty():
		return 0
	return int(e[clampi(tier - 1, 0, e.size() - 1)])

## Rarity per card raised to at least `floor_id` (rune_rarity.json order);
## cards with no rarity ("" or absent: duos, the legend) stay. Pure (copy).
static func floor_rarity(rarity: Dictionary, floor_id: String, rar_tbl: Dictionary) -> Dictionary:
	var order: Array = rar_tbl.get("order", [])
	var fl := order.find(floor_id)
	var out := rarity.duplicate()
	if fl < 0:
		return out
	for k: Variant in out:
		var r := String(out[k])
		if r == "":
			continue
		if order.find(r) < fl:
			out[k] = floor_id
	return out
