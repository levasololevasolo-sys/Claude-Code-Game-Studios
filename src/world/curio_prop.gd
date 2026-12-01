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

## The painted art, loaded on entering the tree (a texture first loaded in
## _draw stays blank on the compatibility renderer).
var _tex: Texture2D

func _enter_tree() -> void:
	var f := String(row.get("art", SPRITE_PATH % String(row.get("id", ""))))
	_tex = load(f) as Texture2D if ResourceLoader.exists(f) else null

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
		var gc := Color(String(row.get("glow", "#9eb3ff")))
		if row.has("glow"):
			_soft_glow(Vector2(0, -float(row.get("sprite_h", 120.0)) * 0.6), 70.0 + glow * 8.0, gc, 0.05 + glow * 0.03)
		else:
			draw_circle(Vector2(0, -50), 58.0 + glow * 6.0, Color(gc, 0.07))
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
	var tx := _tex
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
			_draw_feather(glow)
		_:
			_poly(PackedVector2Array([Vector2(-20, 0), Vector2(-16, -110), Vector2(16, -110), Vector2(20, 0)]), Color("#5a4030"))
			draw_circle(Vector2(-6, -80), 3.5, INK)
			draw_circle(Vector2(6, -80), 3.5, INK)
			draw_line(Vector2(-8, -62), Vector2(8, -62), INK, 3.0)
			for k in 3:
				draw_line(Vector2(-14, -40 + k * 12), Vector2(14, -36 + k * 12), Color(INK, 0.6), 2.0)

## A soft round glow: stacked discs, faint at the rim.
func _soft_glow(c: Vector2, r: float, col: Color, a: float) -> void:
	for i in 6:
		var k := 1.0 - i * 0.15
		draw_circle(c, r * k, Color(col, a * (0.35 + i * 0.13)))

## Перо Жар-птицы: a long fiery feather stuck in the ground, tilted: a thin
## curved quill, loose barbs fanning off its lower half, a solid vane above
## from ember red to gold, a big eye at the tip (gold, flame, dark core) and
## sparks drifting up; a warm pulsing glow behind.
func _draw_feather(glow: float) -> void:
	_soft_glow(Vector2(8, -78), 80.0 + glow * 8.0, Color("#ff9a3a"), 0.05 + glow * 0.03)
	_soft_glow(Vector2(14, -112), 34.0, Color("#ffe08a"), 0.08 + glow * 0.05)
	draw_set_transform(Vector2.ZERO, 0.2 + sin(_t * 1.3) * 0.025, Vector2.ONE)
	var n := 28
	var spine := PackedVector2Array()
	var nrm := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		spine.append(Vector2(sin(t * PI * 0.8) * 9.0 - t * t * 6.0, -t * 136.0))
	for i in n + 1:
		var d := (spine[mini(i + 1, n)] - spine[maxi(i - 1, 0)]).normalized()
		nrm.append(Vector2(-d.y, d.x))
	# loose barbs of the lower half: soft curved wisps drooping off the quill
	for i in range(5, 15, 2):
		var t := float(i) / n
		for side: float in [1.0, -1.0]:
			var ln := 12.0 + (t - 0.18) * 50.0
			var b0 := spine[i]
			var wisp := PackedVector2Array()
			for j in 6:
				var u := float(j) / 5.0
				wisp.append(b0 + nrm[i] * side * ln * u + Vector2(0, -6.0 * u + 12.0 * u * u + sin(_t * 2.0 + i) * u * 1.5))
			draw_polyline(wisp, Color("#ffb347", 0.35), 4.0, true)
			draw_polyline(wisp, Color("#ff6a22") if side > 0.0 else Color("#e0461a"), 1.8, true)
	# the solid vane of the upper half
	var i0 := 14
	var vane := PackedVector2Array()
	var core := PackedVector2Array()
	var wmax := 17.0
	for i in range(i0, n + 1):
		var t := float(i - i0) / (n - i0)
		var w := maxf(sin(pow(t, 0.75) * PI) * wmax, 4.0 * (1.0 - t))
		vane.append(spine[i] + nrm[i] * w)
		core.append(spine[i] + nrm[i] * w * 0.5)
	for i in range(n - 1, i0 - 1, -1):
		var t := float(i - i0) / (n - i0)
		var w := maxf(sin(pow(t, 0.75) * PI) * wmax, 4.0 * (1.0 - t))
		vane.append(spine[i] - nrm[i] * (w * 0.9 + 0.5))
		core.append(spine[i] - nrm[i] * (w * 0.42 + 0.5))
	draw_colored_polygon(vane, Color("#d0381a"))
	draw_colored_polygon(core, Color("#ff8a22"))
	for i in range(i0 + 1, n - 2):
		var t := float(i - i0) / (n - i0)
		var w := sin(pow(t, 0.75) * PI) * wmax
		draw_line(spine[i], spine[i] + nrm[i] * w * 0.95 + Vector2(0, -5), Color("#ffd27a", 0.45), 1.2, true)
		draw_line(spine[i], spine[i] - nrm[i] * w * 0.85 + Vector2(0, -5), Color("#7a1a0e", 0.4), 1.2, true)
	var closed := vane.duplicate()
	closed.append(vane[0])
	draw_polyline(closed, INK, 3.0, true)
	# the eye
	var eye := spine[int(n * 0.8)] + nrm[int(n * 0.8)] * 1.5
	draw_circle(eye, 11.0, INK)
	draw_circle(eye, 9.5, Color("#ffd24a"))
	draw_circle(eye, 6.5, Color("#ff6a1a"))
	draw_circle(eye, 3.6, Color("#5a0c06"))
	draw_circle(eye + Vector2(-1.8, -2.0), 1.4, Color(1, 1, 0.9, 0.95))
	# the quill
	draw_polyline(spine, INK, 4.0, true)
	draw_polyline(spine, Color("#fff0c0"), 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 5:
		var ph := fmod(_t * 0.45 + i * 0.21, 1.0)
		var sp := Vector2(sin(i * 2.1 + _t) * 16.0 + 22.0, -96.0 - ph * 80.0)
		draw_circle(sp, 2.4 * (1.0 - ph) + 0.5, Color("#ffd27a", 0.85 * (1.0 - ph)))
