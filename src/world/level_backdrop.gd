## Backgrounds of a graph level (the developer, 28.11: the background must change
## as the hero walks on, and underground rooms need their own look in every
## location). Built by LevelRoom from assets/data/level_backdrop.json (one block
## per visuals.json style: ruins = Топь, forest = Лес, frost = Мороз):
## - the surface Backdrop (visuals.json layers) with a non-repeating landmark
##   layer (LandmarkPainter) laid across the whole level, so walking on passes
##   huts, idols, towers and bridges that never come back;
## - the horizon follows the floor of the surface room the camera is over
##   (smoothly, anchor_tween s) instead of staying at the entry's height;
## - the far layers drift toward progress_tint as the hero nears the level's end;
## - underground rooms get the cave_backdrop shader (far wall with parallax,
##   stones, stalactites, roots, glowing dots, Navi cracks in the deep band),
##   optional seamless art in cave_tex.
## Visual only.
class_name LevelBackdrop
extends Node2D

const CAVE_SHADER: String = "res://assets/shaders/cave_backdrop.gdshader"

var lr: LevelRoom
## The level_backdrop.json block of this location's style.
var spec: Dictionary = {}
var backdrop: Backdrop
var cave: Node2D
var _cave_mat: ShaderMaterial
var _ground: float = 0.0
## Per surface room column span: [{x0, x1, y_top, y_bot, ground}] (world px).
var _surf: Array = []
var _tinted: Array = []

## The level_backdrop.json block for a visuals.json style key ({} when absent).
static func spec_for(style: String) -> Dictionary:
	var t := Tune.table("level_backdrop")
	return t.get(style, t.get("ruins", {}))

## Builds everything for LevelRoom `l` with the visuals.json style `vis`.
func build(l: LevelRoom, vis: Dictionary, s: Dictionary) -> void:
	lr = l
	spec = s
	_surf = surface_grounds(lr.level, lr.layout.get("surfaces", []), lr.mw, lr.mh, lr.cell)
	var entry: Dictionary = lr.level.rooms[int(lr.level.entry)]
	var g0 := (float(entry.y) * lr.mh + lr.mh - 1) * lr.cell
	_ground = ground_at(_surf, (float(entry.x) + 0.5) * lr.mw * lr.cell, g0, g0)
	backdrop = Backdrop.new()
	backdrop.level_width = lr.cols * lr.cell
	backdrop.start_x = (float(entry.x) + 0.5) * lr.mw * lr.cell
	add_child(backdrop)
	backdrop.build(vis, _ground, _ground - 1200.0)
	_add_landmarks(vis)
	for li: Dictionary in backdrop.layer_info:
		if float(li.scale) <= 0.4:
			_tinted.append(li.par)
	_build_cave()
	_band_seams(vis)
	_add_foreground(vis)
	if not backdrop.moons_at.is_empty():
		var ml := MoonLights.new()
		ml.moons = backdrop.moons_at
		ml.spec = Tune.table("visuals").get("moon_halo", {})
		add_child(ml)

## The foreground band of ink reeds and fog at the bottom of the screen (А-5 lite).
func _add_foreground(vis: Dictionary) -> void:
	# Time-of-day twins of the band (fog_day, fog_a_day, ink_day...; TimeOfDay.pick).
	var fs: Dictionary = TimeOfDay.pick(Tune.table("visuals").get("foreground", {}), String(vis.get("time", TimeOfDay.DEFAULT)))
	if fs.is_empty():
		return
	var fg := ForegroundBand.new()
	fg.spec = fs
	fg.dress = String(spec.get("dress", "swamp"))
	fg.fog_fallback = Color(String(vis.get("fog", "#4a5a7a")))
	fg.seed_i = int(lr.level.get("seed", 1)) % 100000 + 5
	add_child(fg)

func _col(key: String, def: String) -> Color:
	return Color(String(spec.get(key, def)))

func _add_landmarks(vis: Dictionary) -> void:
	var kinds: Array = spec.get("landmarks", [])
	if kinds.is_empty():
		return
	var s := float(spec.get("landmark_scale", 0.45))
	var lp := LandmarkPainter.new()
	lp.kinds = kinds
	lp.every = float(spec.get("landmark_every", 1700.0))
	lp.width = Backdrop.strip_width(backdrop.level_width, s)
	lp.ground = _ground
	var fog := Color(String(vis.get("fog", "#3e5878")))
	lp.col = _col("landmark_col", "#16241d").lerp(fog, float(spec.get("landmark_fog", 0.3)))
	lp.glow = _col("glow", "#8fe36b")
	lp.halo = Color(fog.lightened(0.25), float(spec.get("landmark_halo", 0.22)))
	lp.seed_i = int(lr.level.get("seed", 1)) % 100000 + 17
	# In front of every layer slower than the landmarks.
	var z := 0
	for li: Dictionary in backdrop.layer_info:
		if float(li.scale) <= s:
			z = maxi(z, (li.par as Parallax2D).z_index + 1)
	backdrop.add_layer(lp, s, z, _ground)

## Floor of each surface room (band 0, or flagged "sky" by the level generator:
## an open-topped room, level-review-2026-11-30 §5.1): the lowest standing
## surface inside it, else its top module's bottom row. Pure (tested).
static func surface_grounds(level: Dictionary, surfaces: Array, mw: int, mh: int, cell: float) -> Array:
	var out: Array = []
	for r: Dictionary in level.get("rooms", []):
		if int(r.get("band", 0)) != 0 and not bool(r.get("sky", false)):
			continue
		var rect := Rect2(float(r.x) * mw * cell, float(r.y) * mh * cell, float(r.w) * mw * cell, float(r.h) * mh * cell)
		var g := -INF
		for sf: Vector3 in surfaces:
			var mid := (sf.x + sf.y) * 0.5
			if mid >= rect.position.x and mid < rect.end.x and sf.z > rect.position.y and sf.z <= rect.end.y:
				g = maxf(g, sf.z)
		if g == -INF:
			g = (float(r.y) * mh + mh - 1) * cell
		out.append({ "x0": rect.position.x, "x1": rect.end.x, "y0": rect.position.y, "y1": rect.end.y, "ground": g })
	return out

## Horizon height for a camera at x `x`, height `y`: the floor of the surface
## room over that column nearest to `y`; `keep` when no surface room is there.
## Pure (tested).
static func ground_at(surf: Array, x: float, y: float, keep: float) -> float:
	var best := keep
	var best_d := INF
	for s: Dictionary in surf:
		if x < float(s.x0) or x >= float(s.x1):
			continue
		var d := 0.0 if (y >= float(s.y0) and y < float(s.y1)) else minf(absf(y - float(s.y0)), absf(y - float(s.y1)))
		if d < best_d:
			best_d = d
			best = float(s.ground)
	return best

## Room grid texture for the cave shader: one texel per module, r = depth band,
## g = room top y (px), b = room id, a = room height in modules inside a room
## (0 outside), so the painted cave spans a tall room floor to vault (LR-35).
## Rooms of a vertical shaft (underground rooms stacked straight on top of
## each other, the same x and width) are painted as one: g and a give the
## shaft's top and full height, so the cave art runs on down the climb
## instead of starting over at every room (location bugs 2026-12-08, bug 8).
static func room_image(level: Dictionary, gw: int, gh: int, mh: int, cell: float) -> Image:
	var img := Image.create(maxi(gw, 1), maxi(gh, 1), false, Image.FORMAT_RGBAF)
	img.fill(Color(0, 0, 0, 0))
	var spans := shaft_spans(level.get("rooms", []))
	for r: Dictionary in level.get("rooms", []):
		var sp: Vector2i = spans.get(int(r.get("i", 0)), Vector2i(int(r.y), int(r.h)))
		for y in range(int(r.y), int(r.y) + int(r.h)):
			for x in range(int(r.x), int(r.x) + int(r.w)):
				if x >= 0 and y >= 0 and x < gw and y < gh:
					img.set_pixel(x, y, Color(float(int(r.get("band", 0))), float(sp.x) * mh * cell, float(int(r.get("i", 0))) * 0.37, maxf(float(sp.y), 1.0)))
	return img

## Room id -> Vector2i(top module row, height in modules) of the shaft it
## belongs to: underground rooms (band > 0) joined while one sits straight on
## another with the same x and width. A room alone keeps its own. Pure (tested).
static func shaft_spans(rooms: Array) -> Dictionary:
	var out := {}
	for r: Dictionary in rooms:
		if int(r.get("band", 0)) <= 0:
			continue
		var top := int(r.y)
		var bottom := int(r.y) + int(r.h)
		var t2 := top
		var found := true
		while found:
			found = false
			for q: Dictionary in rooms:
				if int(q.get("band", 0)) > 0 and int(q.x) == int(r.x) and int(q.w) == int(r.w) and int(q.y) + int(q.h) == t2:
					t2 = int(q.y)
					found = true
					break
		top = t2
		var b2 := bottom
		found = true
		while found:
			found = false
			for q: Dictionary in rooms:
				if int(q.get("band", 0)) > 0 and int(q.x) == int(r.x) and int(q.w) == int(r.w) and int(q.y) == b2:
					b2 = int(q.y) + int(q.h)
					found = true
					break
		out[int(r.get("i", 0))] = Vector2i(top, b2 - top)
	return out

func _build_cave() -> void:
	var gw := ceili(float(lr.cols) / lr.mw)
	var gh := ceili(float(lr.rows) / lr.mh)
	var img := room_image(lr.level, gw, gh, lr.mh, lr.cell)
	cave = CaveRect.new()
	cave.size = Vector2(lr.cols * lr.cell, lr.rows * lr.cell)
	cave.z_index = -80
	_cave_mat = ShaderMaterial.new()
	_cave_mat.shader = load(CAVE_SHADER) as Shader
	_cave_mat.set_shader_parameter("rooms", ImageTexture.create_from_image(img))
	_cave_mat.set_shader_parameter("grid_size", Vector2(gw, gh))
	_cave_mat.set_shader_parameter("module_px", Vector2(lr.mw * lr.cell, lr.mh * lr.cell))
	for k: String in ["cave_back", "cave_rock", "cave_far", "glow", "crack", "roots"]:
		if spec.has(k):
			_cave_mat.set_shader_parameter(k, _col(k, "#000000"))
	_cave_mat.set_shader_parameter("glow_density", float(spec.get("glow_density", 0.1)))
	var tex_path := String(spec.get("cave_tex", ""))
	if tex_path != "" and ResourceLoader.exists(tex_path):
		_cave_mat.set_shader_parameter("use_tex", true)
		_cave_mat.set_shader_parameter("cave_tex", load(tex_path) as Texture2D)
		_cave_mat.set_shader_parameter("tex_scale", float(spec.get("cave_tex_scale", 1.0)))
		_cave_mat.set_shader_parameter("tex_fit_room", bool(spec.get("cave_fit_room", false)))
		_cave_mat.set_shader_parameter("fit_rows", float(spec.get("cave_fit_rows", 1.0)))
		# А-5 lite: seeded mirroring of each repeat of the cave art (visuals.json backdrop_vary).
		_cave_mat.set_shader_parameter("vary_mirror", bool((Tune.table("visuals").get("backdrop_vary", {}) as Dictionary).get("mirror", false)))
		_cave_mat.set_shader_parameter("vary_seed", float(int(lr.level.get("seed", 1)) % 1000) * 0.913)
		var mid_path := String(spec.get("cave_mid_tex", ""))
		if mid_path != "" and ResourceLoader.exists(mid_path):
			_cave_mat.set_shader_parameter("use_mid", true)
			_cave_mat.set_shader_parameter("cave_mid_tex", load(mid_path) as Texture2D)
	cave.material = _cave_mat
	add_child(cave)

## LR-36 / LR-37 (level-review-2026-11-30): the cave fades into a neighbouring
## open-sky room over `seam_feather` px instead of meeting it in a hard line,
## and an underground room right under an open-sky room gets a moonlight
## shaft in the moon's glow colour plus a light spot through the darkness
## (visuals.json "skylight"). Visual only.
func _band_seams(vis: Dictionary) -> void:
	var sk: Dictionary = Tune.table("visuals").get("skylight", {})
	_cave_mat.set_shader_parameter("edge_feather", float(sk.get("seam_feather", 0.0)))
	var glow := Color(String(sk.get("col", "#d8e0ff")))
	for l: Dictionary in vis.get("layers", []):
		if String(l.get("kind", "")) == "moon" and l.has("glow"):
			glow = Color(String(l.glow))
	_cave_mat.set_shader_parameter("shaft_col", glow)
	_cave_mat.set_shader_parameter("shaft_a", float(sk.get("shaft_a", 0.0)))
	_cave_mat.set_shader_parameter("shaft_w", float(sk.get("shaft_w", 0.32)))
	_cave_mat.set_shader_parameter("shaft_lean", float(sk.get("shaft_lean", 0.22)))
	var pts := skylights(lr.level, lr.mw, lr.mh, lr.cell)
	if pts.is_empty() or float(sk.get("light_a", 0.0)) <= 0.0:
		return
	var sl := SkyLights.new()
	sl.points = pts
	sl.r = float(sk.get("light_r", 220.0))
	sl.a = float(sk.get("light_a", 0.0))
	sl.drop = float(sk.get("light_drop", 160.0))
	sl.lean = float(sk.get("shaft_lean", 0.22))
	add_child(sl)

## Skylights of a level: for every module column of an underground room whose
## top touches an open-sky room right above (band 0), the point at that
## column's centre on the room top (world px). Pure (tested).
static func skylights(level: Dictionary, mw: int, mh: int, cell: float) -> Array:
	var sky := {}
	for r: Dictionary in level.get("rooms", []):
		if int(r.get("band", 0)) == 0:
			for y in range(int(r.y), int(r.y) + int(r.h)):
				for x in range(int(r.x), int(r.x) + int(r.w)):
					sky[Vector2i(x, y)] = true
	var out: Array = []
	for r: Dictionary in level.get("rooms", []):
		if int(r.get("band", 0)) == 0:
			continue
		for x in range(int(r.x), int(r.x) + int(r.w)):
			if sky.has(Vector2i(x, int(r.y) - 1)):
				out.append(Vector2((float(x) + 0.5) * mw * cell, float(r.y) * mh * cell))
	return out

## Moonlight from skylights as light spots of the darkness (group
## "vfx_lights"): a soft spot `drop` px under each skylight, along the shaft.
class SkyLights:
	extends Node
	var points: Array = []
	var r: float = 220.0
	var a: float = 0.0
	var drop: float = 160.0
	var lean: float = 0.22
	func _ready() -> void:
		add_to_group(&"vfx_lights")
	func light_spots() -> Array[Vector4]:
		var out: Array[Vector4] = []
		var cam := get_viewport().get_camera_2d()
		if cam == null:
			return out
		var view := Rect2(cam.get_screen_center_position() - Vector2(1200, 700), Vector2(2400, 1400)).grow(r)
		for p: Vector2 in points:
			var at := p + Vector2(drop * lean, drop)
			if view.has_point(at):
				out.append(Vector4(at.x, at.y, r, a))
		return out

## Share of the level behind the camera at x `x` (0 at the start, 1 at the end).
static func progress(x: float, level_w: float) -> float:
	return clampf((x - 960.0) / maxf(level_w - 1920.0, 1.0), 0.0, 1.0)

func _process(delta: float) -> void:
	var c := get_viewport().get_camera_2d()
	if c == null or lr == null:
		return
	var at := c.get_screen_center_position()
	_cave_mat.set_shader_parameter("cam", at)
	var target := ground_at(_surf, at.x, at.y, _ground)
	var tw := maxf(float(spec.get("anchor_tween", 0.6)), 0.01)
	_ground = lerpf(_ground, target, 1.0 - exp(-delta * 3.0 / tw))
	if absf(_ground - target) < 0.5:
		_ground = target
	backdrop.set_ground(_ground)
	var p := progress(at.x, backdrop.level_width) * float(spec.get("progress_k", 0.45))
	var tint := Color.WHITE.lerp(_col("progress_tint", "#ffffff").lightened(0.45), p)
	for par: Parallax2D in _tinted:
		par.modulate = tint

## A plain rect for the cave shader to draw on (world coordinates = VERTEX).
class CaveRect:
	extends Node2D
	var size: Vector2 = Vector2.ZERO
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)

## The painted moons as light spots of the darkness (group "vfx_lights", like
## VfxLamps): the darkness opens a soft spot of light_k × the moon radius
## around each moon on screen, so the moon and the sky round it glow through
## the surface darkness (LR-30). Visual only.
class MoonLights:
	extends Node
	## Backdrop.moons_at.
	var moons: Array = []
	## visuals.json "moon_halo" (light_k, light_a).
	var spec: Dictionary = {}
	func _ready() -> void:
		add_to_group(&"vfx_lights")
	func light_spots() -> Array[Vector4]:
		var out: Array[Vector4] = []
		var cam := get_viewport().get_camera_2d()
		if cam == null:
			return out
		var view := Rect2(cam.get_screen_center_position() - Vector2(1200, 700), Vector2(2400, 1400))
		for m: Dictionary in moons:
			var n := m.node as Node2D
			if n == null or not n.is_visible_in_tree():
				continue
			var at := n.global_position
			var r := float(m.r) * float(spec.get("light_k", 4.0))
			if view.grow(r).has_point(at):
				out.append(Vector4(at.x, at.y, r, float(spec.get("light_a", 0.85))))
		return out
