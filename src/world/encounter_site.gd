## The node that plays one встреча-задача in a level room (redesign plan У-2;
## rules: EncounterRunner, data: assets/data/encounters.json). Waits for the
## hero to step inside the room, then: roots shut the room's doors (kinds with
## lock), the waves come (PackRecipes formation, each wave cut to its share of
## the room's threat budget), the чур stands (defend) or the nest broods
## (nest). Won: the roots open, a defended чур flares and burns the nav, a
## chest appears. Failed (time out or the чур drained): the roots open, no
## chest. Drawn procedurally: ink outline #0e0a08, moonlit palette.
class_name EncounterSite
extends Node2D

const INK: Color = Color("#0e0a08")
const ROOT: Color = Color("#4a3a52")
const ROOT_HI: Color = Color("#8a74a8")
const CHUR_WOOD: Color = Color("#6b5640")
const CHUR_FIRE: Color = Color("#ffd27a")
const MOON: Color = Color("#cfd8ff")

var world: World
var lr: LevelRoom
## {room, id, kind, stage, k, marks} from LevelGen.assign_encounters.
var info: Dictionary = {}
var runner: EncounterRunner
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Enemies this encounter spawned.
var mine: Array[Enemy] = []
var chur_at: Vector2 = Vector2.ZERO
var nest: EncounterNest
var _locks: Array[Rect2] = []
var _body: StaticBody2D
var _banner_t: float = 0.0
var _banner: String = ""
var _high: Vector2i = Vector2i(-1, -1)
var _anim: float = 0.0
var _flare_t: float = 0.0

## Sets up the site of encounter `p_info` in level room `p_lr` of `p_world`.
func setup(p_world: World, p_lr: LevelRoom, p_info: Dictionary, rseed: int) -> void:
	world = p_world
	lr = p_lr
	info = p_info
	rng.seed = rseed
	var enc := Tune.table(EncounterRunner.TABLE)
	runner = EncounterRunner.make(EncounterRunner.row(enc, String(info.id)), enc.get("kinds", {}))
	var ri := int(info.room)
	var rc := lr.room_rect(ri)
	chur_at = lr.cell_floor(lr.stand_near(Vector2i(int(rc.get_center().x / lr.cell), int(rc.get_center().y / lr.cell)), ri))
	if runner.win_rule() == "nest":
		nest = EncounterNest.new()
		nest.hits_max = int(runner.kind_row.get("nest_hits", 9))
		nest.world = world
		nest.position = _far_mark()
		world.add_child(nest)

## Room-rect inset the hero must be inside to start the encounter.
static func trigger_rect(rc: Rect2, inset: float) -> Rect2:
	return rc.grow(-inset)

## World rect of socket `s` of exported room `room` (LevelGen export: module
## x, y, w, h already offset; `mw`, `mh` module cells; `cell` px). The rect is
## the 4-cell opening, the same cells LevelGen.socket_cells opens. Pure.
static func socket_rect(room: Dictionary, s: String, mw: int, mh: int, cell: float) -> Rect2:
	var k := int(s.substr(1))
	var rx := int(room.x) * mw
	var ry := int(room.y) * mh
	match s[0]:
		"L":
			return Rect2(rx * cell, (ry + k * mh + 4) * cell, cell, 4 * cell)
		"R":
			return Rect2((rx + int(room.w) * mw - 1) * cell, (ry + k * mh + 4) * cell, cell, 4 * cell)
		"T":
			return Rect2((rx + k * mw + 6) * cell, ry * cell, 4 * cell, cell)
	return Rect2((rx + k * mw + 6) * cell, (ry + int(room.h) * mh - 1) * cell, 4 * cell, cell)

func _room() -> Dictionary:
	return lr.level.rooms[int(info.room)]

func _physics_process(dt: float) -> void:
	_anim += dt
	_banner_t = maxf(0.0, _banner_t - dt)
	_flare_t = maxf(0.0, _flare_t - dt)
	queue_redraw()
	if runner == null or world == null or world.player == null:
		return
	var sdt := dt * world.time_mult()
	if runner.state == "idle":
		var rc := lr.room_rect(int(info.room))
		if trigger_rect(rc, lr.cell * float(Tune.data.get("encounter_trigger_cells", 2.5))).has_point(world.player.position):
			_begin()
		return
	if runner.done():
		return
	var alive := 0
	var near := 0
	var chur_r := float(runner.kind_row.get("chur_r", 0.0))
	for e in mine:
		if is_instance_valid(e) and not e.dead:
			alive += 1
			if chur_r > 0.0 and e.position.distance_to(chur_at) <= chur_r:
				near += 1
	for ev: Dictionary in runner.tick(sdt, { "alive": alive, "attackers": near, "nest_broken": nest == null or nest.dead }):
		match String(ev.ev):
			"spawn":
				_spawn_wave(runner.waves()[int(ev.wave)])
			"brood":
				_spawn_wave(runner.def.get("brood", {}))
			"won":
				_win()
			"failed":
				_end()

func _begin() -> void:
	runner.start()
	_banner = String(runner.kind_row.get("banner", runner.kind_row.get("name", "")))
	_banner_t = float(Tune.data.get("encounter_banner_time", 2.5))
	if bool(runner.kind_row.get("lock", false)):
		_lock()

func _lock() -> void:
	var room := _room()
	_body = StaticBody2D.new()
	_body.collision_layer = 1
	for s: String in room.get("used", []):
		var r := socket_rect(room, s, lr.mw, lr.mh, lr.cell)
		_locks.append(r)
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		shape.position = r.get_center()
		_body.add_child(shape)
	add_child(_body)

func _end() -> void:
	_locks.clear()
	if _body:
		_body.queue_free()
		_body = null
	if world:
		world.add_shake(Tune.f("shake_hit"))

func _win() -> void:
	_end()
	if runner.win_rule() == "survive":
		_flare_t = 1.0
		world.add_flash(0.6)
		for e in mine:
			if is_instance_valid(e) and not e.dead:
				var h := Hit.new()
				h.dmg = (e.hp + e.tina + e.ward) * 2.0 + 1.0
				h.ignore_cap = true
				h.from_x = chur_at.x
				e.hurt(h)
	var ch := Chest.new()
	ch.world = world
	ch.rich = String(runner.def.get("reward", "chest")) == "rich"
	ch.position = chur_at
	world.add_child(ch)
	_banner = "Заслон пройден"
	_banner_t = 1.6

## Spawns one wave (encounters.json wave row) awake, in its formation.
func _spawn_wave(wave: Dictionary) -> void:
	if wave.is_empty():
		return
	var table := Tune.table("enemies")
	var ros := EnemyRoster.for_tier(world.tier, Tune.table("locations"), Tune.data)
	var runs: int = world.director.game.meta.runs if world.director and world.director.game and world.director.game.meta else int(ThreatBudget.config().novice_runs)
	var w := EncounterRunner.wave_kinds(rng, wave, world.tier, int(info.k), runs, (Tune.table(PackRecipes.TABLE).get("recipes", []) as Array),
		ros.intro, table, Tune.data, ThreatBudget.config())
	var at := _spawn_point(String(wave.get("spawn", "E")))
	var rc := PackRecipes.config(Tune.data)
	var gap := float((Tune.data.get("level", {}) as Dictionary).get("member_gap", 70.0))
	var away := 1 if at.x < world.player.position.x else -1
	away = -away  # the back row stands farther from the hero
	var sp := lr.span_at(at)
	var kinds: Array = w.kinds
	for j in kinds.size():
		var e := EnemyRoster.make(String(kinds[j]))
		if e == null:
			continue
		if j in (w.elites as Array) and bool(lr.level.get("elites_ok", false)):
			e.mark = EliteMarks.pick(rng, String(kinds[j]), Tune.data)
		var off := PackRecipes.slot_offset(w.slots, j, away, gap, rc)
		var p := Vector2(clampf(at.x + off.x, float(sp.x0) + 30.0, float(sp.x1) - 30.0), at.y + off.y)
		if PackRecipes.flies(String(kinds[j]), table) and off.y == 0.0:
			p.y -= rng.randf_range(140.0, 200.0)
		mine.append(world.spawn_enemy(e, p, 9000 + int(info.room), false, rng.randi()))
	world.add_ring(at, 90.0)

func _spawn_point(kind: String) -> Vector2:
	var ri := int(info.room)
	var marks: Array = info.get("marks", [])
	match kind:
		"high":
			return lr.cell_floor(_high_cell())
		"edge":
			var room := _room()
			var px := world.player.position.x
			var best := Vector2.INF
			for s: String in room.get("used", []):
				if not s[0] in ["L", "R"]:
					continue
				var r := socket_rect(room, s, lr.mw, lr.mh, lr.cell)
				var inward := 3 if s[0] == "L" else -3
				var c := lr.stand_near(Vector2i(int(r.position.x / lr.cell) + inward, int(r.end.y / lr.cell) - 1), ri)
				var p := lr.cell_floor(c)
				if best == Vector2.INF or absf(p.x - px) > absf(best.x - px):
					best = p
			if best != Vector2.INF:
				return best
	if not marks.is_empty():
		return lr.cell_floor(marks[rng.randi_range(0, marks.size() - 1)])
	return chur_at

## The standing cell highest up in the room (the bombard ledge).
func _high_cell() -> Vector2i:
	if _high.x >= 0:
		return _high
	var rc := lr.room_rect(int(info.room))
	var best := lr.stand_near(Vector2i(int(rc.get_center().x / lr.cell), int(rc.position.y / lr.cell) + 2), int(info.room))
	for y in range(int(rc.position.y / lr.cell) + 1, int(rc.end.y / lr.cell) - 1):
		for x in range(int(rc.position.x / lr.cell) + 2, int(rc.end.x / lr.cell) - 2):
			var c := Vector2i(x, y)
			if lr.solid(c) or lr.solid(c + Vector2i(0, -1)) or not lr.floor_cell(c + Vector2i(0, 1)) or lr.floor_cell(c):
				continue
			if c.y < best.y:
				best = c
	_high = best
	return best

func _far_mark() -> Vector2:
	var marks: Array = info.get("marks", [])
	if marks.is_empty():
		return chur_at
	var room := _room()
	var from_left := String(room.get("entry", "L0")).begins_with("L") or String(room.get("entry", "")).begins_with("T")
	var best: Vector2i = marks[0]
	for c: Vector2i in marks:
		if (from_left and c.x > best.x) or (not from_left and c.x < best.x):
			best = c
	return lr.cell_floor(best)

func _draw() -> void:
	for r in _locks:
		_draw_roots(r)
	if runner == null:
		return
	if runner.win_rule() == "survive" and runner.state != "failed":
		_draw_chur()
	if runner.state == "active" or _banner_t > 0.0:
		_draw_banner()

## Roots across a locked door: thick ink-outlined twisted bars.
func _draw_roots(r: Rect2) -> void:
	var vertical := r.size.y > r.size.x
	var n := 4
	for i in n:
		var pts := PackedVector2Array()
		for s in 7:
			var f := s / 6.0
			var wob := sin(_anim * 1.5 + i * 1.7 + f * 6.0) * 5.0
			if vertical:
				pts.append(Vector2(r.position.x + r.size.x * (0.2 + 0.6 * i / float(n - 1)) + wob, r.position.y + r.size.y * f))
			else:
				pts.append(Vector2(r.position.x + r.size.x * f, r.position.y + r.size.y * (0.2 + 0.6 * i / float(n - 1)) + wob))
		draw_polyline(pts, INK, 11.0)
		draw_polyline(pts, ROOT, 7.0)
		draw_polyline(pts, Color(ROOT_HI, 0.6), 2.0)

## The чур: a carved post with a fire on top; its fire shrinks with its hp.
func _draw_chur() -> void:
	var p := chur_at
	var k := clampf(runner.chur_hp / maxf(1.0, float(runner.kind_row.get("chur_hp", 100.0))), 0.0, 1.0)
	var body := Rect2(p.x - 16, p.y - 130, 32, 130)
	draw_rect(body.grow(4), INK)
	draw_rect(body, CHUR_WOOD)
	draw_rect(Rect2(p.x - 26, p.y - 140, 52, 16).grow(3), INK)
	draw_rect(Rect2(p.x - 26, p.y - 140, 52, 16), CHUR_WOOD.darkened(0.2))
	# Carved face: two eyes and a mouth line.
	draw_circle(Vector2(p.x - 7, p.y - 100), 4, INK)
	draw_circle(Vector2(p.x + 7, p.y - 100), 4, INK)
	draw_line(Vector2(p.x - 8, p.y - 84), Vector2(p.x + 8, p.y - 84), INK, 4.0)
	var fire := 10.0 + 22.0 * k + sin(_anim * 9.0) * 3.0
	var top := Vector2(p.x, p.y - 150)
	if k > 0.0:
		draw_circle(top, fire * 2.2, Color(CHUR_FIRE, 0.12 + 0.1 * k))
		var flame := PackedVector2Array([top + Vector2(-fire * 0.6, 0), top + Vector2(0, -fire * 1.6), top + Vector2(fire * 0.6, 0)])
		draw_colored_polygon(flame, CHUR_FIRE)
		draw_polyline(flame + PackedVector2Array([flame[0]]), INK, 3.0)
	var chur_r := float(runner.kind_row.get("chur_r", 0.0))
	if runner.state == "active":
		draw_arc(p, chur_r, PI, TAU, 40, Color(CHUR_FIRE, 0.35), 3.0)
	if _flare_t > 0.0:
		draw_circle(p + Vector2(0, -80), 400.0 * (1.0 - _flare_t), Color(CHUR_FIRE, 0.4 * _flare_t))

func _draw_banner() -> void:
	var font := ThemeDB.fallback_font
	var base := world.player.position + Vector2(-400, -260) if world and world.player else chur_at
	var line := _banner if _banner_t > 0.0 else ""
	match runner.win_rule():
		"survive":
			if runner.state == "active":
				line = "%s  Чур: %d с" % [line, ceili(maxf(0.0, float(runner.kind_row.get("survive", 30.0)) - runner.t))]
		"nest":
			if runner.state == "active" and nest and not nest.dead:
				line = "%s  Гнездо: %d" % [line, nest.hits_max - nest.hits]
	if line.strip_edges() == "":
		return
	draw_string_outline(font, base, Loc.t(line.strip_edges()), HORIZONTAL_ALIGNMENT_CENTER, 800, UiFont.px(30), 10, INK)
	draw_string(font, base, Loc.t(line.strip_edges()), HORIZONTAL_ALIGNMENT_CENTER, 800, UiFont.px(30), MOON)
