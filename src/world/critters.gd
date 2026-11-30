## Small living things of a level room (approved art, tools/asset-pipeline/
## navart/ambient.py): frogs, hares, crows, owls, rats, moths... sit on the
## room's open floor (flyers hover above it) and run, fly off or dart away when
## the hero comes near, then are gone. Picks and places are a hash of the
## room. Visual only: no collision, no gameplay. Numbers: level_backdrop.json
## (critters, critter_flee, critter_speed).
class_name Critters
extends Node2D

const META: String = "res://assets/art/critters/critters.json"
static var _meta: Dictionary = {}
static var _tex: Dictionary = {}

## The LevelDecor of the same room (floor runs, hash, level).
var decor: LevelDecor
## level_backdrop.json block of the location.
var spec: Dictionary = {}
## One per critter: {name, kind, h, pos, home, face, state ("idle"|"flee"), t, f, a, vel}.
var items: Array = []
## Hero position (world px); World.player when null-free, tests set it.
var hero: Variant = null

static func meta() -> Dictionary:
	if _meta.is_empty():
		var d: Variant = null
		if FileAccess.file_exists(META):
			d = JSON.parse_string(FileAccess.get_file_as_string(META))
		_meta = d if d is Dictionary else { "_": true }
	return _meta

static func _texture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[path]

func _ready() -> void:
	z_index = -1
	if items.is_empty() and decor != null:
		place()

## Puts the room's critters: each floor run of 3+ cells gets one with
## spec "critter_chance", a species of the location / band.
func place() -> void:
	items.clear()
	_box = Rect2()
	var m := meta()
	var place_row: Dictionary = m.get(String(spec.get("dress", "")), {})
	var names: Array = place_row.get("cave" if int(decor.room.get("band", 0)) > 0 else "surface", [])
	if names.is_empty():
		return
	var chance := float(spec.get("critter_chance", 0.25))
	var c := decor.lr.cell
	var s := int(decor.room.get("i", 0)) * 4099 + 61
	for run: Array in decor.floor_runs():
		var n := int(run[1]) - int(run[0])
		var hs := s + int(run[0]) * 37 + int(run[2]) * 59
		if n < 3 or Room._h(hs, 11) >= chance:
			continue
		_add(m, names, run, hs, c)
	# LR-26: every room has at least one living thing, on its longest floor.
	if items.is_empty():
		var best: Array = []
		for run: Array in decor.floor_runs():
			if best.is_empty() or int(run[1]) - int(run[0]) > int(best[1]) - int(best[0]):
				best = run
		if not best.is_empty() and int(best[1]) - int(best[0]) >= 3:
			_add(m, names, best, s + int(best[0]) * 37 + int(best[2]) * 59, c)

## One critter on floor run `run` ([x0, x1, y] cells), picked by hash `hs`.
func _add(m: Dictionary, names: Array, run: Array, hs: int, c: float) -> void:
	var n := int(run[1]) - int(run[0])
	var name := String(names[int(Room._h(hs, 12) * names.size()) % names.size()])
	var sp: Dictionary = (m.get("species", {}) as Dictionary).get(name, {})
	if sp.is_empty():
		return
	var x := (float(run[0]) + 0.5 + Room._h(hs, 13) * (n - 1)) * c
	var y := float(run[2]) * c
	if String(sp.kind) == "flyer":
		y -= 50.0 + Room._h(hs, 14) * 70.0
	for f: Variant in (sp.get("idle", []) as Array) + (sp.get("move", []) as Array):
		_texture(String(f))  # now, not in _draw (would stay blank)
	items.append({ "name": name, "kind": String(sp.kind), "h": float(sp.h), "pos": Vector2(x, y), "home": Vector2(x, y),
		"face": 1.0 if Room._h(hs, 15) < 0.5 else -1.0, "state": "idle", "t": Room._h(hs, 16) * 3.0, "f": 0,
		"a": 1.0, "vel": Vector2.ZERO })

## Advances every critter by dt with the hero at `at` (world px); drops the
## ones that have run off and faded. Returns how many are fleeing.
func step(dt: float, at: Variant) -> int:
	var flee_r := float(spec.get("critter_flee", 150.0))
	var speed := float(spec.get("critter_speed", 220.0))
	var fleeing := 0
	var keep: Array = []
	for it: Dictionary in items:
		it.t = float(it.t) + dt
		var p: Vector2 = it.pos
		if it.state == "idle" and at is Vector2 and p.distance_to(at as Vector2) < flee_r:
			it.state = "flee"
			it.t = 0.0
			var away := 1.0 if p.x >= (at as Vector2).x else -1.0
			it.face = away
			match String(it.kind):
				"bird":
					it.vel = Vector2(away * speed, -speed * 0.8)
				"flyer":
					it.vel = Vector2(away * speed * 0.8, -speed * 0.5)
				_:
					it.vel = Vector2(away * speed, 0.0)
		if it.state == "flee":
			fleeing += 1
			it.pos = p + (it.vel as Vector2) * dt
			it.f = int(float(it.t) * 10.0)
			it.a = clampf(1.0 - (float(it.t) - 0.9) / 0.6, 0.0, 1.0)
			if float(it.a) <= 0.0:
				continue
		else:
			if String(it.kind) == "flyer":
				var h: Vector2 = it.home
				it.pos = h + Vector2(sin(float(it.t) * 0.9) * 30.0, sin(float(it.t) * 2.3) * 10.0)
				it.face = 1.0 if cos(float(it.t) * 0.9) >= 0.0 else -1.0
				it.f = int(float(it.t) * 12.0)
			else:
				it.f = int(float(it.t) / 1.1)
		keep.append(it)
	items = keep
	return fleeing

## Margin for the on-screen check, px.
const VIEW_PAD: float = 300.0
var _box: Rect2 = Rect2()

## The items' home area grown by the flee range (cached; empty items = none).
func _bounds() -> Rect2:
	if _box.size == Vector2.ZERO and not items.is_empty():
		var r := Rect2((items[0].home as Vector2), Vector2.ZERO)
		for it: Dictionary in items:
			r = r.expand(it.home as Vector2)
		_box = r.grow(float(spec.get("critter_flee", 150.0)) * 3.0 + 120.0)
	return _box

func _process(dt: float) -> void:
	if items.is_empty():
		return
	if not ViewCull.near(self, _bounds(), VIEW_PAD):
		return  # off screen they neither move nor redraw (180 FPS work)
	var at: Variant = hero
	var w := decor.lr.get_parent() as World if decor and decor.lr else null
	if w and w.player and is_instance_valid(w.player):
		at = w.player.position + Vector2(0, -20)
	step(dt, at)
	queue_redraw()

func _draw() -> void:
	var sps: Dictionary = meta().get("species", {})
	for it: Dictionary in items:
		var sp: Dictionary = sps.get(String(it.name), {})
		var frames: Array = sp.get("move" if it.state == "flee" or String(it.kind) == "flyer" else "idle", [])
		if frames.is_empty():
			continue
		var tex := _texture(String(frames[int(it.f) % frames.size()]))
		if tex == null:
			continue
		var h := float(it.h)
		var w := tex.get_width() * h / tex.get_height()
		var p: Vector2 = it.pos
		var r := Rect2(p.x - w * 0.5, p.y - h + 2.0, w, h)
		if float(it.face) < 0.0:
			r = Rect2(r.position + Vector2(w, 0), Vector2(-w, h))
		draw_texture_rect(tex, r, false, Color(1, 1, 1, float(it.a)))
