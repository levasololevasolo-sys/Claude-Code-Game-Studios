## A flock of night birds over the surface (level review LR-26: "the world is
## dead"): every `birds_every` [min, max] seconds, while the camera is in a
## room under the sky, a flock of `birds_n` [min, max] dark birds crosses the
## upper part of the view in a loose V, wings flapping. Numbers and colour:
## level_backdrop.json (birds_every, birds_n, birds_col, birds_speed). Visual
## only; drawn behind the terrain, in front of the far backdrop.
class_name NightBirds
extends Node2D

var lr: LevelRoom
## level_backdrop.json block of the location.
var spec: Dictionary = {}
## The flock in flight: [{pos, vel, phase}] (world px), empty between flocks.
var birds: Array = []
var _wait: float = 0.0
var _t: float = 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	z_index = -3
	_rng.seed = int(lr.level.get("seed", 1)) * 31 + 7 if lr != null else 7
	_wait = next_wait(spec, _rng.randf()) * 0.5

## Seconds to the next flock for a random draw `u` in [0, 1). Pure (tested).
static func next_wait(sp: Dictionary, u: float) -> float:
	var ev: Array = sp.get("birds_every", [20.0, 40.0])
	return lerpf(float(ev[0]), float(ev[1]), clampf(u, 0.0, 1.0))

## A flock of `n` birds entering view `view` (world px) from the left
## (`dir` 1) or the right (-1): a loose V a little above the view's middle
## height. Pure (tested).
static func flock(view: Rect2, n: int, dir: float, speed: float, u: float) -> Array:
	var out: Array = []
	var lead := Vector2(view.position.x - 60.0 if dir > 0.0 else view.end.x + 60.0,
		view.position.y + view.size.y * (0.12 + 0.18 * u))
	for i in n:
		var row := (i + 1) / 2
		var side := -1.0 if i % 2 == 1 else 1.0
		var p := lead + Vector2(-dir * row * 34.0, side * row * 16.0)
		out.append({ "pos": p, "vel": Vector2(dir * speed * (0.95 + 0.1 * fmod(i * 0.37, 1.0)), -6.0), "phase": i * 0.7 })
	return out

func _view() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return Rect2()
	var size := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - size * 0.5, size)

func _under_sky(view: Rect2) -> bool:
	if lr == null or view.size == Vector2.ZERO:
		return false
	var i := lr.room_at(view.get_center())
	if i < 0 or i >= (lr.level.get("rooms", []) as Array).size():
		return false
	return bool((lr.level.rooms[i] as Dictionary).get("sky", false))

## Sends a flock across the current view now.
func launch() -> void:
	var nn: Array = spec.get("birds_n", [5, 9])
	var n := _rng.randi_range(int(nn[0]), int(nn[1]))
	var dir := 1.0 if _rng.randf() < 0.5 else -1.0
	birds = flock(_view(), n, dir, float(spec.get("birds_speed", 170.0)), _rng.randf())

func _process(dt: float) -> void:
	_t += dt
	if birds.is_empty():
		_wait -= dt
		if _wait <= 0.0:
			_wait = next_wait(spec, _rng.randf())
			if _under_sky(_view()):
				launch()
		return
	var view := _view()
	var keep: Array = []
	for b: Dictionary in birds:
		b.pos = (b.pos as Vector2) + (b.vel as Vector2) * dt
		if view.grow(400.0).has_point(b.pos):
			keep.append(b)
	birds = keep
	queue_redraw()

## Painted flight frames (owner 2026-11-30: the dark chevrons read as a stub):
## the crow's wings-up and wings-down critter frames, alternated by the flap.
const FRAMES: Array[String] = ["res://assets/art/critters/crow_02.webp", "res://assets/art/critters/crow_03.webp"]
var _frames: Array[Texture2D] = []

func _draw() -> void:
	var col := Color(String(spec.get("birds_col", "#0a0d16")))
	if _frames.is_empty():
		for f: String in FRAMES:
			if ResourceLoader.exists(f):
				_frames.append(load(f) as Texture2D)
	var h := float(spec.get("birds_h", 26.0))
	var mod := Color(String(spec.get("birds_mod", "#8a90a8")))
	for b: Dictionary in birds:
		var p: Vector2 = b.pos
		var flap := sin(_t * 9.0 + float(b.phase))
		if _frames.size() == FRAMES.size():
			var tx: Texture2D = _frames[0 if flap > 0.0 else 1]
			var w := h * tx.get_width() / float(tx.get_height())
			# art faces right; a flock flying left is mirrored
			var dir := 1.0 if (b.vel as Vector2).x >= 0.0 else -1.0
			draw_set_transform(p, 0.0, Vector2(dir, 1.0))
			draw_texture_rect(tx, Rect2(-w * 0.5, -h * 0.5, w, h), false, mod)
			draw_set_transform(Vector2.ZERO)
			continue
		var wing := Vector2(13.0, -8.0 * flap)
		var pts := PackedVector2Array([p + Vector2(-wing.x, wing.y), p, p + wing])
		draw_polyline(pts, col, 3.0, true)
