## Spawns the live pieces of the late-location legend letters into a graph
## level (LD-1 Калинов мост, LD-2 Кощеево царство): crumbling spans R, the fire
## river f, fire vents j, the «Щит героя» landmark U; svetets Y, light grates Q,
## Istukan spots T and chain pendulums M. Static helpers; the World calls
## spawn() once per level after the thorns.
class_name LateHazards
extends RefCounted

## Group of every node spawn() adds (World._clear_room frees them).
const GROUP: StringName = &"late_props"

## Horizontal runs of `ch` in `grid`: Vector3i(x0, x1 (inclusive), y) cells. Pure.
static func runs(grid: PackedStringArray, ch: String) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for y in grid.size():
		var line := grid[y]
		var x := line.find(ch)
		while x >= 0:
			var x0 := x
			while x < line.length() and line[x] == ch:
				x += 1
			out.append(Vector3i(x0, x - 1, y))
			x = line.find(ch, x)
	return out

## Cuts a run of `n` cells into pieces of at most `piece` cells: [start, len]. Pure.
static func pieces(n: int, piece: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var p := maxi(1, piece)
	var k := ceili(float(n) / p)
	var at := 0
	for i in k:
		var len := n / k + (1 if i < n % k else 0)
		out.append(Vector2i(at, len))
		at += len
	return out

## Builds the nodes of `level` (LevelGen output) drawn by LevelRoom `lr` into `w`.
static func spawn(w: World, level: Dictionary, lr: LevelRoom) -> void:
	var grid: PackedStringArray = level.grid
	var lv: Dictionary = Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}
	var cfg := CrumbleSpan.timings(lv)
	for r: Vector3i in runs(grid, "R"):
		for pc: Vector2i in pieces(r.y - r.x + 1, int(lv.get("bridge_piece_cells", 3))):
			var sp := CrumbleSpan.new()
			sp.world = w
			sp.cfg = cfg
			sp.width = pc.y * lr.cell
			sp.position = Vector2((r.x + pc.x) * lr.cell, r.z * lr.cell)
			_add(w, sp)
	var fire_rects: Array = []
	for r: Vector3i in runs(grid, "f"):
		# The fire reaches down to the floor under it (the frame row).
		fire_rects.append(Rect2(r.x * lr.cell, r.z * lr.cell, (r.y - r.x + 1) * lr.cell, lr.cell + 4.0))
	if not fire_rects.is_empty():
		var fire := SmorodinaFire.new()
		fire.world = w
		fire.lr = lr
		fire.rects = fire_rects
		_add(w, fire)
	var nv := 0
	for m: Dictionary in level.get("marks", []):
		match String(m.ch):
			"j":
				var v := FireVent.new()
				v.world = w
				v.cell = lr.cell
				v.offset = nv * 1.1
				v.position = lr.cell_floor(m.c)
				_add(w, v)
				nv += 1
			"U":
				var lm := HeroShield.new()
				lm.position = lr.cell_floor(m.c)
				_add(w, lm)
	KoscheiLights.spawn(w, level, lr)
	OakTrail.spawn(w, level, lr)

## Builds the late-location pieces of a chunk room (legacy `rooms` mode, GD-06):
## `hazards` is RoomGen's layout "hazards" ([{ch, x, y, w?, h?}] world px).
## The fire has no level grid there, so its safe ledge is any floor away from
## the fire. Returns the number of nodes added.
static func spawn_chunks(w: World, hazards: Array, cell: float) -> int:
	var lv: Dictionary = Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}
	var cfg := CrumbleSpan.timings(lv)
	var fire_rects: Array = []
	var n := 0
	var nv := 0
	var np := 0
	var lights := false
	for hz: Dictionary in hazards:
		var at := Vector2(float(hz.x), float(hz.y))
		match String(hz.ch):
			"R":
				for pc: Vector2i in pieces(roundi(float(hz.w) / cell), int(lv.get("bridge_piece_cells", 3))):
					var sp := CrumbleSpan.new()
					sp.world = w
					sp.cfg = cfg
					sp.width = pc.y * cell
					sp.position = at + Vector2(pc.x * cell, 0.0)
					_add(w, sp)
					n += 1
			"f":
				fire_rects.append(Rect2(at, Vector2(float(hz.w), float(hz.h))))
			"j":
				var v := FireVent.new()
				v.world = w
				v.cell = cell
				v.offset = nv * 1.1
				v.position = at
				_add(w, v)
				nv += 1
				n += 1
			"Y":
				var s := Svetets.new()
				s.world = w
				s.position = at
				_add(w, s)
				var tg := SvetetsTarget.new()
				tg.lamp = s
				tg.world = w
				tg.position = at
				_add(w, tg)
				lights = true
				n += 2
			"M":
				var pd := ChainPendulum.new()
				pd.world = w
				pd.cell = cell
				pd.offset = np * 0.6
				pd.position = at
				_add(w, pd)
				np += 1
				n += 1
			"Q":
				var g := LightGrate.new()
				g.world = w
				g.rect = Rect2(at, Vector2(float(hz.w), float(hz.h)))
				_add(w, g)
				lights = true
				n += 1
			"T":
				var e := EnemyRoster.make(String(lv.get("istukan_kind", "statue")))
				if e:
					w.spawn_enemy(e, at, 700 + n, true, roundi(at.x) * 31 + 7)
					lights = true
	if not fire_rects.is_empty():
		var fire := SmorodinaFire.new()
		fire.world = w
		fire.rects = fire_rects
		_add(w, fire)
		n += 1
	if lights:
		var kl := KoscheiLights.new()
		kl.world = w
		kl.kind = String(lv.get("istukan_kind", "statue"))
		_add(w, kl)
		n += 1
	return n

## Adds `n` to the world in GROUP.
static func _add(w: World, n: Node) -> void:
	n.add_to_group(GROUP)
	w.add_child(n)
