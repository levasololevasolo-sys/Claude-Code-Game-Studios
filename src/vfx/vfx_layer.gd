## Draws one VfxPool in a single canvas item (vfx-spec §2): no node per
## particle. `additive` layers sit above the room layer and glow; the plain layer
## sits under it, so blood and mist are shaded by the night like the actors.
## Culls to the camera view.
class_name VfxLayer
extends Node2D

## Pool to draw; owned by Vfx.
var pool: VfxPool
## Soft round texture for mist, flash and embers (Atmosphere.dot()).
var soft: Texture2D
var _view: Rect2 = Rect2(-1e6, -1e6, 2e6, 2e6)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

var _had: bool = false

## Redraws while particles live, plus once after the last one died (to clear).
func tick_redraw() -> void:
	var has := pool != null and pool.alive() > 0
	if has or _had:
		queue_redraw()
	_had = has

## Sets the world rect to draw (camera view plus a margin).
func set_view(r: Rect2) -> void:
	_view = r

func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_pool()
	Vfx.add_cost("layers", Time.get_ticks_usec() - t0)

## Plain shapes and soft (textured) quads of the pool, each list sent as one
## triangle array: two draw calls per layer however many particles live.
var _plain := TriBatch.new()
var _soft := TriBatch.new(true)
## TA-04 (visual-audit 2026-12-02): drops, splats and rings in the painted
## FX kit (PaintFx fx_disc / fx_ring), each one more draw call; plain shapes
## when the kit is missing.
var _pdisc := TriBatch.new(true)
var _pring := TriBatch.new(true)

func _draw_pool() -> void:
	if pool == null or pool.alive() <= 0:
		return
	_plain.clear()
	_soft.clear()
	_pdisc.clear()
	_pring.clear()
	var dt := PaintFx.tex("fx_disc") if PaintFx.enabled else null
	var rt := PaintFx.tex("fx_ring") if PaintFx.enabled else null
	var P := VfxPool.Shape
	for i in pool.live:
		var p := pool.pos[i]
		if not _view.has_point(p):
			continue
		var k := pool.age(i)
		var c := pool.col[i].lerp(pool.col_end[i], k)
		var s := pool.size[i] * lerpf(1.0, pool.size_end[i], k)
		match pool.shape[i]:
			P.DROP:
				var v := pool.vel[i]
				var tail := v * 0.018
				if tail.length() > s * 0.6:
					_plain.line(p - tail, p, c, s)
				if dt:
					_pdisc.tex_rect(Rect2(p - Vector2(s, s) * 0.7, Vector2(s, s) * 1.4), c)
				else:
					_plain.disc(p, s * 0.55, c, 8)
			P.STREAK:
				var tl := pool.vel[i] * pool.lenk[i]
				_plain.line(p - tl, p, Color(c, c.a * 0.55), s * 1.6)
				_plain.line(p - tl * 0.6, p, c, s)
			P.SHARD:
				var a := pool.rot[i]
				var asp := pool.lenk[i]
				var fx := Vector2(cos(a), sin(a)) * s * asp
				var fy := Vector2(-sin(a), cos(a)) * s * 0.6
				_plain.tri(p + fx, p + fy, p - fx, c)
				_plain.tri(p + fx, p - fx, p - fy * 0.5, c)
			P.MIST, P.FLASH, P.EMBER:
				var fade := 1.0 - k if pool.shape[i] != P.MIST else sin(k * PI)
				_soft.tex_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), Color(c, c.a * fade))
				if pool.shape[i] == P.EMBER:
					_plain.disc(p, maxf(s * 0.35, 0.8), Color(c, c.a * fade), 6)
			P.RING:
				if rt:
					_pring.tex_rect(Rect2(p - Vector2(s, s) * 1.08, Vector2(s, s) * 2.16), Color(c, c.a * (1.0 - k)))
				else:
					_plain.arc(p, s, maxf(1.0, 5.0 * (1.0 - k)), Color(c, c.a * (1.0 - k)), 16)
			P.SPLAT:
				var al := c.a * (1.0 - k * k)
				if dt:
					_pdisc.tex_rect(Rect2(p - Vector2(s * 1.2, s * 0.34), Vector2(s * 2.4, s * 0.68)), Color(c, al))
					_pdisc.tex_rect(Rect2(p + Vector2(s * 0.9, 0.0) - Vector2(s * 0.45, s * 0.13), Vector2(s * 0.9, s * 0.26)), Color(c, al))
				else:
					_plain.disc(p, s, Color(c, al), 10, 0.28)
					_plain.disc(p + Vector2(s * 0.9, 0.0), s * 0.35, Color(c, al), 6, 0.28)
			P.RIPPLE:
				if rt:
					_pring.tex_rect(Rect2(p - Vector2(s, s * 0.25) * 1.08, Vector2(s * 2.16, s * 0.54)), Color(c, c.a * (1.0 - k)))
				else:
					_plain.arc(p, s, 3.0, Color(c, c.a * (1.0 - k)), 14, 0.25)
	var ci := get_canvas_item()
	_plain.flush(ci)
	if dt:
		_pdisc.flush(ci, dt)
	if rt:
		_pring.flush(ci, rt)
	_soft.flush(ci, soft)
