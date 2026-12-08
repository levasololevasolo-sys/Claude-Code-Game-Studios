## Set dressing of a level room (approved art drop, tools/asset-pipeline/navart/
## dress.py): painted props from assets/art/dress/dress.json stood on the
## room's open floor runs, behind the hero and the terrain rim. Picks and
## places are a hash of the room, so a seed always dresses the same.
## Surface rooms take the location's "surface" pieces, underground rooms
## (band > 0) the "cave" ones. Visual only: no collision. Some floor runs also
## get a breakable (crate, pot, barrel): a hero swing through it smashes
## it (painted broken piece, a wood burst); nothing drops, no collision.
class_name LevelDecor
extends Node2D

const DRESS_JSON: String = "res://assets/art/dress/dress.json"
static var _meta: Dictionary = {}
static var _tex: Dictionary = {}

var lr: LevelRoom
var room: Dictionary = {}
## level_backdrop.json block: dress (location), dress_every (cells per piece),
## dress_h ([min, max] px tall), dress_mod (tint).
var spec: Dictionary = {}
## Breakables: [kind, rect (world px), broken] per piece.
var breakables: Array = []
const BREAK_KINDS: Array[String] = ["crate", "pot", "barrel"]

## The dress rows of `loc` / `kind` ("surface" | "cave"), [] when missing.
static func pieces(loc: String, kind: String) -> Array:
	if _meta.is_empty() and FileAccess.file_exists(DRESS_JSON):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DRESS_JSON))
		_meta = d if d is Dictionary else { "_": {} }
	return ((_meta.get(loc, {}) as Dictionary).get(kind, [])) as Array

static func _texture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[path]

func _ready() -> void:
	z_index = -2
	modulate = Color(String(spec.get("dress_mod", "#ffffff")))
	if lr != null:
		place_breakables()
		# load every texture now, not in _draw (a texture first loaded in _draw
		# stays blank on the compatibility renderer)
		var loc := String(spec.get("dress", ""))
		for row: Dictionary in pieces(loc, "cave" if int(room.get("band", 0)) > 0 else "surface"):
			_texture(String(row.get("file", "")))
		for k in BREAK_KINDS:
			_texture(_break_path(k, false))
			_texture(_break_path(k, true))
	if not Events.hero_acted.is_connected(_on_hero_acted):
		Events.hero_acted.connect(_on_hero_acted)
	queue_redraw()

## Puts at most one breakable on each floor run of 4+ cells, by the room hash
## and spec "break_chance" (0..1), "break_h" px tall.
func place_breakables() -> void:
	breakables.clear()
	var chance := float(spec.get("break_chance", 0.3))
	var h := float(spec.get("break_h", 40.0))
	var s := int(room.get("i", 0)) * 6151 + 29
	for run: Array in floor_runs():
		var n := int(run[1]) - int(run[0])
		var hs := s + int(run[0]) * 53 + int(run[2]) * 71
		if n < 4 or Room._h(hs, 7) >= chance:
			continue
		var kind: String = BREAK_KINDS[int(Room._h(hs, 8) * BREAK_KINDS.size()) % BREAK_KINDS.size()]
		var tex := _texture(_break_path(kind, false))
		if tex == null:
			continue
		var w := tex.get_width() * h / tex.get_height()
		var cx := (float(run[0]) + 1.0 + Room._h(hs, 9) * (n - 2)) * lr.cell
		breakables.append([kind, Rect2(cx - w * 0.5, float(run[2]) * lr.cell - h, w, h), false])

static func _break_path(kind: String, broken: bool) -> String:
	return "res://assets/art/props/break_%s_%s.webp" % [kind, "broken" if broken else "whole"]

## Smashes every whole breakable touching one of `rects`; returns how many.
func smash(rects: Array) -> int:
	var made := 0
	for b: Array in breakables:
		if bool(b[2]):
			continue
		for r: Rect2 in rects:
			if r.intersects(b[1]):
				b[2] = true
				made += 1
				var w := lr.get_parent() as World if lr else null
				if w and w.atmosphere and w.atmosphere.vfx:
					var rc: Rect2 = b[1]
					w.atmosphere.vfx.hit_fx("wood", rc.get_center(), Vector2.UP, true, rc.end.y)
				break
	if made > 0:
		queue_redraw()
	return made

func _on_hero_acted(action: StringName, _power: float) -> void:
	if action != &"swing" or breakables.is_empty() or lr == null:
		return
	var w := lr.get_parent() as World
	if w and w.player and is_instance_valid(w.player):
		smash(w.player.strike_rects())

## LR-25 (level review §7.3): how many dress pieces room `r` takes, as
## Vector2i(min, max): spec "dress_slots" per module, "open" for a surface
## room, "cave" under the ground, "link" for a link. Pure (tested).
static func slot_range(r: Dictionary, sp: Dictionary) -> Vector2i:
	var slots: Dictionary = sp.get("dress_slots", { "open": [3, 6], "cave": [2, 4], "link": [1, 2] })
	var key := "link" if String(r.get("kind", "")) == "link" else ("cave" if int(r.get("band", 0)) > 0 else "open")
	var lohi: Array = slots.get(key, [0, 99])
	var mods := maxi(1, int(r.get("w", 1)) * int(r.get("h", 1)))
	return Vector2i(int(lohi[0]) * mods, int(lohi[1]) * mods)

## Pieces per floor run: `raw` (by run length) brought into [lo, hi] in
## total. Extra pieces go to the run with the most room per piece (a run takes
## at most one per 2 cells), cuts come off the fullest run. Pure (tested).
static func budget(raw: Array, lens: Array, lo: int, hi: int) -> Array:
	var out: Array = raw.duplicate()
	var total := 0
	for v: int in out:
		total += v
	while total < lo:
		var best := -1
		var room_best := 0.0
		for i in out.size():
			if int(out[i]) + 1 > int(lens[i]) / 2:
				continue
			var per := float(lens[i]) / float(int(out[i]) + 1)
			if per > room_best:
				room_best = per
				best = i
		if best < 0:
			break
		out[best] = int(out[best]) + 1
		total += 1
	while total > hi:
		var most := 0
		for i in out.size():
			if int(out[i]) > int(out[most]):
				most = i
		out[most] = int(out[most]) - 1
		total -= 1
	return out

## Floor runs of the room: [x0 cell, x1 cell, y cell of the floor] where the
## two cells above are open air and the floor is at least two cells thick.
func floor_runs() -> Array:
	var out: Array = []
	var x0 := int(room.x) * lr.mw
	var y0 := int(room.y) * lr.mh
	for y in range(y0 + 2, y0 + int(room.h) * lr.mh):
		var x := x0
		while x < x0 + int(room.w) * lr.mw:
			if _spot(x, y):
				var s := x
				while x < x0 + int(room.w) * lr.mw and _spot(x, y):
					x += 1
				out.append([s, x, y])
			else:
				x += 1
	return out

## A dress spot: floor with two open cells above and rock under it too, so no
## piece stands on a one-cell slab over the void (owner 2026-12-01: dress
## floated over the gaps between thin floating ledges).
## Not under a ramp either: the slope fills those air cells, and a piece
## stood there sank into it (location bugs 2026-12-08, bug 18).
func _spot(x: int, y: int) -> bool:
	return lr.at(Vector2i(x, y)) == "#" and lr.at(Vector2i(x, y - 1)) == "." and lr.at(Vector2i(x, y - 2)) == "." and lr.solid(Vector2i(x, y + 1)) \
		and not lr.ramp_cells.has(Vector2i(x, y - 1)) and not lr.ramp_cells.has(Vector2i(x, y - 2))

## Ceiling runs of the room: [x0 cell, x1 cell, y cell of the rock] where the
## rock is two cells thick and two open cells hang under it (and no ramp).
func ceiling_runs() -> Array:
	var out: Array = []
	var x0 := int(room.x) * lr.mw
	var y0 := int(room.y) * lr.mh
	for y in range(y0, y0 + int(room.h) * lr.mh - 2):
		var x := x0
		while x < x0 + int(room.w) * lr.mw:
			if _hang_spot(x, y):
				var s := x
				while x < x0 + int(room.w) * lr.mw and _hang_spot(x, y):
					x += 1
				out.append([s, x, y])
			else:
				x += 1
	return out

func _hang_spot(x: int, y: int) -> bool:
	return lr.solid(Vector2i(x, y)) and lr.solid(Vector2i(x, y - 1)) and lr.at(Vector2i(x, y + 1)) == "." and lr.at(Vector2i(x, y + 2)) == "." \
		and not lr.ramp_cells.has(Vector2i(x, y + 1))

## Where a dress piece hangs (dress.json row "place"): "floor" (default)
## stands on a floor run, "ceiling" hangs under a rock ceiling, "none" is never
## laid (a piece painted in water, floating in the air, or reading as loot or a
## trap: location bugs 2026-12-08, bugs 10, 11, 20). Pure.
static func place_of(row: Dictionary) -> String:
	return String(row.get("place", "floor"))

## Rect (world px) of a piece `sz` laid on a run [x0, x1] (cells, cell px `c`)
## around x `cx`, its foot sunk `sink` px into the floor at `y`: never wider
## than the run (less `inset` a side) and slid so it never reaches past either
## end, over a pit, a slope or water (bugs 1, 9, 18, 20). `hang` lays it
## under a ceiling at `y` instead. Pure (tested).
static func fit_on_run(sz: Vector2, cx: float, x0: int, x1: int, y: float, c: float, inset: float = 6.0, sink: float = 6.0, hang: bool = false) -> Rect2:
	var lo := x0 * c + inset
	var hi := x1 * c - inset
	if hi - lo <= 1.0:
		return Rect2()
	if sz.x > hi - lo:
		sz *= (hi - lo) / sz.x
	var left := clampf(cx - sz.x * 0.5, lo, hi - sz.x)
	if hang:
		return Rect2(left, y - sink, sz.x, sz.y)
	return Rect2(left, y - sz.y + sink, sz.x, sz.y)

## Every dress piece of the room: [{file, rect (world px), flip, place}].
## Seeded by the room and the level seed, the same every call. The placement
## validator (tests/integration/world/decor_check_driver.gd) reads it too.
func placements() -> Array:
	var out: Array = []
	if lr == null:
		return out
	var loc := String(spec.get("dress", ""))
	var all := pieces(loc, "cave" if int(room.get("band", 0)) > 0 else "surface")
	var floor_list := all.filter(func(r: Dictionary) -> bool: return place_of(r) == "floor")
	var hang_list := all.filter(func(r: Dictionary) -> bool: return place_of(r) == "ceiling")
	var every := maxi(3, int(spec.get("dress_every", 7)))
	var hr: Array = spec.get("dress_h", [70, 150])
	var c := lr.cell
	var s := int(room.get("i", 0)) * 7919 + 17 + int(lr.level.get("seed", 0)) * 104729
	if not floor_list.is_empty():
		var runs: Array = []
		var raw: Array = []
		for run: Array in floor_runs():
			var n := int(run[1]) - int(run[0])
			if n < 3:
				continue
			runs.append(run)
			raw.append(maxi(0, int(floor(float(n) / every + Room._h(s + int(run[0]), 3)))))
		var lens: Array = runs.map(func(r: Array) -> int: return int(r[1]) - int(r[0]))
		var slots := slot_range(room, spec)
		var counts := budget(raw, lens, slots.x, slots.y)
		for ri in runs.size():
			var run: Array = runs[ri]
			var n := int(run[1]) - int(run[0])
			var count := int(counts[ri])
			for k in count:
				var hs := s + int(run[0]) * 31 + int(run[2]) * 97 + k * 13
				var row: Dictionary = floor_list[int(Room._h(hs, 1) * floor_list.size()) % floor_list.size()]
				var tex := _texture(String(row.file))
				if tex == null:
					continue
				var hgt := lerpf(float(hr[0]), float(hr[1]), Room._h(hs, 2))
				var sz := tex.get_size() * (hgt / tex.get_height())
				# each piece keeps to its own share of the run
				var share := float(n) / float(count)
				sz = sz * minf(1.0, (share * c * 0.9) / maxf(sz.x, 1.0))
				var cx := (float(run[0]) + (float(k) + 0.25 + 0.5 * Room._h(hs, 4)) * share) * c
				var rect := fit_on_run(sz, cx, int(run[0]), int(run[1]), float(run[2]) * c, c)
				if rect.size.x <= 0.0:
					continue
				out.append({ "file": String(row.file), "rect": rect, "flip": Room._h(hs, 5) < 0.5, "place": "floor" })
	if not hang_list.is_empty() and int(room.get("band", 0)) > 0:
		var made := 0
		for run: Array in ceiling_runs():
			var n := int(run[1]) - int(run[0])
			var hs := s + int(run[0]) * 37 + int(run[2]) * 101
			if n < 4 or made >= int(spec.get("dress_hang_max", 2)) or Room._h(hs, 6) >= float(spec.get("dress_hang_chance", 0.5)):
				continue
			var row: Dictionary = hang_list[int(Room._h(hs, 1) * hang_list.size()) % hang_list.size()]
			var tex := _texture(String(row.file))
			if tex == null:
				continue
			var hgt := lerpf(float(hr[0]), float(hr[1]), Room._h(hs, 2)) * 0.8
			var sz := tex.get_size() * (hgt / tex.get_height())
			var cx := (float(run[0]) + n * (0.3 + 0.4 * Room._h(hs, 4))) * c
			var rect := fit_on_run(sz, cx, int(run[0]), int(run[1]), float(run[2] + 1) * c, c, 6.0, 6.0, true)
			if rect.size.x <= 0.0:
				continue
			out.append({ "file": String(row.file), "rect": rect, "flip": Room._h(hs, 5) < 0.5, "place": "ceiling" })
			made += 1
	return out

func _draw() -> void:
	if lr == null:
		return
	for pl: Dictionary in placements():
		var tex := _texture(String(pl.file))
		if tex == null:
			continue
		var rect: Rect2 = pl.rect
		if bool(pl.flip):
			rect = Rect2(rect.position + Vector2(rect.size.x, 0), Vector2(-rect.size.x, rect.size.y))
		draw_texture_rect(tex, rect, false)
	for b: Array in breakables:
		var bt := _texture(_break_path(String(b[0]), bool(b[2])))
		if bt == null:
			continue
		var r: Rect2 = b[1]
		if bool(b[2]):  # the broken piece keeps the height ratio, sits on the floor
			var bh := r.size.y * float(bt.get_height()) / float(_texture(_break_path(String(b[0]), false)).get_height())
			var bw := bt.get_width() * bh / bt.get_height()
			r = Rect2(r.get_center().x - bw * 0.5, r.end.y - bh, bw, bh)
		draw_texture_rect(bt, Rect2(r.position + Vector2(0, 4), r.size), false)
