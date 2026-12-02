## Навьи пятна of law 16 «Проклятие» (design/gdd/navi-turns.md §3.4а,
## navi.json room_hazards): cursed floor patches laid by NaviRun at room start.
## The hero standing in one runs ×slow and jumps ×jump_mult of the height
## (Player.navi_slow / navi_jump); enemies are not slowed. A Вспышка within
## flare_r, or the light of a lit Костёр (nav_light.brazier_r × law 9), burns a
## patch out for burn_time s; it comes back after warn s of shimmer. Drawn in
## code like the Водяница ring laid flat on mud of the land's colour, ink edge.
## Rules: NaviLateLaws. Made only on a виток with law 16.
class_name NaviHazards
extends Node2D

var world: World
## Patches: {at: Vector2 (floor point), burn: float s left, room: int}.
var patches: Array[Dictionary] = []
## Mud colour of the land and the ring colour.
var mud: Color = Color("#3d5a2a")
var ring: Color = Color("#7dff6a")
## Hero injected in tests (else world.player).
var target: Player
var cfg: Dictionary = {}
var _age: float = 0.0

func _ready() -> void:
	z_index = Ward.Z + 1  # read above the dark, like the other law signs
	if cfg.is_empty():
		cfg = NaviLateLaws.hazards_cfg(Navi.table())
	ring = Color(String(cfg.get("ring", "#7dff6a")))
	Events.flare_fired.connect(_on_flare)

func _exit_tree() -> void:
	if Events.flare_fired.is_connected(_on_flare):
		Events.flare_fired.disconnect(_on_flare)
	var p := hero()
	if p and is_instance_valid(p):
		p.navi_slow = 1.0
		p.navi_jump = 1.0

## The hero the patches slow, or null.
func hero() -> Player:
	if target:
		return target
	return world.player if world and is_instance_valid(world.player) else null

## Adds patches at the floor points `at` of room `room`.
func add(at: Array[Vector2], room: int) -> void:
	for a in at:
		patches.append({ "at": a, "burn": 0.0, "room": room })
	queue_redraw()

## A Вспышка burns the patches near the hero.
func _on_flare(_shape: String, _power: float) -> void:
	var p := hero()
	if p:
		# Родовое древо «Свет рода» (patch_burn): the flare's burn lasts longer.
		var c := cfg.duplicate()
		c["burn_time"] = float(cfg.get("burn_time", 5.0)) + Legacy.add("patch_burn")
		NaviLateLaws.burn(patches, p.position, float(cfg.get("flare_r", 420.0)), c)

func _physics_process(dt: float) -> void:
	if world and world.hitstop > 0.0:
		return
	if world:
		dt *= world.time_mult()
	step(dt)

## One tick: braziers' light keeps their patches burnt, burns run down, the
## hero's multipliers are set.
func step(dt: float) -> void:
	_age += dt
	if is_inside_tree():
		var br := float((Tune.data.get("nav_light", {}) as Dictionary).get("brazier_r", 230.0)) * NaviRunLaws.world_mult("brazier_r_mult")
		for b in get_tree().get_nodes_in_group(Brazier.GROUP):
			var bz := b as Brazier
			if bz and bz.lit:
				NaviLateLaws.burn(patches, bz.position, br, cfg)
	for pt in patches:
		pt.burn = maxf(0.0, float(pt.burn) - dt)
	var p := hero()
	if p and not p.dead:
		var m := NaviLateLaws.hero_mults(p.position, patches, cfg, Player.H * 0.5)
		p.navi_slow = float(m.slow)
		p.navi_jump = float(m.jump)
	queue_redraw()

func _draw() -> void:
	var hw := float(cfg.get("w", 140.0)) * 0.5
	var warn := float(cfg.get("warn", 0.6))
	var ink := Color(0.05, 0.03, 0.02, 0.95)
	for pt in patches:
		var burn := float(pt.burn)
		var a := 1.0
		if burn > 0.0:
			# burnt: only scorched ash; the last `warn` s it shimmers back
			a = 0.0 if burn > warn else (0.5 + 0.5 * sin(_age * 40.0)) * (1.0 - burn / maxf(warn, 0.01))
		var c: Vector2 = pt.at
		if burn > warn:
			draw_set_transform(c + Vector2(0, -2), 0.0, Vector2(1.0, 0.16))
			PaintFx.arc(self, Vector2.ZERO, hw * 0.9, 0.0, TAU, 28, Color(0.15, 0.12, 0.1, 0.6), 6.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			continue
		var pts := PackedVector2Array()
		for i in 28:
			var ang := TAU * i / 28.0
			var wob := 1.0 + 0.06 * sin(ang * 5.0 + c.x)
			pts.append(c + Vector2(cos(ang) * hw * wob, sin(ang) * 13.0 - 3.0))
		PaintFx.colored_polygon(self, pts, Color(ink, ink.a * a))
		var inner := PackedVector2Array()
		for q in pts:
			inner.append(c + (q - c) * Vector2(0.93, 0.62))
		PaintFx.colored_polygon(self, inner, Color(mud, 0.92 * a))
		# rings breathing outward and grasping wisps: the curse is alive
		for i in 2:
			var k := fmod(_age * 0.7 + i * 0.5, 1.0)
			draw_set_transform(c + Vector2(0, -3), 0.0, Vector2(1.0, 0.16))
			PaintFx.arc(self, Vector2.ZERO, hw * (0.25 + 0.7 * k), 0.0, TAU, 28, Color(ring, 0.85 * (1.0 - k) * a), 14.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 4:
			var bx := c.x + (float(i) - 1.5) * hw * 0.45
			var ph := fmod(_age * 0.9 + i * 0.27, 1.0)
			var top := Vector2(bx + sin(_age * 3.0 + i) * 6.0, c.y - 8.0 - 26.0 * ph)
			PaintFx.line(self, Vector2(bx, c.y - 4.0), top, Color(ink, 0.8 * a * (1.0 - ph)), 5.0)
			PaintFx.line(self, Vector2(bx, c.y - 4.0), top, Color(ring, 0.75 * a * (1.0 - ph)), 2.5)
