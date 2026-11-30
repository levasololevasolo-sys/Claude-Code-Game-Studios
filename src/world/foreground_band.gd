## Foreground band (redesign-plan А-5 lite: «пустой низ кадра закрыт передним
## планом»): ink silhouettes of reeds, cattails, grass tufts, stumps and snags
## along the bottom of the screen with a fog veil behind them, scrolling at
## `par` x the camera so they read as nearer than the room. Laid out by seeded
## index along an endless strip, so nothing repeats. Drawn in screen pixels
## (1920x1080 base view) by following the camera; above the room layer so it is
## not swallowed, below the HUD. Data: visuals.json "foreground". Visual only.
class_name ForegroundBand
extends Node2D

const VIEW: Vector2 = Vector2(1920, 1080)
## Above the room layer (Ward.Z = 50) and the VFX layers (52, 56).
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

## The whole band as one triangle array, one draw call (perf ТЗ 29.11: the
## draw_polygon / draw_colored_polygon / draw_polyline mix broke the 2D batch
## on every part, ~290 of the frame's ~540 draw calls).
var _b := TriBatch.new()

func _draw() -> void:
	if spec.is_empty():
		return
	_b.clear()
	var band := float(spec.get("h", 130.0))
	var ink := Color(String(spec.get("ink", "#0e0a08")), float(spec.get("ink_a", 0.92)))
	var rim := Color(String(spec.get("rim", "#6f7fb8")), float(spec.get("rim_a", 0.35)))
	var fogs: Dictionary = spec.get("fog", {})
	var fog := Color(String(fogs.get(dress, fog_fallback.to_html())))
	var fa := float(spec.get("fog_a", 0.55))
	# Fog veil: transparent at the band top, fog_a at the bottom edge, with a
	# slow wavy top so it is not a ruler line.
	var top := VIEW.y - band
	var n := 24
	var c0 := Color(fog, 0.0)
	var c1 := Color(fog, fa)
	var prev := Vector2.ZERO
	for i in n + 1:
		var x := VIEW.x * float(i) / n
		var u := (x + _cam_x * 0.6) * 0.004
		var p := Vector2(x, top + band * 0.25 + sin(u) * 14.0 + sin(u * 2.3 + 1.0) * 8.0)
		if i > 0:
			var b0 := Vector2(prev.x, VIEW.y)
			var b1 := Vector2(x, VIEW.y)
			_b.tri3(prev, p, b1, c0, c0, c1)
			_b.tri3(prev, b1, b0, c0, c1, c1)
		prev = p
	_b.flush(get_canvas_item())
	# Painted foreground (owner 2026-11-30: no procedural reeds on every
	# location): the location's own painted pieces, tinted toward the band.
	var sp := sprites_for(spec, dress)
	if not sp.is_empty():
		_draw_sprites(sp)
		return
	if not bool(spec.get("procedural", true)):
		return
	# Ink silhouettes along the strip: built once per chunk of CHUNK items into
	# a mesh and only moved with the camera (the per-frame rebuild was ~4-6 ms
	# of GDScript, the frame's biggest script cost; FPS 180 work, QA-07).
	var step := strip_step(spec)
	var off := _cam_x * float(spec.get("par", 1.25))
	var r := visible_range(off, VIEW.x, step)
	_check_cache()
	for ch in range(floori(float(r.x) / CHUNK), floori(float(r.y) / CHUNK) + 1):
		var m := _chunk(ch)
		if m.get_surface_count() > 0:
			draw_mesh(m, null, Transform2D(0.0, Vector2(float(ch * CHUNK) * step - off, 0.0)))
	_trim_cache(floori(float(r.x) / CHUNK))

## The painted pieces of `dress` from spec "sprites" ({dress: [res paths]}),
## only those that exist. Pure but for the file check.
static func sprites_for(sp: Dictionary, d: String) -> Array:
	var out: Array = []
	var all: Variant = sp.get("sprites", {})
	if not all is Dictionary:
		return out
	for f: Variant in (all as Dictionary).get(d, []):
		if ResourceLoader.exists(String(f)):
			out.append(String(f))
	return out

## Screen rect of the painted piece at strip index `i`, or an empty rect for a
## gap: `step` px apart with jitter, sprite_h [min, max] tall, sunk by `sink`
## of its height below the screen edge, `aspect` = its width / height. Pure.
static func sprite_rect(i: int, s: int, step: float, off: float, hr: Array, gap: float, sink: float, aspect: float) -> Rect2:
	if hash01(i, s, 5) < gap:
		return Rect2()
	var h := lerpf(float(hr[0]), float(hr[1]), hash01(i, s, 2))
	var w := h * aspect
	var x := float(i) * step - off + (hash01(i, s, 1) - 0.5) * step * 0.6
	return Rect2(x - w * 0.5, VIEW.y - h * (1.0 - sink), w, h)

var _sprite_tex: Dictionary = {}

func _draw_sprites(files: Array) -> void:
	var step := float(spec.get("sprite_step", 300.0))
	var off := _cam_x * float(spec.get("par", 1.25))
	var hr: Array = spec.get("sprite_h", [150, 260])
	var gap := float(spec.get("sprite_gap", 0.35))
	var sink := float(spec.get("sprite_sink", 0.18))
	var mod := Color(String(spec.get("sprite_mod", "#3a3c4c")))
	var r := visible_range(off, VIEW.x, step)
	for i in range(r.x - 1, r.y + 2):
		var f: String = files[int(hash01(i, seed_i, 3) * files.size()) % files.size()]
		if not _sprite_tex.has(f):
			_sprite_tex[f] = load(f)
		var tx: Texture2D = _sprite_tex[f]
		if tx == null:
			continue
		var rc := sprite_rect(i, seed_i, step, off, hr, gap, sink, float(tx.get_width()) / maxf(1.0, float(tx.get_height())))
		if rc.size.x <= 0.0:
			continue
		# Every other piece mirrored, so a repeat does not read as a copy.
		if hash01(i, seed_i, 6) < 0.5:
			rc = Rect2(rc.position.x + rc.size.x, rc.position.y, -rc.size.x, rc.size.y)
		draw_texture_rect(tx, rc, false, mod)

## Items per cached silhouette mesh.
const CHUNK: int = 16
## Cached chunk meshes kept at most (the rest are dropped, far ones first).
const CACHE_MAX: int = 8
var _meshes: Dictionary = {}
var _cache_key: Array = []

## Strip spacing of the silhouettes from spec "reeds" (items per 1000 px). Pure.
static func strip_step(sp: Dictionary) -> float:
	return 1000.0 / maxf(float(sp.get("reeds", 22.0)), 1.0)

## Cached chunk meshes now (tests read it).
func cached_chunks() -> int:
	return _meshes.size()

func _check_cache() -> void:
	var key := [spec, dress, seed_i]
	if _cache_key.size() != 3 or not is_same(_cache_key[0], spec) or _cache_key[1] != dress or _cache_key[2] != seed_i:
		_meshes.clear()
		_cache_key = key

func _trim_cache(first: int) -> void:
	if _meshes.size() <= CACHE_MAX:
		return
	var ks: Array = _meshes.keys()
	ks.sort_custom(func(a: int, b: int) -> bool: return absi(a - first) > absi(b - first))
	for k: int in ks.slice(0, _meshes.size() - CACHE_MAX):
		_meshes.erase(k)

## The silhouettes of chunk `ch` as a mesh in chunk-local px (x 0 = item ch * CHUNK).
func _chunk(ch: int) -> ArrayMesh:
	if _meshes.has(ch):
		return _meshes[ch]
	_b.clear()
	var ink := Color(String(spec.get("ink", "#0e0a08")), float(spec.get("ink_a", 0.92)))
	var rim := Color(String(spec.get("rim", "#6f7fb8")), float(spec.get("rim_a", 0.35)))
	var step := strip_step(spec)
	var hr: Array = spec.get("reed_h", [40, 120])
	var kinds: Array = (spec.get("kinds", {}) as Dictionary).get(dress, ["tuft", "stump"])
	var x0 := float(ch * CHUNK) * step
	for i in range(ch * CHUNK, (ch + 1) * CHUNK):
		var x := float(i) * step - x0 + (hash01(i, seed_i, 1) - 0.5) * step * 0.9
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
				for k in range(1, poly.size() - 1):  # a fan from the left root
					_b.tri(poly[0], poly[k], poly[k + 1], ink)
				_b.line(base + Vector2(-sw * 0.45, -sh), base + Vector2(-sw * 0.1, -sh - 6.0), rim, 2.0)
				if dress == "frost":
					_b.line(base + Vector2(-sw * 0.45, -sh - 1.0), base + Vector2(sw * 0.45, -sh - 4.0), Color(0.9, 0.95, 1.0, 0.6), 4.0)
			"snag":
				var tip := _blade(base, hh * 0.9, lean, 9.0, ink, rim)
				_blade(base + (tip - base) * 0.55, hh * 0.35, lean + 0.7, 4.0, ink, rim)
	var m := ArrayMesh.new()
	if _b.n > 0:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _b.pts.slice(0, _b.n)
		arr[Mesh.ARRAY_COLOR] = _b.cols.slice(0, _b.n)
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[ch] = m
	return m

## Outline of one tapering curved blade from `base`, `hh` px tall, leaning
## `lean` rad, `w` px wide at the root, in `steps` segments: right edge root to
## tip, the single tip point, left edge tip to root (2·steps+1 points). Edges
## sit on the centre line's normal (review r4 ТЗ-GG-01: the old x-only offset
## folded a leaning blade over itself), with the half width held under the
## bend radius so no edge swings back; half width w/2·(1 − k·taper) at height
## share k. Fewer than 1 px tall: just the base. Pure (tested).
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

## One blade (blade_points) into the batch as convex pieces: a quad per
## segment, a triangle at the tip, and a moonlit rim along its left edge.
## Returns the tip.
func _blade(base: Vector2, hh: float, lean: float, w: float, ink: Color, rim: Color) -> Vector2:
	var pts := blade_points(base, hh, lean, w, int(spec.get("blade_steps", 6)), float(spec.get("tip_taper", 0.9)))
	if pts.size() < 3:
		return pts[0]
	var n := (pts.size() - 1) / 2
	for s in n - 1:
		var r0 := pts[s]
		var r1 := pts[s + 1]
		var l1 := pts[2 * n - s - 1]
		var l0 := pts[2 * n - s]
		_b.quad(l0, r0, r1, l1, ink)
		_b.line(l0, l1, rim, 1.2)
	_b.tri(pts[n - 1], pts[n], pts[n + 1], ink)
	_b.line(pts[n + 1], pts[n], rim, 1.2)
	return pts[n]

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	_b.disc(c, rx, col, 12, ry / maxf(rx, 0.001))
