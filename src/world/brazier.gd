## Костёр / лучина (overhaul plan У-15): a dark fire bowl in a room. A Flare
## within light_r lights it; then it keeps a circle of light (NavLight) for the
## rest of the room: fighting at the fire is a tactic against the Навь.
class_name Brazier
extends Node2D

const GROUP: StringName = &"braziers"

var lit: bool = false
var world: World
## Light radius px (NavLight), -1 = nav_light.brazier_r. A svetets sets its own.
var light_r: float = -1.0
## Seconds a lighting lasts, 0 = for good (a svetets burns svetets_time s).
var burn_time: float = 0.0
## Seconds left of the current lighting (burn_time > 0 only).
var burn_t: float = 0.0
var _t: float = 0.0
## The cold embers' glint, drawn over the room layer so an unlit fire can be
## found; the bowl and the fire stay BEHIND the hero (developer report
## 2026-11-28: the fire was drawn in front of him).
var _glint: Node2D
## Painted fire bowl (assets/art/props, 2x art, all frames one size with the
## bowl's foot on the bottom edge): brazier_unlit and the lit flicker frames
## brazier_lit_1..3. The drawn bowl stays while any file is missing.
const ART_ROOT: String = "res://assets/art/props/"
const FIRE_FPS: float = 8.0
var _art_unlit: Texture2D
var _art_lit: Array[Texture2D] = []

func _ready() -> void:
	add_to_group(GROUP)
	z_index = -1
	if get_script() == Brazier:
		_art_unlit = PieceArt.tex("brazier_unlit", ART_ROOT)
		_art_lit = PieceArt.frames("brazier_lit", 3, ART_ROOT)
		if _art_unlit == null or _art_lit.is_empty():
			_art_unlit = null
			_art_lit = []
	_glint = Node2D.new()
	_glint.z_as_relative = false
	_glint.z_index = Ward.Z + 1
	_glint.draw.connect(_draw_glint)
	add_child(_glint)
	Events.flare_fired.connect(_on_flare)

func _exit_tree() -> void:
	if Events.flare_fired.is_connected(_on_flare):
		Events.flare_fired.disconnect(_on_flare)

func _on_flare(_shape: String, _power: float) -> void:
	if lit or world == null or world.player == null or not is_instance_valid(world.player):
		return
	var reach := float((Tune.data.get("nav_light", {}) as Dictionary).get("brazier_reach", 420.0))
	if world.player.position.distance_to(position) <= reach * 1.2:
		light()

## Lights the fire (also by the dev console and checks).
func light() -> void:
	burn_t = burn_time
	if lit:
		return
	lit = true
	Audio.play_at(&"amulet_ready", position)
	queue_redraw()

func _process(dt: float) -> void:
	_t += dt
	if lit and burn_time > 0.0:
		burn_t -= dt
		if burn_t <= 0.0:
			lit = false
			queue_redraw()
	if lit:
		queue_redraw()
	elif _glint:
		_glint.queue_redraw()

func _draw_glint() -> void:
	if lit or _art_unlit != null:
		return
	for i in 3:
		_glint.draw_circle(Vector2(-8 + i * 8, -31), 2.0, Color(1.0, 0.45, 0.15, 0.25 + 0.2 * sin(_t * 3.0 + i)))

func _draw() -> void:
	if _art_unlit != null:
		if lit:
			var g := 46.0 * (1.0 + 0.06 * sin(_t * 9.0))
			draw_texture_rect(Atmosphere.dot(), Rect2(Vector2(-g, -46.0 - g), Vector2(g, g) * 2.0), false, Color(1.0, 0.6, 0.2, 0.35))
			PieceArt.draw_foot(self, _art_lit[PieceArt.frame_at(_t, _art_lit.size(), FIRE_FPS)], Vector2(0, 2))
		else:
			PieceArt.draw_foot(self, _art_unlit, Vector2(0, 2), false, Color(1, 1, 1).lerp(Color(1.2, 1.05, 0.95), 0.5 + 0.5 * sin(_t * 3.0)))
			queue_redraw()
		return
	# bowl on three legs
	var wood := Color("#3a2a1c")
	draw_line(Vector2(-14, 0), Vector2(-6, -22), wood, 4.0)
	draw_line(Vector2(14, 0), Vector2(6, -22), wood, 4.0)
	draw_line(Vector2(0, 0), Vector2(0, -22), wood, 4.0)
	draw_rect(Rect2(-18, -30, 36, 9), Color("#2a2622"))
	draw_rect(Rect2(-18, -30, 36, 9), Color("#6a5a48"), false, 2.0)
	if not lit:
		# cold embers that hint «light me»
		for i in 3:
			draw_circle(Vector2(-8 + i * 8, -31), 2.5, Color(1.0, 0.45, 0.15, 0.35 + 0.25 * sin(_t * 3.0 + i)))
		return
	for i in 5:
		var ph := fmod(_t * 1.7 + i * 0.37, 1.0)
		var x := -10.0 + i * 5.0 + sin(_t * 6.0 + i) * 2.0
		var hgt := 26.0 + 10.0 * sin(_t * 5.0 + i * 1.3)
		var c := Color(1.0, 0.55 + 0.35 * (1.0 - ph), 0.15, 0.9 - 0.5 * ph)
		draw_primitive(PackedVector2Array([Vector2(x - 6, -30), Vector2(x + 6, -30), Vector2(x, -30 - hgt * (1.0 - ph * 0.4))]),
			PackedColorArray([c, c, Color(1, 0.95, 0.6, 0.0)]), PackedVector2Array())
	draw_circle(Vector2(0, -34), 22.0, Color(1.0, 0.6, 0.2, 0.12))
