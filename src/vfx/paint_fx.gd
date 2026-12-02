## Painted stand-ins for the CanvasItem draw_* primitives (visual audit
## 2026-12-02, owner: «скилы написанные кодом»). Skills, telegraphs, zones and
## shots of the bosses, mini bosses and mobs used to be flat vector shapes on
## top of the painted world. Every call here takes the same arguments as the
## draw_* call it replaces (after the CanvasItem) and draws the same shape with
## a painted, tintable brush texture from assets/art/fx/paint/ (white paint on
## transparency, tinted by the colour). Missing art falls back to the plain
## draw_* call, so the game never draws nothing.
##
## Rules:
##  * a filled circle is a painted disc, a ring or arc a brush stroke along the
##    curve, a line or polyline a brush stroke, a polygon a painted patch,
##    a tall rect a pillar of mist, any other rect a painted patch;
##  * a rect that covers the screen (flash, dim, fade, letterbox) stays flat:
##    those are screen effects, not shapes in the world;
##  * the current draw_set_transform still applies (ellipses keep working).
## Visual only.
class_name PaintFx
extends RefCounted

const DIR: String = "res://assets/art/fx/paint/"
## A rect at least this big on both sides is a screen overlay: drawn flat.
const SCREEN_RECT: Vector2 = Vector2(900.0, 500.0)
## Rect taller than wide by this factor reads as a pillar.
const PILLAR_K: float = 1.8
## Brush tile length in units of the stroke width.
const STROKE_TILE_K: float = 6.0

static var _tex: Dictionary = {}
## Off: every call draws the plain primitive (tests, the "flat" fallback).
static var enabled: bool = true

## The painted texture `name` (fx_disc, fx_ring, fx_stroke, fx_patch,
## fx_column, fx_orb), null when the file is missing.
static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var p := DIR + name + ".png"
		_tex[name] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _tex[name]

static func _on(name: String) -> bool:
	return enabled and tex(name) != null

## draw_circle(pos, radius, color, filled, width, antialiased).
static func circle(c: CanvasItem, pos: Vector2, r: float, col: Color, filled: bool = true, width: float = -1.0, aa: bool = false) -> void:
	if r <= 0.0 or col.a <= 0.0:
		return
	if not filled:
		arc(c, pos, r, 0.0, TAU, 32, col, width, aa)
		return
	if not _on("fx_disc"):
		c.draw_circle(pos, r, col, true, -1.0, aa)
		return
	# The painted disc's paint reaches ~0.92 of the cell: scale so the edge
	# lands on r.
	var s := r / 0.92
	c.draw_texture_rect(tex("fx_disc"), Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, col)

## A glowing painted orb (shots), same footprint as circle().
static func orb(c: CanvasItem, pos: Vector2, r: float, col: Color) -> void:
	if not _on("fx_orb"):
		circle(c, pos, r, col)
		return
	var s := r / 0.8
	c.draw_texture_rect(tex("fx_orb"), Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, col)

## A threat column of painted mist from `top` down to the floor `g`, `hw`
## half wide, brightest at the floor and fading up (the column texture fades
## by itself). Replaces gradient polygon panes and ruled side edges.
static func pillar(c: CanvasItem, x: float, hw: float, top: float, g: float, col: Color) -> void:
	if col.a <= 0.0 or g <= top:
		return
	if not _on("fx_column"):
		var clear := Color(col, 0.0)
		c.draw_polygon(PackedVector2Array([Vector2(x - hw, top), Vector2(x + hw, top), Vector2(x + hw, g), Vector2(x - hw, g)]),
			PackedColorArray([clear, clear, col, col]))
		return
	c.draw_texture_rect(tex("fx_column"), Rect2(x - hw * 1.25, top, hw * 2.5, g - top), false, col)

## draw_arc(center, radius, start, end, point_count, color, width, antialiased).
static func arc(c: CanvasItem, center: Vector2, r: float, a0: float, a1: float, n: int, col: Color, width: float = -1.0, aa: bool = false) -> void:
	if r <= 0.0 or col.a <= 0.0:
		return
	var w := maxf(width, 2.0)
	if not _on("fx_stroke"):
		c.draw_arc(center, r, a0, a1, n, col, width, aa)
		return
	var full := absf(a1 - a0) >= TAU - 0.001
	if full and _on("fx_ring") and w >= r * 0.12:
		# A thick closed ring: the painted ring texture (its stroke is ~1/7 of
		# the radius), stretched so the stroke lands on r.
		var s := r / 0.86
		c.draw_texture_rect(tex("fx_ring"), Rect2(center - Vector2(s, s), Vector2(s, s) * 2.0), false, col)
		return
	var segs := maxi(n, int(clampf(absf(a1 - a0) * r / 10.0, 8.0, 96.0)))
	var pts := PackedVector2Array()
	for i in segs + 1:
		var a := a0 + (a1 - a0) * float(i) / float(segs)
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	_strip(c, pts, col, w, full)

## draw_line(from, to, color, width, antialiased).
static func line(c: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float = -1.0, aa: bool = false) -> void:
	if col.a <= 0.0 or a.is_equal_approx(b):
		return
	if not _on("fx_stroke"):
		c.draw_line(a, b, col, width, aa)
		return
	_strip(c, PackedVector2Array([a, b]), col, maxf(width, 2.0), false)

## draw_dashed_line(from, to, color, width, dash, aligned, antialiased).
static func dashed_line(c: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float = -1.0, dash: float = 2.0, aligned: bool = true, aa: bool = false) -> void:
	if not _on("fx_stroke"):
		c.draw_dashed_line(a, b, col, width, dash, aligned, aa)
		return
	var len := a.distance_to(b)
	if len <= 0.0:
		return
	var d := (b - a) / len
	var step := maxf(dash, 2.0)
	var t := 0.0
	while t < len:
		var e := minf(t + step, len)
		_strip(c, PackedVector2Array([a + d * t, a + d * e]), col, maxf(width, 2.0), false)
		t += step * 2.0

## draw_polyline(points, color, width, antialiased).
static func polyline(c: CanvasItem, pts: PackedVector2Array, col: Color, width: float = -1.0, aa: bool = false) -> void:
	if pts.size() < 2 or col.a <= 0.0:
		return
	if not _on("fx_stroke"):
		c.draw_polyline(pts, col, width, aa)
		return
	var closed := pts.size() > 2 and pts[0].is_equal_approx(pts[pts.size() - 1])
	_strip(c, pts, col, maxf(width, 2.0), closed)

## draw_multiline(points, color, width, antialiased): pairs of points.
static func multiline(c: CanvasItem, pts: PackedVector2Array, col: Color, width: float = -1.0, aa: bool = false) -> void:
	if not _on("fx_stroke"):
		c.draw_multiline(pts, col, width, aa)
		return
	var i := 0
	while i + 1 < pts.size():
		line(c, pts[i], pts[i + 1], col, width)
		i += 2

## draw_rect(rect, color, filled, width, antialiased).
static func rect(c: CanvasItem, r: Rect2, col: Color, filled: bool = true, width: float = -1.0, aa: bool = false) -> void:
	if col.a <= 0.0:
		return
	var a := r.abs()
	if is_screen_rect(a):
		c.draw_rect(r, col, filled, width, aa)
		return
	if not filled:
		var w := maxf(width, 2.0)
		if not _on("fx_stroke"):
			c.draw_rect(r, col, false, width, aa)
			return
		_strip(c, PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)]), col, w, true)
		return
	if a.size.y >= a.size.x * PILLAR_K and _on("fx_column"):
		c.draw_texture_rect(tex("fx_column"), a.grow_individual(a.size.x * 0.15, 0.0, a.size.x * 0.15, 0.0), false, col)
		return
	if not _on("fx_patch"):
		c.draw_rect(r, col, true, -1.0, aa)
		return
	_patch(c, PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)]), col)

## draw_colored_polygon(points, color, uvs, texture): a textured call passes
## through unchanged.
static func colored_polygon(c: CanvasItem, pts: PackedVector2Array, col: Color, uvs: PackedVector2Array = PackedVector2Array(), texture: Texture2D = null) -> void:
	if pts.size() < 3 or col.a <= 0.0:
		return
	if texture != null or not _on("fx_patch"):
		c.draw_colored_polygon(pts, col, uvs, texture)
		return
	_patch(c, pts, col)

## True for a rect that covers the screen (flash, dim, fade, letterbox). Pure.
static func is_screen_rect(r: Rect2) -> bool:
	return r.size.x >= SCREEN_RECT.x and (r.size.y >= SCREEN_RECT.y or r.size.y <= 120.0 and r.size.x >= 1200.0)

## UVs of `pts` over their bounding box, the patch texture laid once over
## the shape (at least 64 px of texture per 64 px of shape). Pure.
static func box_uvs(pts: PackedVector2Array) -> PackedVector2Array:
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var sz := (hi - lo).max(Vector2.ONE)
	var uv := PackedVector2Array()
	for p in pts:
		uv.append((p - lo) / sz)
	return uv

static func _patch(c: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	if Geometry2D.triangulate_polygon(pts).is_empty():
		c.draw_colored_polygon(pts, col)
		return
	c.draw_colored_polygon(pts, col, box_uvs(pts), tex("fx_patch"))

## Quads of a brush stroke `w` wide along `pts`. Each segment maps one stretch
## of the tileable stroke (u 0..len/tile, kept inside one tile so no texture
## repeat is needed); joints overlap by half a width to hide the seams.
static func _strip(c: CanvasItem, pts: PackedVector2Array, col: Color, w: float, closed: bool) -> void:
	var t := tex("fx_stroke")
	var tile := w * STROKE_TILE_K
	var n := pts.size()
	var last := n if closed else n - 1
	var u := 0.0
	for i in last:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var len := a.distance_to(b)
		if len <= 0.01:
			continue
		var d := (b - a) / len
		var nrm := Vector2(-d.y, d.x) * w * 0.5
		var ext := d * minf(w * 0.25, len * 0.5)
		var a2 := a - ext
		var b2 := b + ext
		var du := (len + 2.0 * ext.length()) / tile
		if u + du > 1.0:
			u = 0.0
		var du_c := minf(du, 1.0)
		c.draw_primitive(PackedVector2Array([a2 - nrm, b2 - nrm, b2 + nrm, a2 + nrm]),
			PackedColorArray([col, col, col, col]),
			PackedVector2Array([Vector2(u, 0.0), Vector2(u + du_c, 0.0), Vector2(u + du_c, 1.0), Vector2(u, 1.0)]), t)
		u += du_c

## A painted band: the FX kit texture `name` (a horizontal brush stroke by
## default) stretched over `r`, tinted `col`, mirrored with `flip_h`. False
## when the kit is off or missing (the caller draws its fallback).
static func band(c: CanvasItem, r: Rect2, col: Color, name: String = "fx_stroke", flip_h: bool = false) -> bool:
	if not _on(name) or r.size.x <= 0.0 or r.size.y <= 0.0:
		return false
	var t := tex(name)
	if flip_h:
		c.draw_texture_rect(t, Rect2(r.end.x, r.position.y, -r.size.x, r.size.y), false, col)  # negative width flips
	else:
		c.draw_texture_rect(t, r, false, col)
	return true
