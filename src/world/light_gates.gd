## «Свет сковывает» (LD-2, Кощеево царство): light grates Q are solid in the
## dark and open while a lit svetets (Y) burns within its radius. Each template
## that holds a Q carries two reach tables: `reach` (its svetets lit) and
## `reach_dark` (all shut), and `dark_cut` (markers such as the lair door L cut
## off while shut). This walks the level's room graph (LevelGen output) with
## the table that matches each room's light, to answer «is the lair open?».
## Pure: plain data in, bool out.
class_name LightGates
extends RefCounted

## Every room of `level` lit: {room index: true}.
static func all_lit(level: Dictionary) -> Dictionary:
	var out := {}
	for r: Dictionary in level.get("rooms", []):
		out[int(r.i)] = true
	return out

## Rooms of `level` whose template has light grates (reach_dark), in order.
static func gated_rooms(level: Dictionary, lib: Dictionary) -> Array[int]:
	var by_id := _by_id(lib)
	var out: Array[int] = []
	for r: Dictionary in level.get("rooms", []):
		if (by_id.get(String(r.id), {}) as Dictionary).has("reach_dark"):
			out.append(int(r.i))
	return out

## True when the hero can walk from the entry to the lair door of `level`
## (library `lib`, LevelGen.library) with the svetets of the rooms in `lit`
## ({room index: true}) burning and every other one cold.
static func lair_open(level: Dictionary, lib: Dictionary, lit: Dictionary) -> bool:
	var rooms: Array = level.get("rooms", [])
	if rooms.is_empty():
		return false
	var by_id := _by_id(lib)
	var conn := {}
	for e: Array in level.get("edges", []):
		conn["%d:%s" % [int(e[0]), String(e[3])]] = [int(e[1]), String(e[4])]
		conn["%d:%s" % [int(e[1]), String(e[4])]] = [int(e[0]), String(e[3])]
	var lg := int(level.get("lairgate", -1))
	var seen := { "%d:P" % int(level.get("entry", 0)): true }
	var q: Array = [[int(level.get("entry", 0)), "P"]]
	var qi := 0
	while qi < q.size():
		var cur: Array = q[qi]
		qi += 1
		var ri: int = cur[0]
		var e: String = cur[1]
		var room: Dictionary = rooms[ri]
		var tp: Dictionary = by_id.get(String(room.id), {})
		if String(room.kind) == "link":
			tp = LevelGen.link_template((room.get("used", []) as Array) + (room.get("sealed", []) as Array))
		var dark := tp.has("reach_dark") and not lit.has(ri)
		if ri == lg and not (dark and "L" in (tp.get("dark_cut", []) as Array)):
			return true
		var reach: Dictionary = tp.get("reach_dark", {}) if dark else tp.get("reach", {})
		for s: String in room.get("used", []):
			if not (e == "P" or s in (reach.get(e, []) as Array) or (s == e and e[0] != "T")):
				continue
			var k := "%d:%s" % [ri, s]
			if not conn.has(k):
				continue
			var nb: Array = conn[k]
			var key := "%d:%s" % [int(nb[0]), String(nb[1])]
			if not seen.has(key):
				seen[key] = true
				q.append(nb)
	return false

static func _by_id(lib: Dictionary) -> Dictionary:
	var out := {}
	for tp: Dictionary in lib.get("templates", []):
		out[String(tp.id)] = tp
	return out
