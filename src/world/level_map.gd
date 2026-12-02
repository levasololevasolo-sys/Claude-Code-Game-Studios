## What the hero knows of the level, for the minimap and the full map (GDD
## level-structure §3.6). Pure state over a LevelGen level: no nodes, so the
## reveal rules are unit-tested (tests/unit/level_gen/).
## Rules: a room opens whole when the hero enters it; the rooms its open sockets
## lead to become "seen" (outline with "?"); rooms of one passage (a run of
## link / corridor rooms glued into one straight strip, see passage_groups)
## open, are seen and are drawn together as one room (owner 2026-12-02: «впереди
## по факту не новая комната, а сплошной коридор»); the trails a fork closed are
## crossed out; chests show in opened rooms until opened; a breakable wall shows
## only after its first hit; the lair shows ONLY after the hero has seen its
## door (entered the lair gate room or had the door on screen) — no arrow before
## (developer decision 27.11).
class_name LevelMap
extends RefCounted

var level: Dictionary = {}
var visited: Dictionary = {}
var seen: Dictionary = {}
var lair_seen: bool = false
## Room index -> true for rooms of trails closed by roots.
var closed: Dictionary = {}
## Shrine room index -> true once its reward was taken.
var taken: Dictionary = {}
## Fork room index -> the chosen gate's info ({type, god}).
var chosen: Dictionary = {}
## Chest index (level.chests) -> true once opened.
var opened: Dictionary = {}
## Wall index (level.walls) -> true once hit.
var hit_walls: Dictionary = {}
## Fork room index -> the gate infos of its trails, in trail order (LD-7: the
## meeting and forge doors show on their trails' shrines).
var doors: Dictionary = {}
var _nbrs: Dictionary = {}
## Room index -> passage group id (the smallest room index of its group); see
## passage_groups. A room outside any passage is its own group.
var group: Array = []
var _members: Dictionary = {}

## Room kinds that may be glued into one passage (tuning level.passage_kinds).
const PASSAGE_KINDS: Array = ["link", "corr", "junction", "shaft"]

func _init(p_level: Dictionary = {}, kinds: Array = PASSAGE_KINDS) -> void:
	level = p_level
	group = passage_groups(level, kinds)
	for i in group.size():
		var g := int(group[i])
		if not _members.has(g):
			_members[g] = []
		(_members[g] as Array).append(i)
	for e: Array in level.get("edges", []):
		var a := int(e[0])
		var b := int(e[1])
		if not _nbrs.has(a):
			_nbrs[a] = []
		if not _nbrs.has(b):
			_nbrs[b] = []
		(_nbrs[a] as Array).append(b)
		(_nbrs[b] as Array).append(a)

## The hero entered room `i`: it opens with its whole passage, the rooms next
## to the passage become seen (with their whole passages).
func visit(i: int) -> void:
	if i < 0 or i >= (level.get("rooms", []) as Array).size():
		return
	for m: int in members(i):
		visited[m] = true
		seen.erase(m)
	for m: int in members(i):
		for n: int in _nbrs.get(m, []):
			for nm: int in members(n):
				if not visited.has(nm):
					seen[nm] = true
		if m == int(level.get("lairgate", -1)):
			lair_seen = true

## Group id of room `i` (itself when it is in no passage).
func group_of(i: int) -> int:
	return int(group[i]) if i >= 0 and i < group.size() else i

## Rooms of the passage room `i` belongs to (just [i] outside a passage).
func members(i: int) -> Array:
	return _members.get(group_of(i), [i])

## Module rect (x, y, w, h in modules) of the passage room `i` belongs to.
func group_rect(i: int) -> Rect2:
	return group_rect_of(level, members(i))

## Module rect covering rooms `idx` of `level`. Pure.
static func group_rect_of(p_level: Dictionary, idx: Array) -> Rect2:
	var rooms: Array = p_level.get("rooms", [])
	var out := Rect2()
	for k in idx.size():
		var r: Dictionary = rooms[int(idx[k])]
		var rr := Rect2(float(r.x), float(r.y), float(r.w), float(r.h))
		out = rr if k == 0 else out.merge(rr)
	return out

## Passage groups of `level`: rooms joined by an open socket are glued into one
## group when both are of a kind in `kinds` (links, corridors...) and together
## they still make one straight rectangle (side by side with the same top and
## height, or stacked with the same left and width), so a corridor built of
## several templates reads as one room on the map and the camera keeps one frame
## through it. Returns the group id (smallest room index) per room. Pure.
static func passage_groups(p_level: Dictionary, kinds: Array) -> Array:
	var rooms: Array = p_level.get("rooms", [])
	var par: Array = []
	var box: Array = []
	var area: Array = []
	for r: Dictionary in rooms:
		par.append(par.size())
		box.append(Rect2(float(r.x), float(r.y), float(r.w), float(r.h)))
		area.append(float(r.w) * float(r.h))
	var find := func(x: int) -> int:
		while int(par[x]) != x:
			x = int(par[x])
		return x
	for e: Array in p_level.get("edges", []):
		var a := int(e[0])
		var b := int(e[1])
		if a < 0 or b < 0 or a >= rooms.size() or b >= rooms.size():
			continue
		var ra: Dictionary = rooms[a]
		var rb: Dictionary = rooms[b]
		if not (String(ra.kind) in kinds and String(rb.kind) in kinds):
			continue
		var s := String(e[3]) if e.size() > 3 else ""
		if s == "":
			continue
		var side := s[0] == "L" or s[0] == "R"
		if side and not (int(ra.y) == int(rb.y) and int(ra.h) == int(rb.h)):
			continue
		if not side and not (int(ra.x) == int(rb.x) and int(ra.w) == int(rb.w)):
			continue
		var ga: int = find.call(a)
		var gb: int = find.call(b)
		if ga == gb:
			continue
		var u: Rect2 = (box[ga] as Rect2).merge(box[gb])
		if not is_equal_approx(u.get_area(), float(area[ga]) + float(area[gb])):
			continue  # would not be one straight strip
		var lo := mini(ga, gb)
		var hi := maxi(ga, gb)
		par[hi] = lo
		box[lo] = u
		area[lo] = float(area[ga]) + float(area[gb])
	var out: Array = []
	for i in rooms.size():
		out.append(find.call(i))
	return out

## The lair door was on screen.
func see_lair() -> void:
	lair_seen = true

## "visited", "seen" or "hidden".
func state(i: int) -> String:
	if visited.has(i):
		return "visited"
	if seen.has(i):
		return "seen"
	return "hidden"

## The fork in room `fork_room` chose a gate: the other trails' rooms are closed.
func choose(fork_room: int, info: Dictionary, closed_rooms: Array) -> void:
	chosen[fork_room] = info
	for r: int in closed_rooms:
		closed[r] = true

## The gates of fork room `fork_room` got their rewards (`infos`, one per trail).
func set_doors(fork_room: int, infos: Array) -> void:
	doors[fork_room] = infos.duplicate()

## Icons to draw: [{kind, at (Vector2, module units from the level's top-left),
## room, grey (bool), info}]. Kinds: fork, shrine, chest, wall, spring, lair,
## and (LD-7) encounter / elite (a заслон's «!» shows once its room is seen),
## seal, lore (level.lore, put by World), meet / forge (on the shrine of a
## trail whose gate holds a meeting or the forge, once the fork was seen),
## landmark (rooms of a template flagged "landmark"; info.name), and (LD-3)
## oak (the oak gate once its fork is visited).
func icons() -> Array:
	var out: Array = []
	var mw := float(level.get("module_w", 16))
	var mh := float(level.get("module_h", 9))
	var rooms: Array = level.get("rooms", [])
	var shrines: Array = level.get("shrines", [])
	var lg := int(level.get("lairgate", -1))
	for m: Dictionary in level.get("marks", []):
		var ri := int(m.room)
		var c: Vector2i = m.c
		var at := Vector2((c.x + 0.5) / mw, (c.y + 0.5) / mh)
		var ch := String(m.ch)
		if ch == "L" and ri == lg and lair_seen:
			out.append({ "kind": "lair", "at": at, "room": ri, "grey": false, "info": {} })
		if not visited.has(ri):
			continue
		var kind := String((rooms[ri] as Dictionary).kind)
		if ch == "H":
			if kind == "fork":
				out.append({ "kind": "fork", "at": at, "room": ri, "grey": false, "info": chosen.get(ri, {}) })
			elif ri in shrines:
				out.append({ "kind": "shrine", "at": at, "room": ri, "grey": taken.has(ri), "info": {} })
			elif ri == lg:
				out.append({ "kind": "spring", "at": at, "room": ri, "grey": false, "info": {} })
	# LD-3: the oak gate «Дубовая тропа» shows an oak once its fork is visited.
	var ofi := int(level.get("oak_fork", -1))
	if ofi >= 0:
		var f: Dictionary = (level.get("forks", []) as Array)[ofi]
		var ti := int(f.get("oak", -1))
		if ti >= 0 and visited.has(int(f.room)):
			var first := int(((f.trails as Array)[ti] as Dictionary).rooms[0])
			var r: Dictionary = rooms[first]
			out.append({ "kind": "oak", "at": Vector2(float(r.x) + float(r.w) * 0.5, float(r.y) + float(r.h) * 0.5), "room": first, "grey": closed.has(first), "info": {} })
	var chests: Array = level.get("chests", [])
	for i in chests.size():
		var ch: Dictionary = chests[i]
		if visited.has(int(ch.room)) and not opened.has(i):
			var c: Vector2i = ch.c
			out.append({ "kind": "chest", "at": Vector2((c.x + 0.5) / mw, (c.y + 0.5) / mh), "room": int(ch.room), "grey": false, "info": {} })
	var walls: Array = level.get("walls", [])
	for i in walls.size():
		if hit_walls.has(i):
			var c: Vector2i = (walls[i] as Dictionary).c0
			out.append({ "kind": "wall", "at": Vector2((c.x + 0.5) / mw, (c.y + 2.0) / mh), "room": int((walls[i] as Dictionary).room), "grey": false, "info": {} })
	_more_icons(out, rooms, mw, mh)
	return out

## LD-7 icons (see icons()).
func _more_icons(out: Array, rooms: Array, mw: float, mh: float) -> void:
	var fight := {}
	for en: Dictionary in level.get("encounters", []):
		var ri := int(en.room)
		if ri >= rooms.size() or state(ri) == "hidden":
			continue
		fight[ri] = true
		var kind := "elite" if String(en.get("stage", "")) == "elite" else "encounter"
		out.append({ "kind": kind, "at": _centre(rooms[ri]), "room": ri, "grey": closed.has(ri), "info": {} })
	for pk: Dictionary in level.get("packs", []):
		var ri := int(pk.room)
		if fight.has(ri) or (pk.get("elites", []) as Array).is_empty() or state(ri) == "hidden":
			continue
		fight[ri] = true
		out.append({ "kind": "elite", "at": _centre(rooms[ri]), "room": ri, "grey": closed.has(ri), "info": {} })
	for sl: Dictionary in level.get("seals", []):
		var ri := int(sl.room)
		if state(ri) == "hidden":
			continue
		var z: Vector2i = sl.get("z", Vector2i(-1, -1))
		var at := Vector2((z.x + 0.5) / mw, (z.y + 0.5) / mh) if z.x >= 0 else _centre(rooms[ri])
		out.append({ "kind": "seal", "at": at, "room": ri, "grey": false, "info": { "seal": String(sl.get("kind", "")) } })
	for lo: Dictionary in level.get("lore", []):
		var ri := int(lo.room)
		if visited.has(ri):
			var c: Vector2i = lo.c
			out.append({ "kind": "lore", "at": Vector2((c.x + 0.5) / mw, (c.y + 0.5) / mh), "room": ri, "grey": false, "info": {} })
	var shrine_h := {}
	for m: Dictionary in level.get("marks", []):
		if String(m.ch) == "H":
			shrine_h[int(m.room)] = m.c
	for f: Dictionary in level.get("forks", []):
		var infos: Array = doors.get(int(f.room), [])
		var trails: Array = f.get("trails", [])
		for ti in mini(infos.size(), trails.size()):
			var ty := String((infos[ti] as Dictionary).get("type", ""))
			var kind := "meet" if ty == "meet" else ("forge" if ty == "svarog" else "")
			if kind == "":
				continue
			var sr := int((trails[ti] as Dictionary).shrine)
			var c: Vector2i = shrine_h.get(sr, Vector2i(-1, -1))
			var at := Vector2((c.x + 0.5) / mw + 0.35, (c.y + 0.5) / mh - 0.35) if c.x >= 0 else _centre(rooms[sr])
			out.append({ "kind": kind, "at": at, "room": sr, "grey": closed.has(sr), "info": {} })
	for r: Dictionary in rooms:
		if bool(r.get("landmark", false)) and state(int(r.i)) != "hidden":
			out.append({ "kind": "landmark", "at": Vector2(float(r.x) + float(r.w) * 0.5, float(r.y) + 0.3), "room": int(r.i), "grey": false,
				"info": { "name": String(r.get("name", "")) } })

## Centre of exported room `r` in module units.
static func _centre(r: Dictionary) -> Vector2:
	return Vector2(float(r.x) + float(r.w) * 0.5, float(r.y) + float(r.h) * 0.5)

## True when the map shows the lair (an icon of kind "lair").
func shows_lair() -> bool:
	for ic: Dictionary in icons():
		if String(ic.kind) == "lair":
			return true
	return false
