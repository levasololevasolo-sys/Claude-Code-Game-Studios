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
## Painted letter on its post (the PC art, navart/props_cut.py), drawn SIGN_H px tall.
const SIGN_ART: String = "res://assets/art/props/lore_sign.webp"
const SIGN_H: float = 120.0
var _art: Texture2D

func _enter_tree() -> void:
	_art = load(SIGN_ART) as Texture2D if ResourceLoader.exists(SIGN_ART) else null

## A cell of room `ri` near `o` where the letter's post stands on solid ground
## (not a one-way plank or a ledge lip): air in the cell and above, solid under
## it and under both neighbours. Falls back to LevelRoom.stand_near.
static func ground_spot(lr: LevelRoom, o: Vector2i, ri: int) -> Vector2i:
	var rc := lr.room_rect(ri)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(int(rc.position.y / lr.cell), int(rc.end.y / lr.cell)):
		for x in range(int(rc.position.x / lr.cell) + 1, int(rc.end.x / lr.cell) - 1):
			var c := Vector2i(x, y)
			if lr.solid(c) or lr.solid(c + Vector2i(0, -1)) or lr.floor_cell(c):
				continue
			var ok := true
			for dx in [-1, 0, 1]:
				if not lr.solid(c + Vector2i(dx, 1)) or lr.solid(c + Vector2i(dx, 0)):
					ok = false
			if not ok:
				continue
			var d := Vector2(c).distance_to(Vector2(o))
			if d < best_d:
				best_d = d
				best = c
	return best if best.x >= 0 else lr.stand_near(o, ri)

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
	var top := -104.0
	if _art:
		if not read:
			for i in 4:
				draw_circle(Vector2(0, -SIGN_H * 0.6), (44.0 + sin(Time.get_ticks_msec() / 300.0) * 3.0) * (1.0 - i * 0.2), Color(1.0, 0.85, 0.5, 0.03 + 0.02 * i))
		var sz := _art.get_size() * (SIGN_H / _art.get_height())
		draw_texture_rect(_art, Rect2(Vector2(-sz.x * 0.5, -sz.y + 3.0), sz), false, Color.WHITE if not read else Color(0.78, 0.76, 0.74))
		top = -SIGN_H
	else:
		# the post and the bark letter (no art)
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
		WorldText.glow(self, Vector2(-80, top - 18.0), GameSettings.prompt("E — прочесть"), HORIZONTAL_ALIGNMENT_CENTER, 160, UiFont.px(16), Color(1, 1, 1, 0.85))
	if read and (near or _show_t > 0.0):
		var txt := String(line.get("ru", ""))
		var h := font.get_multiline_string_size(Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 28, UiFont.px(16)).y + 44
		var r := Rect2(-CARD_W / 2.0, top - 24.0 - h, CARD_W, h)
		# owner 2026-12-02: no dark card, the lines glow over the room (WorldText)
		WorldText.glow(self, r.position + Vector2(14, 22), Loc.t("Находка"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(13), Color("#e0c08a"))
		WorldText.glow_multiline(self, r.position + Vector2(14, 44), Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 28, UiFont.px(16), Color("#f6ecd6"), 1.0, 0.6)
