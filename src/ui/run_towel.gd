## Рушник забега (redesign-plan И-7): the run summary's embroidered towel. One
## motif per room cleared, per rune of a god taken, per boss beaten, the grudge
## outcome (Н-8) and the end of the run, in folk red-on-linen cross-stitch with
## the comic ink outline. Values: assets/data/run_towel.json. motifs() and
## layout() are pure (tested); draw() paints on any CanvasItem.
class_name RunTowel
extends RefCounted

## Motifs of a run, in sewing order: [{m, god}] — m is "room", "god", "boss",
## "grudge_off" / "burned" / "knot" (grudge), then "death" / "home" / "win".
## `run`: RunState.to_dict(); `gods`: god id of each rune held; `outcome`:
## Game.end_run outcome; `grudge`: GrudgeRules.settle() result ({} = none). Pure.
static func motifs(run: Dictionary, gods: Array, outcome: String, grudge: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in maxi(0, int(run.get("rooms_cleared", 0))):
		out.append({ "m": "room", "god": "" })
	for g: Variant in gods:
		out.append({ "m": "god", "god": String(g) })
	for i in maxi(0, int(run.get("bosses", 0))):
		out.append({ "m": "boss", "god": "" })
	var ev := String(grudge.get("event", ""))
	if ev in ["answered", "found"]:
		out.append({ "m": "grudge_off", "god": "" })
	elif ev == "burned":
		out.append({ "m": "burned", "god": "" })
	if bool(grudge.get("fresh", false)):
		out.append({ "m": "knot", "god": "" })
	out.append({ "m": "win" if outcome == "win" else ("death" if outcome == "dead" else "home"), "god": "" })
	return out

## Grid of `n` motifs inside a towel of size `sz`: {cols, cell, rows}. Columns
## grow up to cols_max before cells shrink below cell_max; never below cell_min. Pure.
static func layout(n: int, sz: Vector2, cfg: Dictionary) -> Dictionary:
	var cmax := float(cfg.get("cell_max", 120))
	var cmin := float(cfg.get("cell_min", 34))
	var top := int(cfg.get("cols_max", 3))
	var cols := 1
	var cell := cmax
	while true:
		var rows := ceili(float(maxi(n, 1)) / cols)
		cell = minf(minf(cmax, sz.x / cols), sz.y / rows)
		if cell >= cmax * 0.75 or cols >= top:
			break
		cols += 1
	cell = maxf(cell, cmin)
	return { "cols": cols, "cell": cell, "rows": ceili(float(maxi(n, 1)) / cols) }

## Paints the towel on `ci` in `r` with motifs `ms` (from motifs()). Motifs past
## the cloth are not drawn (the layout keeps them in for any real run).
## `pattern`: colours of the Кудель rushnik pattern the towel wears (ТЗ-LO-01,
## KudelRules.rushnik_colors: ground, then motif colours); [] = the plain red bands.
static func draw(ci: CanvasItem, r: Rect2, ms: Array[Dictionary], cfg: Dictionary, pattern: Array[Color] = []) -> void:
	var linen := Color(String(cfg.get("linen", "#e6d8ba")))
	var red := Color(String(cfg.get("red", "#b8231c")))
	var ink := Color(String(cfg.get("ink", "#0e0a08")))
	var band := red
	var wave_c := red
	if pattern.size() >= 2:
		band = pattern[1]
		wave_c = pattern[2] if pattern.size() >= 3 else pattern[1]
	# Cloth with the ink outline and a soft shade.
	ci.draw_rect(Rect2(r.position + Vector2(10, 12), r.size), Color(0, 0, 0, 0.45))
	ci.draw_rect(r, linen)
	ci.draw_rect(r, ink, false, 6.0)
	# Woven bands at the ends: red stripes and a wave («вода») between them.
	for end in 2:
		var y := r.position.y + (26.0 if end == 0 else r.size.y - 46.0)
		if pattern.size() >= 1:
			ci.draw_rect(Rect2(r.position.x + 8, y - 2, r.size.x - 16, 26), pattern[0])
		ci.draw_rect(Rect2(r.position.x + 8, y, r.size.x - 16, 5), band)
		ci.draw_rect(Rect2(r.position.x + 8, y + 17, r.size.x - 16, 5), band)
		var wave := PackedVector2Array()
		for i in 25:
			var x := r.position.x + 12.0 + (r.size.x - 24.0) * i / 24.0
			wave.append(Vector2(x, y + 11.0 + (4.0 if i % 2 == 0 else -4.0)))
		ci.draw_polyline(wave, wave_c, 3.0)
		if pattern.size() >= 2:  # the pattern's diamonds sewn between the wave's peaks
			for i in 12:
				var cx := r.position.x + 12.0 + (r.size.x - 24.0) * (2 * i + 1) / 24.0
				var d := PackedVector2Array([Vector2(cx, y + 6), Vector2(cx + 4, y + 11), Vector2(cx, y + 16), Vector2(cx - 4, y + 11)])
				ci.draw_colored_polygon(d, pattern[1 + i % (pattern.size() - 1)])
	# Fringe.
	for i in 22:
		var x := r.position.x + 10.0 + (r.size.x - 20.0) * i / 21.0
		ci.draw_line(Vector2(x, r.end.y), Vector2(x + (2.0 if i % 2 == 0 else -2.0), r.end.y + 26.0), ink, 4.0)
		ci.draw_line(Vector2(x, r.end.y), Vector2(x + (2.0 if i % 2 == 0 else -2.0), r.end.y + 24.0), linen.darkened(0.15), 2.0)
	var field := Rect2(r.position + Vector2(14, 64), r.size - Vector2(28, 128))
	var lay := layout(ms.size(), field.size, cfg)
	var cell := float(lay.cell)
	var cols := int(lay.cols)
	var x0 := field.position.x + (field.size.x - cell * cols) / 2.0
	for i in ms.size():
		var row := i / cols
		var c := Vector2(x0 + (i % cols + 0.5) * cell, field.position.y + (row + 0.5) * cell)
		if c.y + cell * 0.5 > field.end.y + 1.0:
			break
		motif(ci, String(ms[i].m), c, cell * 0.38, red, Color(String(cfg.get("dark", "#3a1410"))), String(ms[i].get("god", "")))

## One motif `m` centred at `c`, half-size `s`, sewn in `red` (`dark` for death).
static func motif(ci: CanvasItem, m: String, c: Vector2, s: float, red: Color, dark: Color, god: String = "") -> void:
	var w := maxf(2.0, s * 0.16)
	match m:
		"room":  # засеянное поле: a rhombus with four seeds
			_poly(ci, [c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)], red, w)
			_poly(ci, [c + Vector2(0, -s * 0.45), c + Vector2(s * 0.45, 0), c + Vector2(0, s * 0.45), c + Vector2(-s * 0.45, 0)], red, w)
			for d: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
				ci.draw_rect(Rect2(c + d.rotated(PI / 4.0) * s * 0.55 - Vector2(w, w), Vector2(w, w) * 2.0), red)
		"god":  # алатырь: an eight-point star, the god's colour in the heart
			_poly(ci, [c + Vector2(-s, -s) * 0.7, c + Vector2(s, -s) * 0.7, c + Vector2(s, s) * 0.7, c + Vector2(-s, s) * 0.7], red, w)
			_poly(ci, [c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)], red, w)
			ci.draw_rect(Rect2(c - Vector2(w, w) * 1.5, Vector2(w, w) * 3.0), Enemy.god_colour(god) if god != "" else red)
		"boss":  # древо жизни: a stem with three pairs of branches and a crown
			ci.draw_line(c + Vector2(0, s), c + Vector2(0, -s * 0.8), red, w)
			for k in 3:
				var y := s * (0.5 - k * 0.45)
				ci.draw_line(c + Vector2(0, y), c + Vector2(-s * 0.7, y - s * 0.35), red, w)
				ci.draw_line(c + Vector2(0, y), c + Vector2(s * 0.7, y - s * 0.35), red, w)
			_poly(ci, [c + Vector2(0, -s), c + Vector2(s * 0.25, -s * 0.75), c + Vector2(0, -s * 0.5), c + Vector2(-s * 0.25, -s * 0.75)], red, w)
		"grudge_off":  # развязанный узел: two hooks turned apart
			ci.draw_arc(c + Vector2(-s * 0.4, 0), s * 0.5, PI * 0.5, PI * 1.6, 10, red, w)
			ci.draw_arc(c + Vector2(s * 0.4, 0), s * 0.5, -PI * 0.5, PI * 0.6, 10, red, w)
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), red, w * 0.6)
		"burned", "knot":  # узел: a closed knot (burned: with three flames over it)
			ci.draw_arc(c + Vector2(-s * 0.3, s * 0.15), s * 0.45, 0, TAU, 14, red, w)
			ci.draw_arc(c + Vector2(s * 0.3, s * 0.15), s * 0.45, 0, TAU, 14, red, w)
			if m == "burned":
				for k in 3:
					var fx := (k - 1) * s * 0.5
					_poly(ci, [c + Vector2(fx - s * 0.18, -s * 0.35), c + Vector2(fx, -s), c + Vector2(fx + s * 0.18, -s * 0.35)], dark, w * 0.8)
		"death":  # оборванная нить: a thread cut in the middle, frayed ends,
			# in dark thread (no hooked cross: it reads as a banned symbol)
			ci.draw_line(c + Vector2(0, -s), c + Vector2(0, -s * 0.22), dark, w * 1.2)
			ci.draw_line(c + Vector2(0, s * 0.22), c + Vector2(0, s), dark, w * 1.2)
			for k in [-1.0, 0.0, 1.0]:
				ci.draw_line(c + Vector2(0, -s * 0.22), c + Vector2(k * s * 0.22, -s * 0.05), dark, w * 0.6)
				ci.draw_line(c + Vector2(0, s * 0.22), c + Vector2(k * s * 0.22, s * 0.05), dark, w * 0.6)
			ci.draw_circle(c + Vector2(0, -s), w * 1.1, dark)
			ci.draw_circle(c + Vector2(0, s), w * 1.1, dark)
		"home":  # изба: a roof over a door
			_poly(ci, [c + Vector2(-s, -s * 0.1), c + Vector2(0, -s), c + Vector2(s, -s * 0.1)], red, w, false)
			_poly(ci, [c + Vector2(-s * 0.7, -s * 0.1), c + Vector2(s * 0.7, -s * 0.1), c + Vector2(s * 0.7, s), c + Vector2(-s * 0.7, s)], red, w)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.2, s * 0.3), Vector2(s * 0.4, s * 0.7)), red)
		_:  # win — the sun with eight straight rays (no bent rays: they read as a
			# rotating sun cross)
			ci.draw_arc(c, s * 0.45, 0, TAU, 16, red, w)
			for k in 8:
				var a := k * TAU / 8.0
				ci.draw_line(c + Vector2.from_angle(a) * s * 0.6, c + Vector2.from_angle(a) * s, red, w)

static func _poly(ci: CanvasItem, pts: Array, col: Color, w: float, closed: bool = true) -> void:
	var p := PackedVector2Array(pts)
	if closed:
		p.append(pts[0])
	ci.draw_polyline(p, col, w)
