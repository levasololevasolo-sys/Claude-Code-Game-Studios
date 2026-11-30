## A house the hero walks into (level review LR-9, GDD level-structure §3.3 "h /
## d / r"): one per connected run of `h` (inside) and `d` (wall with a doorway)
## cells of the level grid, with the `r` roof rows over it. Drawn as a plane
## behind the actors:
##   * the interior art (stove, polati, bench) fills the h/d box;
##   * the location's facade art covers the house and its roof; while the hero
##     stands inside the h/d box it fades to `inside_alpha` in `fade_s` seconds,
##     and back when he leaves, so the interior and whoever waits in it show;
##   * the facade's windows glow warm (#FF9A3C rim, #FFB060 core) over the
##     night, and a soft warm light fills the room once it is open;
##   * a house lower than `min_rows` (a lean-to) gets a log back wall and plank
##     roof drawn instead of a facade.
## The roof `r` cells are one-way platforms (LevelRoom._oneway), so the roof is
## a ledge. Art and look values: assets/data/izba_art.json (izba_art.py). Visual
## only.
class_name IzbaHouse
extends Node2D

const DATA_PATH: String = "res://assets/data/izba_art.json"

## Box of the h/d cells (grid cells).
var house: Rect2i
## Box of the r cells over it (size 0 when there is no roof).
var roof: Rect2i
## Room template id (its prefix picks the facade art).
var room_id: String = ""
var cell: float = 40.0
## Returns the hero's world position (or Vector2.INF when there is none).
var hero_pos: Callable
## izba_art.json (art entries and "look").
var data: Dictionary = {}

var _facade: Texture2D
var _facade_key: String = ""
var _interior: Texture2D
var _alpha: float = 1.0
var _t: float = 0.0
var _glow: Node2D

## Houses of a level grid: [{house: Rect2i, roof: Rect2i}] for every
## 4-connected run of `h`/`d` cells, with the `r` cells that sit over it (the
## roof rows straight above, as far as they run). Pure (tested).
static func regions(g: PackedStringArray) -> Array:
	var out: Array = []
	var seen := {}
	var rows := g.size()
	for y in rows:
		for x in g[y].length():
			var c := Vector2i(x, y)
			if seen.has(c) or not "hd".contains(g[y][x]):
				continue
			var lo := c
			var hi := c
			var q: Array[Vector2i] = [c]
			seen[c] = true
			while not q.is_empty():
				var p: Vector2i = q.pop_back()
				lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
				hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n := p + d
					if n.y < 0 or n.y >= rows or n.x < 0 or n.x >= g[n.y].length() or seen.has(n):
						continue
					if "hd".contains(g[n.y][n.x]):
						seen[n] = true
						q.append(n)
			var box := Rect2i(lo, hi - lo + Vector2i.ONE)
			out.append({ "house": box, "roof": _roof_over(g, box) })
	return out

## The r cells over house box `box`: rows of `r` straight above it (each row
## touching the columns of the row below it), merged into one box.
static func _roof_over(g: PackedStringArray, box: Rect2i) -> Rect2i:
	var x0 := box.position.x
	var x1 := box.end.x - 1
	var y := box.position.y - 1
	var top := -1
	var lo := 1 << 20
	var hi := -1
	while y >= 0:
		var line := g[y]
		var found := false
		var nlo := 1 << 20
		var nhi := -1
		for x in range(maxi(0, x0 - 2), mini(line.length(), x1 + 3)):
			if line[x] == "r":
				found = true
				nlo = mini(nlo, x)
				nhi = maxi(nhi, x)
		if not found:
			break
		# follow the run of r out to its ends on this row
		while nlo > 0 and line[nlo - 1] == "r":
			nlo -= 1
		while nhi < line.length() - 1 and line[nhi + 1] == "r":
			nhi += 1
		lo = mini(lo, nlo)
		hi = maxi(hi, nhi)
		top = y
		x0 = nlo
		x1 = nhi
		y -= 1
	if top < 0:
		return Rect2i()
	return Rect2i(lo, top, hi - lo + 1, box.position.y - top)

## Where a texture of size `tex` goes over `target` (world px): bottom-centred,
## as wide as the target; its height follows the target but the art is never
## squashed or stretched more than `max_skew` against its own aspect. Pure.
static func fit_rect(tex: Vector2, target: Rect2, max_skew: float = 1.25) -> Rect2:
	if tex.x <= 0.0 or tex.y <= 0.0:
		return target
	var sx := target.size.x / tex.x
	var sy := clampf(target.size.y / tex.y, sx / max_skew, sx * max_skew)
	var size := Vector2(target.size.x, tex.y * sy)
	return Rect2(Vector2(target.position.x, target.end.y - size.y), size)

## The facade alpha one frame on: toward `inside_a` while the hero is inside,
## toward 1 when he is out, over `fade_s` seconds. Pure.
static func step_alpha(a: float, inside: bool, dt: float, fade_s: float, inside_a: float) -> float:
	var goal := inside_a if inside else 1.0
	var rate := (1.0 - inside_a) / maxf(fade_s, 0.001)
	return move_toward(a, goal, rate * dt)

## Builds one IzbaHouse per house of LevelRoom `lr` and adds them to it.
static func attach(lr: LevelRoom) -> Array:
	var out: Array = []
	var regs := regions(lr.grid)
	if regs.is_empty():
		return out
	var d := load_data()
	for reg: Dictionary in regs:
		var h := IzbaHouse.new()
		h.house = reg.house
		h.roof = reg.roof
		h.cell = lr.cell
		h.data = d
		var box: Rect2i = reg.house
		var ri := lr.room_at((Vector2(box.get_center()) + Vector2(0.5, 0.5)) * lr.cell)
		for room: Dictionary in lr.level.get("rooms", []):
			if int(room.i) == ri:
				h.room_id = String(room.id)
		h.hero_pos = func() -> Vector2:
			var w := lr.get_parent() as World
			if w != null and is_instance_valid(w.player):
				return w.player.global_position
			return Vector2.INF
		lr.add_child(h)
		out.append(h)
	return out

static func load_data() -> Dictionary:
	if not FileAccess.file_exists(DATA_PATH):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return v if v is Dictionary else {}

func _look() -> Dictionary:
	return data.get("look", {})

func _ready() -> void:
	z_index = -1
	var look := _look()
	var prefix := room_id.get_slice("_", 0)
	_facade_key = String((look.get("loc_art", {}) as Dictionary).get(prefix, ""))
	if house.size.y >= int(look.get("min_rows", 3)):
		_facade = _tex(_facade_key)
		_interior = _tex(String(look.get("interior", "")))
	# Window glow over the night (the Darkness layer would swallow it).
	_glow = Node2D.new()
	_glow.z_as_relative = false
	_glow.z_index = Darkness.Z + 1
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = mat
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

func _tex(k: String) -> Texture2D:
	var e: Dictionary = data.get(k, {})
	var p := String(e.get("tex", ""))
	if p == "" or not ResourceLoader.exists(p):
		return null
	return load(p) as Texture2D

## True when feet point `p` (world px) is inside the house box: the feet
## stand on the floor under it, so the point is taken half a cell up.
func is_inside(p: Vector2) -> bool:
	return _house_px().has_point(p - Vector2(0, cell * 0.5))

func _house_px() -> Rect2:
	return Rect2(Vector2(house.position) * cell, Vector2(house.size) * cell)

## The facade's box: house and roof, half a cell of eaves each side.
func facade_rect() -> Rect2:
	var hb := _house_px()
	var top := hb.position.y
	var x0 := hb.position.x
	var x1 := hb.end.x
	if roof.size.x > 0:
		top = roof.position.y * cell - cell * 0.5
		x0 = minf(x0, roof.position.x * cell)
		x1 = maxf(x1, roof.end.x * cell)
	var target := Rect2(x0 - cell * 0.5, top, x1 - x0 + cell, hb.end.y - top)
	if _facade == null:
		return target
	return fit_rect(_facade.get_size(), target)

func _process(dt: float) -> void:
	_t += dt
	var look := _look()
	var p: Vector2 = hero_pos.call() if hero_pos.is_valid() else Vector2.INF
	var inside := p != Vector2.INF and is_inside(p)
	var na := step_alpha(_alpha, inside, dt, float(look.get("fade_s", 0.3)), float(look.get("inside_alpha", 0.12)))
	if not is_equal_approx(na, _alpha):
		_alpha = na
		queue_redraw()
	_glow.queue_redraw()

func _draw() -> void:
	var hb := _house_px()
	if _facade == null:
		_draw_shed(hb)
		return
	if _alpha < 0.999:
		_draw_interior(hb)
	draw_texture_rect(_facade, facade_rect(), false, Color(1, 1, 1, _alpha))

func _draw_interior(hb: Rect2) -> void:
	var open := 1.0 - _alpha
	if _interior == null:
		draw_rect(hb, Color(0.16, 0.1, 0.07, open))
		return
	# cover the box: as wide as the house, squashed at most to 0.75 of the
	# art's height, cut from the top (floor, stove mouth and bench stay)
	var ts := _interior.get_size()
	var sx := hb.size.x / ts.x
	var sy := maxf(hb.size.y / ts.y, sx * 0.75)
	var src_h := minf(ts.y, hb.size.y / sy)
	var src := Rect2(0, ts.y - src_h, ts.x, src_h)
	draw_texture_rect_region(_interior, hb, src, Color(1, 1, 1, open))

## A lean-to: dark log back wall and a plank roof over the r row.
func _draw_shed(hb: Rect2) -> void:
	draw_rect(hb, Color("#2a1d16"))
	var y := hb.position.y + 6.0
	while y < hb.end.y:
		draw_line(Vector2(hb.position.x, y), Vector2(hb.end.x, y), Color("#1a120d"), 3.0)
		y += 14.0
	if roof.size.x > 0:
		var rr := Rect2(Vector2(roof.position) * cell, Vector2(roof.size.x * cell, cell * 0.45))
		draw_rect(rr, Color("#4a3426"))
		draw_rect(Rect2(rr.position + Vector2(0, rr.size.y - 4.0), Vector2(rr.size.x, 4.0)), Color("#20160f"))

func _draw_glow() -> void:
	var look := _look()
	var rim := Color(String(look.get("window", "#FF9A3C")))
	var core := Color(String(look.get("core", "#FFB060")))
	var ga := float(look.get("glow_a", 0.55))
	var flick := 0.9 + 0.1 * sin(_t * 3.1 + house.position.x) * sin(_t * 1.7)
	if _facade != null and _alpha > 0.05:
		var fr := facade_rect()
		for w: Array in (data.get(_facade_key, {}) as Dictionary).get("windows", []):
			var c := fr.position + Vector2(float(w[0]) * fr.size.x, float(w[1]) * fr.size.y)
			var r := maxf(float(w[2]) * fr.size.x, float(w[3]) * fr.size.y) * 0.5
			var a := ga * _alpha * flick
			for i in 8:
				_glow.draw_circle(c, r * (3.0 - i * 0.3), Color(rim, a * 0.035 * (i + 1) * 0.5))
			_glow.draw_rect(Rect2(c - Vector2(float(w[2]) * fr.size.x, float(w[3]) * fr.size.y) * 0.35,
				Vector2(float(w[2]) * fr.size.x, float(w[3]) * fr.size.y) * 0.7), Color(core, a * 0.5))
	# the warm room once it is open
	var open := 1.0 - _alpha
	if open > 0.02 or _facade == null:
		var hb := _house_px()
		var k := open if _facade != null else 0.5
		var ra := float(look.get("room_glow_a", 0.35)) * k * flick
		# warm light kept inside the walls: nested boxes, brightest low by the stove
		for i in 6:
			var inset := Vector2(hb.size.x * 0.06, hb.size.y * 0.08) * i
			var box := Rect2(hb.position + inset, hb.size - inset * 2.0)
			box.position.y += inset.y * 0.6
			_glow.draw_rect(box, Color(core, ra * 0.05))
