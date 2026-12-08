## A house the hero walks into (level review LR-9, GDD level-structure §3.8.9
## "h / d / r"): one per connected run of `h` (inside) and `d` (wall with a
## door) cells of the level grid, with the `r` roof rows over it.
##   * Outside, the location's facade art stands behind the actors as a
##     background house the hero walks past; its windows glow warm (#FF9A3C
##     rim, #FFB060 core) over the night.
##   * At the facade's drawn door (izba_art.json `door`, a fraction of the art
##     width) the hero sees "E — войти"; the interact button fades the screen to
##     black (`fade_s`) and back in on the interior: the stove-room art fills the
##     house box, a warm light fills it, the world outside the walls is dimmed
##     (`outside_dim`) under a log frame, and the `d` walls and the ceiling turn
##     solid, so the room reads as a cutaway, not as a missing roof. "E — выйти"
##     at the same door takes him back out the same way; falling out of the
##     room (a cellar hole) takes him out too.
##   * A house lower than `min_rows` (a lean-to) is open: a log back wall and a
##     plank roof, no door.
## The roof `r` cells are one-way platforms (LevelRoom._oneway): the roof is a
## ledge. Art and look values: assets/data/izba_art.json (izba_art.py).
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
## Columns of the door walls (`d` cells), grid x.
var doors: Array = []
## Returns the hero (Player) or null.
var get_player: Callable
## izba_art.json (art entries and "look").
var data: Dictionary = {}

var _facade: Texture2D
var _facade_key: String = ""
var _interior: Texture2D
## The same house in a cutaway (izba-interiors-ORDER.md), laid on the facade's
## spot while inside; null until the art is in.
var _cutaway: Texture2D
var _alpha: float = 1.0
var _t: float = 0.0
var _glow: Node2D
var _dim: Node2D
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
## The hero is inside (the interior is shown).
var inside: bool = false
## Fade: 0 none, 1 going black, 2 coming back; _fade_in: the inside state at
## full black.
var _phase: int = 0
var _fade_k: float = 0.0

## True while an izba fade is dark anywhere under the tree of `n` (the pause
## menu waits: the fade layer 90 draws over it, visual audit LY-02).
static func fading(n: Node) -> bool:
	if not n.is_inside_tree():
		return false
	for h: Node in n.get_tree().get_nodes_in_group(&"izba_house"):
		if h is IzbaHouse and (h as IzbaHouse)._fade_k > 0.0:
			return true
	return false
var _fade_in: bool = false
## Prompt over the door the hero stands at ("" = none).
var prompt: String = ""
var _walls: Array = []
## The front ledges the hero climbs by (window sills and frame tops): one-way,
## off while he is inside (they belong to the facade, not the room).
var _ledges: Array = []
## The walkable roof: one-way segments on the facade's painted roof line.
var roof_line: PackedVector2Array = PackedVector2Array()
var _prompt_at: Vector2 = Vector2.ZERO

## Houses of a level grid: [{house: Rect2i, roof: Rect2i, doors: [x]}] for every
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
			var doors: Array = []
			for dx in range(box.position.x, box.end.x):
				for dy in range(box.position.y, box.end.y):
					if g[dy][dx] == "d":
						doors.append(dx)
						break
			out.append({ "house": box, "roof": _roof_over(g, box), "doors": doors })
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

## True when feet point `p` (world px) stands at the door whose centre is
## world x `door_x`: within `reach` px of it and on the house's bottom rows of
## box `box` (grid cells, cell size `c`). Pure (tested).
static func at_door(box: Rect2i, door_x: float, p: Vector2, c: float, reach: float = 40.0) -> bool:
	return absf(p.x - door_x) <= reach and p.y >= (box.end.y - 2) * c and p.y <= box.end.y * c + c * 0.5

## World x for a chest at `x` near a door at `door`: unchanged when it already
## stands `clear` px off; else `clear` px to its own side of the door (left
## when on it), then the other side, each only inside [lo, hi] and where
## `free` (x -> bool) says it can stand; unchanged when neither fits. Pure (tested).
static func clear_of_door(x: float, door: float, lo: float, hi: float, clear: float, free: Callable) -> float:
	if absf(x - door) >= clear:
		return x
	var side := 1.0 if x > door else -1.0
	for s: float in [side, -side]:
		var nx := door + s * clear
		if nx >= lo and nx <= hi and bool(free.call(nx)):
			return nx
	return x

## Chest feet point `p` moved clear of this house's door (LR-9: the chest's
## «E — открыть» must not sit on «E — войти»); `lr` checks the new spot's
## floor. Points outside the house, and houses without a door, stay put.
func clear_spot(p: Vector2, lr: LevelRoom) -> Vector2:
	var hb := _house_px()
	if _facade == null or not hb.grow(cell * 0.5).has_point(p - Vector2(0, 4)):
		return p
	var clear := float(_look().get("chest_clear", 160.0))
	var free := func(nx: float) -> bool:
		var c := lr.cell_of(Vector2(nx, p.y - 4.0))
		return not lr.solid(c) and lr.floor_cell(c + Vector2i(0, 1))
	return Vector2(clear_of_door(p.x, door_x(), hb.position.x + cell, hb.end.x - cell, clear, free), p.y)

## World points of a roof line `line` ([[x, y]] fractions of the facade art,
## izba_art.json `roof`) on the facade drawn in `fr`. Pure (tested).
static func roof_points(line: Array, fr: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Variant in line:
		var a := q as Array
		if a == null or a.size() < 2:
			continue
		out.append(fr.position + Vector2(float(a[0]) * fr.size.x, float(a[1]) * fr.size.y))
	return out

## The ledges the hero climbs to the roof by (owner 2026-12-08: up by the
## windows): per window [cx, cy, w, h] (fractions of the art drawn in `fr`) its
## sill and the top of its frame, `look` ledge_w times the window wide at
## ledge_sill / ledge_top window heights from its centre. Pure (tested).
static func climb_rects(windows: Array, fr: Rect2, look: Dictionary) -> Array:
	var out: Array = []
	var kw := float(look.get("ledge_w", 1.6))
	for w: Variant in windows:
		var a := w as Array
		if a == null or a.size() < 4:
			continue
		var cx := fr.position.x + float(a[0]) * fr.size.x
		var cy := fr.position.y + float(a[1]) * fr.size.y
		var ww := float(a[2]) * fr.size.x * kw
		var wh := float(a[3]) * fr.size.y
		for k: float in [float(look.get("ledge_sill", 0.6)), float(look.get("ledge_top", -0.75))]:
			out.append(Rect2(cx - ww * 0.5, cy + wh * k, ww, 10.0))
	return out

## Cells of the `r` roofs of grid `g` that carry a painted facade roof (a house
## at least `min_rows` tall): LevelRoom lays no flat plank there, IzbaHouse
## lays the roof line instead. Pure (tested).
static func walk_in_roof_cells(g: PackedStringArray, min_rows: int) -> Dictionary:
	var out := {}
	for reg: Dictionary in regions(g):
		var b: Rect2i = reg.house
		var r: Rect2i = reg.roof
		if b.size.y < min_rows or r.size.x <= 0:
			continue
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if g[y][x] == "r":
					out[Vector2i(x, y)] = true
	return out

## True when the hero with feet at `feet` covers a window glow at `c` of
## radius `r` (his body is about 100 px tall, 50 wide). Pure (tested).
static func glow_hidden_by(feet: Vector2, c: Vector2, r: float) -> bool:
	return Rect2(feet - Vector2(25.0, 100.0), Vector2(50.0, 100.0)).grow(r * 0.5).has_point(c)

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
		h.doors = reg.get("doors", [])
		h.cell = lr.cell
		h.data = d
		var box: Rect2i = reg.house
		var ri := lr.room_at((Vector2(box.get_center()) + Vector2(0.5, 0.5)) * lr.cell)
		for room: Dictionary in lr.level.get("rooms", []):
			if int(room.i) == ri:
				h.room_id = String(room.id)
		h.get_player = func() -> Node2D:
			var w := lr.get_parent() as World
			if w != null and is_instance_valid(w.player):
				return w.player
			return null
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
	add_to_group(&"izba_house")
	z_index = -1
	var look := _look()
	var prefix := room_id.get_slice("_", 0)
	_facade_key = String((look.get("loc_art", {}) as Dictionary).get(prefix, ""))
	if house.size.y >= int(look.get("min_rows", 3)):
		_facade = _tex(_facade_key)
		_interior = _tex(String(look.get("interior", "")))
		_cutaway = _tex(_facade_key.replace("/facade", "/cutaway"))
	# Window glow drawn above the Ward layer so it stays warm.
	_glow = Node2D.new()
	_glow.z_as_relative = false
	_glow.z_index = Ward.Z + 1
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = mat
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	if _facade == null:
		return  # a lean-to stays open
	# The walls and the ceiling: solid only while the hero is inside.
	var body := StaticBody2D.new()
	body.collision_layer = 1
	var hb := _house_px()
	var rects: Array = [Rect2(hb.position.x, hb.position.y - 8.0, hb.size.x, 8.0)]
	for dx: int in doors:
		rects.append(Rect2(dx * cell, hb.position.y, cell, hb.size.y))
	for r: Rect2 in rects:
		var sh := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = r.size
		sh.shape = rs
		sh.position = r.get_center()
		sh.disabled = true
		body.add_child(sh)
		_walls.append(sh)
	add_child(body)
	_build_roof()
	# The dimmed world around the room while the hero is inside, the door
	# prompt, over the actors and under the night.
	_dim = Node2D.new()
	_dim.z_as_relative = false
	_dim.z_index = Ward.Z - 1
	_dim.draw.connect(_draw_dim)
	add_child(_dim)
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 90
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)
	add_child(_fade_layer)

## The roof the hero walks on, on the facade's painted roof line, and the
## window ledges he climbs to it by; one-way (layer 2, like the planks: he
## jumps up through them and drops down through them).
func _build_roof() -> void:
	var art: Dictionary = data.get(_facade_key, {})
	var fr := facade_rect()
	var pb := StaticBody2D.new()
	pb.collision_layer = 2
	roof_line = roof_points(art.get("roof", []), fr)
	for i in roof_line.size() - 1:
		var sh := CollisionShape2D.new()
		var seg := SegmentShape2D.new()
		seg.a = roof_line[i]
		seg.b = roof_line[i + 1]
		sh.shape = seg
		sh.one_way_collision = true
		sh.one_way_collision_margin = 8.0
		pb.add_child(sh)
	# hand-set steps of the facade (izba_art.json `ledges`: a porch roof)
	for ln: Variant in art.get("ledges", []):
		var pts := roof_points(ln as Array, fr)
		for i in pts.size() - 1:
			var sh := CollisionShape2D.new()
			var seg := SegmentShape2D.new()
			seg.a = pts[i]
			seg.b = pts[i + 1]
			sh.shape = seg
			sh.one_way_collision = true
			sh.one_way_collision_margin = 8.0
			pb.add_child(sh)
			_ledges.append(sh)
	for r: Rect2 in climb_rects(art.get("windows", []), fr, _look()):
		var sh := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = r.size
		sh.shape = rs
		sh.position = r.get_center()
		sh.one_way_collision = true
		pb.add_child(sh)
		_ledges.append(sh)
	add_child(pb)

func _tex(k: String) -> Texture2D:
	var e: Dictionary = data.get(k, {})
	var p := String(e.get("tex", ""))
	if p == "" or not ResourceLoader.exists(p):
		return null
	return load(p) as Texture2D

## True when the house has its painted facade (a walk-in izba, not a lean-to).
func has_facade() -> bool:
	return _facade != null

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
	_glow.queue_redraw()
	if _facade == null:
		return
	var pl: Node2D = get_player.call() if get_player.is_valid() else null
	var fade_s := float(_look().get("fade_s", 0.3))
	if _phase != 0:
		_step_fade(dt, fade_s, pl)
		return
	prompt = ""
	if pl == null:
		return
	var p := pl.global_position
	# Fell out of the room (a cellar hole): back to the outside view.
	if inside and not is_inside(p):
		_start_fade(false)
		return
	var dx := door_x()
	if not at_door(house, dx, p, cell):
		_dim.queue_redraw()
		return
	prompt = "E — выйти" if inside else "E — войти"
	_prompt_at = Vector2(dx, (house.end.y - 3) * cell - 24.0)
	_dim.queue_redraw()
	if not bool(pl.get("scripted")) and Input.is_action_just_pressed(&"interact"):
		enter(not inside)

## World x of the door drawn on the facade (art `door`, default the middle).
func door_x() -> float:
	var fr := facade_rect()
	var f := float((data.get(_facade_key, {}) as Dictionary).get("door", 0.5))
	return clampf(fr.position.x + fr.size.x * f, (house.position.x + 1.5) * cell, (house.end.x - 1.5) * cell)

## Goes in (or out when `going_in` is false) through a fade to black; the view
## turns over at full black.
func enter(going_in: bool) -> void:
	_start_fade(going_in)

func _start_fade(now_inside: bool) -> void:
	_phase = 1
	_fade_k = 0.0
	_fade_in = now_inside
	prompt = ""

func _step_fade(dt: float, fade_s: float, _pl: Node2D) -> void:
	var half := maxf(fade_s * 0.5, 0.01)
	if _phase == 1:
		_fade_k = minf(1.0, _fade_k + dt / half)
		if _fade_k >= 1.0:
			inside = _fade_in
			for sh: CollisionShape2D in _walls:
				sh.set_deferred("disabled", not inside)
			for sh: CollisionShape2D in _ledges:
				sh.set_deferred("disabled", inside)
			_alpha = 0.0 if inside else 1.0
			queue_redraw()
			_dim.queue_redraw()
			_phase = 2
	else:
		_fade_k = maxf(0.0, _fade_k - dt / half)
		if _fade_k <= 0.0:
			_phase = 0
	_fade_rect.color = Color(0, 0, 0, _fade_k)

## The world around the room dimmed while inside (a cutaway framed by its
## walls), and the door prompt.
func _draw_dim() -> void:
	if inside:
		var hb := _house_px()
		var big := 4000.0
		var col := Color(0.02, 0.02, 0.04, float(_look().get("outside_dim", 0.78)))
		_dim.draw_rect(Rect2(hb.position.x - big, hb.position.y - big, big * 2.0 + hb.size.x, big), col)
		_dim.draw_rect(Rect2(hb.position.x - big, hb.end.y, big * 2.0 + hb.size.x, big), col)
		_dim.draw_rect(Rect2(hb.position.x - big, hb.position.y, big, hb.size.y), col)
		_dim.draw_rect(Rect2(hb.end.x, hb.position.y, big, hb.size.y), col)
		if _cutaway != null:
			_draw_prompt()
			return
		# log walls and the ceiling beam of the cutaway
		var wood := Color("#2b1c13")
		_dim.draw_rect(Rect2(hb.position.x - 10.0, hb.position.y - 14.0, hb.size.x + 20.0, 14.0), wood)
		_dim.draw_rect(Rect2(hb.position.x - 10.0, hb.position.y, 10.0, hb.size.y), wood)
		_dim.draw_rect(Rect2(hb.end.x, hb.position.y, 10.0, hb.size.y), wood)
	_draw_prompt()

func _draw_prompt() -> void:
	if prompt != "":
		WorldText.glow(_dim, _prompt_at + Vector2(-80, 0), Loc.t(prompt), HORIZONTAL_ALIGNMENT_CENTER, 160, UiFont.px(18), Color(1, 1, 1, 0.9))

func _draw() -> void:
	var hb := _house_px()
	if _facade == null:
		_draw_shed(hb)
		return
	if inside:
		if _cutaway != null:
			draw_texture_rect(_cutaway, facade_rect(), false)
			return
		# No cutaway art yet: the room inside the walls and this house's own
		# roof kept over it (the facade above the room), so the roof stays.
		_draw_interior(hb)
		var fr := facade_rect()
		var ts := _facade.get_size()
		var top_h := hb.position.y - fr.position.y
		if top_h > 0.0:
			var k := ts.y / fr.size.y
			draw_texture_rect_region(_facade, Rect2(fr.position, Vector2(fr.size.x, top_h)), Rect2(0, 0, ts.x, top_h * k))
		return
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
		var pl: Node2D = get_player.call() if get_player.is_valid() else null
		for w: Array in (data.get(_facade_key, {}) as Dictionary).get("windows", []):
			var c := fr.position + Vector2(float(w[0]) * fr.size.x, float(w[1]) * fr.size.y)
			var r := maxf(float(w[2]) * fr.size.x, float(w[3]) * fr.size.y) * 0.5
			var a := ga * _alpha * flick
			# the hero climbing by the window stands in front of it: its glow
			# is drawn over the actors, so it fades off him
			if pl != null and glow_hidden_by(pl.global_position, c, r):
				a *= 0.2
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
