## A living campfire (owner 2026-12-01: the haven fire looked like a sticker).
## The painted fire split by navart/campfire_split.py: the stones and logs
## (campfire_base) stand still, the flame (campfire_flame) sways and licks in
## the flame_sway shader and breathes in height; a warm PointLight2D flickers
## on the ground and on every normal-mapped sprite near it (the hero, the
## peddler); sparks and smoke rise as CPUParticles2D. Feet at the node's
## origin, fire_h px tall (tuning haven_fire_h). Visual only.
## With the painted 8-frame flame from the PC (navart/campfire_flames.py) the
## flame plays those frames behind the logs instead of the swayed split flame.
class_name CampFire
extends Node2D

const BASE_ART: String = "res://assets/art/props/campfire_base.webp"
const FLAME_ART: String = "res://assets/art/props/campfire_flame.webp"
const SHADER: String = "res://assets/shaders/flame_sway.gdshader"
## Padding of the flame art, px of the art (campfire_split.py PAD).
const PAD: float = 16.0
## The painted flame loop: FRAMES frames at FPS, FRAME_W of the base's width
## wide, its base line at FRAME_FOOT of the base's height (inside the logs,
## which hide it).
const FRAME_ART: String = "res://assets/art/props/campfire_flame_%d.webp"
const FRAMES: int = 8
const FPS: float = 11.0
const FRAME_W: float = 0.5
const FRAME_FOOT: float = 0.74
var _frames: Array[Texture2D] = []

## Height of the fire art (the lit art's height), px.
var fire_h: float = 110.0
var _t: float = 0.0
var _base: Texture2D
var _flame: Sprite2D
var _light: PointLight2D
var _k: float = 1.0

## True when the split art is in (else the caller keeps its old look).
static func has_art() -> bool:
	return ResourceLoader.exists(BASE_ART) and ResourceLoader.exists(FLAME_ART)

func _ready() -> void:
	_base = load(BASE_ART) as Texture2D
	var ft := load(FLAME_ART) as Texture2D
	_k = fire_h / float(_base.get_height())
	for i in FRAMES:
		var fp := FRAME_ART % (i + 1)
		if not ResourceLoader.exists(fp):
			_frames.clear()
			break
		_frames.append(load(fp) as Texture2D)
	# glow first, behind everything of the fire
	_flame = Sprite2D.new()
	_flame.centered = false
	if _frames.is_empty():
		_flame.texture = ft
		var m := ShaderMaterial.new()
		m.shader = load(SHADER) as Shader
		_flame.material = m
		_flame.scale = Vector2(_k, _k)
		_flame.position = Vector2(-ft.get_width() * 0.5 * _k, 6.0 - (_base.get_height() + PAD) * _k)
	else:
		# behind the base, so the logs stand in front of the flame's foot
		_flame.show_behind_parent = true
		_flame.texture = _frames[0]
		var fk := _base.get_width() * _k * FRAME_W / float(_frames[0].get_width())
		_flame.scale = Vector2(fk, fk)
		_flame.position = Vector2(-_frames[0].get_width() * 0.5 * fk, 6.0 - fire_h + _base.get_height() * _k * FRAME_FOOT - _frames[0].get_height() * fk)
	add_child(_flame)
	_light = PointLight2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 128
	gt.height = 128
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	_light.texture = gt
	_light.color = Color("#ffb060")
	_light.texture_scale = 7.0
	_light.position = Vector2(0, -fire_h * 0.45)
	_light.height = 40.0
	add_child(_light)
	add_child(_sparks())
	add_child(_smoke())

func _sparks() -> CPUParticles2D:
	var e := CPUParticles2D.new()
	e.amount = 22
	e.lifetime = 1.6
	e.position = Vector2(0, -fire_h * 0.45)
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.emission_rect_extents = Vector2(fire_h * 0.18, 6.0)
	e.direction = Vector2(0, -1)
	e.spread = 22.0
	e.gravity = Vector2(0, -30)
	e.initial_velocity_min = 50.0
	e.initial_velocity_max = 120.0
	e.angular_velocity_min = -90.0
	e.angular_velocity_max = 90.0
	e.scale_amount_min = 2.0
	e.scale_amount_max = 3.5
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color("#fff0b0"), Color("#ffa040"), Color(1.0, 0.35, 0.1, 0.0)])
	e.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	e.material = mat
	return e

func _smoke() -> CPUParticles2D:
	var e := CPUParticles2D.new()
	e.amount = 10
	e.lifetime = 3.2
	e.show_behind_parent = true
	e.position = Vector2(0, -fire_h * 0.95)
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.emission_rect_extents = Vector2(fire_h * 0.12, 4.0)
	e.direction = Vector2(0.15, -1)
	e.spread = 14.0
	e.gravity = Vector2(6, -8)
	e.initial_velocity_min = 22.0
	e.initial_velocity_max = 40.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 32
	gt.height = 32
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	e.texture = gt
	e.scale_amount_min = 0.9
	e.scale_amount_max = 1.6
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(1, 2.2))
	e.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	ramp.colors = PackedColorArray([Color(0.4, 0.36, 0.34, 0.0), Color(0.4, 0.36, 0.34, 0.22), Color(0.3, 0.3, 0.32, 0.0)])
	e.color_ramp = ramp
	return e

func _process(dt: float) -> void:
	_t += dt
	var fl := 0.5 + 0.3 * sin(_t * 7.0) + 0.2 * sin(_t * 13.0 + 1.0)
	_light.energy = 0.45 + 0.2 * fl + 0.05 * sin(_t * 31.0)
	_light.texture_scale = 6.6 + 0.6 * fl
	if not _frames.is_empty():
		_flame.texture = _frames[int(_t * FPS) % FRAMES]
		queue_redraw()
		return
	# the flame breathes: a little taller and narrower, then back
	var sy := 1.0 + 0.05 * fl
	_flame.scale = Vector2(_k * (1.0 - 0.02 * fl), _k * sy)
	var fw := _flame.texture.get_width() * _flame.scale.x
	# anchored at the logs: the art row under the fire stays on the ground line
	_flame.position = Vector2(-fw * 0.5, 6.0 - (_base.get_height() + PAD) * _k * sy)
	queue_redraw()

func _draw() -> void:
	var fl := 0.5 + 0.3 * sin(_t * 7.0) + 0.2 * sin(_t * 13.0 + 1.0)
	# light pooled on the ground and a warm haze, flickering with the fire
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.22))
	for i in 5:
		draw_circle(Vector2.ZERO, fire_h * (2.4 - i * 0.38), Color("#ffb060", 0.025 + 0.012 * i + 0.012 * fl))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 5:
		draw_circle(Vector2(0, -fire_h * 0.5), fire_h * (1.1 - i * 0.18), Color("#ffb35c", 0.012 + 0.008 * i + 0.008 * fl))
	var bw := _base.get_width() * _k
	draw_texture_rect(_base, Rect2(-bw * 0.5, 6.0 - fire_h, bw, fire_h), false)
