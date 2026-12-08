## Flickering lights of a location (vfx-spec §4.4): a rotten-wood glow stump in
## the swamp, votive candles on a post in the forest, a pitch torch in the
## frost. Wooden Rus only (art-bible §6). The flame and a soft additive halo
## flicker by two sines. Visual only.
## Painted (assets/art/props lamp_<kind>.webp, 2x art, foot at its bottom
## edge, plus lamp_<kind>_flame.webp: LAMP_FLAME_N flicker frames in a row
## with their bottom on the cup / the torch head, or for the rotlight
## lamp_rotlight_glow.webp, its glowing caps alone, pulsed by the flicker);
## the drawn post and triangle flames stay while a kind's art is missing.
class_name VfxLamps
extends Node2D

const SPAWN_CLEAR: float = 320.0
## Folder and names of the painted lamps.
const LAMP_ART: String = "res://assets/art/props/lamp_%s%s.webp"
## Frames of a flame sheet.
const LAMP_FLAME_N: int = 3
## Flame frames per second.
const LAMP_FPS: float = 8.0
## How far the top of the painted flame frame sits above the top of the
## painted lamp, art px (2x): the frame's lower part overlaps the wicks / the
## torch head (art notes 2026-12-02).
const LAMP_FLAME_UP: Dictionary = { "candle": 24.0, "torch": 46.0 }

## The "lamps" block of a vfx.json world style.
var spec: Dictionary = {}
var view: Rect2 = Rect2(-1e6, -1e6, 2e6, 2e6)
## Glow LOD distance from the view centre, px (vfx.json lod.lamp_far).
var lamp_far: float = 1800.0
## Lamp feet positions.
var at: Array[Vector2] = []
## Feet of the level's chests: a lamp keeps KEEP_OFF px off them (owner bug
## 2026-12-08: a glow stump stood right over a cave chest).
var keep_off: Array[Vector2] = []
const KEEP_OFF: float = 110.0
var _t: float = 0.0
var _glow: Node2D
## The painted lamp of this kind and its flame / glow sheet (null = drawn).
var body_tex: Texture2D
var fx_tex: Texture2D
var _bb := TriBatch.new(true)
var _fb := TriBatch.new(true)

## The painted lamp texture of `kind` with `suffix` ("", "_flame", "_glow"), or null.
static func lamp_tex(kind: String, suffix: String = "") -> Texture2D:
	var p := LAMP_ART % [kind, suffix]
	return load(p) as Texture2D if ResourceLoader.exists(p) else null

func _ready() -> void:
	z_index = -1
	var kind := String(spec.get("kind", "candle"))
	body_tex = lamp_tex(kind)
	fx_tex = lamp_tex(kind, "_glow" if kind == "rotlight" else "_flame") if body_tex else null
	_glow = Node2D.new()
	_glow.z_index = 56
	_glow.z_as_relative = false
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = m
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

## Places lamps on the ground every `every` px (hash jitter), not on solids,
## not at the hero spawn and not at the room's far edge.
func build(layout: Dictionary, ground: float) -> void:
	if layout.has("surfaces"):
		# growing things (the rotlight stump) and lamps stand on ground only
		_build_on_surfaces(layout.get("ground", layout.surfaces))
		return
	var w := float(layout.get("w", 2000.0))
	var every := float(spec.get("every", 1000.0))
	var cx := SPAWN_CLEAR + every * 0.4
	var k := 0
	while cx < w - 200.0:
		k += 1
		var px := cx + (Room._h(k, 31) - 0.5) * every * 0.4
		var free := true
		for r: Rect2 in layout.get("solids", []):
			if r.end.y >= ground - 1.0 and px > r.position.x - 30.0 and px < r.end.x + 30.0:
				free = false
		if free:
			at.append(Vector2(px, ground))
		cx += every

## A whole level (LevelRoom): lamps only on open floor tops at least 160 px
## wide, about one per `every` px of floor, never near the hero spawn.
func _build_on_surfaces(surfaces: Array) -> void:
	var every := float(spec.get("every", 1000.0))
	var walked := every * 0.6
	var k := 0
	for sf: Vector3 in surfaces:
		var span := sf.y - sf.x
		if span < 160.0:
			continue
		walked += span
		if walked >= every:
			walked = 0.0
			k += 1
			var px := clear_x(lerpf(sf.x + 60.0, sf.y - 60.0, Room._h(k, 31)), sf, keep_off)
			if px > SPAWN_CLEAR:
				at.append(Vector2(px, sf.z))

## Lamp x `px` on floor top `sf` (x0, x1, y) moved KEEP_OFF px clear of every
## chest foot in `chests` on that floor, to whichever side still fits the
## floor; -1 when neither does. Pure (tested).
static func clear_x(px: float, sf: Vector3, chests: Array[Vector2]) -> float:
	if _free_x(px, sf, chests):
		return px
	# the nearest spot of the floor clear of every chest, KEEP_OFF steps out
	for k in range(1, 6):
		for side: float in [-1.0, 1.0]:
			var nx := px + side * KEEP_OFF * 0.5 * k
			if nx >= sf.x + 40.0 and nx <= sf.y - 40.0 and _free_x(nx, sf, chests):
				return nx
	return -1.0

static func _free_x(px: float, sf: Vector3, chests: Array[Vector2]) -> bool:
	for c: Vector2 in chests:
		if absf(c.y - sf.z) <= 20.0 and absf(c.x - px) < KEEP_OFF:
			return false
	return true

## Flicker factor of lamp i at time t, around 1.
func flick(i: int) -> float:
	var f := float(spec.get("flicker", 0.25))
	return 1.0 + f * (0.6 * sin(_t * 13.0 + i * 1.7) + 0.4 * sin(_t * 7.3 + i * 3.1)) * 0.5

func _flame(i: int) -> Vector2:
	if body_tex:
		var kind := String(spec.get("kind", "candle"))
		var top := body_tex.get_height() * PieceArt.PX
		if kind == "rotlight":
			return at[i] - Vector2(0, top * 0.6)
		return at[i] - Vector2(0, top + float(LAMP_FLAME_UP.get(kind, 0.0)) * PieceArt.PX * 0.4)
	return at[i] - Vector2(0, float(spec.get("post_h", 60.0)) + 8.0)

func _process(dt: float) -> void:
	var fx := get_parent() as Vfx
	if fx and fx.fixed_dt > 0.0:
		dt = fx.fixed_dt
	_t += dt
	# no lamp in view (and none drawn last frame): nothing to flicker, no redraw
	var any := any_in_view()
	if any or _drawn:
		queue_redraw()
		_glow.queue_redraw()
	_drawn = any

var _drawn: bool = true

## True when a lamp foot or its flame is inside `view`.
func any_in_view() -> bool:
	var g := float(spec.get("glow", 90.0))
	var v := view.grow(g)
	for p in at:
		if v.has_point(p):
			return true
	return false

## Posts, candles and flames of the lamps in view as one triangle array, the
## glows as one textured array: 2 draw calls for all lamps (perf ТЗ 29.11; the
## draw_rect / draw_circle / draw_primitive mix broke the 2D batch per part).
var _b := TriBatch.new()
var _gb := TriBatch.new(true)

func _draw() -> void:
	var post := Color(String(spec.get("post", "#2a221c")))
	var ph := float(spec.get("post_h", 60.0))
	var kind := String(spec.get("kind", "candle"))
	var col := Color(String(spec.get("col", "#ff9a3c")))
	var core := Color(String(spec.get("core", "#ffe8b0")))
	if body_tex:
		_draw_painted(kind)
		return
	_b.clear()
	for i in at.size():
		var p := at[i]
		if not view.has_point(p):
			continue
		var f := flick(i)
		match kind:
			"rotlight":
				# A rotten stump with glowing fungus caps (гнилушки).
				var a := p + Vector2(-16, 0)
				_b.tri(a, p + Vector2(-11, -ph), p + Vector2(-3, -ph - 6), post)
				_b.tri(a, p + Vector2(-3, -ph - 6), p + Vector2(9, -ph + 2), post)
				_b.tri(a, p + Vector2(9, -ph + 2), p + Vector2(15, 0), post)
				for j in 4:
					var q := p + Vector2(-9 + j * 6, -ph * (0.3 + 0.17 * j))
					_b.disc(q, 3.0 + j % 2, col.lerp(core, 0.3 * f), 8)
			"torch":
				_b.rect(Rect2(p.x - 3, p.y - ph, 6, ph), post)
				_b.rect(Rect2(p.x - 6, p.y - ph - 4, 12, 9), post.darkened(0.3))
				_flame_shape(p - Vector2(0, ph + 4), 9.0, 22.0 * f, col, core, i)
			_:
				# Votive post with a little shelf and three candles.
				_b.rect(Rect2(p.x - 4, p.y - ph, 8, ph), post)
				_b.rect(Rect2(p.x - 15, p.y - ph, 30, 5), post.lightened(0.1))
				for j in 3:
					var cxp := p.x - 9 + j * 9
					var chh := 9.0 + (j % 2) * 4.0
					_b.rect(Rect2(cxp - 2, p.y - ph - chh, 4, chh), Color("#d8ccb0"))
					_flame_shape(Vector2(cxp, p.y - ph - chh), 3.0, 8.0 * (f + 0.1 * sin(_t * 17.0 + j)), col, core, i + j)
	_b.flush(get_canvas_item())

## The painted lamps in view: the bodies as one textured array, then the
## flame frames (or the rotlight's caps pulsing) as another: 2 draw calls.
func _draw_painted(kind: String) -> void:
	_bb.clear()
	_fb.clear()
	var bs := Vector2(body_tex.get_width(), body_tex.get_height()) * PieceArt.PX
	for i in at.size():
		var p := at[i]
		if not view.has_point(p) and not view.has_point(p - Vector2(0, bs.y)):
			continue
		# every other lamp mirrored, so a row of them does not repeat
		var flip := posmod(int(p.x / 97.0), 2) == 1
		var uv := Rect2(1, 0, -1, 1) if flip else Rect2(0, 0, 1, 1)
		_bb.tex_region(Rect2(p - Vector2(bs.x * 0.5, bs.y), bs), uv, Color.WHITE)
		if fx_tex == null:
			continue
		var f := flick(i)
		if kind == "rotlight":
			_fb.tex_region(Rect2(p - Vector2(bs.x * 0.5, bs.y), bs), uv, Color(1, 1, 1, clampf(0.55 + (f - 1.0) * 2.5 + 0.25 * sin(_t * 2.2 + i), 0.2, 1.0)))
			continue
		var fw := fx_tex.get_width() / float(LAMP_FLAME_N)
		var fs := Vector2(fw, fx_tex.get_height()) * PieceArt.PX
		var fr := posmod(int(floor(_t * LAMP_FPS + i * 1.7)), LAMP_FLAME_N)
		var u0 := float(fr) / LAMP_FLAME_N
		var fuv := Rect2(u0 + 1.0 / LAMP_FLAME_N, 0, -1.0 / LAMP_FLAME_N, 1) if flip else Rect2(u0, 0, 1.0 / LAMP_FLAME_N, 1)
		var ftop := p.y - bs.y - float(LAMP_FLAME_UP.get(kind, 0.0)) * PieceArt.PX
		_fb.tex_region(Rect2(Vector2(p.x - fs.x * 0.5, ftop), fs), fuv, Color(1, 1, 1, clampf(0.85 + (f - 1.0), 0.6, 1.0)))
	_bb.flush(get_canvas_item(), body_tex)
	_fb.flush(get_canvas_item(), fx_tex)

## A flame as plain triangles (draw_colored_polygon triangulated and failed on
## short flames, "Invalid polygon data", 4613 errors in 10 min).
func _flame_shape(base: Vector2, w: float, hgt: float, col: Color, core: Color, i: int) -> void:
	hgt = maxf(hgt, w * 0.6)
	var sway := sin(_t * 9.0 + i) * w * 0.3
	var l := base + Vector2(-w, 0)
	var r := base + Vector2(w, 0)
	_b.tri(l, base + Vector2(sway, -hgt), r, col)
	_b.tri(l, r, base + Vector2(0, w * 0.5), col)
	_b.tri(base + Vector2(-w * 0.45, 0), base + Vector2(sway * 0.6, -hgt * 0.55), base + Vector2(w * 0.45, 0), core)

func _draw_glow() -> void:
	var col := Color(String(spec.get("col", "#ff9a3c")))
	var g := float(spec.get("glow", 90.0))
	_gb.clear()
	for i in at.size():
		var p := _flame(i)
		if not view.has_point(p):
			continue
		if view.size.x < 1e5 and p.distance_to(view.get_center()) > lamp_far:
			continue  # distance LOD: far lamps skip the glow quads
		var r := g * flick(i)
		_gb.tex_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), Color(col, 0.32))
		_gb.tex_rect(Rect2(p - Vector2(r, r) * 0.3, Vector2(r, r) * 0.6), Color(col, 0.5))
	_gb.flush(_glow.get_canvas_item(), Atmosphere.dot())
