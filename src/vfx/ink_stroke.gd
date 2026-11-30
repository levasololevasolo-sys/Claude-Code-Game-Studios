## Inked, painterly strokes drawn procedurally (comic look: thick dark ink
## #0e0a08 under a colour stroke). Replaces flat draw_arc rings and flat
## triangles for the Перехват / Flare ring and the execution rings and thorns.
## A ring wobbles off the circle, swells and thins like brush pressure, breaks
## in a few dry-brush gaps and throws ink flecks; a spike has bowed sides and
## a heavier ink edge on its shadow side. Seeded, so a ring does not shimmer
## frame to frame. Data: visuals.json "ink_ring". Visual only.
class_name InkStroke
extends RefCounted

const INK: Color = Color("#0e0a08")
const SEGMENTS: int = 56
const DEFAULTS: Dictionary = { "wobble": 0.035, "pressure": 0.55, "gaps": 3, "ink_k": 2.0, "splat": 9 }

## visuals.json "ink_ring" over DEFAULTS.
static func cfg() -> Dictionary:
	var d := DEFAULTS.duplicate()
	var v: Variant = Tune.table("visuals").get("ink_ring", {}) if Tune.data else {}
	if v is Dictionary:
		d.merge(v, true)
	return d

## Seeded smooth noise on the circle in [-1, 1] at angle `a` (three sines). Pure.
static func wave(a: float, seed_i: int) -> float:
	var p := float(seed_i % 997) * 0.731
	return (sin(a * 3.0 + p) * 0.5 + sin(a * 5.0 + p * 1.7) * 0.3 + sin(a * 9.0 + p * 2.3) * 0.2)

## Radius of the wobbling ring at angle `a`: r x (1 + wobble x wave). Pure (tested).
static func ring_radius(r: float, a: float, wobble: float, seed_i: int) -> float:
	return r * (1.0 + wobble * wave(a, seed_i))

## Brush width factor at angle `a`: 1 - pressure/2 .. 1 + pressure/2 around 1. Pure (tested).
static func pressure_k(a: float, pressure: float, seed_i: int) -> float:
	return 1.0 + pressure * 0.5 * wave(a + 1.3, seed_i + 11)

## True when segment `i` of `n` falls in one of `gaps` dry-brush breaks
## (each about 1/40 of the ring, seeded). Pure (tested).
static func in_gap(i: int, n: int, gaps: int, seed_i: int) -> bool:
	for g in gaps:
		var at := int(absf(sin(float(seed_i + g * 37) * 12.9898)) * 43758.5453) % maxi(n, 1)
		var len := maxi(1, n / 40)
		if i >= at and i < at + len:
			return true
	return false

## One ring segment (GG-01, r4 package 5): a quad from the inner to the outer
## edge, or a triangle to the centre when the stroke is wider than the radius
## (the inner edge would cross the centre: a self-crossing «bow tie» that
## Godot fails to triangulate). Always a simple convex polygon.
static func ring_segment(c: Vector2, d0: Vector2, d1: Vector2, r0: float, r1: float, w0: float, w1: float) -> PackedVector2Array:
	var i0 := maxf(r0 - w0, 0.0)
	var i1 := maxf(r1 - w1, 0.0)
	if i0 <= 0.0 or i1 <= 0.0:
		return PackedVector2Array([c, c + d0 * (r0 + w0), c + d1 * (r1 + w1)])
	return PackedVector2Array([c + d0 * i0, c + d0 * (r0 + w0), c + d1 * (r1 + w1), c + d1 * i1])

## Draws an inked ring on `ci` at `c`, radius `r`, colour stroke `width` px.
static func ring(ci: CanvasItem, c: Vector2, r: float, col: Color, width: float, seed_i: int, k: Dictionary = {}) -> void:
	if r <= 1.0 or col.a <= 0.0:
		return
	var s := k if not k.is_empty() else cfg()
	var wob := float(s.wobble)
	var pr := float(s.pressure)
	var gaps := int(s.gaps)
	var ink := Color(INK, col.a * 0.9)
	for layer in 2:
		var wk := float(s.ink_k) if layer == 0 else 1.0
		var lc := ink if layer == 0 else col
		for i in SEGMENTS:
			if layer == 1 and in_gap(i, SEGMENTS, gaps, seed_i):
				continue
			var a0 := TAU * float(i) / SEGMENTS
			var a1 := TAU * float(i + 1) / SEGMENTS
			var r0 := ring_radius(r, a0, wob, seed_i)
			var r1 := ring_radius(r, a1, wob, seed_i)
			var w0 := width * wk * pressure_k(a0, pr, seed_i) * 0.5
			var w1 := width * wk * pressure_k(a1, pr, seed_i) * 0.5
			var d0 := Vector2.from_angle(a0)
			var d1 := Vector2.from_angle(a1)
			ci.draw_colored_polygon(ring_segment(c, d0, d1, r0, r1, w0, w1), lc)
	# Ink flecks thrown off the brush just outside the ring.
	for j in int(s.splat):
		var a := TAU * fposmod(sin(float(seed_i + j * 13) * 78.233) * 437.585, 1.0)
		var off := width * (1.2 + fposmod(float(j * 7 + seed_i), 5.0) * 0.5)
		var p := c + Vector2.from_angle(a) * (ring_radius(r, a, wob, seed_i) + off)
		ci.draw_circle(p, maxf(1.2, width * (0.25 + 0.1 * float(j % 3))), ink)

## Draws an inked spike (thorn, flame tongue) from `b` to `tip`, half-width
## `hw`: bowed sides, colour fill, ink edge heavier on the right of the stroke.
static func spike(ci: CanvasItem, b: Vector2, tip: Vector2, hw: float, col: Color) -> void:
	var d := tip - b
	if d.length() < 0.5 or col.a <= 0.0:
		return
	var n := d.normalized().orthogonal() * hw
	var mid := b + d * 0.4
	var pts := PackedVector2Array([b - n, mid - n * 0.85 - d.normalized() * 0.0, tip, mid + n * 1.05, b + n])
	ci.draw_colored_polygon(pts, Color(INK, col.a))
	var inner := PackedVector2Array([b - n * 0.55, mid - n * 0.45, tip - d.normalized() * minf(4.0, d.length() * 0.2), mid + n * 0.4, b + n * 0.45])
	ci.draw_colored_polygon(inner, col)
	# A light stroke down the lit side.
	ci.draw_line(b - n * 0.25, b + d * 0.7 - n * 0.1, Color(col.lightened(0.45), col.a * 0.8), maxf(1.0, hw * 0.25))
