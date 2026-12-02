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

## Id of the mini-boss living in location land `land` (row "land", LD-4:
## Леший = forest, Метелица = frost wherever the route puts them); "" = none.
static func id_for_land(tbl: Dictionary, land: String) -> String:
	if land == "":
		return ""
	for id: String in tbl:
		var r: Variant = tbl[id]
		if r is Dictionary and String((r as Dictionary).get("land", "")) == land:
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

## Mini-boss of the location played at `tier`: the one of its `land` (LD-4),
## else (rows without land, land "") the one of home tier `tier`.
static func id_here(tbl: Dictionary, tier: int, land: String = "") -> String:
	var id := id_for_land(tbl, land)
	return id if id != "" else id_for_tier(tbl, tier)

## True when location `tier` may show its door: it has a mini-boss (of `land`
## when given, id_here) and the door was not shown in this location yet
## (`shown` = tiers already shown).
## `release` (a release build, not OS.is_debug_build()): a mini-boss whose row
## has no drawn "sheet" is out of the pool there (art-director TZ VD-02: the
## code-drawn placeholder never ships; debug builds keep it for testing).
static func door_ok(tbl: Dictionary, tier: int, shown: Array, land: String = "", release: bool = false) -> bool:
	var id := id_here(tbl, tier, land)
	return id != "" and not tier in shown and shippable(tbl, id, release)

## True when mini-boss `id` may appear: always in a debug build, and in a
## release build only with a drawn sheet (row "sheet" not empty). Pure.
static func shippable(tbl: Dictionary, id: String, release: bool) -> bool:
	if not release:
		return true
	return String(row(tbl, id).get("sheet", "")) != ""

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
