## Диковина (redesign plan У-13): an odd thing of the level — a stone idol, a
## giant's rib, a talking skull, a firebird feather, a carved oak. E by it: its
## line shows and its gift (mutators.json curios: heal_pct, embers) comes once.
## Drawn procedurally in the comic ink look (thick #0e0a08 outline).
class_name CurioProp
extends Node2D

const INK: Color = Color("#0e0a08")
const SHOW: float = 6.0
## Painted art of a curio by id (mutators.json curios.list).
const SPRITE_PATH: String = "res://assets/art/props/curio_%s.webp"

var world: World
## The mutators.json curios.list row.
var row: Dictionary = {}
var used: bool = false
var near: bool = false
var _show_t: float = 0.0
var _t: float = 0.0

func _physics_process(dt: float) -> void:
	_t += dt
	var p := world.player if world else null
	near = p != null and is_instance_valid(p) and not p.dead and absf(p.position.x - position.x) < Tune.f("chest_reach") \
		and absf(p.position.y - position.y) < 80.0
	if near and not used and not p.scripted and Input.is_action_just_pressed(&"interact"):
		touch()
	_show_t = maxf(0.0, _show_t - dt)
	queue_redraw()

## Touches the curio once: heal_pct of the hero's max hp and embers to the run.
func touch() -> void:
	if used:
		return
	used = true
	_show_t = SHOW
	var p := world.player if world else null
	if p and is_instance_valid(p):
		p.hp = Legacy.heal_pct(p.hp, float(row.get("heal_pct", 0.0)))  # balance pass 3
	var em := int(row.get("embers", 0))
	if em > 0 and world and world.director and world.director.run:
		world.director.run.embers += em
	if world:
		world.add_ring(position + Vector2(0, -50), 70.0)

func _poly(pts: PackedVector2Array, fill: Color) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, INK, 4.0, true)

func _draw() -> void:
	var glow := 0.5 + 0.5 * sin(_t * 2.2)
	if not used:
		draw_circle(Vector2(0, -50), 58.0 + glow * 6.0, Color(0.62, 0.7, 1.0, 0.07))
	if not _draw_sprite():
		_draw_shape()
	var font := UiFont.get_font()
	if near and not used:
		draw_string(font, Vector2(-120, -130), GameSettings.prompt("E — %s" % String(row.get("name", "диковина"))), HORIZONTAL_ALIGNMENT_CENTER, 240, UiFont.px(16), Color(1, 1, 1, 0.9))
	if used and (near or _show_t > 0.0):
		var txt := String(row.get("line", ""))
		var r := Rect2(-220, -210, 440, 70)
		draw_rect(r, Color(0.05, 0.05, 0.09, 0.92))
		draw_rect(r, INK, false, 4.0)
		draw_rect(r.grow(-3), Color("#8a90c8"), false, 1.5)
		draw_string(font, r.position + Vector2(12, 20), Loc.t(String(row.get("name", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(13), Color("#a8b0ff"))
		draw_multiline_string(font, r.position + Vector2(12, 40), Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, 416, UiFont.px(15), -1, Color("#eee8dc"))

## Painted curio: assets/art/props/curio_<id>.webp, standing on the floor,
## row sprite_h px tall (default 120). False when there is no art yet.
func _draw_sprite() -> bool:
	var f := SPRITE_PATH % String(row.get("id", ""))
	if not ResourceLoader.exists(f):
		return false
	var tx := load(f) as Texture2D
	if tx == null:
		return false
	var h := float(row.get("sprite_h", 120.0))
	var w := h * tx.get_width() / float(tx.get_height())
	draw_texture_rect(tx, Rect2(-w * 0.5, -h, w, h), false)
	return true

## Procedural stand-in, kept for a curio without painted art.
func _draw_shape() -> void:
	var glow := 0.5 + 0.5 * sin(_t * 2.2)
	match String(row.get("id", "")):
		"kamennaya_baba":
			_poly(PackedVector2Array([Vector2(-22, 0), Vector2(-26, -60), Vector2(-16, -96), Vector2(16, -96), Vector2(26, -60), Vector2(22, 0)]), Color("#5d6478"))
			draw_line(Vector2(-10, -78), Vector2(-4, -78), INK, 3.0)
			draw_line(Vector2(4, -78), Vector2(10, -78), INK, 3.0)
			draw_line(Vector2(-14, -48), Vector2(14, -48), INK, 3.0)
			draw_arc(Vector2(0, -30), 12.0, 0.2, PI - 0.2, 8, INK, 3.0)
		"chudo_kost":
			for k in 4:
				var x := -36.0 + k * 22.0
				draw_arc(Vector2(x + 30, -4), 40.0 - k * 4, PI, PI * 1.55, 10, INK, 11.0)
				draw_arc(Vector2(x + 30, -4), 40.0 - k * 4, PI, PI * 1.55, 10, Color("#d8cfb8"), 6.0)
			draw_circle(Vector2(0, -6), 7.0, Color("#ff9a3a", 0.5 + glow * 0.4))
		"veschiy_cherep":
			draw_rect(Rect2(-4, -40, 8, 40), Color("#4a3424"))
			draw_rect(Rect2(-4, -40, 8, 40), INK, false, 3.0)
			draw_circle(Vector2(0, -58), 20.0, INK)
			draw_circle(Vector2(0, -58), 17.0, Color("#e4dcc8"))
			draw_circle(Vector2(-7, -60), 5.0, INK)
			draw_circle(Vector2(7, -60), 5.0, INK)
			draw_circle(Vector2(-7, -60), 2.0, Color("#7fd0ff", glow))
			draw_circle(Vector2(7, -60), 2.0, Color("#7fd0ff", glow))
		"zhar_pero":
			var pts := PackedVector2Array()
			for k in 9:
				var a := float(k) / 8.0
				pts.append(Vector2(sin(a * PI) * 14.0, -a * 80.0))
			for k in range(8, -1, -1):
				var a2 := float(k) / 8.0
				pts.append(Vector2(-sin(a2 * PI) * 8.0, -a2 * 80.0))
			draw_circle(Vector2(0, -44), 34.0, Color(1.0, 0.6, 0.2, 0.15 + glow * 0.1))
			_poly(pts, Color("#ff8c2a"))
			draw_line(Vector2(0, 0), Vector2(0, -78), INK, 2.0)
		_:
			_poly(PackedVector2Array([Vector2(-20, 0), Vector2(-16, -110), Vector2(16, -110), Vector2(20, 0)]), Color("#5a4030"))
			draw_circle(Vector2(-6, -80), 3.5, INK)
			draw_circle(Vector2(6, -80), 3.5, INK)
			draw_line(Vector2(-8, -62), Vector2(8, -62), INK, 3.0)
			for k in 3:
				draw_line(Vector2(-14, -40 + k * 12), Vector2(14, -36 + k * 12), Color(INK, 0.6), 2.0)
