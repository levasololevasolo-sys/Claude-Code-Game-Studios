## Death as a scene (fix-plan P1-13, Hades-style rising out of the river): a red
## thread comes down to the fallen hero, lifts him `lift` px over `time` s and
## fades him out while Доля's line shows at the bottom of the screen. Display
## only: moves the hero's visual, never the body. Freed with the room.
class_name DeathPull
extends Node2D

var hero: Player
## Доля's line (dialogue.json death_pull_lines row's "ru").
var line: String = ""
var time: float = 2.6
var lift: float = 260.0
var _t: float = 0.0
var _vis_y: float = 0.0
var _label: Label

const THREAD: Color = Color("#d0282e")

func _ready() -> void:
	z_index = 40
	if hero and hero.visual:
		_vis_y = hero.visual.position.y
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_label = Label.new()
	_label.text = Loc.t(line)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, 880)
	_label.size = Vector2(1920, 80)
	_label.add_theme_font_size_override("font_size", 38)
	_label.add_theme_color_override("font_color", Color("#f0d8c8"))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 10)
	_label.modulate.a = 0.0
	layer.add_child(_label)

## How far the hero is lifted at time `t`, 0..lift: the thread comes down for
## the first 20%, then pulls with an ease-in. Pure.
static func lift_at(t: float, total: float, p_lift: float) -> float:
	var k := clampf((t / maxf(total, 0.01) - 0.2) / 0.8, 0.0, 1.0)
	return p_lift * k * k

func _process(dt: float) -> void:
	_t += dt
	# gone before the summary (QA: the line hung over «Пал» and the base)
	if _t >= time + 0.4:
		queue_free()
		return
	if _label:
		_label.modulate.a = clampf((_t - 0.4) / 0.4, 0.0, 1.0) * clampf((time + 0.4 - _t) / 0.4, 0.0, 1.0)
	if hero == null or not is_instance_valid(hero) or hero.visual == null:
		return
	var up := lift_at(_t, time, lift)
	hero.visual.position.y = _vis_y - up
	var fade := clampf((_t / time - 0.7) / 0.3, 0.0, 1.0)
	hero.visual.modulate.a = 1.0 - fade
	queue_redraw()

func _draw() -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var k := clampf(_t / (time * 0.2), 0.0, 1.0)
	var top := to_local(hero.global_position + Vector2(0, -1400))
	var end := to_local(hero.global_position + Vector2(0, -70.0 - lift_at(_t, time, lift)))
	var tip := top.lerp(end, k)
	# a slight sway, a dark core and a glow
	var mid := (top + tip) * 0.5 + Vector2(sin(_t * 3.0) * 14.0, 0)
	var pts := PackedVector2Array()
	for i in 17:
		var u := i / 16.0
		pts.append(top.lerp(mid, u).lerp(mid.lerp(tip, u), u))
	draw_polyline(pts, Color(THREAD, 0.25), 10.0, true)
	draw_polyline(pts, THREAD, 3.0, true)
	draw_circle(tip, 6.0, Color("#ff5a4a"))
