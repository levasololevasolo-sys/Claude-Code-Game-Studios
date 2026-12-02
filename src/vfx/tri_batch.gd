## A triangle soup built on the CPU and sent as ONE canvas command
## (RenderingServer.canvas_item_add_triangle_array): the VFX drew every
## particle and lamp part with its own draw_* call, and the 2D batcher breaks a
## batch on every change of command type or texture, so a hit burst cost
## dozens of draw calls (perf ТЗ 29.11, 180 FPS). Reused between frames:
## clear() keeps the arrays' capacity, no allocation in the hot path.
##
## Usage:
##   var b := TriBatch.new()
##   b.clear()
##   b.disc(Vector2(10, 10), 4.0, Color.RED)
##   b.line(Vector2.ZERO, Vector2(30, 0), Color.WHITE, 2.0)
##   b.flush(get_canvas_item())          # one draw call
##   var tb := TriBatch.new(true)
##   tb.tex_rect(Rect2(0, 0, 32, 32), Color.WHITE)
##   tb.flush(get_canvas_item(), soft_texture)
## Not thread-safe (main thread, inside _draw()).
class_name TriBatch
extends RefCounted

var pts: PackedVector2Array = PackedVector2Array()
var cols: PackedColorArray = PackedColorArray()
var uvs: PackedVector2Array = PackedVector2Array()
## Vertices in use (the arrays may be longer: kept capacity).
var n: int = 0
## UVs are written (textured batch).
var textured: bool = false

func _init(p_textured: bool = false) -> void:
	textured = p_textured

## Forgets the triangles, keeps the capacity.
func clear() -> void:
	n = 0

func _grow(k: int) -> void:
	if n + k > pts.size():
		var cap := maxi(64, (n + k) * 2)
		pts.resize(cap)
		cols.resize(cap)
		if textured:
			uvs.resize(cap)

## One triangle a, b, c in colour `c0`.
func tri(a: Vector2, b: Vector2, c: Vector2, c0: Color) -> void:
	_grow(3)
	pts[n] = a
	pts[n + 1] = b
	pts[n + 2] = c
	cols[n] = c0
	cols[n + 1] = c0
	cols[n + 2] = c0
	n += 3

## One triangle with a colour per corner (gradients: fog veils).
func tri3(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	_grow(3)
	pts[n] = a
	pts[n + 1] = b
	pts[n + 2] = c
	cols[n] = ca
	cols[n + 1] = cb
	cols[n + 2] = cc
	n += 3

## Quad a b c d (in order around) in colour `c0`.
func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, c0: Color) -> void:
	tri(a, b, c, c0)
	tri(a, c, d, c0)

## Axis-aligned rectangle.
func rect(r: Rect2, c0: Color) -> void:
	quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), c0)

## Line a-b `w` px wide (no caps), like draw_line(..., antialiased false).
func line(a: Vector2, b: Vector2, c0: Color, w: float) -> void:
	var d := b - a
	var l := d.length()
	if l <= 0.0001:
		return
	var o := Vector2(-d.y, d.x) / l * (w * 0.5)
	quad(a + o, b + o, b - o, a - o, c0)

## Filled ellipse (a circle when sy = 1) of `segs` triangles.
func disc(c: Vector2, r: float, c0: Color, segs: int = 10, sy: float = 1.0) -> void:
	var prev := c + Vector2(r, 0.0)
	for i in range(1, segs + 1):
		var a := TAU * i / segs
		var p := c + Vector2(cos(a) * r, sin(a) * r * sy)
		tri(c, prev, p, c0)
		prev = p

## Ring outline of radius r, width w (an ellipse when sy != 1).
func arc(c: Vector2, r: float, w: float, c0: Color, segs: int = 16, sy: float = 1.0) -> void:
	var ri := maxf(0.0, r - w * 0.5)
	var ro := r + w * 0.5
	var pi0 := c + Vector2(ri, 0.0)
	var po0 := c + Vector2(ro, 0.0)
	for i in range(1, segs + 1):
		var a := TAU * i / segs
		var u := Vector2(cos(a), sin(a) * sy)
		var pi1 := c + u * ri
		var po1 := c + u * ro
		quad(pi0, po0, po1, pi1, c0)
		pi0 = pi1
		po0 = po1

## Textured quad over rect `r` with the whole texture (UV 0..1). Textured
## batches only.
func tex_rect(r: Rect2, c0: Color) -> void:
	_grow(6)
	var q := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var u := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		pts[n] = q[k]
		cols[n] = c0
		uvs[n] = u[k]
		n += 1

## Textured quad over rect `r` showing the `uv` part of the texture (UV
## 0..1; a negative uv.size mirrors). Textured batches only.
func tex_region(r: Rect2, uv: Rect2, c0: Color) -> void:
	_grow(6)
	var q := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var u := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		pts[n] = q[k]
		cols[n] = c0
		uvs[n] = u[k]
		n += 1

## Triangles held now.
func triangles() -> int:
	return n / 3

## Adds the triangles to canvas item `ci` as one command (nothing when
## empty), textured with `tex` when given.
func flush(ci: RID, tex: Texture2D = null) -> void:
	if n == 0:
		return
	var p := pts.slice(0, n)
	var c := cols.slice(0, n)
	var u := uvs.slice(0, n) if textured else PackedVector2Array()
	RenderingServer.canvas_item_add_triangle_array(ci, PackedInt32Array(), p, c, u, PackedInt32Array(), PackedFloat32Array(),
		tex.get_rid() if tex else RID())
