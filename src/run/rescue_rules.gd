## Найденные NPC (owner 2026-12-01; data assets/data/rescue.json): a new save
## starts with a near-empty Застава and the other NPCs are met in the runs of
## the first playthrough, then move to the yard (like Rogue Legacy / Hades).
## Pure rules on the table and MetaState; the live gate (`enforce`) is set by
## the RunDirector with UnlockFlow.enforce — a real run, or a check given
## `--rescue` — so tests and -check runs see every NPC in the yard as before.
class_name RescueRules
extends RefCounted

## Story flag prefix of a found NPC.
const FLAG_PREFIX: String = "found_"
## Story flag of a save that knows this rule (an older save with runs finds everyone).
const SAVE_FLAG: String = "rescue_v1"

## True in a real run (never under a -check flag without --rescue, nor in tests).
static var enforce: bool = false

## The table (Tune when up, else read from disk).
static func table() -> Dictionary:
	var tl := Engine.get_main_loop() as SceneTree
	var tune := tl.root.get_node_or_null("Tune") if tl else null
	if tune:
		return tune.call("table", "rescue")
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rescue.json"))
	return v if v is Dictionary else {}

## The story flag of NPC `id`.
static func flag(id: String) -> String:
	return FLAG_PREFIX + id

## True when `id` is an NPC of the table (one met in a run).
static func is_rescued_npc(id: String, t: Dictionary) -> bool:
	return (t.get("npcs", {}) as Dictionary).has(id)

## True when NPC `id` stands in the yard by this rule: not one of the table,
## or found (flag), or `runs` reached its fallback_runs (> 0). Pure.
static func found(id: String, flags: Dictionary, runs: int, t: Dictionary) -> bool:
	var row: Variant = (t.get("npcs", {}) as Dictionary).get(id)
	if not (row is Dictionary):
		return true
	if flags.has(flag(id)):
		return true
	var fb := int((row as Dictionary).get("fallback_runs", 0))
	return fb > 0 and runs >= fb

## The live check of the base: true unless enforced and NPC `id` is not found.
static func present(id: String, m: MetaState) -> bool:
	return not enforce or m == null or found(id, m.story.get("flags", {}), m.runs, table())

## The NPC to meet at the shrine of room `room` of a location of land `land`:
## the first of `order` whose land is `land`, whose room is `room` or earlier
## (a room skipped by a route still finds them at the next shrine), not found
## yet and not met in this run (`met`). "" when none. Pure.
static func due(land: String, room: int, flags: Dictionary, runs: int, met: Array, t: Dictionary) -> String:
	var npcs: Dictionary = t.get("npcs", {})
	for id: String in t.get("order", npcs.keys()):
		var row: Dictionary = npcs.get(id, {})
		if row.is_empty() or String(row.get("land", "")) != land or room < int(row.get("room", 1)):
			continue
		if id in met or found(id, flags, runs, t):
			continue
		return id
	return ""

## Marks NPC `id` found and queues its arrival news for the next visit: a fresh
## event {event: first_visit, npc: id}, or the row's `arrive` event with npc
## (DialogueRules.match_event lets only that NPC's lines take it), so its own
## first-meeting line is said. `t`: the table (default: RescueRules.table()).
## Returns true when the flag was new.
static func mark_found(id: String, story: Dictionary, t: Dictionary = {}) -> bool:
	if t.is_empty():
		t = table()
	var flags: Dictionary = story.get("flags", {})
	if flags.has(flag(id)):
		return false
	flags[flag(id)] = true
	story["flags"] = flags
	var ev := { "event": "first_visit" }
	var arrive: Variant = event_of(id, t).get("arrive", {})
	if arrive is Dictionary and not (arrive as Dictionary).is_empty():
		ev = (arrive as Dictionary).duplicate()
		if ev.has("n"):
			ev["n"] = int(ev.n)  # JSON numbers are floats; saved events keep ints
	ev["npc"] = id
	var fresh: Array = story.get("fresh", [])
	fresh.append(ev)
	story["fresh"] = fresh
	return true

## Brings the save up to this rule (call before the yard is built, in a real
## run only): a save from before the rule (no rescue_v1, runs > 0) finds every
## NPC at once, quietly; a save of any age gets every NPC whose fallback_runs
## came, with its arrival news. Returns the ids that arrived now.
static func settle(m: MetaState, t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var flags: Dictionary = m.story.get("flags", {})
	var npcs: Dictionary = t.get("npcs", {})
	if not flags.has(SAVE_FLAG):
		flags[SAVE_FLAG] = true
		m.story["flags"] = flags
		if m.runs > 0:
			for id: String in npcs:
				flags[flag(id)] = true
			return out
	for id: String in npcs:
		if not flags.has(flag(id)) and found(id, flags, m.runs, t):
			mark_found(id, m.story, t)
			out.append(id)
	return out

## The MeetingScreen event of NPC `id` (its table row; MeetingScreen reads
## name, art, text and options). {} when unknown.
static func event_of(id: String, t: Dictionary) -> Dictionary:
	return (t.get("npcs", {}) as Dictionary).get(id, {})
