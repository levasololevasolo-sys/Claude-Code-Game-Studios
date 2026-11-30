## Painted dress over free-standing rock (owner, 2026-11-30: «возвышенности
## как брёвнышки из одной текстуры»): narrow columns and raised blocks of a
## LevelRoom get painted sprites instead of the tiled earth strip. Columns are
## built from a cap, varied shaft segments and a base; blocks from stacked
## ledge rocks. Visual only: LevelRoom keeps the collision, the cells are the
## level designer's. Art and its sizes: assets/art/elevations/elevations.json
## (one block per location, see its _note). A location without art gets no
## node, so the level keeps its LevelArt look.
class_name ElevationDress
extends Node2D

const ART_PATH: String = "res://assets/art/elevations/elevations.json"
## Widest column (cells) drawn as a pillar; wider free-standing rock is a block.
const PILLAR_MAX_W: int = 3
## Widest free-standing block (cells) dressed with ledge rocks.
const BLOCK_MAX_W: int = 10
## Px the sprites overhang the rock cells on each side and at the walkable top.
const PAD: float = 4.0

var lr: LevelRoom
## Location key of elevations.json.
var loc: String = ""
var _art: Dictionary = {}
## [Texture2D, Rect2 dest, Rect2 src, flip_v] in draw order.
var _items: Array = []

static var _cache: Dictionary = {}

## The art block of `loc` from elevations.json, {} when there is none.
static func art_for(loc: String) -> Dictionary:
	if not _cache.has("_all"):
		var parsed: Variant = null
		if FileAccess.file_exists(ART_PATH):
			parsed = JSON.parse_string(FileAccess.get_file_as_string(ART_PATH))
		_cache["_all"] = parsed if parsed is Dictionary else {}
	var all: Dictionary = _cache["_all"]
	var v: Variant = all.get(loc, {})
	return v if v is Dictionary else {}

## True when `loc` has painted pillars or ledges.
static func has_art(loc: String) -> bool:
	var a := art_for(loc)
	return a.has("pillar_narrow") or a.has("pillar_wide") or a.has("ledge")

## Free-standing rock of a cols x rows grid. `is_rock` takes a Vector2i;
## outside the grid counts as rock. A shape is a stack of rows whose rock run
## has the same x range and open cells on both sides. Returns dictionaries
## {kind: "pillar" | "block", rect: Rect2i (cells), top_open, bottom_open}:
## pillar when at most `pillar_max_w` wide and at least 2 tall; block when
## 2..`block_max_w` wide with an open top. Pure, for the tests.
static func find(cols: int, rows: int, is_rock: Callable, pillar_max_w: int = PILLAR_MAX_W, block_max_w: int = BLOCK_MAX_W) -> Array:
	var rock := func(c: Vector2i) -> bool:
		if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
			return true
		return bool(is_rock.call(c))
	# Runs with open sides, merged down while the x range stays the same.
	var open_runs := {}
	var shapes: Array = []
	for y in rows + 1:
		var runs := {}
		if y < rows:
			var x := 0
			while x < cols:
				if rock.call(Vector2i(x, y)):
					var x0 := x
					while x < cols and rock.call(Vector2i(x, y)):
						x += 1
					if x0 > 0 and x < cols and x - x0 <= block_max_w:
						runs[Vector2i(x0, x)] = true
				else:
					x += 1
		var nxt := {}
		for k: Vector2i in open_runs:
			if runs.has(k):
				nxt[k] = open_runs[k]
			else:
				shapes.append(Rect2i(k.x, int(open_runs[k]), k.y - k.x, y - int(open_runs[k])))
		for k: Vector2i in runs:
			if not nxt.has(k):
				nxt[k] = y
		open_runs = nxt
	var out: Array = []
	for r: Rect2i in shapes:
		var top_open := true
		var bottom_open := true
		for x in range(r.position.x, r.end.x):
			if rock.call(Vector2i(x, r.position.y - 1)):
				top_open = false
			if rock.call(Vector2i(x, r.end.y)):
				bottom_open = false
		var kind := ""
		if r.size.x <= pillar_max_w and r.size.y >= 2:
			kind = "pillar"
		elif r.size.x >= 2 and top_open:
			kind = "block"
		if kind != "":
			out.append({"kind": kind, "rect": r, "top_open": top_open, "bottom_open": bottom_open})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: Rect2i = a.rect
		var rb: Rect2i = b.rect
		return ra.position.y < rb.position.y or (ra.position.y == rb.position.y and ra.position.x < rb.position.x))
	return out

## Deterministic 0..1 hash for variant picks.
static func _h(a: int, b: int) -> float:
	var n := (a * 73856093) ^ (b * 19349663)
	n = (n ^ (n >> 13)) * 1274126177
	return float(n & 0xffff) / 65535.0

func _ready() -> void:
	_art = art_for(loc)
	if lr == null or _art.is_empty():
		return
	for s: Dictionary in find(lr.cols, lr.rows, lr.solid):
		if s.kind == "pillar":
			_pillar(s)
		else:
			_block(s)
	queue_redraw()

func _tex(e: Dictionary) -> Texture2D:
	var f := String(e.get("file", ""))
	return load(f) as Texture2D if f != "" and ResourceLoader.exists(f) else null

func _pick(list: Array, seed_a: int, seed_b: int) -> Dictionary:
	if list.is_empty():
		return {}
	return list[int(_h(seed_a, seed_b) * list.size()) % list.size()]

func _put(e: Dictionary, x: float, y: float, w: float, max_h: float = INF, flip: bool = false) -> float:
	var tx := _tex(e)
	if tx == null:
		return 0.0
	# wk: the piece's width over the rock's (a cap or base wider than the shaft).
	var wk := float(e.get("wk", 1.0))
	x -= w * (wk - 1.0) * 0.5
	w *= wk
	var s := w / float(tx.get_width())
	var h := tx.get_height() * s
	var src := Rect2(Vector2.ZERO, tx.get_size())
	if h > max_h:
		src.size.y = max_h / s
		if flip:
			src.position.y = tx.get_height() - src.size.y
		h = max_h
	_items.append([tx, Rect2(x, y, w, h), src, flip])
	return h

func _pillar(s: Dictionary) -> void:
	var r: Rect2i = s.rect
	var c := float(lr.cell)
	var fam: Dictionary = _art.get("pillar_narrow" if r.size.x == 1 else "pillar_wide", _art.get("pillar_wide", _art.get("pillar_narrow", {})))
	if fam.is_empty():
		if _art.has("ledge"):
			_block(s)
		return
	var x := r.position.x * c - PAD
	var w := r.size.x * c + 2.0 * PAD
	var top := r.position.y * c
	var bottom := r.end.y * c
	var y := top
	if s.top_open:
		y += _put(_pick(fam.get("cap", []), r.position.x, r.position.y), x, top - PAD, w) - PAD
	var end_h := 0.0
	var end_e: Dictionary = {}
	if s.bottom_open:
		end_e = _pick(fam.get("cap", []), r.position.x, r.end.y + 7)
	else:
		end_e = _pick(fam.get("base", []), r.position.x, r.end.y)
	var et := _tex(end_e)
	if et != null:
		end_h = et.get_height() * w * float(end_e.get("wk", 1.0)) / float(et.get_width())
	var shaft_end := bottom - end_h + (PAD if s.bottom_open else 0.0)
	var i := 0
	while y < shaft_end - 0.5 and i < 64:
		var sh := _put(_pick(fam.get("shaft", []), r.position.x * 31 + i, r.position.y), x, y, w, shaft_end - y)
		if sh <= 0.0:
			break
		y += sh
		i += 1
	if et != null:
		if s.bottom_open:
			_put(end_e, x, bottom - end_h + PAD, w, INF, true)
		else:
			_put(end_e, x, bottom - end_h, w)

func _block(s: Dictionary) -> void:
	var r: Rect2i = s.rect
	var c := float(lr.cell)
	var list: Array = _art.get("ledge", [])
	if list.is_empty():
		return
	var x := r.position.x * c - PAD
	var w := r.size.x * c + 2.0 * PAD
	var bottom := r.end.y * c
	var y := r.position.y * c - PAD
	var i := 0
	while y < bottom - 0.5 and i < 16:
		var lim := INF if s.bottom_open else bottom - y
		var h := _put(_pick(list, r.position.x + i * 13, r.position.y), x, y, w, lim)
		if h <= 0.0 or s.bottom_open:
			break
		# The next rock tucks under this one a little.
		y += h * 0.8
		i += 1

func _draw() -> void:
	for it: Array in _items:
		var tx: Texture2D = it[0]
		var dst: Rect2 = it[1]
		var src: Rect2 = it[2]
		if bool(it[3]):
			draw_set_transform(Vector2(0, dst.position.y * 2.0 + dst.size.y), 0.0, Vector2(1, -1))
			draw_texture_rect_region(tx, dst, src)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_texture_rect_region(tx, dst, src)
