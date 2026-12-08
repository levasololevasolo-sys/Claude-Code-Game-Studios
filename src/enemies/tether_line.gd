## A line an enemy casts to something else (Анчутка's heal thread, Шуликун's hook
## chain; bestiary §3.5). It lives in the world, not under the enemy, and sits
## above the ward layer (Ward.Z + 1): a Навья body fades to its ghost silhouette
## outside the ward (Enemy._nav_look), but the line is a telegraph the hero
## must read to cut it or dodge it. Frees itself once `ends` returns no points
## or its caster is gone.
class_name TetherLine
extends Node2D

## The caster; the line goes away with it.
var caster: Node = null
## Callable() -> PackedVector2Array: [from, to] in world space, empty = done.
var ends: Callable
var colour: Color = Color("#ff8a3c")
## Line width, px, and the wave amplitude at its middle (0 = straight).
var width: float = 2.5
var wave: float = 4.0
## Glow drawn on the far end (radius px, 0 = none).
var end_glow: float = 0.0
var _pts: PackedVector2Array = PackedVector2Array()
var _t: float = 0.0

## A line for `by` with end points from `fn`, added to `world` (none without one).
static func cast(world: Node, by: Node, fn: Callable, c: Color, wave_px: float = 4.0, glow: float = 0.0) -> TetherLine:
	if world == null:
		return null
	var l := TetherLine.new()
	l.caster = by
	l.ends = fn
	l.colour = c
	l.wave = wave_px
	l.end_glow = glow
	world.add_child(l)
	return l

## Points of the line at time `t`: `segs` + 1 points from a to b, bowed by a sine
## of amplitude `amp` that is 0 at both ends. Pure.
static func wavy(a: Vector2, b: Vector2, segs: int, amp: float, t: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in segs + 1:
		var k := float(i) / float(segs)
		out.append(a.lerp(b, k) + Vector2(0, sin(t * 16.0 + k * 9.0) * amp * (1.0 - absf(k - 0.5) * 2.0)))
	return out

func _ready() -> void:
	z_index = Ward.Z + 1

func _process(dt: float) -> void:
	_t += dt
	if not is_instance_valid(caster) or not ends.is_valid():
		queue_free()
		return
	_pts = ends.call()
	if _pts.size() < 2:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	if _pts.size() < 2:
		return
	var a := _pts[0]
	var b := _pts[1]
	PaintFx.line(self, a, b, Color(0.05, 0.03, 0.02, 0.7), width + 3.5)
	PaintFx.polyline(self, wavy(a, b, 10, wave, _t), colour, width)
	if end_glow > 0.0:
		for i in 5:
			PaintFx.circle(self, b, end_glow * (1.0 - float(i) / 5.0), Color(colour, 0.12 + 0.06 * sin(_t * 10.0)))
