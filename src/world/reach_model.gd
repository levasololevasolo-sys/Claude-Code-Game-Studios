## The jump model the room templates are checked with (port of
## tools/level-proto/gen_map.py analyse(): walk, jump up <= rise cells, gap <=
## gap cells, fall with drift), with the late legend letters (LD-1, LD-2):
## `R` crumbling span counts as a platform, `f` Smorodina fire as void (no
## standing in it), `j` vent / `Y` svetets / `T` / `M` markers as air, and `Q`
## light grates as solid unless `gates_open`. reach() returns the template's
## socket reach table {sock: [socks]}. Pure; used by the tests and tools.
class_name ReachModel
extends RefCounted

const SOLID: String = "#S"
const ONEWAY: String = "=BRr"  # r: izba roof (LR-9), walkable like planks
const HAZARD: String = "^f"

var g: Array[PackedStringArray] = []
var w: int = 1
var h: int = 1
var mw: int = 16
var mh: int = 9
var rise: int = 3
var gap: int = 5
var _stands: Dictionary = {}
var _adj: Dictionary = {}

## Model of template grid `grid` (w x h modules); Q open when `gates_open`.
func _init(grid: PackedStringArray, p_w: int, p_h: int, gates_open: bool = true, p_rise: int = 3, p_gap: int = 5) -> void:
	w = p_w
	h = p_h
	rise = p_rise
	gap = p_gap
	for line in grid:
		var row := PackedStringArray()
		for i in line.length():
			var ch := line[i]
			if ch == "D" or ch == "S":
				ch = "."
			elif ch == "Q":
				ch = "." if gates_open else "#"
			row.append(ch)
		g.append(row)
	for r in g.size():
		for x in g[0].size():
			if standable(r, x):
				_stands[Vector2i(r, x)] = true
	for p: Vector2i in _stands:
		_adj[p] = _neighbours(p.x, p.y)

func _at(r: int, x: int) -> String:
	return g[r][x]

func _passable(ch: String) -> bool:
	return not SOLID.contains(ch) and not HAZARD.contains(ch)

## True when the hero can stand in cell (row r, column x).
func standable(r: int, x: int) -> bool:
	if r < 0 or r >= g.size() - 1 or x < 0 or x >= g[0].size():
		return false
	var ch := _at(r, x)
	if not _passable(ch) or ONEWAY.contains(ch):
		return false
	var below := _at(r + 1, x)
	if SOLID.contains(below) or ONEWAY.contains(below):
		return r == 0 or not SOLID.contains(_at(r - 1, x))
	return false

func _clear_col(x: int, r0: int, r1: int) -> bool:
	for r in range(maxi(mini(r0, r1), 0), maxi(r0, r1) + 1):
		if SOLID.contains(_at(r, x)):
			return false
	return true

func _clear_row(r: int, x0: int, x1: int) -> bool:
	if r < 0:
		return true
	for x in range(mini(x0, x1), maxi(x0, x1) + 1):
		if SOLID.contains(_at(r, x)):
			return false
	return true

func _neighbours(r: int, x: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var up := 2 if _at(r, x) == "~" else rise
	for dx in range(-gap - 4, gap + 5):
		for dr in range(-up, g.size()):
			var r2 := r + dr
			var x2 := x + dx
			if (dx == 0 and dr == 0) or not _stands.has(Vector2i(r2, x2)):
				continue
			if dr <= 0:
				if absi(dx) > gap:
					continue
				var apex := mini(r, r2) - 1
				if _clear_col(x, r, apex) and _clear_row(apex, x, x2) and _clear_row(apex + 1, x, x2):
					out.append(Vector2i(r2, x2))
			else:
				if absi(dx) > gap + dr / 2:
					continue
				if _clear_row(r - 1, x, x2) and _clear_col(x2, r, r2):
					out.append(Vector2i(r2, x2))
	return out

## Standing cells reachable from `starts`.
func region(starts: Dictionary) -> Dictionary:
	var seen := {}
	var q: Array = []
	for p: Vector2i in starts:
		if _stands.has(p):
			seen[p] = true
			q.append(p)
	var qi := 0
	while qi < q.size():
		var p: Vector2i = q[qi]
		qi += 1
		for n: Vector2i in _adj[p]:
			if not seen.has(n):
				seen[n] = true
				q.append(n)
	return seen

func _sock_cells(side: String, m: int) -> Array[Vector2i]:
	var W := w * mw
	var H := h * mh
	var out: Array[Vector2i] = []
	match side:
		"L":
			out = [Vector2i(m * mh + 7, 0), Vector2i(m * mh + 7, 1)]
		"R":
			out = [Vector2i(m * mh + 7, W - 1), Vector2i(m * mh + 7, W - 2)]
		"T":
			for r in range(0, 2):
				for x in range(m * mw + 2, m * mw + 14):
					out.append(Vector2i(r, x))
		_:
			for r in range(H - 3, H - 1):
				for x in range(m * mw + 6, m * mw + 10):
					out.append(Vector2i(r, x))
	return out

func _entry_spots(side: String, m: int) -> Dictionary:
	var H := g.size()
	var spots := {}
	if side == "T":
		for x in range(m * mw + 2, m * mw + 14):
			for r in H:
				if _stands.has(Vector2i(r, x)):
					spots[Vector2i(r, x)] = true
					break
		return spots
	if side == "B":
		for p: Vector2i in _stands:
			if p.x >= H - 1 - rise - 1 and p.y >= m * mw + 2 and p.y < m * mw + 14:
				spots[p] = true
		return spots
	for c in _sock_cells(side, m):
		if _stands.has(c):
			spots[c] = true
	return spots

func _exit_ok(side: String, m: int, reg: Dictionary) -> bool:
	var H := g.size()
	if side == "L" or side == "R":
		for c in _sock_cells(side, m):
			if reg.has(c):
				return true
		return false
	for p: Vector2i in reg:
		if p.y < m * mw + 2 or p.y >= m * mw + 14:
			continue
		if side == "B" and p.x >= H - 1 - rise - 1:
			return true
		if side == "T" and p.x <= 1:
			return true
	return false

## Reach table over `socks` (["L0", "R0", ...]): {sock: [socks it reaches]}.
func reach(socks: Array) -> Dictionary:
	var out := {}
	for s: String in socks:
		var reg := region(_entry_spots(s[0], int(s.substr(1))))
		var list: Array = []
		for o: String in socks:
			if o != s and _exit_ok(o[0], int(o.substr(1)), reg):
				list.append(o)
		out[s] = list
	return out

## True when cell `to` (x, y) is within one cell of a cell reachable from socket `s`.
func reaches_cell(s: String, to: Vector2i) -> bool:
	var reg := region(_entry_spots(s[0], int(s.substr(1))))
	for dr in [0, 1]:
		for dx in [-1, 0, 1]:
			if reg.has(Vector2i(to.y + dr, to.x + dx)):
				return true
	return false
