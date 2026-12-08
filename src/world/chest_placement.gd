## Where the chests of a level stand (design/gdd/loot-and-chests.md §3.7, owner
## 2026-11-30: «не в рандомных местах»). A chest's worth follows the risk of its
## room (loot.json placement):
## - secret: the cache (rich), always;
## - nook (a dead end) and yard (an izba's house, the template's C mark): a
##   plain chest, an easy reward for looking;
## - hall: a C mark is kept only when the room holds a fight (a pack);
## - arena (the big fight): a reward chest by the far exit, sturdy or better,
##   locked until the room is cleared; the biggest fights first, up to add.arena.max;
## - gauntlet (the trial run): a chest at its far end, ornate;
## - corridors, shafts, forks and the rest: none.
## Challenge chests (§3.6) are picked among the arena / gauntlet chests.
## Pure: reads the exported level dict (LevelGen._export), returns chest rows
## {c, rich, room, grade_min, clear, challenge_ok}. Called by LevelGen._fill.
class_name ChestPlacement
extends RefCounted

## Chest rows for `level` from the C marks `cmarks` [{c, room, roll}] (roll =
## the old chest_chance draw, kept so the level stream is unchanged) and the
## packs [{room, size}], by the rules of `cfg` (loot.json placement).
static func place(level: Dictionary, cmarks: Array, packs: Array, cfg: Dictionary) -> Array:
	var out: Array = []
	var rooms: Array = level.get("rooms", [])
	var fight := {}
	for p: Dictionary in packs:
		fight[int(p.room)] = int(fight.get(int(p.room), 0)) + int(p.get("size", 0))
	var keep: Dictionary = cfg.get("keep", {})
	var gmin: Dictionary = cfg.get("grade_min", {})
	var used := {}
	for m: Dictionary in cmarks:
		var ri := int(m.room)
		var kind := String((rooms[ri] as Dictionary).get("kind", "")) if ri >= 0 and ri < rooms.size() else ""
		if not keep.has(kind):
			continue
		if kind == "hall" and bool(cfg.get("hall_needs_fight", true)) and int(fight.get(ri, 0)) <= 0:
			continue
		if float(m.get("roll", 0.0)) >= float(keep[kind]):
			continue
		out.append(_row(m.c, ri, kind == "secret", String(gmin.get(kind, "")), false, false))
		used[ri] = true
	var add: Dictionary = cfg.get("add", {})
	for kind: String in add:
		var rule: Dictionary = add[kind]
		var cands: Array = []
		for r: Dictionary in rooms:
			var ri := int(r.i)
			if String(r.kind) != kind or used.has(ri):
				continue
			if int(fight.get(ri, 0)) < int(rule.get("min_pack", 0)):
				continue
			cands.append([int(fight.get(ri, 0)), ri])
		# the biggest fights first, then the room order (stable, no random draw)
		cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
		var n := 0
		for cd: Array in cands:
			if n >= int(rule.get("max", 1)):
				break
			var r: Dictionary = rooms[int(cd[1])]
			var gap := int(rule.get("door_gap", cfg.get("door_gap", 3)))
			var c := far_floor(level, r, gap)
			if c.x < 0:  # a tight room (a gauntlet over spikes): a 3-cell flat spot will do
				c = far_floor(level, r, gap, 1)
			if c.x < 0:
				continue
			out.append(_row(c, int(r.i), false, String(gmin.get(kind, "")), kind in (cfg.get("clear_first", []) as Array), true))
			n += 1
	return out

static func _row(c: Vector2i, ri: int, rich: bool, grade_min: String, clear: bool, challenge_ok: bool) -> Dictionary:
	return { "c": c, "rich": rich, "room": ri, "grade_min": grade_min, "clear": clear, "challenge_ok": challenge_ok }

## Level cell char at `c` ("#" outside the grid).
static func _at(grid: PackedStringArray, c: Vector2i) -> String:
	if c.y < 0 or c.y >= grid.size() or c.x < 0 or c.x >= grid[c.y].length():
		return "#"
	return grid[c.y][c.x]

## True when a chest can stand in cell `c`: air with air above, solid ground
## under it and flat ground two cells to each side (not by a 1-2 cell step,
## which LevelRoom turns into a slope).
static func flat_spot(grid: PackedStringArray, c: Vector2i, half: int = 2) -> bool:
	for dx in range(-half, half + 1):
		if _at(grid, c + Vector2i(dx, 0)) != "." or _at(grid, c + Vector2i(dx, -1)) != ".":
			return false
		if _at(grid, c + Vector2i(dx, 1)) != "#":
			return false
	return true

## Centre (cells) of socket `s` of exported room `r`.
static func sock_centre(level: Dictionary, r: Dictionary, s: String) -> Vector2:
	var mw := int(level.get("module_w", 16))
	var mh := int(level.get("module_h", 9))
	var k := int(s.substr(1))
	var rx := int(r.x) * mw
	var ry := int(r.y) * mh
	match s[0]:
		"L":
			return Vector2(rx, ry + k * mh + 6)
		"R":
			return Vector2(rx + int(r.w) * mw - 1, ry + k * mh + 6)
		"T":
			return Vector2(rx + k * mw + 8, ry)
		"B":
			return Vector2(rx + k * mw + 8, ry + int(r.h) * mh - 1)
	return Vector2(rx + int(r.w) * mw * 0.5, ry + int(r.h) * mh * 0.5)

## The flat floor cell of room `r` farthest from where the hero comes in (its
## entry socket), at least `gap` cells from every open socket, flat `half`
## cells to each side; (-1, -1) if none.
static func far_floor(level: Dictionary, r: Dictionary, gap: int, half: int = 2) -> Vector2i:
	var grid: PackedStringArray = level.get("grid", PackedStringArray())
	var mw := int(level.get("module_w", 16))
	var mh := int(level.get("module_h", 9))
	var x0 := int(r.x) * mw
	var y0 := int(r.y) * mh
	var socks: Array = []
	for s: String in r.get("used", []):
		socks.append(sock_centre(level, r, s))
	var entry := String(r.get("entry", ""))
	var from := sock_centre(level, r, entry) if entry != "" else Vector2(x0, y0)
	var best := Vector2i(-1, -1)
	var bd := -1.0
	for y in range(y0 + 1, y0 + int(r.h) * mh - 1):
		for x in range(x0 + 2, x0 + int(r.w) * mw - 2):
			var c := Vector2i(x, y)
			if not flat_spot(grid, c, half):
				continue
			var near_door := false
			for sc: Vector2 in socks:
				if Vector2(c).distance_to(sc) < gap + 2.0:
					near_door = true
					break
			if near_door:
				continue
			var d := Vector2(c).distance_to(from)
			if d > bd:
				bd = d
				best = c
	return best
