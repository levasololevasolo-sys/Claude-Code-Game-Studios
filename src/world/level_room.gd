## The whole location level as one Room (GDD level-structure §3.5, §3.9 stage 1):
## builds collision from the LevelGen grid (`#` merged into static rectangles,
## `=` and `B` one-way platforms, `~` bog water and `^` thorn strips are zones
## read by the hero and the thorn Traps), draws it with LevelArt per room, and
## answers grid questions (floor under a point, the floor span an enemy may walk,
## which room a point is in, bog water). The rest of the World treats it as a
## Room whose layout.w is the level width.
class_name LevelRoom
extends Room

## The LevelGen level dictionary.
var level: Dictionary = {}
var cell: float = 40.0
var cols: int = 0
var rows: int = 0
var grid: PackedStringArray = PackedStringArray()
var mw: int = 16
var mh: int = 9
## The level's backgrounds (surface backdrop, landmarks, caves).
var backdrop: LevelBackdrop
## Smooth ground (owner 2026-11-30: «не ступеньки, а плавные переходы»): the
## ramps laid on low steps, see find_ramps(); world px triangles.
var ramps: Array = []
## Air cells a ramp fills (Vector2i -> ramp index): rims, grass and wall
## shading skip them.
var ramp_cells: Dictionary = {}

## Builds collision and art for `l` (LevelGen.build output).
func build_level(l: Dictionary) -> void:
	level = l
	add_to_group(GROUP)
	cell = float(l.get("cell", 40))
	cols = int(l.cols)
	rows = int(l.rows)
	mw = int(l.module_w)
	mh = int(l.module_h)
	grid = l.grid
	var solids := merged_rects("#")
	var plats: Array = []
	# A walk-in izba's roof is its painted roof line (IzbaHouse), not a flat
	# plank over the slopes (owner 2026-12-08: the hero ran on air there).
	var izba_look: Dictionary = IzbaHouse.load_data().get("look", {})
	var roofed := IzbaHouse.walk_in_roof_cells(grid, int(izba_look.get("min_rows", 3)))
	for y in rows:
		var line := grid[y]
		var x := 0
		while x < cols:
			if _oneway(line[x]) and not roofed.has(Vector2i(x, y)):
				var x0 := x
				while x < cols and _oneway(line[x]) and not roofed.has(Vector2i(x, y)):
					x += 1
				plats.append(Vector3(x0 * cell, y * cell, (x - x0) * cell))
			else:
				x += 1
	var lv: Dictionary = Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}
	ramps = find_ramps(grid, busy_cells(l), lv.get("ramp_len", {"1": [2], "2": [4, 3]}), int(lv.get("ramp_max_h", 2)))
	for i in ramps.size():
		for c: Vector2i in (ramps[i] as Dictionary).cells:
			ramp_cells[c] = i
	layout = { "w": cols * cell, "h": rows * cell, "plats": plats, "packs": [], "solids": solids, "top": 0.0, "portal": false, "level": true,
		"surfaces": off_ramps(surfaces(grid), ramp_cells, cell),
		"ground": off_ramps(surfaces(grid, cell, true), ramp_cells, cell) }
	var body := StaticBody2D.new()
	body.collision_layer = 1
	for r: Rect2 in solids:
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		shape.position = r.get_center()
		body.add_child(shape)
	# Nothing outside the rooms can be entered (owner 2026-11-30: from a ledge
	# of the earth between surface rooms the hero ran off the map): the open
	# cells outside every room, the sky over the surface among them, hold an
	# invisible wall.
	for r: Rect2 in outside_walls(l):
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size * cell
		shape.shape = rect
		shape.position = r.get_center() * cell
		body.add_child(shape)
	for rp: Dictionary in ramps:
		var shape := CollisionShape2D.new()
		var poly := ConvexPolygonShape2D.new()
		var pts := PackedVector2Array()
		for q: Vector2 in rp.pts:
			pts.append(q * cell)
		poly.points = pts
		shape.shape = poly
		body.add_child(shape)
	add_child(body)
	var pb := StaticBody2D.new()
	pb.collision_layer = 2
	for p: Vector3 in plats:
		var shape := CollisionShape2D.new()
		var seg := RectangleShape2D.new()
		seg.size = Vector2(p.z, 16)
		shape.shape = seg
		shape.one_way_collision = true
		shape.position = Vector2(p.x + p.z / 2.0, p.y + 8)
		pb.add_child(shape)
	add_child(pb)
	# Backgrounds (LevelBackdrop): the surface sky and landmarks follow the hero
	# along the level; underground rooms get the cave wall shader.
	var bspec := LevelBackdrop.spec_for(String(look.get("props", "ruins")))
	backdrop = LevelBackdrop.new()
	add_child(backdrop)
	backdrop.build(self, vis, bspec)
	var fill := LevelArt.new()
	fill.lr = self
	fill.t = vis.get("terrain", {})
	fill.earth = bspec
	fill.mode = "fill"
	add_child(fill)
	for room: Dictionary in l.rooms:
		var a := LevelArt.new()
		a.lr = self
		a.t = vis.get("terrain", {})
		a.room = room
		a.earth = bspec
		a.mode = "room"
		add_child(a)
		if bspec.has("dress"):
			var dec := LevelDecor.new()
			dec.lr = self
			dec.room = room
			dec.spec = bspec
			add_child(dec)
			var cr := Critters.new()
			cr.decor = dec
			cr.spec = bspec
			add_child(cr)
	# Painted columns and raised rock over the tiled earth (ElevationDress).
	var eloc := String(bspec.get("elevations", bspec.get("dress", "")))
	if eloc != "" and ElevationDress.has_art(eloc):
		var ed := ElevationDress.new()
		ed.lr = self
		ed.loc = eloc
		add_child(ed)
	# LR-9: houses the hero walks into (h / d cells, r roofs).
	IzbaHouse.attach(self)
	# LR-24: a different idol at each crossroads.
	ForkIdols.attach(self)
	# LR-26: a flock of night birds over the surface now and then.
	var nb := NightBirds.new()
	nb.lr = self
	nb.spec = bspec
	add_child(nb)

## Cells a ramp must leave alone: every mark, chest and mob pack spot of
## level `l` (they stand in that air cell on the floor below it).
static func busy_cells(l: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["marks", "chests", "packs"]:
		for m: Variant in l.get(key, []):
			if m is Dictionary and (m as Dictionary).has("c"):
				out[(m as Dictionary).c] = true
	return out

## Ramps on the low steps of grid `g` (owner 2026-11-30: smooth transitions,
## honest cliffs only where the ground drops far). A step is a solid `#`
## column whose open top sits h rows (1..max_h) above the floor next to it; a
## ramp then fills the air on the low side as a slope: lens[str(h)] cells
## long, the first length that fits. It fits when each of those cells is
## plain air ("."), not in `busy`, not claimed by another ramp, stands on solid floor, has air above the ramp's top row,
## and the cell past the foot is plain floor (no thorns, water or pit). A
## post one cell wide keeps its walls. Taller drops stay cliffs. Returns [{pts: [Vector2 in cell units: top, foot, corner], cells:
## [Vector2i], h, side, len}]. Pure (tested).
static func find_ramps(g: PackedStringArray, busy: Dictionary, lens: Dictionary, max_h: int) -> Array:
	var out: Array = []
	var taken := {}
	var rows_n := g.size()
	if rows_n == 0:
		return out
	var cols_n := g[0].length()
	var at_c := func(x: int, y: int) -> String:
		if x < 0 or y < 0 or y >= rows_n or x >= g[y].length():
			return "#"
		return g[y][x]
	for y in range(1, rows_n):
		for x in cols_n:
			if at_c.call(x, y) != "#" or at_c.call(x, y - 1) == "#":
				continue
			for side: int in [-1, 1]:
				var h := 0
				while h <= max_h and at_c.call(x + side, y + h) == ".":
					h += 1
				if h < 1 or h > max_h or at_c.call(x + side, y + h) != "#":
					continue
				var face := true
				for dy in h + 1:
					face = face and at_c.call(x, y + dy) == "#"
				if not face:
					continue  # a ledge with air under it, not a step
				# a post one cell wide stays a post (a designed obstacle)
				if at_c.call(x - side, y) != "#":
					continue
				for ln: Variant in lens.get(str(h), []):
					var n := int(ln)
					var cells: Array[Vector2i] = []
					var ok := true
					for k in range(1, n + 1):
						var cx := x + side * k
						if at_c.call(cx, y + h) != "#" or at_c.call(cx, y - 1) == "#":
							ok = false
							break
						for dy in h:
							var c := Vector2i(cx, y + dy)
							if at_c.call(c.x, c.y) != "." or busy.has(c) or taken.has(c):
								ok = false
								break
							cells.append(c)
						if not ok:
							break
					# past the foot: plain floor or the next step down of a stair,
					# never thorns, water or a pit
					var bx := x + side * (n + 1)
					var past: String = at_c.call(bx, y + h - 1)
					var ground: bool = at_c.call(bx, y + h) == "#" or (at_c.call(bx, y + h) == "." and at_c.call(bx, y + h + 1) == "#")
					if ok and not (past in [".", "#"] and ground):
						ok = false
					if not ok:
						continue
					var edge := float(x + 1) if side > 0 else float(x)
					var foot := edge + side * n
					out.append({ "pts": [Vector2(edge, y), Vector2(foot, y + h), Vector2(edge, y + h)],
						"cells": cells, "h": h, "side": side, "len": n })
					for c: Vector2i in cells:
						taken[c] = true
					break
	return out

## Surface runs (surfaces()) with the stretches under a ramp cut out, so grass
## and lamps never stand inside a slope. Pure.
static func off_ramps(surf: Array, cells: Dictionary, c: float) -> Array:
	if cells.is_empty():
		return surf
	var out: Array = []
	for sf: Vector3 in surf:
		var cy := int(round(sf.z / c)) - 1
		var x := int(round(sf.x / c))
		var x1 := int(round(sf.y / c))
		var x0 := x
		while x <= x1:
			if x == x1 or cells.has(Vector2i(x, cy)):
				if x > x0:
					out.append(Vector3(x0 * c, x * c, sf.z))
				x0 = x + 1
			x += 1
	return out

## Rectangles (world px) covering every cell of `chars`, rows merged vertically.
func merged_rects(chars: String) -> Array:
	var out: Array = []
	var open := {}
	for y in rows + 1:
		var runs := {}
		if y < rows:
			var line := grid[y]
			var x := 0
			while x < cols:
				if chars.contains(line[x]):
					var x0 := x
					while x < cols and chars.contains(line[x]):
						x += 1
					runs[Vector2i(x0, x)] = true
				else:
					x += 1
		var nxt := {}
		for k: Vector2i in open:
			if runs.has(k):
				nxt[k] = open[k]
			else:
				out.append(Rect2(k.x * cell, int(open[k]) * cell, (k.y - k.x) * cell, (y - int(open[k])) * cell))
		for k: Vector2i in runs:
			if not nxt.has(k):
				nxt[k] = y
		open = nxt
	return out

## Floor tops a thing can stand on and see the sky from: Vector3(x0, x1, y) in
## world px for each run of `#` or one-way cells whose cell above is open air
## (not solid, not a platform, not bog water or thorns). The VFX grass and lamps
## stand only on these, so they never float or sit inside rock. Pure (tested).
##
## `ground_only`: only ground a thing can grow from (VFX lamps and grass): `#`
## cells under open air, never a one-way plank, an izba roof (`r`) or a house's
## floor (owner bug 2026-12-08: a glowing stump grew on an izba's ridge).
static func surfaces(g: PackedStringArray, c: float = 40.0, ground_only: bool = false) -> Array:
	var out: Array = []
	for y in range(1, g.size()):
		var line := g[y]
		var up := g[y - 1]
		var x := 0
		var n := mini(line.length(), up.length())
		while x < n:
			if _floor_cell(line[x], up[x], ground_only):
				var x0 := x
				while x < n and _floor_cell(line[x], up[x], ground_only):
					x += 1
				out.append(Vector3(x0 * c, x * c, y * c))
			else:
				x += 1
	return out

static func _floor_cell(ch: String, above: String, ground_only: bool = false) -> bool:
	if ground_only and (ch != "#" or above == "h" or above == "d"):
		return false
	return (ch == "#" or _oneway(ch)) and not (above == "#" or _oneway(above) or above == "~" or above == "^" or above == "f" or above == "R" or above == "Q")

static func _oneway(ch: String) -> bool:
	return ch == "=" or ch == "B" or ch == "r"

## Grid character at cell `c` ("#" outside the level).
func at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
		return "#"
	return grid[c.y][c.x]

## Cell of a world point.
func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / cell), floori(p.y / cell))

## Where a thing dropped at world point `p` comes to rest: lifted out of the
## rock (up to `climb` cells up, else the nearest open column within `climb`
## cells sideways) and laid on the first floor below. `p` itself when no open
## cell is near or no floor lies under it. One rule for every loose thing in a
## level (weapon drops, idols, curios: location bugs 2026-12-08, bugs 5, 21).
func rest_point(p: Vector2, climb: int = 6) -> Vector2:
	var c := cell_of(p - Vector2(0, 1))
	var open := Vector2i(-1, -1)
	for d in climb + 1:
		if not solid(c + Vector2i(0, -d)):
			open = c + Vector2i(0, -d)
			break
	if open.x < 0:
		for d in range(1, climb + 1):
			for sx: int in [-1, 1]:
				if open.x < 0 and not solid(c + Vector2i(sx * d, 0)):
					open = c + Vector2i(sx * d, 0)
		if open.x < 0:
			return p
	var x := p.x if open.x == c.x else (open.x + 0.5) * cell
	var y := floor_below(Vector2(x, (open.y + 1) * cell - 1.0))
	if y >= rows * cell:
		return p
	return Vector2(x, y)

## Group of the live level (WorldText finds the open span round a label).
const GROUP: StringName = &"level_room"

## The open air round world point `p` along its row: Vector2(x0, x1) in world
## px between the nearest solid cells left and right (at most `reach` cells
## each way); Vector2.ZERO when `p` itself is inside rock. World labels keep
## inside it (WorldText.glow, bug 6 of the location bugs 2026-12-08).
func open_span(p: Vector2, reach: int = 40) -> Vector2:
	var c := cell_of(p)
	if solid(c):
		return Vector2.ZERO
	var l := c.x
	while l > c.x - reach and not solid(Vector2i(l - 1, c.y)):
		l -= 1
	var r := c.x
	while r < c.x + reach and not solid(Vector2i(r + 1, c.y)):
		r += 1
	return Vector2(l * cell, (r + 1) * cell)

## True when the cell blocks (solid earth or an unbroken breakable wall cell).
func solid(c: Vector2i) -> bool:
	var ch := at(c)
	return ch == "#"

## True when a hero or an enemy can stand on top of cell `c`.
func floor_cell(c: Vector2i) -> bool:
	var ch := at(c)
	# R (LD-1 crumbling span) holds like a platform while whole (CrumbleSpan).
	return ch == "#" or _oneway(ch) or ch == "S" or ch == "R"

## Height (world y) of the first floor at or below `p` in its column; the level
## bottom when none.
func floor_below(p: Vector2) -> float:
	var c := cell_of(p - Vector2(0, 1))
	for y in range(maxi(c.y, 0), rows):
		if floor_cell(Vector2i(c.x, y)) and not floor_cell(Vector2i(c.x, y - 1)):
			return y * cell
	return rows * cell

## The walkable span [x0, x1] (world px) of the floor under the feet at `p`, and
## whether each end is a wall (true) or a drop / thorns (false):
## {x0, x1, y, wall_l, wall_r}. Enemies patrol inside it (level-structure §3.9).
func span_at(p: Vector2) -> Dictionary:
	var y := floor_below(p)
	var fy := roundi(y / cell)
	var c := cell_of(Vector2(p.x, y - cell * 0.5))
	var l := c.x
	var wall_l := false
	while true:
		var n := Vector2i(l - 1, c.y)
		if solid(n) or at(n) == "S" or at(n) == "A" or at(n) == "Q":
			wall_l = true
			break
		if not floor_cell(Vector2i(l - 1, fy)) or at(n) == "^":
			break
		l -= 1
	var r := c.x
	var wall_r := false
	while true:
		var n := Vector2i(r + 1, c.y)
		if solid(n) or at(n) == "S" or at(n) == "A" or at(n) == "Q":
			wall_r = true
			break
		if not floor_cell(Vector2i(r + 1, fy)) or at(n) == "^":
			break
		r += 1
	return { "x0": l * cell, "x1": (r + 1) * cell, "y": y, "wall_l": wall_l, "wall_r": wall_r }

## True when `p` (feet) stands in bog water `~`.
func in_bog(p: Vector2) -> bool:
	return at(cell_of(p - Vector2(0, 4))) == "~"

## True per cell (rows of bools as bytes 1/0) when cell (x, y) of `l` lies in
## a room's rect. Pure.
static func room_mask(l: Dictionary) -> Array:
	var mw_: int = int(l.module_w)
	var mh_: int = int(l.module_h)
	var out: Array = []
	for y in int(l.rows):
		var row := PackedByteArray()
		row.resize(int(l.cols))
		row.fill(0)
		out.append(row)
	for r: Dictionary in l.rooms:
		for y in range(int(r.y) * mh_, (int(r.y) + int(r.h)) * mh_):
			for x in range(int(r.x) * mw_, (int(r.x) + int(r.w)) * mw_):
				if y >= 0 and y < out.size() and x >= 0 and x < int(l.cols):
					out[y][x] = 1
	return out

## Invisible walls, in cells: row runs of the open (not "#") cells of level `l`
## that lie outside every room, so the hero can never leave the rooms (the sky
## over the surface, the air over the earth between surface rooms). Pure.
static func outside_walls(l: Dictionary) -> Array:
	var mask := room_mask(l)
	var g: PackedStringArray = l.grid
	var out: Array = []
	for y in g.size():
		var line := g[y]
		var x := 0
		while x < line.length():
			if line[x] != "#" and mask[y][x] == 0:
				var x0 := x
				while x < line.length() and line[x] != "#" and mask[y][x] == 0:
					x += 1
				out.append(Rect2(x0, y, x - x0, 1))
			else:
				x += 1
	return out

## Index of the room holding world point `p`, -1 outside every room.
func room_at(p: Vector2) -> int:
	var m := Vector2i(floori(p.x / (cell * mw)), floori(p.y / (cell * mh)))
	return LevelGen.room_at_module(level, m)

## World rect of room `i`.
func room_rect(i: int) -> Rect2:
	var r: Dictionary = level.rooms[i]
	return Rect2(float(r.x) * mw * cell, float(r.y) * mh * cell, float(r.w) * mw * cell, float(r.h) * mh * cell)

## World position of a marker cell's floor point (bottom-centre of the cell).
func cell_floor(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * cell, (c.y + 1) * cell)

## True when the feet at `p` stand on a one-way platform (drop-through).
func oneway_under(p: Vector2) -> bool:
	return _oneway(at(cell_of(p + Vector2(0, 4))))

## The standing cell of room `ri` nearest to cell `o` (an empty cell with an
## empty cell above and a floor below): where the hook pulls the hero.
func stand_near(o: Vector2i, ri: int) -> Vector2i:
	var rc := room_rect(ri)
	var best := o
	var best_d := INF
	for y in range(int(rc.position.y / cell), int(rc.end.y / cell)):
		for x in range(int(rc.position.x / cell), int(rc.end.x / cell)):
			var c := Vector2i(x, y)
			if not standable(c):
				continue
			var d := Vector2(c).distance_to(Vector2(o))
			if d < best_d:
				best_d = d
				best = c
	return best

## True when a hero or a walker can stand in cell `c`: two free cells of
## height over a floor, and `c` itself is no platform.
func standable(c: Vector2i) -> bool:
	return not (solid(c) or solid(c + Vector2i(0, -1)) or not floor_cell(c + Vector2i(0, 1)) or floor_cell(c))

## A stand cell of room `ri` whose floor point lies at least `min_d` px from
## `from`, the nearest to `near` among them; the farthest from `from` when no
## cell of the room is that far; `near`'s own cell when the room has no stand
## cell at all. Keeps a door's arrival spot clear of enemies (World.clear_arrival).
func stand_away(from: Vector2, ri: int, min_d: float, near: Vector2) -> Vector2i:
	var rc := room_rect(ri)
	var best := cell_of(near)
	var best_d := INF
	var far := best
	var far_d := -1.0
	for y in range(int(rc.position.y / cell), int(rc.end.y / cell)):
		for x in range(int(rc.position.x / cell), int(rc.end.x / cell)):
			var c := Vector2i(x, y)
			if not standable(c):
				continue
			var fp := cell_floor(c)
			var dh := fp.distance_to(from)
			if dh > far_d:
				far_d = dh
				far = c
			if dh < min_d:
				continue
			var dn := fp.distance_to(near)
			if dn < best_d:
				best_d = dn
				best = c
	return best if best_d < INF else far

## Fits an enemy to the level before it enters the tree: a walker gets its own
## floor height and the floor span it may walk (never off a ledge), a flyer the
## frame of its room (edge case 6).
func fit_enemy(e: Enemy) -> void:
	var ri := room_at(e.position)
	if e.flies:
		if ri >= 0:
			e.fly_box = room_rect(ri).grow(-cell)
		return
	var sp := span_at(e.position)
	e.floor_y = float(sp.y)
	e.position.y = e.floor_y
	e.span = Vector2(float(sp.x0), float(sp.x1))
	e.span_wall = Vector2i(1 if bool(sp.wall_l) else 0, 1 if bool(sp.wall_r) else 0)

func _draw() -> void:
	pass
