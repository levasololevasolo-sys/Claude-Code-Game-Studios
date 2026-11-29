## One step of the oak trail «Дубовая тропа» (LD-3), an Enemy `prop` so every
## hit source finds it (like the BreakableWall): mode "chest" (the chest on the
## oak: oak_chest_hits hits open it), "hare" (wakes when the hero enters its
## room once the chest is open, runs to the far edge at p2_hare_speed ×
## oak_hare_speed_mult; one hit catches it, past the edge it is gone), "duck"
## (wakes once the hare is caught, flies in a sine over the pond with the
## p2_duck_* numbers; one hit drops the egg), and the egg itself ("egg": falls,
## the hero picks it up by touch). Each done step moves the run's needle_stage.
class_name OakPiece
extends Enemy

var mode: String = "chest"
## The room this step lives in (world px).
var room_rect: Rect2 = Rect2()
var hits: int = 0
## "wait", "run" / "fly", "done", "gone".
var state: String = "wait"
var dir: float = 1.0
var vy: float = 0.0
var _home: Vector2 = Vector2.ZERO

func _load_stats() -> void:
	kind_id = "oak_" + mode
	prop = true
	stats = { "embers": 0, "color": "#5a3a20", "eye": "#000000" }
	max_hp = 1.0
	hp = 1.0
	weight = 99.0
	w = 70.0 if mode == "chest" else 40.0
	h = 60.0 if mode == "chest" else 36.0
	_home = position

func _behave(_dt: float) -> void:
	pass

func light_spots() -> Array[Vector4]:
	return [Vector4(position.x, position.y - 30.0, 110.0, 0.8)] if state != "gone" else []

## The koschei boss row (bosses.json): the p2_* numbers of his own quest.
static func boss_row() -> Dictionary:
	return (Tune.table("bosses").get("koschei", {}) as Dictionary)

func _lv() -> Dictionary:
	return Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}

func _stage() -> String:
	var d: Object = world.director if world else null
	if d == null or d.get("run") == null:
		return ""
	return String(d.get("run").get("needle_stage"))

func _set_stage(s: String) -> void:
	var d: Object = world.director if world else null
	if d == null or d.get("run") == null:
		return
	var run: Object = d.get("run")
	run.set("needle_stage", OakTrail.advance(String(run.get("needle_stage")), s))

## Hits needed to open the oak chest.
func chest_hits() -> int:
	return int(_lv().get("oak_chest_hits", 6))

## Takes a hit: counts the chest, catches the hare, downs the duck.
func hurt(_hit: Hit) -> float:
	if state == "done" or state == "gone":
		return 0.0
	flash = 0.2
	match mode:
		"chest":
			hits += 1
			if world:
				world.add_shake(3.0)
			if hits >= chest_hits():
				state = "done"
				_set_stage("chest")
				_tell("Сундук раскрылся — заяц дал стрекача!")
		"hare":
			if state == "run":
				state = "done"
				_set_stage("hare")
				_tell("Заяц пойман — из него вылетела утка!")
		"duck":
			if state == "fly":
				state = "done"
				_set_stage("duck")
				var egg := OakPiece.new()
				egg.mode = "egg"
				egg.world = world
				egg.room_rect = room_rect
				egg.floor_y = floor_y
				egg.position = position
				egg.state = "fall"
				LateHazards._add(world, egg)
				_tell("Утка выронила яйцо!")
	return 0.0

func _tell(s: String) -> void:
	if world and world.director and world.director.has_method("_say"):
		world.director.call("_say", s)

func _physics_process(dt: float) -> void:
	t += dt
	flash -= dt
	var p := world.player if world else null
	var hero_in := p != null and is_instance_valid(p) and room_rect.has_point(p.position - Vector2(0, 10))
	match mode:
		"hare":
			if state == "wait" and hero_in and OakTrail.reached(_stage(), "chest"):
				state = "run"
				dir = 1.0 if p.position.x < position.x else -1.0
			elif state == "run":
				position.x += dir * float(boss_row().get("p2_hare_speed", 300.0)) * float(_lv().get("oak_hare_speed_mult", 0.8)) * dt
				position.y = floor_y - absf(sin(t * 9.0)) * 18.0
				if position.x < room_rect.position.x + 20.0 or position.x > room_rect.end.x - 20.0:
					state = "gone"
					_tell("Заяц убежал...")
		"duck":
			if state == "wait" and hero_in and OakTrail.reached(_stage(), "hare"):
				state = "fly"
			elif state == "fly":
				var row := boss_row()
				var half := room_rect.size.x * 0.35
				position.x = _home.x + sin(t * TAU / maxf(float(row.get("p2_duck_period", 2.6)) * 2.0, 0.1)) * half
				var k := 0.5 + 0.5 * cos(t * TAU / maxf(float(row.get("p2_duck_period", 2.6)), 0.1))
				position.y = floor_y - float(row.get("p2_duck_low", 50.0)) - k * (float(row.get("p2_duck_high", 300.0)) - float(row.get("p2_duck_low", 50.0)))
		"egg":
			if state == "fall":
				vy += Tune.f("gravity") * dt
				position.y = minf(position.y + vy * dt, floor_y)
				if p and is_instance_valid(p) and p.position.distance_to(position) < 60.0:
					state = "gone"
					_set_stage("egg")
					_tell("Кощеева смерть: игла в яйце")
	queue_redraw()

func _draw() -> void:
	if state == "gone" or (mode in ["hare", "duck"] and state == "done"):
		return
	if mode == "hare" and state == "wait" and not OakTrail.reached(_stage(), "chest"):
		return
	if mode == "duck" and state == "wait" and not OakTrail.reached(_stage(), "hare"):
		return
	var hot := flash > 0.0
	match mode:
		"chest":
			# the oak: trunk and crown behind, chains, the chest hung on them
			draw_rect(Rect2(-18, -260, 36, 260), Color("#3a2614"))
			draw_circle(Vector2(0, -290), 90.0, Color("#26301c"))
			draw_circle(Vector2(-50, -250), 60.0, Color("#2c3820"))
			draw_circle(Vector2(55, -255), 60.0, Color("#2c3820"))
			draw_line(Vector2(-30, -180), Vector2(-26, -70), Color("#8a8a70"), 3.0)
			draw_line(Vector2(30, -180), Vector2(26, -70), Color("#8a8a70"), 3.0)
			var open := state == "done"
			var c := Color.WHITE if hot else Color("#6a4424")
			draw_rect(Rect2(-35, -70, 70, 44), c)
			draw_rect(Rect2(-35, -70, 70, 44), Color("#c8a050"), false, 3.0)
			if open:
				draw_rect(Rect2(-35, -92, 70, 14), Color("#6a4424"))
			for i in chest_hits():
				draw_circle(Vector2(-30 + i * 12, -16), 3.0, Color("#e0c060") if i < hits else Color("#40301c"))
		"hare":
			var c := Color.WHITE if hot else Color("#b8b0a0")
			draw_circle(Vector2(0, -14), 14.0, c)
			draw_circle(Vector2(14 * dir, -24), 8.0, c)
			draw_line(Vector2(12 * dir, -30), Vector2(8 * dir, -50), c, 4.0)
			draw_line(Vector2(17 * dir, -30), Vector2(20 * dir, -50), c, 4.0)
		"duck":
			var c := Color.WHITE if hot else Color("#6a7a50")
			draw_circle(Vector2(0, -14), 14.0, c)
			draw_circle(Vector2(14, -22), 7.0, Color("#3a5a30"))
			draw_colored_polygon(PackedVector2Array([Vector2(-6, -16), Vector2(10, -16), Vector2(2, -16 - 18 * absf(sin(t * 12.0)))]), Color("#4a5a38"))
		"egg":
			draw_circle(Vector2(0, -12), 12.0, Color("#f0ecd8"))
			draw_circle(Vector2(0, -12), 22.0, Color(0.7, 1.0, 0.5, 0.15 + 0.1 * sin(t * 4.0)))
