## A found lore stone (fix-plan P1-14, Dead Cells lore rooms): a carved birch
## bark letter on a post. E by it reads it: the line shows above and goes to
## the codex («Летопись Нави», Находки); a read line never comes again.
## Display + one meta write through StoryRules.note_lore.
class_name LoreProp
extends Node2D

var world: World
## The dialogue.json lore_lines row.
var line: Dictionary = {}
var read: bool = false
var near: bool = false
var _show_t: float = 0.0

const READ_SHOW: float = 7.0
const CARD_W: float = 520.0

func _physics_process(dt: float) -> void:
	var p := world.player if world else null
	near = p != null and is_instance_valid(p) and not p.dead and absf(p.position.x - position.x) < Tune.f("chest_reach") \
		and absf(p.position.y - position.y) < 80.0
	if near and not read and not p.scripted and Input.is_action_just_pressed(&"interact"):
		open()
	_show_t = maxf(0.0, _show_t - dt)
	queue_redraw()

## Reads the letter (once): marks it said and shows the text.
func open() -> void:
	if read:
		return
	read = true
	_show_t = READ_SHOW
	if world and world.director and world.director.game:
		StoryRules.note_lore(world.director.game.meta, String(line.get("id", "")))
	Audio.play(&"map_open")  # bark unrolling

func _draw() -> void:
	var font := UiFont.get_font()
	# the post and the bark letter
	draw_rect(Rect2(-5, -70, 10, 70), Color("#4a3424"))
	var bark := Rect2(-26, -104, 52, 40)
	draw_rect(bark, Color("#e8dcc0") if not read else Color("#b8ab92"))
	draw_rect(bark, Color("#2a1a12"), false, 2.0)
	for k in 3:
		draw_line(Vector2(-18, -94 + k * 10), Vector2(16 - k * 6, -94 + k * 10), Color("#5a4030"), 2.0)
	if not read:
		draw_circle(Vector2(0, -84), 34.0 + sin(Time.get_ticks_msec() / 300.0) * 3.0, Color(1.0, 0.85, 0.5, 0.08))
	if DeathPull.showing():
		return  # ТЗ N-3: no tags over the death line
	if near and not read:
		draw_string(font, Vector2(-80, -122), GameSettings.prompt("E — прочесть"), HORIZONTAL_ALIGNMENT_CENTER, 160, UiFont.px(16), Color(1, 1, 1, 0.85))
	if read and (near or _show_t > 0.0):
		var txt := String(line.get("ru", ""))
		var h := font.get_multiline_string_size(Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 28, UiFont.px(16)).y + 44
		var r := Rect2(-CARD_W / 2.0, -128 - h, CARD_W, h)
		draw_rect(r, Color(0.06, 0.05, 0.04, 0.92))
		draw_rect(r, Color("#c8a878"), false, 2.0)
		draw_string(font, r.position + Vector2(14, 22), Loc.t("Находка"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(13), Color("#c8a878"))
		draw_multiline_string(font, r.position + Vector2(14, 44), Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 28, UiFont.px(16), -1, Color("#f0e6d0"))
