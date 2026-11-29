## Узел гибели (redesign-plan Н-8 / СВ-5): a knot of the hero's red thread with
## the embers lost on the last death. While its guard (the named elite) lives it
## cannot be taken; then the hero picks it up by walking over it (`picked`).
## Drawn procedurally: a red thread knot with the comic ink outline and ember sparks.
class_name SoulKnot
extends Node2D

## Emitted once when the hero takes the knot.
signal picked(knot: SoulKnot)

const INK: Color = Color("#0e0a08")
const THREAD: Color = Color("#c8322a")
const EMBER: Color = Color("#ffb04a")

var world: World
## Embers the knot gives back.
var embers: int = 0
## The guard (null = an unguarded knot).
var guard: Enemy
## Pick-up reach in px (grudge.json reach).
var reach: float = 70.0
var taken: bool = false
var near: bool = false
var _t: float = 0.0

## True while the guard stands (alive and in the tree).
func guarded() -> bool:
	return guard != null and is_instance_valid(guard) and not guard.dead

func _physics_process(dt: float) -> void:
	_t += dt
	var p := world.player if world else null
	near = p != null and is_instance_valid(p) and not p.dead and p.position.distance_to(position) < reach
	if near and not taken and not guarded() and not p.scripted:
		taken = true
		picked.emit(self)
		queue_free()
	queue_redraw()

func _draw() -> void:
	var c := Vector2(0, -34 + sin(_t * 2.2) * 4.0)
	draw_circle(c, 40.0, Color(EMBER, 0.10 + 0.05 * sin(_t * 3.0)))
	# The knot: three thread loops round a centre (a «вузол» of the towel ornament).
	for pass_i in 2:
		var col := INK if pass_i == 0 else THREAD
		var wdt := 9.0 if pass_i == 0 else 4.5
		for k in 3:
			var a := _t * 0.6 + k * TAU / 3.0
			var pts := PackedVector2Array()
			for s in 17:
				var u := float(s) / 16.0 * TAU
				var r := 15.0 * sin(u * 0.5)
				pts.append(c + Vector2(cos(a + u * 0.5), sin(a + u * 0.5)) * r * 1.6)
			draw_polyline(pts, col, wdt, true)
		draw_circle(c, 6.0 if pass_i == 0 else 4.0, col)
	# Loose tail of the thread down to the ground.
	draw_polyline(PackedVector2Array([c + Vector2(0, 6), c + Vector2(6, 18), Vector2(-4, 0)]), INK, 7.0, true)
	draw_polyline(PackedVector2Array([c + Vector2(0, 6), c + Vector2(6, 18), Vector2(-4, 0)]), THREAD, 3.0, true)
	# Ember sparks caught in the thread.
	for i in mini(6, maxi(1, embers / 5 + 1)):
		var a := _t * 1.3 + i * 1.05
		var sp := c + Vector2(cos(a), sin(a * 1.3)) * 22.0
		draw_circle(sp, 3.5, INK)
		draw_circle(sp, 2.2, EMBER)
	var font: Font = ThemeDB.fallback_font
	# While the guard stands its tag carries the knot line (one label stack per
	# enemy, QA 2026-11-29 r2 grudge-guard); here only the refusal shows, low.
	if guarded():
		if near:
			draw_string_outline(font, Vector2(-140, -86), Loc.t("Сначала одолей сторожа"), HORIZONTAL_ALIGNMENT_CENTER, 280, UiFont.px(16), 5, INK)
			draw_string(font, Vector2(-140, -86), Loc.t("Сначала одолей сторожа"), HORIZONTAL_ALIGNMENT_CENTER, 280, UiFont.px(16), Color("#ff8a70"))
		return
	var label := label_of(embers)
	draw_string_outline(font, Vector2(-120, -86), Loc.t(label), HORIZONTAL_ALIGNMENT_CENTER, 240, UiFont.px(18), 6, INK)
	draw_string(font, Vector2(-120, -86), Loc.t(label), HORIZONTAL_ALIGNMENT_CENTER, 240, UiFont.px(18), Color("#f0d8a8"))

## The knot's line «Узел гибели · N углей». Pure.
static func label_of(n: int) -> String:
	return "Узел гибели · %d углей" % n
