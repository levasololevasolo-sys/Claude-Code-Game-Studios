## Мутаторы заготовок, диковины и секреты в три уровня (redesign plan
## /mnt/project-files/last-lumen/redesign-9/redesign-plan.md У-13, У-10):
## which rooms of a built level are flooded, overgrown, dark or collapsed,
## where the диковины stand, which secret pocket gets a world hint, which nook
## chest is the заклятый клад, and the «Секреты n/m» count. Data:
## assets/data/mutators.json; omens (Omens) tilt the rolls. Pure static rules
## on LevelGen.build output: the layout never changes, every roll has its own
## random stream from the level seed.
class_name RoomMutators
extends RefCounted

const TABLE: String = "mutators"
## «Темно» is gone (CD-1); the `dark` mutator now thins the ward (Ward.navi).
const IDS: Array[String] = ["flooded", "overgrown", "collapse"]

static func _rng(lseed: int, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = lseed * 7717 + salt
	return r

## Room index -> mutator id for `level` of `tier`. `allow`: template base id
## -> Array of the mutator ids that template allows (a template's "mutators"
## field; [] = none), absent = any of the kind. Rooms of skip_kinds keep none;
## an encounter room never collapses (falling stones on top of the waves).
static func assign(level: Dictionary, tbl: Dictionary, lseed: int, tier: int, omen: Dictionary = {}, allow: Dictionary = {}) -> Dictionary:
	var rng := _rng(lseed, 11)
	var out := {}
	var muts: Dictionary = tbl.get("mutators", {})
	var chances: Array = tbl.get("chance_by_tier", [0.25])
	var chance := float(chances[clampi(tier - 1, 0, chances.size() - 1)]) + Omens.num(omen, "mut_add", 0.0)
	var cap := int(tbl.get("max_per_level", 6))
	var skip: Array = tbl.get("skip_kinds", [])
	var enc := {}
	for en: Dictionary in level.get("encounters", []):
		enc[int(en.room)] = true
	for room: Dictionary in level.get("rooms", []):
		var roll := rng.randf()
		var pick := rng.randf()
		if out.size() >= cap or skip.has(String(room.kind)) or roll >= chance:
			continue
		var base := String(room.get("id", "")).trim_suffix("~m")
		var ids: Array = []
		var ws: Array = []
		var total := 0.0
		for id: String in IDS:
			if not muts.has(id):
				continue
			var m: Dictionary = muts[id]
			if not (m.get("kinds", []) as Array).has(String(room.kind)):
				continue
			if allow.has(base) and not (allow[base] as Array).has(id):
				continue
			if enc.has(int(room.i)) and id == "collapse":
				continue
			if id == "flooded" and flood_cells(level, int(room.i), int(m.get("min_run_cells", 4))).is_empty():
				continue
			var w := float(m.get("weight", 1.0)) * Omens.mut_w(omen, id)
			if w <= 0.0:
				continue
			ids.append(id)
			ws.append(w)
			total += w
		if ids.is_empty():
			continue
		var r := pick * total
		for k in ids.size():
			r -= float(ws[k])
			if r < 0.0 or k == ids.size() - 1:
				out[int(room.i)] = ids[k]
				break
	return out

## Level cells of room `ri` that hold water when it is flooded: the empty "."
## cells right above solid "#" floor, in runs of at least `min_run` cells that
## are hollows (solid earth at both ends of the run, in its row), on the lowest
## row of the room (inside its frame) that has one. [] when none.
static func flood_cells(level: Dictionary, ri: int, min_run: int = 4) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var grid: PackedStringArray = level.get("grid", PackedStringArray())
	if grid.is_empty() or ri < 0 or ri >= (level.rooms as Array).size():
		return out
	var room: Dictionary = level.rooms[ri]
	var mw := int(level.get("module_w", 16))
	var mh := int(level.get("module_h", 9))
	var x0 := int(room.x) * mw + 1
	var x1 := (int(room.x) + int(room.w)) * mw - 2
	var y0 := int(room.y) * mh + 1
	var y1 := (int(room.y) + int(room.h)) * mh - 2
	# Water stands only in a hollow (owner 2026-12-01: strips of water hung
	# over flat floor): a run of floor whose both ends meet solid earth in its
	# own row. The lowest row that has one floods. Cells already under water
	# ("~") count, so asking again after the flood gives the same cells.
	for low in range(y1, y0 - 1, -1):
		var run: Array[Vector2i] = []
		for x in range(x0, x1 + 2):
			var wet := x <= x1 and (grid[low][x] == "." or grid[low][x] == "~") and low + 1 < grid.size() and grid[low + 1][x] == "#"
			if wet:
				run.append(Vector2i(x, low))
			else:
				if run.size() >= min_run and grid[low][x] == "#" and grid[low][run[0].x - 1] == "#":
					out.append_array(run)
				run.clear()
		if not out.is_empty():
			return out
	return out

## Floor-standing cells of room `ri` ("." with "#" below, not in a socket
## column band), left to right then top down.
static func floor_cells(level: Dictionary, ri: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var grid: PackedStringArray = level.get("grid", PackedStringArray())
	var room: Dictionary = level.rooms[ri]
	var mw := int(level.get("module_w", 16))
	var mh := int(level.get("module_h", 9))
	for y in range(int(room.y) * mh + 1, (int(room.y) + int(room.h)) * mh - 1):
		for x in range(int(room.x) * mw + 2, (int(room.x) + int(room.w)) * mw - 2):
			if grid[y][x] == "." and grid[y - 1][x] == "." and grid[y + 1][x] == "#":
				out.append(Vector2i(x, y))
	return out

## floor_cells() of room `ri` with room for a prop `half` cells each side:
## flat open floor under the whole width (no pit, water or platform under any
## of its cells) and no rock step in its row within `half + step` cells, where
## a ramp (LevelRoom.find_ramps, up to 4 cells long) could slope over it.
## Location bugs 2026-12-08, bug 7: a curio stood in a one-cell pit against a
## wall, its bones sticking out of the rock. Pure (tested).
static func clear_floor_cells(level: Dictionary, ri: int, half: int, step: int = 4) -> Array[Vector2i]:
	var grid: PackedStringArray = level.get("grid", PackedStringArray())
	var out: Array[Vector2i] = []
	for c: Vector2i in floor_cells(level, ri):
		var ok := true
		for dx in range(-half - step, half + step + 1):
			var x := c.x + dx
			if x < 0 or x >= grid[c.y].length():
				ok = false
				break
			if grid[c.y][x] == "#":
				ok = false
				break
			if absi(dx) <= half and (grid[c.y - 1][x] != "." or grid[c.y + 1][x] != "#" or grid[c.y][x] != "."):
				ok = false
				break
		if ok:
			out.append(c)
	return out

## Диковины: [{room, id, c (floor cell)}], min..max (+ omen curio_add), each in
## a different room of curios.kinds without an encounter, on the floor cell
## nearest the room's bottom centre; no id twice.
static func curios(level: Dictionary, tbl: Dictionary, lseed: int, omen: Dictionary = {}) -> Array:
	var cfg: Dictionary = tbl.get("curios", {})
	var list: Array = cfg.get("list", [])
	var res: Array = []
	if list.is_empty():
		return res
	var rng := _rng(lseed, 23)
	var want := rng.randi_range(int(cfg.get("min", 1)), int(cfg.get("max", 2))) + int(Omens.num(omen, "curio_add", 0.0))
	var enc := {}
	for en: Dictionary in level.get("encounters", []):
		enc[int(en.room)] = true
	var rooms: Array = []
	for room: Dictionary in level.get("rooms", []):
		if (cfg.get("kinds", []) as Array).has(String(room.kind)) and not enc.has(int(room.i)) and String(room.get("path", "")) != "link":
			rooms.append(room)
	LevelGen.shuffle(rooms, rng)
	var used := {}
	for room: Dictionary in rooms:
		if res.size() >= want:
			break
		var cells := clear_floor_cells(level, int(room.i), int(cfg.get("clear_half", 2))).filter(
			func(c: Vector2i) -> bool: return not near_chest(level, c, int(cfg.get("clear_half", 2)) + 2))
		if cells.is_empty():
			continue
		var mid := Vector2((int(room.x) + int(room.w) * 0.5) * int(level.module_w), (int(room.y) + int(room.h)) * int(level.module_h))
		var best: Vector2i = cells[0]
		for c: Vector2i in cells:
			if Vector2(c).distance_to(mid) < Vector2(best).distance_to(mid):
				best = c
		var id := _weighted_id(rng, list, used)
		used[id] = true
		res.append({ "room": int(room.i), "id": id, "c": best })
	return res

static func _weighted_id(rng: RandomNumberGenerator, list: Array, used: Dictionary) -> String:
	var total := 0.0
	for row: Dictionary in list:
		if not used.has(String(row.id)):
			total += float(row.get("weight", 1.0))
	var r := rng.randf() * total
	for row: Dictionary in list:
		if used.has(String(row.id)):
			continue
		r -= float(row.get("weight", 1.0))
		if r < 0.0:
			return String(row.id)
	return String((list[rng.randi_range(0, list.size() - 1)] as Dictionary).id)

## The curio row of `id` ({} when missing).
static func curio_row(tbl: Dictionary, id: String) -> Dictionary:
	for row: Dictionary in (tbl.get("curios", {}) as Dictionary).get("list", []):
		if String(row.id) == id:
			return row
	return {}

## Tier 1 secrets: a world hint by secret pocket walls. [{wall, kind, c}]:
## wall = index in level.walls, kind = zarubki / soroka / gnilushka, c = the
## floor cell the hint stands on (hint_off_cells from the wall, on its open side).
static func hints(level: Dictionary, tbl: Dictionary, lseed: int, omen: Dictionary = {}) -> Array:
	var cfg: Dictionary = tbl.get("secrets", {})
	var rng := _rng(lseed, 37)
	var chance := 1.0 if Omens.flag(omen, "hint_all") else float(cfg.get("hint_chance", 0.7))
	var kinds: Dictionary = cfg.get("hints", { "zarubki": 1.0 })
	var off := int(cfg.get("hint_off_cells", 2))
	var grid: PackedStringArray = level.get("grid", PackedStringArray())
	var res: Array = []
	var walls: Array = level.get("walls", [])
	for wi in walls.size():
		var roll := rng.randf()
		var kind := LevelGen._pick_w(rng, kinds)
		if roll >= chance:
			continue
		var c1: Vector2i = walls[wi].c1
		# The open side (an empty cell next to the wall's foot) is where the hero
		# comes from: the hint sits there.
		var side := 1 if c1.x + 1 < grid[c1.y].length() and grid[c1.y][c1.x + 1] == "." else -1
		# The pocket's rich chest lies behind the wall: the hint goes the other way.
		for ch: Dictionary in level.get("chests", []):
			if bool(ch.get("rich", false)) and int(ch.room) == int(walls[wi].get("room", -2)):
				side = -1 if (ch.c as Vector2i).x > c1.x else 1
		var c := Vector2i(c1.x + side * off, c1.y)
		if c.x < 0 or c.x >= grid[c.y].length() or grid[c.y][c.x] != ".":
			c = Vector2i(c1.x + side, c1.y)
		# a hint never stands on a chest: a cell or two farther out, else none
		var k := off + 1
		while near_chest(level, c) and k <= off + 3:
			var n := Vector2i(c1.x + side * k, c1.y)
			if n.x >= 0 and n.x < grid[n.y].length() and grid[n.y][n.x] == "." and n.y + 1 < grid.size() and grid[n.y + 1][n.x] != ".":
				c = n
			k += 1
		if near_chest(level, c):
			continue
		res.append({ "wall": wi, "kind": kind, "c": c, "side": side })
	return res

## True when floor cell `c` stands within `cells` cells of a chest of `level`
## on the same floor row (owner bug 2026-12-08: a berry bush and a hint stump
## stood right over a chest). Floor props keep off a chest. Pure (tested).
static func near_chest(level: Dictionary, c: Vector2i, cells: int = 2) -> bool:
	for ch: Dictionary in level.get("chests", []):
		var cc: Vector2i = ch.c
		if cc.y == c.y and absi(cc.x - c.x) <= cells:
			return true
	return false

## Tier 2: index in level.chests of the заклятый клад, -1 when none: a plain
## (not rich, not vault) chest of a nook room first, else any plain chest;
## rolled with cursed_chance, forced by the omen's cursed_force.
static func cursed_chest(level: Dictionary, tbl: Dictionary, lseed: int, omen: Dictionary = {}) -> int:
	var cfg: Dictionary = tbl.get("secrets", {})
	var rng := _rng(lseed, 41)
	var roll := rng.randf()
	if not Omens.flag(omen, "cursed_force") and roll >= float(cfg.get("cursed_chance", 0.6)):
		return -1
	var nook: Array = []
	var plain: Array = []
	var chests: Array = level.get("chests", [])
	for i in chests.size():
		var ch: Dictionary = chests[i]
		if bool(ch.get("rich", false)) or bool(ch.get("vault", false)):
			continue
		plain.append(i)
		if String((level.rooms[int(ch.room)] as Dictionary).kind) == "nook":
			nook.append(i)
	var pool := nook if not nook.is_empty() else plain
	if pool.is_empty():
		return -1
	return int(pool[rng.randi_range(0, pool.size() - 1)])

## The vow row of the заклятый клад of level seed `lseed`.
static func vow(tbl: Dictionary, lseed: int) -> Dictionary:
	var vows: Array = (tbl.get("secrets", {}) as Dictionary).get("vows", [])
	if vows.is_empty():
		return { "id": "no_hit", "line": "" }
	return vows[_rng(lseed, 43).randi_range(0, vows.size() - 1)]

## Vow check: broken when the hero was hurt (no_hit) or flared (no_flare).
static func vow_broken(vow_id: String, hurt: bool, flared: bool) -> bool:
	match vow_id:
		"no_hit":
			return hurt
		"no_flare":
			return flared
	return false

## «Секреты n/m» of a level: m = secret pocket walls + the клад (when there is
## one) + the key secret (seal vaults).
static func secret_total(level: Dictionary, cursed: int) -> int:
	return (level.get("walls", []) as Array).size() + (1 if cursed >= 0 else 0) + (level.get("seals", []) as Array).size()

## Counter text.
static func counter_text(found: int, total: int) -> String:
	return "Секреты %d/%d" % [found, total]
