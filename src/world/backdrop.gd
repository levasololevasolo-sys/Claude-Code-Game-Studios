## Background of a combat room (visual-upgrade-plan §2.1, art-bible §6): one
## Parallax2D per layer of assets/data/visuals.json, back to front. A layer with a
## "tex" image shows that image (the slot for painted or 3D-rendered backgrounds,
## e.g. the Blender Топь layers), scaled by "tex_scale" and repeated every
## texture width x tex_scale px, tinted by "tex_mod"; without one, or when the
## file is missing, a BackdropPainter draws the "kind" procedural
## placeholder once (static draw list, not redrawn per frame). Visual only.
##
## Parallax2D places itself at screen_offset × (1 − scroll_scale), where
## screen_offset = camera centre − half the unzoomed viewport (checked in Godot
## 4.7.2). Each layer's holder is shifted so that, with the camera centred at
## CAM_REF above the floor, layer coordinates equal world coordinates: painters
## and images are authored against ground_y like the rest of the room.
class_name Backdrop
extends Node2D

## Width of one repeating tile of every layer, px (also the image width to author).
const TILE: float = 2048.0
## Half of the 1920x1080 base viewport: Parallax2D's screen_offset origin.
const HALF_VIEW: Vector2 = Vector2(960, 540)
## Camera centre height above ground_y when the hero stands on the floor (World.CAM_OFFSET).
const CAM_REF_DY: float = -120.0
## Vertical parallax is softer than horizontal: sy = lerp(scale, 1, Y_SOFT).
const Y_SOFT: float = 0.55

## Floor height the layers were built for (build's `ground`).
var built_ground: float = 0.0
## Per layer: {par: Parallax2D, holder: Node2D, base_y: float, sy: float, scale: float}.
var layer_info: Array = []
## Grade of the painted layers: the style's resolved "grade" (TimeOfDay.resolve),
## else the global layer_grade with the look.
var grade: Dictionary = {}
## Sun shafts over the far layers (SunRays), null when the style has no "rays".
var rays: SunRays

## Builds the layers of `vis` (one visuals.json style) for a room whose floor is
## at `ground` and whose highest point is `top`.
func build(vis: Dictionary, ground: float, top: float) -> void:
	z_index = -100
	built_ground = ground
	var g: Variant = vis.get("grade", null)
	grade = g if g is Dictionary else VisualLook.grade(Tune.table("visuals").get("layer_grade", {}))
	# The style resolved for its time of day names the sky body (TimeOfDay.resolve).
	sky_body = String(vis.get("sky_body", sky_body))
	var fog := Color(String(vis.get("fog", "#3e5878")))
	var layers: Array = vis.get("layers", [])
	_sky_scale = sky_scale(layers)
	for i in layers.size():
		var spec: Dictionary = layers[i]
		var s := float(spec.get("scale", 0.5))
		var par := Parallax2D.new()
		par.scroll_scale = Vector2(s, lerpf(s, 1.0, Y_SOFT))
		par.repeat_size = Vector2(TILE, 0.0)
		par.repeat_times = 3
		par.z_index = i
		var holder := Node2D.new()
		var cref := Vector2(HALF_VIEW.x, ground + CAM_REF_DY)
		holder.position = -(cref - HALF_VIEW) * (Vector2.ONE - par.scroll_scale)
		par.add_child(holder)
		var tex_path := String(spec.get("tex", ""))
		var variants := _existing(spec.get("tex_list", []))
		if String(spec.get("kind", "")) == "moon":
			if not _moon(par, holder, spec, ground):
				par.free()
				continue
			add_child(par)
			layer_info.append({ "par": par, "holder": holder, "base_y": holder.position.y, "sy": par.scroll_scale.y, "scale": s })
			continue
		if not variants.is_empty():
			_variants(par, holder, spec, variants, ground, i)
		elif tex_path != "" and ResourceLoader.exists(tex_path):
			var spr := Sprite2D.new()
			spr.texture = load(tex_path) as Texture2D
			spr.centered = false
			var k := float(spec.get("tex_scale", 1.0))
			spr.scale = Vector2.ONE * k
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			spr.modulate = Color(String(spec.get("tex_mod", "#ffffff")))
			spr.position = Vector2(0.0, ground + float(spec.get("tex_y", -900.0)))
			par.repeat_size = Vector2(spr.texture.get_width() * k, 0.0)
			holder.add_child(spr)
			_caps(holder, spr, spec)
		else:
			var p := BackdropPainter.new()
			p.spec = spec
			p.fog = fog
			p.ground = ground
			p.top = top
			p.layer_seed = i * 101 + 7
			holder.add_child(p)
		_grade(par, holder, spec)
		add_child(par)
		layer_info.append({ "par": par, "holder": holder, "base_y": holder.position.y, "sy": par.scroll_scale.y, "scale": s })
	var rs: Variant = vis.get("rays", null)
	if rs is Dictionary and not (rs as Dictionary).is_empty():
		rays = SunRays.new()
		rays.spec = rs
		var rz := SunRays.layer_z(layers, float((rs as Dictionary).get("over_scale", 0.4)))
		# Same z as the last far layer and right after it in the tree, so the
		# middle layers (z = rz and up) stand in front of the shafts.
		rays.z_index = maxi(rz - 1, 0)
		add_child(rays)
		move_child(rays, rz)
	_mist(vis, ground, fog, layers.size())

## Mist veil in front of every painted layer and behind the room (owner
## 2026-12-01, approved visual mock-up): the style's fog colour rises from the
## floor, so the backdrop recedes and the play layer reads in front of it.
## visuals.json "mist" {h, a, lift}, a style's own "mist" over it; a = 0 is off.
func _mist(vis: Dictionary, ground: float, fog: Color, z: int) -> void:
	var cfg := mist_cfg(Tune.table("visuals").get("mist", {}), vis.get("mist", {}))
	if float(cfg.get("a", 0.0)) <= 0.0:
		return
	var h := float(cfg.get("h", 420.0))
	var spr := Sprite2D.new()
	spr.texture = mist_texture(fog, float(cfg.a))
	spr.centered = false
	spr.z_index = z
	spr.position = Vector2(-MIST_HALF_W, ground - h + float(cfg.get("lift", 0.0)))
	spr.scale = Vector2(MIST_HALF_W * 2.0 / 4.0, h / 64.0)
	add_child(spr)
	# RW-27 / RX-58 (visual-audit 2026-12-02): under the floor the veil fades
	# out over MIST_TAIL px instead of stopping in a straight line (seen
	# across the screen in a room lower than the one the veil was built for),
	# and the veil follows the floor of the room the camera is in (set_ground).
	var tail := Sprite2D.new()
	tail.texture = mist_texture(fog, float(cfg.a))
	tail.centered = false
	tail.flip_v = true
	tail.z_index = z
	tail.position = Vector2(-MIST_HALF_W, ground + float(cfg.get("lift", 0.0)))
	tail.scale = Vector2(MIST_HALF_W * 2.0 / 4.0, MIST_TAIL / 64.0)
	add_child(tail)
	_mist_nodes = [spr, tail]
	_mist_y = [spr.position.y, tail.position.y]

## Px under the floor over which the mist veil fades out.
const MIST_TAIL: float = 260.0
var _mist_nodes: Array = []
var _mist_y: Array = []

## Half width of the mist quad, world px (wider than any level).
const MIST_HALF_W: float = 60000.0

## The global mist config with a style's own keys over it. Pure.
static func mist_cfg(base: Variant, own: Variant) -> Dictionary:
	var out: Dictionary = (base as Dictionary).duplicate() if base is Dictionary else {}
	if own is Dictionary:
		out.merge(own as Dictionary, true)
	return out

## 4x64 vertical gradient: `fog` clear at the top, alpha `a` at the bottom.
static func mist_texture(fog: Color, a: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(fog, 0.0))
	g.set_color(1, Color(fog, a))
	g.add_point(0.5, Color(fog, a * 0.5))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 4
	t.height = 64
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	return t

## Grades a painted layer with `grade` (the style's resolved grade: layer_grade,
## the look and the time of day; А-2 quiet background) under the layer's own
## "grade" keys; procedural painters keep their own material. tint multiplies
## the layer (a night layer warmed for day).
func _grade(par: Parallax2D, holder: Node2D, spec: Dictionary = {}) -> void:
	var g: Dictionary = layer_grade(spec, grade)
	if g.is_empty() or not ResourceLoader.exists(GRADE_SHADER):
		return
	var m := ShaderMaterial.new()
	m.shader = load(GRADE_SHADER) as Shader
	for k: String in ["sat", "contrast", "pivot", "bright", "hue_from", "hue_w", "hue_shift"]:
		if g.has(k):
			m.set_shader_parameter(k, float(g[k]))
	_tint(m, g)
	_haze(m, g, par.scroll_scale.x)
	par.material = m
	holder.use_parent_material = true
	for c in holder.get_children():
		if c is Sprite2D and (c as Sprite2D).material == null:
			(c as Sprite2D).use_parent_material = true

## The grade of one layer: visuals.json "layer_grade", the active look's
## "grade" over it, then the layer's own "grade" (and, under a look, its
## "grade_<look>") over that, so each depth can take its own haze and brightness.
static func layer_grade(spec: Dictionary, base: Dictionary = {}) -> Dictionary:
	var g := base if not base.is_empty() else VisualLook.grade(Tune.table("visuals").get("layer_grade", {}))
	g = VisualLook.merged(g, spec.get("grade", {}))
	var look := VisualLook.current_name()
	if look != "":
		g = VisualLook.merged(g, spec.get("grade_" + look, {}))
	return g

## Sets the grade's haze on `m`: grade.haze × (1 − scroll) so far layers (small
## scroll scale) take more of grade.haze_col (look presets; 0 = none).
static func _haze(m: ShaderMaterial, g: Dictionary, scroll: float) -> void:
	if not g.has("haze") and not g.has("haze_layer"):
		return
	# haze_layer (a layer's own grade): this layer's haze as is, not by depth.
	var h := float(g.haze_layer) if g.has("haze_layer") else haze_for(float(g.haze), scroll)
	m.set_shader_parameter("haze", h)
	m.set_shader_parameter("haze_col", Color(String(g.get("haze_col", "#8c8cd0"))))

## Sets the grade's "tint" on `m`, if any: a colour string (time of day) or
## [r, g, b] channel multipliers (a layer's own grade).
static func _tint(m: ShaderMaterial, g: Dictionary) -> void:
	var t: Variant = g.get("tint")
	if t is Array and (t as Array).size() == 3:
		m.set_shader_parameter("tint", Color(float(t[0]), float(t[1]), float(t[2])))
	elif t is String:
		m.set_shader_parameter("tint", Color(String(t)))

## Haze of a layer scrolling at `scroll` (1 = moves with the world). Pure.
static func haze_for(haze: float, scroll: float) -> float:
	return clampf(haze * (1.0 - clampf(scroll, 0.0, 1.0)), 0.0, 1.0)

const GRADE_SHADER: String = "res://assets/shaders/layer_grade.gdshader"

## Moves every layer as if it had been built for a floor at `g`: the layer's
## content follows the floor by g - built_ground scaled by its vertical scroll,
## so the horizon stays at the floor of the room the camera is in.
func set_ground(g: float) -> void:
	for li: Dictionary in layer_info:
		(li.holder as Node2D).position.y = float(li.base_y) + (g - built_ground) * float(li.sy)
	for i in _mist_nodes.size():
		(_mist_nodes[i] as Node2D).position.y = float(_mist_y[i]) + (g - built_ground)

## Adds `node` as an extra layer at scroll `s` drawn at depth `z` (layers at or
## above z move one step forward). Returns its holder's Parallax2D.
func add_layer(node: Node2D, s: float, z: int, ground: float, repeat: float = 0.0) -> Parallax2D:
	for li: Dictionary in layer_info:
		var p: Parallax2D = li.par
		if p.z_index >= z:
			p.z_index += 1
	var par := Parallax2D.new()
	par.scroll_scale = Vector2(s, lerpf(s, 1.0, Y_SOFT))
	par.repeat_size = Vector2(repeat, 0.0)
	par.z_index = z
	var holder := Node2D.new()
	var cref := Vector2(HALF_VIEW.x, ground + CAM_REF_DY)
	holder.position = -(cref - HALF_VIEW) * (Vector2.ONE - par.scroll_scale)
	holder.add_child(node)
	par.add_child(holder)
	add_child(par)
	layer_info.append({ "par": par, "holder": holder, "base_y": holder.position.y, "sy": par.scroll_scale.y, "scale": s })
	return par

## Stretches an image's top rows upward (tex_up px) and its bottom rows downward
## (tex_down px, default 900), so a tall room, a high or a low camera never sees
## the image's edge: sky stays sky above, the ground body goes on below.
func _caps(holder: Node2D, spr: Sprite2D, spec: Dictionary) -> void:
	var tex := spr.texture
	var k := spr.scale.x
	for side in 2:
		var ext := float(spec.get("tex_up", 0.0)) if side == 0 else float(spec.get("tex_down", 900.0))
		if ext <= 0.0:
			continue
		var cap := Sprite2D.new()
		cap.centered = false
		if side == 1:
			# texture audit 2026-12-08: the bottom row stretched 900 px down read as
			# bright vertical streaks under raised floors (Калинов мост, Бор). The
			# body below the image is now that row's mean colour going darker.
			cap.texture = _below_fill(tex)
			cap.scale = Vector2(k * tex.get_width() / 4.0, ext / 64.0)
		else:
			cap.texture = tex
			cap.region_enabled = true
			cap.region_rect = Rect2(0.0, 0.0, tex.get_width(), 2.0)
			cap.scale = Vector2(k, ext / 2.0)
		cap.texture_filter = spr.texture_filter
		cap.modulate = spr.modulate
		cap.material = spr.material
		cap.position = spr.position - Vector2(0.0, ext) if side == 0 else spr.position + Vector2(0.0, tex.get_height() * k)
		holder.add_child(cap)

static var _fills: Dictionary = {}

## 4x64 vertical gradient below `tex`: the mean colour (and alpha) of its
## bottom 4 rows at the top, 35 % darker at the bottom. Cached per texture.
static func _below_fill(tex: Texture2D) -> Texture2D:
	if _fills.has(tex):
		return _fills[tex]
	var img := tex.get_image()
	var col := Color(0, 0, 0, 0)
	if img != null:
		if img.is_compressed():
			img.decompress()
		var n := 0
		var acc := Color(0, 0, 0, 0)
		for y in range(maxi(img.get_height() - 4, 0), img.get_height()):
			for x in range(0, img.get_width(), 4):
				var c := img.get_pixel(x, y)
				acc += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
				n += 1
		if n > 0 and acc.a > 0.0:
			col = Color(acc.r / acc.a, acc.g / acc.a, acc.b / acc.a, acc.a / n)
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.darkened(0.35), col.a))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 64
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	_fills[tex] = gt
	return gt

## Paths of `list` that exist as resources.
static func _existing(list: Variant) -> Array:
	var out: Array = []
	if list is Array:
		for p: Variant in list:
			if ResourceLoader.exists(String(p)):
				out.append(String(p))
	return out

## Order of `n` variants along a strip of `count` tiles: seeded, never the same
## image twice in a row (when n > 1). Pure (tested).
static func variant_order(n: int, count: int, seed_i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var prev := -1
	for k in count:
		var v := int(Room._h(k + seed_i * 31, 41) * n) % maxi(n, 1)
		if n > 1 and v == prev:
			v = (v + 1) % n
		out.append(v)
		prev = v
	return out

## Looks of `count` tiles from `n` variants (А-5 lite): Vector2i(variant,
## mirrored 0/1). Seeded; never the same variant twice in a row (n > 1) and
## never the same look as either of the two tiles before. `mirror` false =
## variant_order() unmirrored. Pure (tested).
static func tile_looks(n: int, count: int, seed_i: int, mirror: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var order := variant_order(n, count, seed_i)
	for k in count:
		var v := order[k]
		var f := 0
		if mirror:
			f = int(Room._h(k + seed_i * 17, 59) * 2.0) % 2
			var look := Vector2i(v, f)
			if k >= 2 and out[k - 2] == look:
				f = 1 - f
			if k >= 1 and out[k - 1] == Vector2i(v, f):
				f = 1 - f
		out.append(Vector2i(v, f))
	return out

## Seeded vertical jitter of tile `k`, in [-j, j] px. Pure (tested).
static func tile_jitter(k: int, seed_i: int, j: float) -> float:
	return (Room._h(k + seed_i * 7, 73) * 2.0 - 1.0) * j

const TILE_SHADER: String = "res://assets/shaders/backdrop_tile.gdshader"

## Material of one tile look: the А-2 grade plus mirroring with the feathered
## seam kept on the left (backdrop_tile.gdshader). Null when the shader is missing.
func _tile_mat(flip: bool, feather: float, scroll: float = 0.5, spec: Dictionary = {}, fade_right: float = 0.0) -> ShaderMaterial:
	if not ResourceLoader.exists(TILE_SHADER):
		return null
	var m := ShaderMaterial.new()
	m.shader = load(TILE_SHADER) as Shader
	var g: Dictionary = layer_grade(spec, grade)
	for key: String in ["sat", "contrast", "pivot", "bright", "hue_from", "hue_w", "hue_shift"]:
		if g.has(key):
			m.set_shader_parameter(key, float(g[key]))
	_tint(m, g)
	_haze(m, g, scroll)
	m.set_shader_parameter("flip", flip)
	m.set_shader_parameter("feather", feather)
	m.set_shader_parameter("fade_right", fade_right)
	return m

## A layer made of several painted images (AI art "tex_list"): laid edge to edge
## in a seeded order without repeating one twice in a row, across the strip the
## camera can see over a level of LEVEL_STRIP px, so walking on shows new scenery.
func _variants(par: Parallax2D, holder: Node2D, spec: Dictionary, paths: Array, ground: float, layer_i: int) -> void:
	var k := float(spec.get("tex_scale", 1.0))
	var texs: Array = []
	for p: String in paths:
		texs.append(load(p) as Texture2D)
	# tex_overlap: image px each variant lies over the previous one (the art's
	# left edge is feathered, tools/asset-pipeline/navart/layout.py).
	var ov := float(spec.get("tex_overlap", 0.0)) * k
	var tw := float((texs[0] as Texture2D).get_width()) * k - ov
	var span := strip_width(level_width, par.scroll_scale.x)
	# A spare tile at each end of the strip: the camera must never see where
	# the first or the last tile ends (a straight edge down the frame).
	var count := int(ceil((span + ov) / tw)) + 3
	par.repeat_size = Vector2(0.0, 0.0)
	var vary: Dictionary = Tune.table("visuals").get("backdrop_vary", {})
	var mirror := bool(vary.get("mirror", false))
	# RX-09 / RX-21 (visual-audit 2026-12-02): a layer may pin its own jitter
	# (0 for a single mirrored image: twin edges must meet at the same height,
	# and a sky gradient shifted up or down shows a step at the seam).
	var jit := float(spec.get("jitter_y", vary.get("jitter_y", 0.0)))
	if String(spec.get("kind", "")) == "sky":
		jit = 0.0
	var looks := tile_looks(texs.size(), count, layer_i + 3, mirror)
	var feather := float(spec.get("tex_overlap", 0.0)) / maxf(float((texs[0] as Texture2D).get_width()), 1.0)
	var mats: Array = [null, null]
	# Bug 19 (location bugs 2026-12-08): a layer with see-through parts fades
	# its tiles' right edges too, so a trunk cut by the art's border never ends
	# in a hard line where the next tile is clear. Opaque sky layers keep theirs.
	var fade_r := right_fade(spec, feather)
	if mirror or fade_r > 0.0:
		mats = [_tile_mat(false, feather, par.scroll_scale.x, spec, fade_r), _tile_mat(true, feather, par.scroll_scale.x, spec, fade_r)]
	var x := -ov - tw
	for j in count:
		var tex: Texture2D = texs[looks[j].x]
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = false
		spr.scale = Vector2.ONE * k
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		spr.modulate = Color(String(spec.get("tex_mod", "#ffffff")))
		spr.material = mats[looks[j].y]
		spr.position = Vector2(x, ground + float(spec.get("tex_y", -900.0)) + tile_jitter(j, layer_i, jit))
		holder.add_child(spr)
		_caps(holder, spr, spec)
		x += float(tex.get_width()) * k - ov

## Share of a tile's width its right edge fades over (backdrop_tile.gdshader
## fade_right): the layer's "fade_right" when set, else its left feather for a
## layer with see-through parts, 0 for the opaque "sky" layer. Pure (tested).
static func right_fade(spec: Dictionary, feather: float) -> float:
	if spec.has("fade_right"):
		return clampf(float(spec.fade_right), 0.0, 0.5)
	return 0.0 if String(spec.get("kind", "")) == "sky" else clampf(feather, 0.0, 0.5)

## Width of a level the layers must cover (set before build; 0 = one room).
var level_width: float = 0.0

## Layer px a camera sweeping a level `w` px wide sees on a layer of scroll `s`
## (layer point = world − cam·(1 − s)). Pure (tested).
static func strip_width(w: float, s: float) -> float:
	return maxf(w - HALF_VIEW.x * 2.0, 0.0) * s + HALF_VIEW.x * 2.0 + 400.0


## Camera centre x when the level starts (LevelBackdrop sets it before build);
## the moon layer is placed on screen for this camera.
var start_x: float = HALF_VIEW.x
## Moons laid by _moon: [{node: Sprite2D at the moon centre, r: radius px}],
## for the darkness to open a moonlit spot (LevelBackdrop.MoonLights).
var moons_at: Array = []
## What the "moon" layer shows (time of day, thread «Убрать тьму»): "moon",
## "sun" (visuals.json "sun" block over the layer's own optional "sun" keys)
## or "none". build() takes the resolved style's "sky_body" (TimeOfDay.resolve);
## without one it keeps this value.
var sky_body: String = "moon"

const VIEW_W: float = 1280.0

## Layer x that puts a point at screen share `sx` (0 left, 1 right; base view
## VIEW_W world px wide) when the camera centre is at `cam_x`, on a Parallax2D
## of scroll `s` (draw x = layer x + (cam − HALF_VIEW.x)·(1 − s)). Pure (tested).
static func moon_layer_x(sx: float, cam_x: float, s: float) -> float:
	return HALF_VIEW.x + s * (cam_x - HALF_VIEW.x) + (sx - 0.5) * VIEW_W

## The location's one moon (LR-30, visuals.json layer kind "moon"): moon.webp
## on its own nearly still layer, `size` px across, at screen share `x` when the
## level starts and `y` px above the floor, with additive halo rings
## (visuals.json "moon_halo"). False when the image is missing.
## The sky body spec of a moon layer for `body`: the layer itself for the
## moon, the visuals.json "sun" block with the layer's "sun" keys over it for
## the sun (the moon's x and scale stay), {} for "none". Pure.
static func sky_body_spec(spec: Dictionary, body: String, sun_defaults: Dictionary) -> Dictionary:
	match body:
		"none":
			return {}
		"sun":
			var out := sun_defaults.duplicate()
			out.erase("_note")
			for k: String in ["x", "y", "scale", "kind"]:
				if spec.has(k) and not out.has(k):
					out[k] = spec[k]
			var own: Variant = spec.get("sun", {})
			if own is Dictionary:
				out.merge(own as Dictionary, true)
			return out
	return spec

## Horizontal scroll of the "sky" layer the moon hangs in (set by build).
var _sky_scale: float = 0.12

## Scroll of the first "sky" layer of `layers`, else the slowest painted one
## (0.12 without any). Pure (tested).
static func sky_scale(layers: Array) -> float:
	var slow := INF
	for l: Variant in layers:
		if not (l is Dictionary):
			continue
		var d: Dictionary = l
		if String(d.get("kind", "")) == "sky":
			return float(d.get("scale", 0.12))
		if String(d.get("kind", "")) != "moon":
			slow = minf(slow, float(d.get("scale", 0.5)))
	return 0.12 if slow == INF else slow

func _moon(par: Parallax2D, holder: Node2D, spec: Dictionary, ground: float) -> bool:
	spec = sky_body_spec(spec, sky_body, Tune.table("visuals").get("sun", {}))
	var path := String(spec.get("tex", ""))
	if path == "" or not ResourceLoader.exists(path):
		return false
	par.repeat_size = Vector2.ZERO
	# Bug 2 (location bugs 2026-12-08): the moon / sun moves up and down with
	# the sky painting behind it. Held still on screen (the old scroll y = x)
	# it slid against the clouds at every jump, as if it jumped with the hero.
	par.scroll_scale.y = lerpf(_sky_scale, 1.0, Y_SOFT)
	var cref := Vector2(HALF_VIEW.x, ground + CAM_REF_DY)
	holder.position = -(cref - HALF_VIEW) * (Vector2.ONE - par.scroll_scale)
	var tex := load(path) as Texture2D
	var size := float(spec.get("size", 150.0))
	var at := Vector2(moon_layer_x(float(spec.get("x", 0.72)), start_x, par.scroll_scale.x), ground + float(spec.get("y", -480.0)))
	var hs: Dictionary = Tune.table("visuals").get("moon_halo", {})
	var col := Color(String(spec.get("glow", "#f2e6cf")))
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var r := size * 0.5
	for ring: Array in hs.get("rings", []):
		var h := Sprite2D.new()
		h.texture = halo_texture()
		h.material = mat
		h.position = at
		h.scale = Vector2.ONE * (r * float(ring[0]) * 2.0 / 256.0)
		h.modulate = Color(col, float(ring[1]) * float(spec.get("halo_k", 1.0)))
		holder.add_child(h)
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.position = at
	spr.scale = Vector2.ONE * (size / float(maxi(tex.get_width(), 1)) * 1.15)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# "bright" lifts the disc past its painted white (a pale moon over a light sky).
	var mb := float(spec.get("bright", 1.0))
	var mm := Color(String(spec.get("tex_mod", "#ffffff")))
	spr.modulate = Color(mm.r * mb, mm.g * mb, mm.b * mb, mm.a)
	holder.add_child(spr)
	moons_at.append({ "node": spr, "r": r })
	return true

static var _halo_tex: GradientTexture2D

## A soft radial glow, white in the centre, clear at the edge.
static func halo_texture() -> GradientTexture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(1.0, 0.5)
		_halo_tex.width = 256
		_halo_tex.height = 256
	return _halo_tex
