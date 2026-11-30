## The Застава yard's floor and the NPCs' places (lobby dressing 2026-11-30):
## a plank walk (мостки) over trodden earth along the whole yard, and the
## painted props of assets/data/outpost.json around each station (Пряха's loom
## and spinning wheel, Баюн's stove, the idols of the Капище, Сова's herb racks,
## Потап's anvil and weapon rack, lanterns and fences between). Base adds two:
## layer "back" before the stations (the floor and everything behind the NPCs)
## and layer "front" after them (low things in front of their feet). Pure
## drawing: no collision, the floor the hero walks on is still ground_y.
## A piece whose texture is missing is skipped, so structures ordered from the
## PC (art-requests/outpost/ORDER.md) show up the moment their file lands; a
## piece with `unless` hides once that other piece's texture exists.
## Lanterns, the campfire and the forge glow through the darkness (group
## vfx_lights, see Darkness).
class_name OutpostDressing
extends Node2D

## "back" draws the floor and the pieces behind the NPCs, "front" the rest.
var layer: String = "back"
## outpost.json (Tune.table("outpost")); set before _ready for tests.
var cfg: Dictionary = {}
## Station id -> x, world px (base.json stations; all rows, present or not).
var station_x: Dictionary = {}
## The pieces to draw: [{tex, pos, size, flip, light}] (built in _ready).
var pieces: Array[Dictionary] = []
var _floor: Dictionary = {}
var _t: float = 0.0

func _ready() -> void:
	if cfg.is_empty():
		cfg = Tune.table("outpost")
	if station_x.is_empty():
		for row: Dictionary in Base.station_rows():
			station_x[String(row.get("id", ""))] = float(row.get("x", 0))
	if layer == "back":
		_floor = floor_spec(cfg)
	pieces = build(cfg, layer, station_x, Tune.f("ground_y"), Callable(self, "_tex"))
	if not light_list().is_empty():
		add_to_group(&"vfx_lights")

## Texture at `path`, null when it is not there.
func _tex(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

## The floor block of `c` with its textures loaded, {} when it has none.
func floor_spec(c: Dictionary) -> Dictionary:
	var f: Dictionary = (c.get("floor", {}) as Dictionary).duplicate()
	if f.is_empty():
		return {}
	f["deck_tex"] = _tex(String(f.get("deck", "")))
	f["earth_tex"] = _tex(String(f.get("earth", "")))
	return f

## The pieces of `c` drawn on `lay`, placed for ground `g`: each row is
## {id, tex, pos (top-left), size, flip, light: Array[Vector3] of local glow
## spots (x, y, radius)}. A row with a missing texture, a missing station, or
## an `unless` piece that exists is left out. `load_tex(path) -> Texture2D`.
static func build(c: Dictionary, lay: String, xs: Dictionary, g: float, load_tex: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var paths: Dictionary = {}
	for row: Dictionary in c.get("pieces", []):
		paths[String(row.get("id", ""))] = String(row.get("tex", ""))
	for row: Dictionary in c.get("pieces", []):
		if String(row.get("layer", "back")) != lay:
			continue
		var un := String(row.get("unless", ""))
		if un != "" and load_tex.call(String(paths.get(un, ""))) != null:
			continue
		var tex: Texture2D = load_tex.call(String(row.get("tex", "")))
		if tex == null:
			continue
		var x := float(row.get("x", 0.0))
		var at := String(row.get("at", ""))
		if at != "":
			if not xs.has(at):
				continue
			x += float(xs[at])
		x += float(row.get("dx", 0.0))
		var h := float(row.get("h", tex.get_height()))
		var sz := Vector2(tex.get_width() * h / float(tex.get_height()), h)
		var pos := Vector2(x - sz.x / 2.0, g + float(row.get("dy", 0.0)) - sz.y)
		var lights: Array[Vector3] = []
		for l: Array in row.get("light", []):
			# [x, y] as fractions of the piece's box, radius in world px
			var fx := float(l[0])
			if bool(row.get("flip", false)):
				fx = 1.0 - fx
			lights.append(Vector3(pos.x + fx * sz.x, pos.y + float(l[1]) * sz.y, float(l[2])))
		out.append({ "id": String(row.get("id", "")), "tex": tex, "pos": pos, "size": sz,
			"flip": bool(row.get("flip", false)), "light": lights, "mod": Color(String(row.get("mod", "#ffffff"))) })
	return out

## Every glow spot of this layer's pieces, local px: Vector3(x, y, radius).
func light_list() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Dictionary in pieces:
		for l: Vector3 in p.light:
			out.append(l)
	return out

## Darkness spots (group vfx_lights): every glow, world px, flickering a little.
func light_spots() -> Array[Vector4]:
	var out: Array[Vector4] = []
	var a := float(cfg.get("light_a", 0.75))
	var i := 0
	for l: Vector3 in light_list():
		var p := global_transform * Vector2(l.x, l.y)
		out.append(Vector4(p.x, p.y, l.z * _flick(i), a))
		i += 1
	return out

func _flick(i: int) -> float:
	if GameSettings.reduce_motion_on:
		return 1.0
	return 1.0 + 0.05 * sin(_t * 7.0 + i * 1.7) + 0.03 * sin(_t * 13.0 + i)

func _process(dt: float) -> void:
	_t += dt
	if layer == "back" and not light_list().is_empty():
		queue_redraw()

func _draw() -> void:
	var g := Tune.f("ground_y")
	if not _floor.is_empty():
		_draw_floor(g)
	for p: Dictionary in pieces:
		var r := Rect2(p.pos, p.size)
		if p.flip:
			r = Rect2(Vector2(r.position.x + r.size.x, r.position.y), Vector2(-r.size.x, r.size.y))
		draw_texture_rect(p.tex, r, false, p.mod)
	# a warm halo round each flame, under the darkness (it lights the wood near it)
	var i := 0
	var halo := Color(String(cfg.get("glow", "#ffb060")))
	for l: Vector3 in light_list():
		var k := _flick(i)
		for s in 4:
			draw_circle(Vector2(l.x, l.y), l.z * (0.25 + 0.17 * s) * k, Color(halo, 0.05))
		i += 1

## The plank walk over trodden earth from floor.from to floor.to: the deck
## texture is cut seam to seam (tools/asset-pipeline/navart/outpost.py), so its
## runs join without a joint; `gaps` [[x0, x1]] leave bare earth.
func _draw_floor(g: float) -> void:
	var f := _floor
	var x0 := float(f.get("from", -400))
	var x1 := float(f.get("to", 3100))
	var earth: Texture2D = f.get("earth_tex")
	var eh := float(f.get("earth_h", 90))
	var ey := g + float(f.get("earth_y", 10))
	if earth:
		var ew := earth.get_width() * eh / float(earth.get_height())
		var x := x0
		while x < x1:
			draw_texture_rect(earth, Rect2(x, ey, ew + 1.0, eh), false, Color(String(f.get("earth_mod", "#ffffff"))))
			x += ew
	# fade the earth into the dark below (Base draws the solid dark under it)
	var dark := Color(String(f.get("dark", "#120c0a")))
	var fy := ey + eh * 0.45
	for k in 8:
		draw_rect(Rect2(x0, fy + k * eh * 0.07, x1 - x0, eh * 0.07 + 1.0), Color(dark, 0.12 * (k + 1)))
	draw_rect(Rect2(x0, fy + eh * 0.56, x1 - x0, 600.0), dark)
	var deck: Texture2D = f.get("deck_tex")
	if deck == null:
		return
	var dh := float(f.get("deck_h", 60))
	var sc := dh / float(deck.get_height())
	var dw := deck.get_width() * sc
	var dy := g - float(f.get("deck_surface", 28)) * sc + float(f.get("deck_sink", 0))
	var mod := Color(String(f.get("deck_mod", "#ffffff")))
	var gaps: Array = f.get("gaps", [])
	var x := x0
	while x < x1:
		var skip := false
		for gp: Array in gaps:
			if x + dw > float(gp[0]) and x < float(gp[1]):
				skip = true
		if not skip:
			# +1 px: no hairline between two runs of boards
			draw_texture_rect(deck, Rect2(x, dy, dw + 1.0, dh), false, mod)
		x += dw
