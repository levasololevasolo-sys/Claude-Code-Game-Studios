## Look of a LevelRoom (GDD level-structure §3.3, §3.8; stage 1 "без красоты"):
## reuses TerrainArt's rim, platform and grain shader on the level grid.
## mode "fill": every solid cell of the level, earth darkening with depth
## (earth_fill shader: mottling, strata, pebbles, roots);
## "room": one room's lit rims on exposed tops, dark lips with hanging roots
## under overhangs, one-way platforms and bog water. The back walls of
## underground rooms are LevelBackdrop's cave shader. Visual only; LevelRoom
## owns collision.
class_name LevelArt
extends TerrainArt

var lr: LevelRoom
## LevelGen room dictionary ("room" mode).
var room: Dictionary = {}
var mode: String = "room"
## The level_backdrop.json block ("fill" mode: earth colours, optional earth_tex).
var earth: Dictionary = {}


func _ready() -> void:
	if mode == "room":
		_scree_pick(0)  # loaded here: first loaded inside _draw() a texture stays blank
		_water_tex()
	if edge.is_empty() and not earth.is_empty():
		edge = edge_set(earth)
	super._ready()
	if mode == "fill" and not earth.is_empty():
		material = earth_material(earth)
		if lr != null:
			_set_void(material as ShaderMaterial)
			_float_tex = _load_tex(String(earth.get("float_tex", "")))
			if _float_tex != null:
				# drawn on a child: this node's earth shader would repaint the art
				var n := Node2D.new()
				n.name = "FloatingRock"
				n.draw.connect(_draw_floats.bind(n))
				add_child(n)

## Painted underside of floating rock (level_backdrop.json float_tex, the
## island piece of the location's tile sheet; float_top = px from its top to
## its walking line). Null: the procedural cone (underside()).
var _float_tex: Texture2D

static func _load_tex(path: String) -> Texture2D:
	return load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null

## Air cells under floating shape `r` (at most 8).
func _air_below(r: Rect2i) -> int:
	var air := 0
	while air < 8 and r.end.y + air < lr.rows:
		for x in range(r.position.x, r.end.x):
			if lr.solid(Vector2i(x, r.end.y + air)):
				return air
		air += 1
	return air

## The island art under every floating shape: its body below the top cap,
## copies side by side across the shape's width (a little overhang) at about
## the earth's scale, as deep as the art's aspect allows and at most the air
## under it.
func _draw_floats(n: Node2D) -> void:
	var tw := float(_float_tex.get_width())
	var th := float(_float_tex.get_height())
	var s0 := float(earth.get("float_top", 0)) + (th - float(earth.get("float_top", 0))) * float(earth.get("float_skip", 0.3))
	for f: Dictionary in floating(lr):
		var r: Rect2i = f.rect
		var air := _air_below(r)
		if air < 1:
			continue
		var over := 6.0
		var w := r.size.x * lr.cell + over * 2.0
		var x0 := r.position.x * lr.cell - over
		var pieces := float_pieces(w, tw * float(earth.get("earth_tex_scale", 0.6)))
		for j in pieces.size():
			var pc: Vector2 = pieces[j]
			var flip := _hh(r.position.x + j, r.position.y) < 0.5
			# Bug 12 (location bugs 2026-12-08): the copies overlap into one
			# rocky underside, no deeper than float_max_h (squashed, not cut),
			# so no row of separate stones hangs under a long ledge.
			var h := minf(minf((th - s0) * pc.y / tw, air * lr.cell - 4.0), float(earth.get("float_max_h", 64.0)))
			var x := x0 + pc.x
			var dst := Rect2(x + (pc.y if flip else 0.0), r.end.y * lr.cell - 6.0, -pc.y if flip else pc.y, h + 6.0)
			n.draw_texture_rect_region(_float_tex, dst, Rect2(0, s0, tw, th - s0))

## Pieces of island art under a floating shape `w` px wide, art about `unit`
## px wide at the ground's scale: Vector2(x from the shape's left, width) per
## piece, as many as fit by width, each 35 % wider than its share and spread so
## the first starts at 0 and the last ends at `w` (neighbours overlap). Pure (tested).
static func float_pieces(w: float, unit: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var k := maxi(1, int(round(w / maxf(unit, 1.0))))
	if k == 1:
		out.append(Vector2(0.0, w))
		return out
	var pw := minf(w, w / k * 1.35)
	for j in k:
		out.append(Vector2((w - pw) * j / (k - 1), pw))
	return out

## Cells counted by void_depth(); deeper rock is all void colour.
const VOID_CAP: int = 8

## Depth of every grid cell into the rock, in cells (0 = open, 1 = rock face
## next to open space, capped at `cap`), row-major. 8-neighbour BFS from the
## open cells; `is_solid` takes a Vector2i. Pure, for the earth fade below.
static func void_depth(cols: int, rows: int, is_solid: Callable, cap: int = VOID_CAP) -> PackedByteArray:
	var d := PackedByteArray()
	d.resize(cols * rows)
	d.fill(cap)
	var q: Array[Vector2i] = []
	for y in rows:
		for x in cols:
			if not bool(is_solid.call(Vector2i(x, y))):
				d[y * cols + x] = 0
				q.append(Vector2i(x, y))
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		var nd := d[c.y * cols + c.x] + 1
		if nd >= cap:
			continue
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				var n := c + Vector2i(ox, oy)
				if n.x < 0 or n.y < 0 or n.x >= cols or n.y >= rows:
					continue
				if d[n.y * cols + n.x] > nd:
					d[n.y * cols + n.x] = nd
					q.append(n)
	return d

## Rock far from any room fades into the location's dark (QA: the camera
## showed a wall of the earth tile around short rooms). Data: earth_void_col,
## earth_void_near / earth_void_far (cells) in level_backdrop.json.
func _set_void(m: ShaderMaterial) -> void:
	if lr.cols <= 0 or lr.rows <= 0:
		return
	var d := void_depth(lr.cols, lr.rows, lr.solid)
	for i in d.size():
		d[i] = int(d[i] * 255 / VOID_CAP)
	var img := Image.create_from_data(lr.cols, lr.rows, false, Image.FORMAT_R8, d)
	m.set_shader_parameter("void_on", true)
	m.set_shader_parameter("void_tex", ImageTexture.create_from_image(img))
	m.set_shader_parameter("grid_px", Vector2(lr.cols * lr.cell, lr.rows * lr.cell))
	m.set_shader_parameter("void_cap", float(VOID_CAP))
	m.set_shader_parameter("void_near", float(earth.get("earth_void_near", 1.2)))
	m.set_shader_parameter("void_far", float(earth.get("earth_void_far", 4.0)))
	m.set_shader_parameter("void_col", Color(String(earth.get("earth_void_col", "#06080a"))))

## Rock drawn past the level grid's sides and bottom (px).
const BORDER_PX: float = 1600.0

## Widest floating slab (cells) that gets a rock underside.
const FLOAT_MAX_W: int = 40

const EARTH_SHADER: String = "res://assets/shaders/earth_fill.gdshader"

## The earth_fill material for a level_backdrop.json block.
static func earth_material(e: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(EARTH_SHADER) as Shader
	m.set_shader_parameter("stone", Color(String(e.get("stone", "#45534a"))))
	m.set_shader_parameter("strata", Color(String(e.get("strata", "#1c2620"))))
	m.set_shader_parameter("roots", Color(String(e.get("earth_roots", "#4a3d26"))))
	var tex := String(e.get("earth_tex", ""))
	if tex != "" and ResourceLoader.exists(tex):
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("earth_tex", load(tex) as Texture2D)
		m.set_shader_parameter("tex_scale", float(e.get("earth_tex_scale", 1.0)))
		m.set_shader_parameter("tint", Color(String(e.get("earth_tint", "#ffffff"))))
		m.set_shader_parameter("recolor", float(e.get("earth_recolor", 0.0)))
	return m

func _depth_k(y: float) -> float:
	return clampf(y / maxf(1.0, lr.rows * lr.cell), 0.0, 1.0)

func _draw() -> void:
	if lr == null:
		return
	match mode:
		"fill":
			_draw_fill()
		_:
			_draw_room()

func _draw_fill() -> void:
	var top := Color(String(earth.get("earth_hi", t.get("solid", "#2a3530"))))
	var deep := Color(String(earth.get("earth_lo", t.get("body_bottom", "#0e1512"))))
	if material is ShaderMaterial and bool((material as ShaderMaterial).get_shader_parameter("use_tex")):
		# painted earth: a grey ramp that only darkens it with depth
		top = Color.WHITE
		deep = Color(1, 1, 1).darkened(float(earth.get("earth_tex_dark", 0.55)))
	for r: Rect2 in lr.layout.get("solids", []):
		var k := _depth_k(r.position.y) * 0.8
		draw_rect(r, top.lerp(deep, k))
	# Rock past the grid's sides and bottom (stub hunt 2026-12-01 Н8: the
	# camera showed a flat colour field beyond the level): from each side's
	# topmost rock down, and under the whole level.
	var c := lr.cell
	var gw := lr.cols * c
	var gh := lr.rows * c
	var m := BORDER_PX
	for side: int in [0, lr.cols - 1]:
		var y0 := lr.rows
		for y in lr.rows:
			if lr.solid(Vector2i(side, y)):
				y0 = y
				break
		var bx := -m if side == 0 else gw
		draw_rect(Rect2(bx, y0 * c, m, gh - y0 * c), deep)
	draw_rect(Rect2(-m, gh, gw + m * 2.0, m), deep)
	# Slopes on the low steps (LevelRoom.find_ramps), in the same earth.
	for rp: Dictionary in lr.ramps:
		var pts := PackedVector2Array()
		for q: Vector2 in rp.pts:
			pts.append(q * lr.cell)
		draw_colored_polygon(pts, top.lerp(deep, _depth_k(pts[0].y) * 0.8))
	# Cliff faces broken into a natural, uneven edge instead of a cut wall.
	for f: Dictionary in faces_of(lr):
		draw_colored_polygon(face_poly(f, lr.cell), top.lerp(deep, _depth_k(float(f.y0) * lr.cell) * 0.8))
	# Rock hanging in the air (owner 2026-12-01: floating earth columns read as
	# cut blocks): a ragged rock cone tapers away under it, ink-edged.
	var ink := Color(String(earth.get("float_ink", "#0e0a08")))
	for f: Dictionary in floating(lr) if _float_tex == null else []:
		var r: Rect2i = f.rect
		var air := _air_below(r)
		if air < 1:
			continue
		var pts := underside(r, lr.cell, r.position.x * 31 + r.position.y, air * lr.cell - 6.0)
		var col := top.lerp(deep, _depth_k(pts[0].y) * 0.8 + 0.15)
		var rim := pts.duplicate()
		draw_colored_polygon(pts, col)
		draw_polyline(rim, ink, 4.0)

## Free-standing rock with open air under it (ElevationDress.find shapes whose
## bottom is open): floating islands, columns in the air, rock hanging from a
## ceiling. Returns those shape dictionaries.
static func floating(l: LevelRoom) -> Array:
	return ElevationDress.find(l.cols, l.rows, l.solid, ElevationDress.PILLAR_MAX_W, FLOAT_MAX_W).filter(func(s: Dictionary) -> bool: return bool(s.bottom_open))

## The ragged, tapering rock under a floating shape `r` (cells, cell px `c`):
## from the shape's bottom-left corner down to a tip near the middle and back
## up to the bottom-right corner, `depth` = 0.8 x the width (50..220 px, at
## most `max_depth`). Deterministic by `seed_i`. Pure (tested).
static func underside(r: Rect2i, c: float, seed_i: int, max_depth: float = INF) -> PackedVector2Array:
	var x0 := r.position.x * c
	var x1 := r.end.x * c
	var y := r.end.y * c
	var w := x1 - x0
	var depth := minf(clampf(w * 0.8, 50.0, 220.0), max_depth)
	var tip_x := x0 + w * (0.42 + 0.16 * _hh(seed_i, 1))
	var pts := PackedVector2Array([Vector2(x0, y - 2.0)])
	var n := 7
	for i in range(1, n):
		var u := float(i) / n
		var px := lerpf(x0, tip_x, u) + (_hh(seed_i, i + 10) - 0.5) * w * 0.08
		var py := y + depth * pow(u, 1.3) * (0.85 + 0.3 * _hh(seed_i, i + 20))
		pts.append(Vector2(px, py))
	pts.append(Vector2(tip_x, y + depth))
	for i in range(n - 1, 0, -1):
		var u := float(i) / n
		var px := lerpf(x1, tip_x, u) + (_hh(seed_i, i + 30) - 0.5) * w * 0.08
		var py := y + depth * pow(u, 1.3) * (0.85 + 0.3 * _hh(seed_i, i + 40))
		pts.append(Vector2(px, py))
	pts.append(Vector2(x1, y - 2.0))
	return pts

static func _hh(a: int, b: int) -> float:
	var v := (a * 73856093) ^ (b * 19349663)
	v = (v ^ (v >> 13)) * 1274126177
	return float(v & 0xffff) / 65535.0

## Exposed side faces of the rock: runs of `#` cells with open air on side
## `side` (not a ramp's air). [{x (cell column of the rock), side, y0, y1
## (cell rows, y1 exclusive), top_open (the run's top cell has air above)}].
static func faces(l: LevelRoom) -> Array:
	var out: Array = []
	for x in l.cols:
		for side: int in [-1, 1]:
			var y := 0
			while y < l.rows:
				if _face_cell(l, x, y, side):
					var y0 := y
					while y < l.rows and _face_cell(l, x, y, side):
						y += 1
					out.append({ "x": x, "side": side, "y0": y0, "y1": y, "top_open": not l.solid(Vector2i(x, y0 - 1)) })
				else:
					y += 1
	return out

## faces(`l`) computed once per level and kept on it: every room's LevelArt
## draws only its own faces, and each _draw scanning the whole grid again made
## the first frame after the gate hang for seconds on a 40-50 room level (hang
## of 2026-12-02 «зайти в Навь»). The grid does not change after the build.
static func faces_of(l: LevelRoom) -> Array:
	if not l.has_meta(&"art_faces"):
		l.set_meta(&"art_faces", faces(l))
	return l.get_meta(&"art_faces")

static func _face_cell(l: LevelRoom, x: int, y: int, side: int) -> bool:
	var n := Vector2i(x + side, y)
	return l.at(Vector2i(x, y)) == "#" and not l.solid(n) and not l.ramp_cells.has(n) and n.x >= 0 and n.x < l.cols

## The uneven edge of face `f` (faces()) in world px: the rock bulges up to
## ~10 px into the air and back, by a hash of the cell, so no two faces match.
static func face_poly(f: Dictionary, c: float) -> PackedVector2Array:
	var side := int(f.side)
	var fx := (int(f.x) + (1 if side > 0 else 0)) * c
	var ya := int(f.y0) * c
	var yb := int(f.y1) * c
	var pts := PackedVector2Array([Vector2(fx, ya)])
	var n := maxi(2, int((yb - ya) / 11.0))
	for i in range(1, n):
		var y := ya + (yb - ya) * i / n
		var u := fposmod(sin(float(int(f.x) * 12.9898 + y * 0.0781 + side * 3.1)) * 43758.5453, 1.0)
		var bulge := 2.0 + u * 9.0
		if i == 1 and bool(f.top_open):
			bulge += 4.0  # sod and roots lip over the top
		pts.append(Vector2(fx + side * bulge, y))
	pts.append(Vector2(fx, yb))
	return pts

func _room_cells() -> Rect2i:
	return Rect2i(int(room.x) * lr.mw, int(room.y) * lr.mh, int(room.w) * lr.mw, int(room.h) * lr.mh)

func _draw_room() -> void:
	var rc := _room_cells()
	var c := lr.cell
	var seed_i := int(room.i) * 977
	# Lit rims on exposed tops and dark lips under overhangs.
	for y in range(rc.position.y, rc.end.y):
		var x := rc.position.x
		while x < rc.end.x:
			var ch := lr.at(Vector2i(x, y))
			var top_open := _top_open(x, y)
			if top_open:
				var x0 := x
				while x < rc.end.x and _top_open(x, y):
					x += 1
				_rim(x0 * c - 2.0, x * c + 2.0, y * c, seed_i + y * 131 + x0)
			else:
				x += 1
		x = rc.position.x
		while x < rc.end.x:
			var under := lr.at(Vector2i(x, y)) == "#" and y + 1 < lr.rows and not lr.solid(Vector2i(x, y + 1))
			if under:
				var x0 := x
				while x < rc.end.x and lr.at(Vector2i(x, y)) == "#" and not lr.solid(Vector2i(x, y + 1)):
					x += 1
				_lip(x0 * c, x * c, (y + 1) * c, seed_i + y * 17 + x0)
			else:
				x += 1
	# Side shading of exposed walls.
	for y in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			if lr.at(Vector2i(x, y)) != "#":
				continue
			if not lr.solid(Vector2i(x + 1, y)) and not lr.ramp_cells.has(Vector2i(x + 1, y)):
				draw_rect(Rect2((x + 1) * c - 6.0, y * c, 6.0, c), Color(0, 0, 0, 0.3))
			if not lr.solid(Vector2i(x - 1, y)) and not lr.ramp_cells.has(Vector2i(x - 1, y)):
				draw_rect(Rect2(x * c, y * c, 5.0, c), Color(1, 1, 1, 0.04))
	# Slopes: the sod rim runs down them.
	for rp: Dictionary in lr.ramps:
		var a: Vector2 = (rp.pts[0] as Vector2) * c
		var b: Vector2 = (rp.pts[1] as Vector2) * c
		if rc.has_point(Vector2i((rp.cells[0] as Vector2i))):
			_rim_slope(a, b, seed_i + int(a.x))
	# Cliffs: grass and roots hanging over the top, scree at the foot.
	for f: Dictionary in LevelArt.faces_of(lr):
		if not rc.has_point(Vector2i(int(f.x), int(f.y0))):
			continue
		_cliff_dress(f, c, seed_i + int(f.x) * 7 + int(f.y0))
	# One-way platforms (mostki and bog hummocks) and bog water.
	var k := 0
	for y in range(rc.position.y, rc.end.y):
		var x := rc.position.x
		while x < rc.end.x:
			var ch := lr.at(Vector2i(x, y))
			if ch == "=" or ch == "B":
				var x0 := x
				while x < rc.end.x and lr.at(Vector2i(x, y)) == ch:
					x += 1
				# owner 2026-11-30: the grey half-disc hummocks read as a stub;
				# with painted tiles a hummock is the location's ledge (plat.webp)
				if ch == "B" and not tiles.is_empty():
					_plat_tex(Vector3(x0 * c, y * c, (x - x0) * c))
				elif ch == "B":
					_hummock(Vector2((x0 + x) * 0.5 * c, y * c), (x - x0) * c)
				else:
					_plat(Vector3(x0 * c, y * c, (x - x0) * c), seed_i + k)
				k += 1
			elif ch == "~":
				var x0 := x
				while x < rc.end.x and lr.at(Vector2i(x, y)) == "~":
					x += 1
				_water(Rect2(x0 * c, y * c + 6.0, (x - x0) * c, c - 6.0), seed_i + x0)
			else:
				x += 1

func _top_open(x: int, y: int) -> bool:
	return lr.at(Vector2i(x, y)) == "#" and not lr.solid(Vector2i(x, y - 1)) and lr.at(Vector2i(x, y - 1)) != "S" and not lr.ramp_cells.has(Vector2i(x, y - 1))

## The top rim drawn along a slope from `a` (top) to `b` (foot), world px: the
## painted strip turned to the slope when there is one, else the drawn sod.
func _rim_slope(a: Vector2, b: Vector2, s: int) -> void:
	var d := b - a
	var ang := d.angle() if d.x > 0.0 else (a - b).angle()
	var p0 := a if d.x > 0.0 else b
	var ln := d.length()
	if not tiles.is_empty():
		var tex: Texture2D = tiles.top
		var sc: float = tiles.top_scale
		var w := ln / sc
		draw_set_transform_matrix(Transform2D(ang, p0) * Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(0.0, -float(tiles.top_surface) * sc)))
		var off := fposmod(p0.x / sc, float(tex.get_width()))
		draw_texture_rect_region(tex, Rect2(0, 0, w, tex.get_height()), Rect2(off, 0, w, tex.get_height()))
		draw_set_transform(Vector2.ZERO)
		return
	draw_set_transform(p0, ang, Vector2.ONE)
	_rim(-2.0, ln + 2.0, 0.0, s)
	draw_set_transform(Vector2.ZERO)

## Natural cliff `f` (LevelArt.faces): sod and roots over its top edge when the
## top is open, a scree of stones on the floor at its foot when it is 2+ cells
## tall and stands on ground.
func _cliff_dress(f: Dictionary, c: float, s: int) -> void:
	var side := int(f.side)
	var fx := (int(f.x) + (1 if side > 0 else 0)) * c
	var tall := int(f.y1) - int(f.y0)
	if bool(f.top_open):
		var hang := _c("hang", "#3f5a32")
		var rim := _c("rim", "#5f6b3c")
		var ty := int(f.y0) * c
		# a tuft of sod rolling over the edge
		draw_colored_polygon(PackedVector2Array([Vector2(fx - side * 10.0, ty - 2.0), Vector2(fx + side * 9.0, ty + 1.0),
			Vector2(fx + side * 6.0, ty + 9.0 + _h(s, 31) * 6.0), Vector2(fx - side * 4.0, ty + 8.0)]), rim)
		for i in 2 + int(_h(s, 32) * 3.0):
			var hx := fx + side * (1.0 + _h(s + i, 33) * 7.0)
			var hl := 10.0 + pow(_h(s + i, 34), 1.4) * minf(60.0, tall * c * 0.6)
			_strand(Vector2(hx, ty + 4.0), hl * (0.6 if icy() else 1.0), side * (2.0 + _h(s + i, 35) * 5.0), 1.2 + _h(s + i, 36) * 1.6, hang, icy())
	var foot := Vector2i(int(f.x) + side, int(f.y1))
	if tall >= 2 and lr.solid(foot) and not lr.solid(foot - Vector2i(0, 1)):
		var fy := int(f.y1) * c
		var scree := _scree_pick(s)
		if scree != null:
			# texture audit 2026-12-08: the grey discs read as a stub; a painted
			# heap of the location's stones (level_backdrop.json scree_tex)
			var sw := (40.0 + minf(tall, 5) * 14.0) * float(earth.get("scree_scale", 1.0))
			var sh := sw * scree.get_height() / float(scree.get_width())
			var x0 := fx - side * sw * 0.12
			draw_texture_rect(scree, Rect2(Vector2(x0, fy - sh + 3.0), Vector2(sw * side, sh)), false)
			return
		var stone := _c("solid", "#2a3530").lightened(0.18)
		var w := 26.0 + minf(tall, 5) * 8.0
		var hgt := 8.0 + minf(tall, 5) * 4.0
		draw_colored_polygon(PackedVector2Array([Vector2(fx, fy), Vector2(fx, fy - hgt), Vector2(fx + side * w * 0.4, fy - hgt * 0.45), Vector2(fx + side * w, fy)]), stone.darkened(0.25))
		for i in 4:
			var px := fx + side * (4.0 + _h(s + i, 41) * w * 0.85)
			var r := 3.0 + _h(s + i, 42) * 5.0
			draw_circle(Vector2(px, fy - r * 0.6), r, stone.lerp(Color(0.5, 0.5, 0.45), _h(s + i, 43) * 0.3))

var _screes: Array[Texture2D] = []
var _screes_read: bool = false

## One painted scree heap of this location (level_backdrop.json "scree_tex"),
## picked by seed `s`; null when the location has none (the drawn discs).
func _scree_pick(s: int) -> Texture2D:
	if not _screes_read:
		_screes_read = true
		for p: Variant in earth.get("scree_tex", []):
			var t := _load_tex(String(p))
			if t != null:
				_screes.append(t)
	if _screes.is_empty():
		return null
	return _screes[absi(s * 7 + 3) % _screes.size()]

var _wt: Texture2D
var _wt_read: bool = false

## The painted water of this location (level_backdrop.json "water_tex"), null = drawn.
func _water_tex() -> Texture2D:
	if not _wt_read:
		_wt_read = true
		_wt = _load_tex(String(earth.get("water_tex", "")))
	return _wt

## Dark lip and hanging roots under an overhang at height y.
func _lip(x0: float, x1: float, y: float, s: int) -> void:
	draw_rect(Rect2(x0, y - 6.0, x1 - x0, 6.0), Color(0, 0, 0, 0.35))
	var hang := _c("hang", "#3f5a32")
	var n := int((x1 - x0) / 26.0)
	for i in n:
		if _h(s + i, 11) < 0.45:
			var hx := x0 + 10.0 + i * 26.0 + _h(s + i, 12) * 10.0
			var hl := 10.0 + pow(_h(s + i, 13), 1.5) * 46.0
			_strand(Vector2(hx, y - 2.0), hl * (0.6 if icy() else 1.0), 0.0 if icy() else (_h(s + i, 14) - 0.5) * 8.0, 1.5 + _h(s + i, 15) * 1.5, hang, icy())

## Standing water in a hollow `r` (its top at the rim, a few px under the
## banks): owner 2026-12-01, the old near-black fill read as an empty dip.
func _water(r: Rect2, s: int) -> void:
	var wt := _water_tex()
	if wt != null:
		# texture audit 2026-12-08: painted bog water (level_backdrop.json
		# water_tex, tinted by water_mod) instead of the flat teal box
		var k := r.size.y / float(wt.get_height())
		var tw := wt.get_width() * k
		var mod := Color(String(earth.get("water_mod", "#ffffff")))
		var x := r.position.x - fposmod(r.position.x, tw)
		while x < r.end.x:
			var x0 := maxf(x, r.position.x)
			var x1 := minf(x + tw, r.end.x)
			draw_texture_rect_region(wt, Rect2(x0, r.position.y - 4.0, x1 - x0, r.size.y + 4.0),
				Rect2((x0 - x) / k, 0.0, (x1 - x0) / k, wt.get_height()), mod)
			x += tw
		return
	draw_rect(r, Color("#1f5a52", 0.78))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.55), Vector2(r.size.x, r.size.y * 0.45)), Color("#0f2e2a", 0.5))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0)), Color("#9fd6c0", 0.75))
	for i in int(r.size.x / 30.0):
		if _h(s + i, 21) < 0.5:
			var px := r.position.x + i * 30.0 + _h(s + i, 22) * 20.0
			draw_line(Vector2(px, r.position.y + 8.0), Vector2(px + 14.0, r.position.y + 8.0), Color("#c8eadc", 0.45), 1.5)

## A bog hummock (Болотница's spot): a mossy mound that holds like mostki.
func _hummock(top: Vector2, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		pts.append(top + Vector2(cos(a) * w * 0.55, -sin(a) * 26.0 + 4.0))
	draw_colored_polygon(pts, _c("plat", "#4a4a38").darkened(0.1))
	draw_polyline(PackedVector2Array([top + Vector2(-w * 0.5, 2), top + Vector2(0, -3), top + Vector2(w * 0.5, 2)]), _c("rim_light", "#7d9a5a"), 3.0)
