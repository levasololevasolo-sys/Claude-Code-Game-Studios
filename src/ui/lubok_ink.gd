## Lubok ink kit (redesign plan БС-3): the procedural pieces of a lubok print
## that the boss poster, the phase banner and the finisher freeze-frame share.
## A double frame (thick ink #0e0a08 outside, red-ochre band, thin ink inside)
## with corner rosettes, a parchment field, and a halftone dot screen. All drawn
## on a CanvasItem in its own coordinates; no textures.
class_name LubokInk
extends RefCounted

## The comic ink of the project.
const INK: Color = Color("#0e0a08")
## Lubok red ochre, the parchment and the moonlit blue-violet accent.
const OCHRE: Color = Color("#a8321e")
const PAPER: Color = Color("#e6d3a8")
const MOON: Color = Color("#5a5a9a")

## Number of halftone dots along one side of `size` at a `step` px grid. Pure.
static func dot_grid(size: Vector2, step: float) -> Vector2i:
	var s := maxf(step, 1.0)
	return Vector2i(ceili(size.x / s), ceili(size.y / s))

## Halftone dot radius at screen point `p` inside `r`: dots grow from the
## centre to the edges (a vignette), max `rmax`. Pure.
static func dot_r(p: Vector2, r: Rect2, rmax: float) -> float:
	var c := r.get_center()
	var half := r.size * 0.5
	var k := Vector2(absf(p.x - c.x) / maxf(half.x, 1.0), absf(p.y - c.y) / maxf(half.y, 1.0)).length() / sqrt(2.0)
	return rmax * clampf(k * k * 1.4, 0.0, 1.0)

## Parchment plaque with the double lubok frame around `r`, opacity `a`.
static func plaque(ci: CanvasItem, r: Rect2, a: float, paper: Color = PAPER) -> void:
	ci.draw_rect(r.grow(14.0), Color(INK, a))
	ci.draw_rect(r.grow(9.0), Color(OCHRE, a))
	ci.draw_rect(r.grow(4.0), Color(INK, a))
	ci.draw_rect(r, Color(paper, a))
	frame_corners(ci, r.grow(9.0), a)

## Corner rosettes of the frame: an ink disc, an ochre petal ring, a paper eye.
static func frame_corners(ci: CanvasItem, r: Rect2, a: float, rad: float = 16.0) -> void:
	for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		ci.draw_circle(c, rad + 4.0, Color(INK, a))
		for i in 6:
			var d := Vector2.from_angle(TAU * i / 6.0) * rad * 0.62
			ci.draw_circle(c + d, rad * 0.42, Color(OCHRE, a))
		ci.draw_circle(c, rad * 0.4, Color(PAPER, a))

## An open frame around the whole rect `r` (thickness `th`), no fill: the
## freeze-frame border over the frozen game image.
static func border(ci: CanvasItem, r: Rect2, th: float, a: float) -> void:
	var band := th * 0.45
	_ring(ci, r, th, Color(INK, a))
	_ring(ci, r.grow(-th), band, Color(OCHRE, a))
	_ring(ci, r.grow(-th - band), 4.0, Color(INK, a))
	frame_corners(ci, r.grow(-th * 0.5), a, th * 0.8)

## Halftone dot screen over `r` (dots bigger toward the edges), ink at `a`.
static func halftone(ci: CanvasItem, r: Rect2, step: float, a: float, col: Color = INK) -> void:
	var n := dot_grid(r.size, step)
	for j in n.y:
		for i in n.x:
			var p := r.position + Vector2((i + 0.5 + 0.5 * float(j % 2)) * step, (j + 0.5) * step)
			var dr := dot_r(p, r, step * 0.48)
			if dr > 0.6:
				ci.draw_circle(p, dr, Color(col, a))

static func _ring(ci: CanvasItem, r: Rect2, th: float, c: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, th)), c)
	ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - th), Vector2(r.size.x, th)), c)
	ci.draw_rect(Rect2(r.position, Vector2(th, r.size.y)), c)
	ci.draw_rect(Rect2(Vector2(r.end.x - th, r.position.y), Vector2(th, r.size.y)), c)
