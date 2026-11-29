## Кощеево царство «Свет сковывает» (LD-2): spawns the level's svetets Y (with
## their hit boxes), light grates Q (one per vertical run), chain pendulums M
## and Истуканы on T; then, as a node, keeps every Истукан (level.istukan_kind)
## standing inside a lit svetets' light frozen (look_freeze by light).
class_name KoscheiLights
extends Node2D

## Rooms where no Истукан is stood (safe nodes).
const QUIET_KINDS: Array[String] = ["entry", "fork", "altar", "junction", "lairgate", "nook", "secret"]

var world: World
var kind: String = "statue"

## Vertical runs of Q in `grid`: Vector3i(x, y0, y1) cells. Pure.
static func grate_runs(grid: PackedStringArray) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var cols := {}
	for y in grid.size():
		var line := grid[y]
		var x := line.find("Q")
		while x >= 0:
			if not cols.has(x):
				cols[x] = []
			(cols[x] as Array).append(y)
			x = line.find("Q", x + 1)
	for x: int in cols:
		var ys: Array = cols[x]
		var y0: int = ys[0]
		var prev: int = ys[0]
		for i in range(1, ys.size() + 1):
			var y: int = ys[i] if i < ys.size() else -100
			if y != prev + 1:
				out.append(Vector3i(x, y0, prev))
				y0 = y
			prev = y
	return out

## True when an Истукан at `pos` stands in one of the light circles
## Vector3(x, y, r) of `lights` and so is frozen. Pure.
static func frozen(pos: Vector2, lights: Array) -> bool:
	for c: Vector3 in lights:
		if pos.distance_to(Vector2(c.x, c.y)) <= c.z:
			return true
	return false

## Builds the light pieces of `level` into `w` (no-op for levels without them).
static func spawn(w: World, level: Dictionary, lr: LevelRoom) -> void:
	var lv: Dictionary = Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}
	var any := false
	var np := 0
	for m: Dictionary in level.get("marks", []):
		var ri := int(m.room)
		match String(m.ch):
			"Y":
				var s := Svetets.new()
				s.world = w
				s.position = lr.cell_floor(m.c)
				LateHazards._add(w, s)
				var tg := SvetetsTarget.new()
				tg.lamp = s
				tg.world = w
				tg.position = s.position
				LateHazards._add(w, tg)
				any = true
			"M":
				var pd := ChainPendulum.new()
				pd.world = w
				pd.cell = lr.cell
				pd.offset = np * 0.6
				pd.position = Vector2((m.c.x + 0.5) * lr.cell, m.c.y * lr.cell)
				LateHazards._add(w, pd)
				np += 1
			"T":
				var room: Dictionary = level.rooms[ri]
				if String(room.kind) in QUIET_KINDS:
					continue
				var e := EnemyRoster.make(String(lv.get("istukan_kind", "statue")))
				if e:
					w.spawn_enemy(e, lr.cell_floor(m.c), 700 + ri, true, ri * 31 + 7)
					any = true
	for r: Vector3i in grate_runs(level.grid):
		var g := LightGrate.new()
		g.world = w
		g.rect = Rect2(r.x * lr.cell, r.y * lr.cell, lr.cell, (r.z - r.y + 1) * lr.cell)
		LateHazards._add(w, g)
		any = true
	if any:
		var kl := KoscheiLights.new()
		kl.world = w
		kl.kind = String(lv.get("istukan_kind", "statue"))
		LateHazards._add(w, kl)

func _physics_process(_dt: float) -> void:
	var lights: Array = []
	for n in get_tree().get_nodes_in_group(Brazier.GROUP):
		var s := n as Svetets
		if s and s.lit:
			lights.append(s.light_circle())
	if lights.is_empty():
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.dead and e.kind_id == kind and frozen(e.position + Vector2(0, -30), lights):
			e.stun = maxf(e.stun, 0.15)
