## Foreground band (redesign-plan А-5 lite: «пустой низ кадра закрыт передним
## планом»): ink silhouettes of reeds, cattails, grass tufts, stumps and snags
## along the bottom of the screen with a fog veil behind them, scrolling at
## `par` x the camera so they read as nearer than the room. Laid out by seeded
## index along an endless strip, so nothing repeats. Drawn in screen pixels
## (1920x1080 base view) by following the camera; above the darkness so it is
## not swallowed, below the HUD. Data: visuals.json "foreground". Visual only.
class_name ForegroundBand
extends Node2D

const VIEW: Vector2 = Vector2(1920, 1080)
## Above the darkness (50) and the VFX layers (52, 56).
const Z: int = 58

## visuals.json "foreground" block.
var spec: Dictionary = {}
## level_backdrop.json dress key of the location ("swamp", "forest", "frost"...).
var dress: String = "swamp"
## Veil colour when the spec has none for this dress.
var fog_fallback: Color = Color("#4a5a7a")
var seed_i: int = 1
var _cam_x: float = 0.0

func _ready() -> void:
	z_as_relative = false
	z_index = Z

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		visible = false
		return
	visible = true
	var zoom := cam.zoom
	var c := cam.get_screen_center_position()
	global_position = c - VIEW * 0.5 / zoom
	global_scale = Vector2.ONE / zoom
	_cam_x = c.x * zoom.x
	queue_redraw()

## Kind of the item at strip index `i` from `kinds` (seeded). Pure (tested).
static func kind_at(i: int, kinds: Array, s: int) -> String:
	if kinds.is_empty():
		return "tuft"
	return String(kinds[int(hash01(i, s, 3) * kinds.size()) % kinds.size()])

## Seeded hash of strip index `i` in [0, 1). Pure (tested).
static func hash01(i: int, s: int, salt: int) -> float:
	return fposmod(sin(float(i * 127 + s * 311 + salt * 74)) * 43758.5453, 1.0)

## Strip indices visible on a screen `w` px wide at strip offset `off` with
## items every `step` px (one spare each side). Pure (tested).
static func visible_range(off: float, w: float, step: float) -> Vector2i:
	var s := maxf(step, 1.0)
	return Vector2i(floori(off / s) - 1, floori((off + w) / s) + 1)

func _draw() -> void:
	if spec.is_empty():
		return
	var band := float(spec.get("h", 130.0))
	var ink := Color(String(spec.get("ink", "#0e0a08")), float(spec.get("ink_a", 0.92)))
	var rim := Color(String(spec.get("rim", "#6f7fb8")), float(spec.get("rim_a", 0.35)))
	var fogs: Dictionary = spec.get("fog", {})
	var fog := Color(String(fogs.get(dress, fog_fallback.to_html())))
	var fa := float(spec.get("fog_a", 0.55))
	# Fog veil: transparent at the band top, fog_a at the bottom edge, with a
	# slow wavy top so it is not a ruler line.
	var top := VIEW.y - band
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var n := 24
	for i in n + 1:
		var x := VIEW.x * float(i) / n
		var u := (x + _cam_x * 0.6) * 0.004
		pts.append(Vector2(x, top + band * 0.25 + sin(u) * 14.0 + sin(u * 2.3 + 1.0) * 8.0))
		cols.append(Color(fog, 0.0))
	for i in range(n, -1, -1):
		pts.append(Vector2(VIEW.x * float(i) / n, VIEW.y))
		cols.append(Color(fog, fa))
	draw_polygon(pts, cols)
	# Ink silhouettes along the strip.
	var per := maxf(float(spec.get("reeds", 22.0)), 1.0)
	var step := 1000.0 / per
	var off := _cam_x * float(spec.get("par", 1.25))
	var r := visible_range(off, VIEW.x, step)
	var hr: Array = spec.get("reed_h", [40, 120])
	var kinds: Array = (spec.get("kinds", {}) as Dictionary).get(dress, ["tuft", "stump"])
	for i in range(r.x, r.y + 1):
		var x := float(i) * step - off + (hash01(i, seed_i, 1) - 0.5) * step * 0.9
		var hh := lerpf(float(hr[0]), float(hr[1]), hash01(i, seed_i, 2))
		var lean := (hash01(i, seed_i, 4) - 0.5) * 0.5
		var base := Vector2(x, VIEW.y + 6.0)
		match kind_at(i, kinds, seed_i):
			"reed":
				for b in 3:
					_blade(base + Vector2(float(b) * 6.0 - 6.0, 0), hh * (0.7 + 0.15 * b), lean + float(b) * 0.12 - 0.12, 5.0, ink, rim)
			"cattail":
				var tip := _blade(base, hh, lean * 0.6, 4.0, ink, rim)
				var head := tip + Vector2(0, hh * 0.18)
				_ellipse(head, 5.5, hh * 0.13, ink)
				_blade(base + Vector2(5, 0), hh * 0.6, lean + 0.25, 4.0, ink, rim)
			"tuft":
				for b in 5:
					_blade(base + Vector2(float(b) * 5.0 - 10.0, 0), hh * (0.35 + 0.1 * float((b * 3 + i) % 4)), lean + (float(b) - 2.0) * 0.22, 4.0, ink, rim)
			"stump":
				var sw := 26.0 + hh * 0.2
				var sh := hh * 0.45
				var poly := PackedVector2Array([base + Vector2(-sw * 0.6, 0), base + Vector2(-sw * 0.45, -sh), base + Vector2(-sw * 0.1, -sh - 6.0),
					base + Vector2(sw * 0.2, -sh + 2.0), base + Vector2(sw * 0.45, -sh - 3.0), base + Vector2(sw * 0.6, 0)])
				draw_colored_polygon(poly, ink)
				draw_line(base + Vector2(-sw * 0.45, -sh), base + Vector2(-sw * 0.1, -sh - 6.0), rim, 2.0)
				if dress == "frost":
					draw_line(base + Vector2(-sw * 0.45, -sh - 1.0), base + Vector2(sw * 0.45, -sh - 4.0), Color(0.9, 0.95, 1.0, 0.6), 4.0)
			"snag":
				var tip := _blade(base, hh * 0.9, lean, 9.0, ink, rim)
				_blade(base + (tip - base) * 0.55, hh * 0.35, lean + 0.7, 4.0, ink, rim)

## One tapering curved blade from `base`, `hh` px tall, leaning `lean` rad,
## `w` px wide at the root; ink body and a thin moonlit rim. Returns the tip.
func _blade(base: Vector2, hh: float, lean: float, w: float, ink: Color, rim: Color) -> Vector2:
	var mid := PackedVector2Array()
	var steps := 6
	for s in steps + 1:
		var k := float(s) / steps
		mid.append(base + Vector2(sin(lean * k * 1.6) * hh * k, -cos(lean * k) * hh * k))
	# Edges offset across the blade (not along x), drawn as one quad a segment:
	# a strongly leaning blade folded the old single outline into a polygon
	# the renderer could not triangulate (an error a blade a frame).
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for s in steps + 1:
		var k := float(s) / steps
		var dir := (mid[mini(s + 1, steps)] - mid[maxi(s - 1, 0)]).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		var n := Vector2(-dir.y, dir.x) * (w * 0.5 * (1.0 - k * 0.9))
		right.append(mid[s] + n)
		left.append(mid[s] - n)
	for s in steps:
		var quad := PackedVector2Array([left[s], right[s], right[s + 1], left[s + 1]])
		if absf((quad[1] - quad[0]).cross(quad[3] - quad[0])) + absf((quad[2] - quad[1]).cross(quad[3] - quad[1])) > 0.01:
			draw_colored_polygon(quad, ink)
	draw_polyline(left, rim, 1.2)
	return mid[steps]

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
