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
var spec: Dictionary = {}:
	set(v):
		spec = v
		_reset()
## level_backdrop.json dress key of the location ("swamp", "forest", "frost"...).
## A new dress redraws the silhouettes at once.
var dress: String = "swamp":
	set(v):
		dress = v
		_reset()
## Veil colour when the spec has none for this dress.
var fog_fallback: Color = Color("#4a5a7a")
var seed_i: int = 1
var _cam_x: float = 0.0
## Silhouettes, drawn in strip coordinates and slid sideways each frame; they
## redraw only when the visible strip range changes (review r4 ТЗ-GG-01).
var _ink: Node2D
var _range: Vector2i = NO_RANGE
var _fog_t: float = 0.0
const NO_RANGE: Vector2i = Vector2i(-2147483648, -2147483648)

func _ready() -> void:
	z_as_relative = false
	z_index = Z
	_ink = Node2D.new()
	_ink.name = "Ink"
	_ink.draw.connect(_draw_ink)
	add_child(_ink)

## Forgets the drawn range so the next frame redraws everything.
func _reset() -> void:
	_range = NO_RANGE
	_fog_t = INF
	if _ink != null:
		_ink.queue_redraw()
	queue_redraw()

func _process(dt: float) -> void:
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
	if spec.is_empty():
		return
	var step := strip_step(spec)
	var off := _cam_x * float(spec.get("par", 1.25))
	var r := visible_range(off, VIEW.x, step)
	_ink.position.x = -(off - float(r.x) * step)
	if r != _range:
		_range = r
		_ink.queue_redraw()
	# The fog veil's wave follows the camera slowly: a few redraws a second do.
	_fog_t += dt
	if _fog_t >= 1.0 / maxf(float(spec.get("fog_redraw_hz", 15.0)), 1.0):
		_fog_t = 0.0
		queue_redraw()

## Strip px between silhouettes (`reeds` per 1000 px). Pure.
static func strip_step(sp: Dictionary) -> float:
	return 1000.0 / maxf(float(sp.get("reeds", 22.0)), 1.0)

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

## The silhouettes of the strip range `_range`, in strip coordinates (x 0 at
## index _range.x); _process slides the Ink node under the camera.
func _draw_ink() -> void:
	if spec.is_empty() or _range == NO_RANGE:
		return
	var ink := Color(String(spec.get("ink", "#0e0a08")), float(spec.get("ink_a", 0.92)))
	var rim := Color(String(spec.get("rim", "#6f7fb8")), float(spec.get("rim_a", 0.35)))
	var step := strip_step(spec)
	var hr: Array = spec.get("reed_h", [40, 120])
	var kinds: Array = (spec.get("kinds", {}) as Dictionary).get(dress, ["tuft", "stump"])
	var tri := _Tris.new()
	var rims: Array = []
	for i in range(_range.x, _range.y + 1):
		var x := float(i - _range.x) * step + (hash01(i, seed_i, 1) - 0.5) * step * 0.9
		var hh := lerpf(float(hr[0]), float(hr[1]), hash01(i, seed_i, 2))
		var lean := (hash01(i, seed_i, 4) - 0.5) * 0.5
		var base := Vector2(x, VIEW.y + 6.0)
		match kind_at(i, kinds, seed_i):
			"reed":
				for b in 3:
					_blade(tri, rims, base + Vector2(float(b) * 6.0 - 6.0, 0), hh * (0.7 + 0.15 * b), lean + float(b) * 0.12 - 0.12, 5.0)
			"cattail":
				var tip := _blade(tri, rims, base, hh, lean * 0.6, 4.0)
				var head := tip + Vector2(0, hh * 0.18)
				_ellipse(_ink, head, 5.5, hh * 0.13, ink)
				_blade(tri, rims, base + Vector2(5, 0), hh * 0.6, lean + 0.25, 4.0)
			"tuft":
				for b in 5:
					_blade(tri, rims, base + Vector2(float(b) * 5.0 - 10.0, 0), hh * (0.35 + 0.1 * float((b * 3 + i) % 4)), lean + (float(b) - 2.0) * 0.22, 4.0)
			"stump":
				var sw := 26.0 + hh * 0.2
				var sh := hh * 0.45
				var poly := PackedVector2Array([base + Vector2(-sw * 0.6, 0), base + Vector2(-sw * 0.45, -sh), base + Vector2(-sw * 0.1, -sh - 6.0),
					base + Vector2(sw * 0.2, -sh + 2.0), base + Vector2(sw * 0.45, -sh - 3.0), base + Vector2(sw * 0.6, 0)])
				_ink.draw_colored_polygon(poly, ink)
				_ink.draw_line(base + Vector2(-sw * 0.45, -sh), base + Vector2(-sw * 0.1, -sh - 6.0), rim, 2.0)
				if dress == "frost":
					_ink.draw_line(base + Vector2(-sw * 0.45, -sh - 1.0), base + Vector2(sw * 0.45, -sh - 4.0), Color(0.9, 0.95, 1.0, 0.6), 4.0)
			"snag":
				var tip := _blade(tri, rims, base, hh * 0.9, lean, 9.0)
				_blade(tri, rims, base + (tip - base) * 0.55, hh * 0.35, lean + 0.7, 4.0)
	# Every blade in one triangle array: convex pieces never fail to triangulate.
	if not tri.idx.is_empty():
		var cols := PackedColorArray()
		cols.resize(tri.pts.size())
		cols.fill(ink)
		RenderingServer.canvas_item_add_triangle_array(_ink.get_canvas_item(), tri.idx, tri.pts, cols)
	for line: PackedVector2Array in rims:
		_ink.draw_polyline(line, rim, 1.2)

## Triangle soup the blades of one redraw add to.
class _Tris:
	var pts := PackedVector2Array()
	var idx := PackedInt32Array()

## Outline of one tapering curved blade from `base`, `hh` px tall, leaning
## `lean` rad, `w` px wide at the root, in `steps` segments: right edge root to
## tip, the single tip point, left edge tip to root (2·steps+1 points). Edges
## sit on the normal of the centre line, so a strongly leaning blade never
## folds over itself; half width w/2·(1 − k·taper) at height share k. Fewer
## than 1 px tall: just the base. Pure (tested).
static func blade_points(base: Vector2, hh: float, lean: float, w: float, steps: int, taper: float = 0.9) -> PackedVector2Array:
	if hh < 1.0:
		return PackedVector2Array([base])
	var n := maxi(steps, 1)
	var c := PackedVector2Array()
	for s in n + 1:
		var k := float(s) / n
		c.append(base + Vector2(sin(lean * k * 1.6) * hh * k, -cos(lean * k) * hh * k))
	var nrms := PackedVector2Array()
	var halves := PackedFloat32Array()
	for s in n:
		nrms.append((c[s + 1] - c[maxi(s - 1, 0)]).normalized().orthogonal())
		halves.append(w * 0.5 * (1.0 - float(s) / n * taper))
	# On the inside of a bend an edge must not swing back past the previous
	# one: the half width stays under 0.8 x the bend radius (segment / turn).
	var seg := c[0].distance_to(c[1])
	for s in range(1, n):
		var turn := absf(nrms[s].angle_to(nrms[s - 1]))
		if turn > 1e-6:
			var lim := 0.8 * seg / turn
			halves[s] = minf(halves[s], lim)
			halves[s - 1] = minf(halves[s - 1], lim)
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for s in n:
		# orthogonal() of an upward line points left; the right edge is -nrm.
		right.append(c[s] - nrms[s] * halves[s])
		left.append(c[s] + nrms[s] * halves[s])
	var out := PackedVector2Array(right)
	out.append(c[n])
	for s in range(n - 1, -1, -1):
		out.append(left[s])
	return out

## Adds one blade to `tri` as convex pieces (a quad per segment, a triangle at
## the tip) and its left edge to `rims`. Returns the tip.
func _blade(tri: _Tris, rims: Array, base: Vector2, hh: float, lean: float, w: float) -> Vector2:
	var steps := int(spec.get("blade_steps", 6))
	var pts := blade_points(base, hh, lean, w, steps, float(spec.get("tip_taper", 0.9)))
	if pts.size() < 3:
		return pts[0]
	var n := (pts.size() - 1) / 2
	var o := tri.pts.size()
	tri.pts.append_array(pts)
	# Point j: right edge j (0..n-1), tip n, left edge of segment s at 2n - s.
	for s in n - 1:
		var r0 := o + s
		var r1 := o + s + 1
		var l0 := o + 2 * n - s
		var l1 := o + 2 * n - s - 1
		tri.idx.append_array(PackedInt32Array([r0, r1, l1, r0, l1, l0]))
	tri.idx.append_array(PackedInt32Array([o + n - 1, o + n, o + n + 1]))
	var rim := PackedVector2Array()
	for j in range(2 * n, n - 1, -1):
		rim.append(pts[j])
	rims.append(rim)
	return pts[n]

func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)
