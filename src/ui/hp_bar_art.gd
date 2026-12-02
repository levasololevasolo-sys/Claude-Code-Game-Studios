## Painted health bars of the enemies and bosses (tools/asset-pipeline/navart/
## hp_bars.py, from the approved HUD sheets): each bar is a frame with its
## trough (back), the grey painted fill tinted by the bar colour, and the frame
## over the fill's ends (front). The ends and the centre ornament keep their
## shape; the rails between stretch, so one bar fits any length.
##   * "mob"  the hero's carved log bar with the diamond caps (rank and file,
##            elites; over the head in the world);
##   * "mini" the stone bar with the skulls and the crest (mini bosses);
##   * "boss" the long mossy bar with the skulls and the knot clasps (bosses).
## The lost part shows as a pale ghost that holds a moment, then drains
## (HpLag). Geometry is pure (frame_rect, slices); draw() returns false when
## the art is missing, so callers keep their plain bars.
class_name HpBarArt
extends RefCounted

const META: String = "res://assets/art/ui/hpbar/hpbar.json"
## Brightens the grey fill (mean ~0.72) back to the bar colour.
const TINT_K: float = 1.3
## Colour of the ghost of the part just lost.
const GHOST: Color = Color(1.3, 1.12, 0.82)

static var _meta: Dictionary = {}
static var _tex: Dictionary = {}

## Row of bar `name` from hpbar.json: {size, fill_rect, centre, back, fill, front}.
static func row(name: String) -> Dictionary:
	if _meta.is_empty():
		var d: Variant = null
		if FileAccess.file_exists(META):
			d = JSON.parse_string(FileAccess.get_file_as_string(META))
		_meta = d if d is Dictionary else { "_": true }
	return _meta.get(name, {}) as Dictionary

static func _texture(name: String, part: String) -> Texture2D:
	var key := name + "/" + part
	if _tex.has(key):
		return _tex[key]
	var p := String(row(name).get(part, ""))
	var t: Texture2D = load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null
	_tex[key] = t
	return t

## Loads the textures of `names` now: call from _ready (a texture first
## loaded inside _draw stays blank for that frame).
static func warm(names: Array = ["mob", "mini", "boss"]) -> void:
	for n: String in names:
		for part in ["back", "fill", "front"]:
			_texture(n, part)

## True when all three layers of bar `name` are there.
static func has_art(name: String) -> bool:
	return _texture(name, "back") != null and _texture(name, "fill") != null and _texture(name, "front") != null

# ---------------- pure geometry ----------------

## Horizontal slices of bar `r` (its json row) drawn with the fill at `fill`
## (target px): [[src_x0, src_x1, dst_x0, dst_x1], ...] for the left end, rail,
## centre ornament, rail and right end; `s` = the scale of the fixed parts
## (fill height over its texture height). Pure.
static func slices(r: Dictionary, fill: Rect2) -> Array:
	var size: Array = r.get("size", [1, 1])
	var fr: Array = r.get("fill_rect", [0, 0, 1, 1])
	var ce: Array = r.get("centre", [0, 0])
	var tw := float(size[0])
	var fx0 := float(fr[0])
	var fx1 := fx0 + float(fr[2])
	var c0 := clampf(float(ce[0]), fx0, fx1)
	var c1 := clampf(float(ce[1]), c0, fx1)
	var s := fill.size.y / maxf(float(fr[3]), 0.001)
	var cw := (c1 - c0) * s
	var rails := maxf(fill.size.x - cw, 0.0)
	var rl := c0 - fx0
	var rr := fx1 - c1
	var lw := rails * rl / maxf(rl + rr, 0.001)
	var x := fill.position.x
	var out: Array = []
	out.append([0.0, fx0, x - fx0 * s, x])
	out.append([fx0, c0, x, x + lw])
	out.append([c0, c1, x + lw, x + lw + cw])
	out.append([c1, fx1, x + lw + cw, fill.end.x])
	out.append([fx1, tw, fill.end.x, fill.end.x + (tw - fx1) * s])
	return out

## The whole painted frame around a fill at `fill` (target px) for bar row `r`. Pure.
static func frame_rect(r: Dictionary, fill: Rect2) -> Rect2:
	var size: Array = r.get("size", [1, 1])
	var fr: Array = r.get("fill_rect", [0, 0, 1, 1])
	var s := fill.size.y / maxf(float(fr[3]), 0.001)
	var x0 := fill.position.x - float(fr[0]) * s
	var x1 := fill.end.x + (float(size[0]) - float(fr[0]) - float(fr[2])) * s
	var y0 := fill.position.y - float(fr[1]) * s
	return Rect2(x0, y0, x1 - x0, float(size[1]) * s)

## Fill rect for a bar whose fill is `w` wide at natural proportions (no
## stretch: the frame keeps the texture's aspect), centred on `centre`. Pure.
static func natural_fill(r: Dictionary, w: float, centre: Vector2) -> Rect2:
	var fr: Array = r.get("fill_rect", [0, 0, 1, 1])
	var h := w * float(fr[3]) / maxf(float(fr[2]), 0.001)
	return Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h))

# ---------------- drawing ----------------

## Draws bar `name` on `ci` with its fill at `fill` (target px), `k` 0..1 of
## health lit in `colour`, the ghost to `ghost`, `marks` (fractions) as notches.
## False (nothing drawn) when the art is missing.
static func draw(ci: CanvasItem, name: String, fill: Rect2, k: float, ghost: float, colour: Color, marks: Array = [], alpha: float = 1.0) -> bool:
	if not has_art(name):
		return false
	var r := row(name)
	var sl := slices(r, fill)
	var fy := frame_rect(r, fill)
	var mod := Color(1, 1, 1, alpha)
	_sliced(ci, _texture(name, "back"), sl, fy, mod)
	var ft := _texture(name, "fill")
	var tw := float(ft.get_width())
	var th := float(ft.get_height())
	k = clampf(k, 0.0, 1.0)
	ghost = clampf(ghost, 0.0, 1.0)
	if ghost > k:
		ci.draw_texture_rect_region(ft, Rect2(fill.position, Vector2(fill.size.x * ghost, fill.size.y)), Rect2(0, 0, tw * ghost, th), Color(GHOST.r, GHOST.g, GHOST.b, 0.95 * alpha))
	if k > 0.0:
		var c := Color(colour.r * TINT_K, colour.g * TINT_K, colour.b * TINT_K, alpha)
		ci.draw_texture_rect_region(ft, Rect2(fill.position, Vector2(fill.size.x * k, fill.size.y)), Rect2(0, 0, tw * k, th), c)
	for m: Variant in marks:
		var mx := fill.position.x + fill.size.x * float(m)
		var lw := maxf(fill.size.y * 0.12, 2.0)
		ci.draw_line(Vector2(mx, fill.position.y), Vector2(mx, fill.end.y), Color(0.08, 0.04, 0.03, 0.9 * alpha), lw * 2.0)
		ci.draw_line(Vector2(mx, fill.position.y), Vector2(mx, fill.end.y), Color(1.0, 0.93, 0.78, 0.85 * alpha), lw)
	_sliced(ci, _texture(name, "front"), sl, fy, mod)
	return true

static func _sliced(ci: CanvasItem, t: Texture2D, sl: Array, fy: Rect2, mod: Color) -> void:
	var th := float(t.get_height())
	for p: Array in sl:
		var sw := float(p[1]) - float(p[0])
		var dw := float(p[3]) - float(p[2])
		if sw <= 0.0 or dw <= 0.0:
			continue
		ci.draw_texture_rect_region(t, Rect2(float(p[2]), fy.position.y, dw, fy.size.y), Rect2(float(p[0]), 0, sw, th), mod)

# ---------------- the ghost of the lost part ----------------

## One step of the ghost (the pale part just lost) of a bar now at `k` that
## was at `last_k` a step ago: returns Vector3(ghost, hold, k). Every new drop
## holds the ghost `hold_t` s (a combo keeps it up), then it drains at `rate`
## of the bar per s; a heal pulls it up at once. Pure.
static func lag_step(ghost: float, hold: float, last_k: float, k: float, dt: float, hold_t: float, rate: float) -> Vector3:
	if k >= ghost:
		return Vector3(k, 0.0, k)
	if k < last_k - 0.0001:
		return Vector3(ghost, hold_t, k)
	if hold > 0.0:
		return Vector3(ghost, maxf(hold - dt, 0.0), k)
	return Vector3(move_toward(ghost, k, rate * dt), 0.0, k)
