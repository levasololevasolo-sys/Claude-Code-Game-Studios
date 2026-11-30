## Рушащийся пролёт (LD-1, Калинов мост, legend `R`): a piece of bridge deck
## that holds like `=` (one-way from above), cracks bridge_crack s after the
## hero first stands on it, falls bridge_fall s later and is back bridge_return
## s after that (tuning.json level.bridge_*). The phase clock is pure (step()).
class_name CrumbleSpan
extends Node2D

## "whole", "crack", "fall" (falling, still holds), "gone".
var phase: String = "whole"
var t: float = 0.0
## Piece width px; position = left end at the deck's top.
var width: float = 120.0
var world: World
var cfg: Dictionary = {}
var _shape: CollisionShape2D

## LD-9 B1 art (PieceArt): one charred plank per cell, whole / cracking / breaking.
const ART: String = "bridge/span_"
## Width of one plank (a 3-cell piece holds two; the art is 2.5:1, a 40 px plank read as a thin line).
const PLANK_W: float = 60.0
## Root of the art (tests point it elsewhere to check the fallback).
var art_root: String = PieceArt.DIR
## Phase -> plank texture ("whole", "crack", "fall"); empty without art.
var tex: Dictionary = {}

## Loads the painted planks; false when any is missing (procedural fallback).
func load_art() -> bool:
	tex = {}
	for ph: String in ["whole", "crack", "fall"]:
		var t := PieceArt.tex(ART + ph, art_root)
		if t == null:
			tex = {}
			return false
		tex[ph] = t
	return true

## The plank texture of the current phase, or null (gone, or no art).
func phase_tex() -> Texture2D:
	return tex.get(phase) as Texture2D if tex.has(phase) else null

## Seconds of each phase from tuning.json "level" (defaults per LD-1).
static func timings(lv: Dictionary) -> Dictionary:
	return { "crack": float(lv.get("bridge_crack", 0.7)), "fall": float(lv.get("bridge_fall", 0.3)), "back": float(lv.get("bridge_return", 6.0)) }

## Advances the clock by dt; `touched` = the hero stands on the piece now.
## Returns the new phase. Pure: tests drive it.
func step(dt: float, touched: bool) -> String:
	match phase:
		"whole":
			if touched:
				phase = "crack"
				t = float(cfg.get("crack", 0.7))
		"crack":
			t -= dt
			if t <= 0.0:
				phase = "fall"
				t += float(cfg.get("fall", 0.3))
		"fall":
			t -= dt
			if t <= 0.0:
				phase = "gone"
				t += float(cfg.get("back", 6.0))
		"gone":
			t -= dt
			if t <= 0.0:
				phase = "whole"
				t = 0.0
	return phase

## True while the piece holds weight.
func solid() -> bool:
	return phase != "gone"

func _ready() -> void:
	load_art()
	if cfg.is_empty():
		cfg = timings(Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {})
	var body := StaticBody2D.new()
	body.collision_layer = Player.PLATFORM_LAYER
	_shape = CollisionShape2D.new()
	var seg := RectangleShape2D.new()
	seg.size = Vector2(width, 16)
	_shape.shape = seg
	_shape.one_way_collision = true
	_shape.position = Vector2(width / 2.0, 8)
	body.add_child(_shape)
	add_child(body)

func _physics_process(dt: float) -> void:
	var p := world.player if world else null
	var on := p != null and is_instance_valid(p) and not p.dead and p.is_on_floor() \
		and p.position.x > position.x - 4.0 and p.position.x < position.x + width + 4.0 and absf(p.position.y - position.y) < 8.0
	var was := phase
	step(dt, on)
	if was != phase:
		_shape.set_deferred("disabled", not solid())
		if phase == "crack":
			Audio.play_at(&"wall_crack", position + Vector2(width / 2.0, 0))
	queue_redraw()

func _draw() -> void:
	if phase == "gone":
		return
	var shake := 0.0
	if phase == "crack":
		shake = sin(t * 60.0) * 1.5
	elif phase == "fall":
		shake = (float(cfg.get("fall", 0.3)) - t) * 40.0
	var art := phase_tex()
	if art:
		var n := maxi(1, roundi(width / PLANK_W))
		var tw := width / n
		var th := tw * float(art.get_height()) / float(art.get_width())
		for i in n:
			# planks of a breaking span drop one after another, a little apart
			var dy := shake * (1.0 + 0.35 * i) if phase == "fall" else shake * (1.0 if i % 2 == 0 else -1.0)
			draw_texture_rect(art, Rect2(i * tw, dy - 2.0, tw, th), false)
		return
	var wood := Color("#4a3026")
	var hi := Color("#ff9a5a", 0.8)
	var ink := Color("#120806")
	draw_rect(Rect2(0, shake, width, 14), ink)
	draw_rect(Rect2(1, shake + 1, width - 2, 11), wood)
	draw_line(Vector2(2, shake + 2), Vector2(width - 2, shake + 2), hi, 2.0)
	var n := maxi(1, int(width / 20.0))
	for i in n:
		draw_line(Vector2(i * width / n, shake), Vector2(i * width / n, shake + 13), ink, 1.5)
	if phase != "whole":
		for i in 3:
			var x := width * (0.25 + 0.25 * i)
			draw_line(Vector2(x - 6, shake + 2), Vector2(x + 4, shake + 12), Color("#ffcc66"), 1.5)
