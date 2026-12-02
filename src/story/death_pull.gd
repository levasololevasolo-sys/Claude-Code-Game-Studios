## Death as a scene (fix-plan P1-13, Hades-style rising out of the river): a red
## thread comes down to the fallen hero, lifts him `lift` px over `time` s and
## fades him out while Доля's line shows at the bottom of the screen. Display
## only: moves the hero's visual, never the body. Freed with the room.
## ТЗ N-3: the line has its speaker — the name (dialogue.json names[npc],
## «Пряха») over it and her portrait bust to the left (NpcPortrait.for_npc, the
## one the base dialogue boxes use); while it shows, DeathPull.showing() is true
## and the in-run name tags (Коробейник, Чур's banner, finds) hide.
class_name DeathPull
extends Node2D

var hero: Player
## Доля's line (dialogue.json death_pull_lines row's "ru").
var line: String = ""
## The speaker's shown name (dialogue.json names[npc]); "" = no name row.
var speaker: String = ""
## The speaker's npc id (dialogue.json death_pull_lines row's "npc"), for the portrait.
var npc: String = ""
var time: float = 2.6
var lift: float = 260.0
var _t: float = 0.0
var _vis_y: float = 0.0
var _label: Label
var _name: Label
var _face: Control

const THREAD: Color = Color("#d0282e")
## The speaker's name colour (navi_scenes.json colours.dolya_sister).
const NAME_COL: Color = Color("#FFF6E0")
const NAME_SIZE: int = 26
const LINE_SIZE: int = 38
const FACE_PX: float = 96.0

## DeathPulls on screen now (the name tags of the run hide while > 0).
static var _live: int = 0

## True while a death line is on screen: in-run name tags (Коробейник...) skip drawing.
static func showing() -> bool:
	return _live > 0

## Left edge x of the portrait for a centred text block `text_w` px wide on a
## `screen_w` screen: FACE_PX + `gap` left of the block, never off screen. Pure.
static func face_x(text_w: float, screen_w: float = 1920.0, gap: float = 24.0) -> float:
	return maxf(16.0, (screen_w - text_w) / 2.0 - gap - FACE_PX)

func _enter_tree() -> void:
	_live += 1

func _exit_tree() -> void:
	_live = maxi(_live - 1, 0)

func _ready() -> void:
	z_index = 40
	if hero and hero.visual:
		_vis_y = hero.visual.position.y
	var layer := CanvasLayer.new()
	layer.layer = 30  # under the pause menu (50): visual audit LY-03
	add_child(layer)
	_label = Label.new()
	_label.text = Loc.t(line)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, 880)
	_label.size = Vector2(1920, 80)
	UiFont.size_to(_label, LINE_SIZE)
	_label.add_theme_color_override("font_color", Color("#f0d8c8"))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 10)
	_label.modulate.a = 0.0
	layer.add_child(_label)
	if speaker != "":
		_name = Label.new()
		_name.text = Loc.t(speaker)
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name.position = Vector2(0, 842)
		_name.size = Vector2(1920, 40)
		UiFont.size_to(_name, NAME_SIZE)
		_name.add_theme_color_override("font_color", NAME_COL)
		_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_name.add_theme_constant_override("outline_size", 8)
		_name.modulate.a = 0.0
		layer.add_child(_name)
	var tex: Texture2D = NpcPortrait.for_npc(npc, 1.0) if npc != "" else null
	if tex:
		var font := _label.get_theme_font("font")
		var w := font.get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(LINE_SIZE)).x
		if _name:
			w = maxf(w, font.get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(NAME_SIZE)).x)
		_face = Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.04, 0.03, 0.85)
		sb.border_color = Color("#B3262E")
		sb.set_border_width_all(3)
		_face.add_theme_stylebox_override("panel", sb)
		_face.position = Vector2(face_x(w), 846)
		_face.size = Vector2(FACE_PX, FACE_PX)
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(3, 3)
		tr.size = Vector2(FACE_PX - 6, FACE_PX - 6)
		tr.clip_contents = true
		_face.clip_contents = true
		_face.add_child(tr)
		_face.modulate.a = 0.0
		layer.add_child(_face)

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
		var a := clampf((_t - 0.4) / 0.4, 0.0, 1.0) * clampf((time + 0.4 - _t) / 0.4, 0.0, 1.0)
		_label.modulate.a = a
		if _name:
			_name.modulate.a = a
		if _face:
			_face.modulate.a = a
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
