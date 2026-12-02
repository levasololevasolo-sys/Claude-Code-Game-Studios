## The boss's own phase-change motif (user request 2026-11-30): drawn over the
## LairBoss ward ring while the boss is immune between phases. Each boss and
## mini-boss has a row in assets/data/phase_fx.json (style, colours, count, spin).
## The immunity, its length and the ring are LairBoss's (_begin_shift,
## _draw_shift); this only adds the look, so balance does not depend on it.
class_name PhaseFx
extends RefCounted

## Data file.
const TABLE: String = "phase_fx"
## Styles draw() knows. "ring" = no motif (the ward ring alone).
const STYLES: Array[String] = ["ring", "swamp", "eye", "frost", "fire", "bones", "crows", "water", "leaves", "blizzard", "whistle", "lids"]

## The row of boss `id` merged over the table's defaults. Pure (tested).
static func row_for(tbl: Dictionary, id: String) -> Dictionary:
	var out: Dictionary = (tbl.get("defaults", {}) as Dictionary).duplicate(true)
	var own: Variant = tbl.get(id, null)
	if own is Dictionary:
		out.merge((own as Dictionary).duplicate(true), true)
	if not String(out.get("style", "ring")) in STYLES:
		out["style"] = "ring"
	return out

## Ring colour of the row: its colour, else `fallback` (the boss's eye). Pure.
static func ring_colour(row: Dictionary, fallback: Color) -> Color:
	var s := String(row.get("colour", ""))
	return Color(s) if s != "" else fallback

## Fills polygon `pts` on `c`, skipping one that has collapsed (the motif
## grows from 0 at the start of the shift: a zero-length shard is a degenerate
## triangle and the renderer fails to triangulate it).
static func _fill(c: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	if poly_area(pts) < 1.0:
		return
	PaintFx.colored_polygon(c, pts, col)

## Area (px²) of polygon `pts` by the shoelace formula, 0 for fewer than 3 points. Pure.
static func poly_area(pts: PackedVector2Array) -> float:
	if pts.size() < 3:
		return 0.0
	var area := 0.0
	for i in pts.size():
		area += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(area) * 0.5

## Opening burst progress 0..1 at `since` seconds into the shift (1 = over). Pure.
static func burst_q(row: Dictionary, since: float) -> float:
	return clampf(since / maxf(float(row.get("burst_s", 0.6)), 0.01), 0.0, 1.0)

## Draws the motif of `row` on `c` round `at` (body centre; the feet are at
## at + (0, foot)). `r` ward radius, `t` boss clock, `since` seconds into the
## shift, `k` immunity left 1..0, `ping` a blow on the ward (0..0.25), `look`
## the direction to the hero (the eye follows it), zero for none.
static func draw(c: CanvasItem, row: Dictionary, at: Vector2, foot: float, r: float, t: float, since: float, k: float, ping: float, look: Vector2 = Vector2.ZERO) -> void:
	var c1 := ring_colour(row, Color.WHITE)
	var c2 := Color(String(row.get("colour2", "#ffffff")))
	var n := maxi(int(row.get("n", 8)), 1)
	var spin := float(row.get("spin", 0.0)) * TAU
	var sz := float(row.get("size", 1.0))
	var q := burst_q(row, since)
	var a := clampf(0.35 + 0.65 * k + ping * 2.0, 0.0, 1.0)
	var rr := r * sz
	match String(row.get("style", "ring")):
		"swamp":
			_swamp(c, at, foot, rr, t, q, a, n, c1, c2)
		"eye":
			_eye(c, at, rr, t, q, a, n, spin, c1, c2, look)
		"frost":
			_frost(c, at, rr, t, q, a, n, spin, c1, c2)
		"fire":
			_fire(c, at, rr, t, q, a, n, c1, c2)
		"bones":
			_bones(c, at, rr, t, q, a, n, spin, c1, c2)
		"crows":
			_crows(c, at, rr, t, q, a, n, spin, c1, c2)
		"water":
			_water(c, at, foot, rr, t, q, a, n, c1, c2)
		"leaves":
			_leaves(c, at, rr, t, q, a, n, spin, c1, c2)
		"blizzard":
			_blizzard(c, at, rr, t, q, a, n, spin, c1, c2)
		"whistle":
			_whistle(c, at, rr, t, q, a, n, c1, c2)
		"lids":
			_lids(c, at, foot, rr, t, q, a, n, c1, c2)

## Кикимора: bog bubbles rise round her and burst, slime flies out at the start.
static func _swamp(c: CanvasItem, at: Vector2, foot: float, r: float, t: float, q: float, a: float, n: int, c1: Color, c2: Color) -> void:
	for i in n:
		var ph := fmod(t * 0.9 + float(i) * 0.37, 1.0)
		var x := (float(i) / float(n - 1 if n > 1 else 1) - 0.5) * r * 2.0
		var p := at + Vector2(x, foot - ph * (foot + r * 0.9))
		var br := 6.0 + 10.0 * ph + float(i % 3) * 3.0
		PaintFx.arc(c, p, br, 0.0, TAU, 16, Color(c1, a * (1.0 - ph * 0.7)), 3.0)
		PaintFx.circle(c, p + Vector2(-br * 0.35, -br * 0.35), br * 0.22, Color(c2.lightened(0.6), a * 0.8))
	if q < 1.0:
		for i in n:
			var ang := TAU * float(i) / float(n) - PI * 0.5
			var d := Vector2(cos(ang), sin(ang) * 0.7)
			var p := at + d * r * (0.4 + 1.3 * q) + Vector2(0, 120.0 * q * q)
			PaintFx.circle(c, p, 12.0 * (1.0 - q) + 3.0, Color(c2, (1.0 - q)))
			PaintFx.circle(c, p, 7.0 * (1.0 - q) + 2.0, Color(c1, (1.0 - q)))

## Лихо's painted eye (tools/asset-pipeline/navart/likho_eye.py): the eyeball
## and the iris, both clipped to the almond by UV.
const EYE_BALL: Texture2D = preload("res://assets/art/fx/bosses/likho/evil_eye_ball.png")
const EYE_IRIS: Texture2D = preload("res://assets/art/fx/bosses/likho/evil_eye_iris.png")

## UV of point `p` on a texture of half-size `half` centred on `centre`:
## (0.5, 0.5) at the centre, outside 0..1 past its edge (clear there). Pure.
static func eye_uv(p: Vector2, centre: Vector2, half: float) -> Vector2:
	return (p - centre) / maxf(half * 2.0, 0.001) + Vector2(0.5, 0.5)

## How open the eye is (0..1) `t` s into the boss clock with burst progress
## `q`: it opens over the burst, breathes, and blinks shut every `period` s
## for `blink` s. Pure.
static func eye_open(q: float, t: float, period: float = 2.6, blink: float = 0.18) -> float:
	var o := minf(q * 1.4, 1.0) * (0.92 + 0.08 * sin(t * 5.0))
	var b := fposmod(t, period)
	if b < blink:
		o *= absf(b / (blink * 0.5) - 1.0)
	return o

## Лихо: the evil eye opens above him, follows the hero, red light fans out of it.
static func _eye(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, spin: float, c1: Color, c2: Color, look: Vector2 = Vector2.ZERO) -> void:
	var e := at + Vector2(0, -r * 0.92)
	var ew := r * 0.42
	var open := eye_open(q, t)
	for j in n:
		var ang := spin * t + TAU * float(j) / float(n)
		var dv := Vector2(cos(ang), sin(ang) * 0.75)
		var l := ew * (1.05 + 0.45 * q) + 16.0 * sin(t * 9.0 + float(j))
		PaintFx.line(c, e + dv * ew * 0.75, e + dv * l, Color(c1, a * 0.3 * open), 6.0)
		PaintFx.line(c, e + dv * ew * 0.75, e + dv * (l * 0.92), Color(c2, a * 0.35 * open), 2.0)
	draw_evil_eye(c, e, ew, open, look, a, c1)

## Лихо's painted evil eye on `c`, centred at `e`, `ew` px half-wide, `open`
## 0..1, the iris turned toward `look` (a direction, length up to 1), alpha
## `a`, its light in `glow`. Shared by the phase motif and the arena sky eye
## (BossArena "eye" layer), so the player learns one look for it.
static func draw_evil_eye(c: CanvasItem, e: Vector2, ew: float, open: float, look: Vector2, a: float, glow: Color) -> void:
	var eh := ew * 0.52 * open
	var d := Atmosphere.dot()
	# A dark soft backing lifts it off any background, then its own light.
	c.draw_texture_rect(d, Rect2(e - Vector2(ew * 1.6, ew * 1.0), Vector2(ew * 3.2, ew * 2.0)), false, Color(0.06, 0.0, 0.02, 0.7 * a))
	c.draw_texture_rect(d, Rect2(e - Vector2(ew * 1.3, ew * 0.75), Vector2(ew * 2.6, ew * 1.5)), false, Color(glow, (0.2 + 0.35 * open) * a))
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for j in 21:
		var u := float(j) / 20.0 * 2.0 - 1.0
		var s := pow(maxf(1.0 - u * u, 0.0), 0.85)
		top.append(e + Vector2(u * ew, -eh * s * 1.08))
		bot.append(e + Vector2(u * ew, eh * s * 0.92))
	var lens := top.duplicate()
	for j in range(bot.size() - 2, 0, -1):
		lens.append(bot[j])
	if poly_area(lens) > 4.0:
		var w := Color(1, 1, 1, a)
		var uv_b := PackedVector2Array()
		var uv_i := PackedVector2Array()
		var lk := look.limit_length(1.0)
		var ic := e + Vector2(lk.x * ew * 0.36, lk.y * eh * 0.3)
		var ri := ew * 0.46
		for p in lens:
			uv_b.append(eye_uv(p, e, ew))
			uv_i.append(eye_uv(p, ic, ri))
		PaintFx.colored_polygon(c, lens, w, uv_b, EYE_BALL)
		PaintFx.colored_polygon(c, lens, w, uv_i, EYE_IRIS)
		# the upper lid's shadow on the ball
		var sh := PackedVector2Array()
		for p in top:
			sh.append(p + Vector2(0, eh * 0.12))
		PaintFx.polyline(c, sh, Color(0.12, 0.02, 0.02, 0.45 * a), maxf(eh * 0.22, 1.0))
	# Lids: a skin rim with a dark ink edge; lashes on the upper lid.
	var ink := Color(0.05, 0.02, 0.02, a)
	var skin := Color(0.36, 0.22, 0.2, a)
	var up := PackedVector2Array()
	for p in top:
		up.append(p + Vector2(0, -5.0))
	PaintFx.polyline(c, up, skin, 9.0)
	PaintFx.polyline(c, top, ink, 6.0)
	PaintFx.polyline(c, bot, ink, 4.0)
	for j in range(3, 18, 2):
		var p := top[j]
		var dv := (p - (e + Vector2(0, ew * 0.9))).normalized()
		PaintFx.line(c, p, p + dv * ew * (0.14 + 0.05 * float(j % 4 == 1)), ink, 3.5)

## Морена: ice shards grow out of the ring and a six-armed snowflake turns behind her.
static func _frost(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, spin: float, c1: Color, c2: Color) -> void:
	for arm in 6:
		var ang := spin * t + TAU * float(arm) / 6.0
		var d := Vector2(cos(ang), sin(ang))
		var tip := at + d * r * 1.15 * q
		PaintFx.line(c, at, tip, Color(c2, a * 0.6), 4.0)
		for b in [0.45, 0.72]:
			var base: Vector2 = at + d * r * 1.15 * q * float(b)
			var side := d.rotated(PI / 3.0) * r * 0.18 * q
			PaintFx.line(c, base, base + side, Color(c2, a * 0.6), 3.0)
			PaintFx.line(c, base, base + side.reflect(d), Color(c2, a * 0.6), 3.0)
	for i in n:
		var ang := -spin * t * 0.5 + TAU * float(i) / float(n)
		var d := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-d.y, d.x)
		var l := r * (0.28 + 0.12 * float(i % 3)) * q
		var b0 := at + d * r * 0.95
		var poly := PackedVector2Array([b0 + nrm * 9.0, b0 + d * l, b0 - nrm * 9.0])
		_fill(c, poly, Color(c1, a * 0.85))
		PaintFx.polyline(c, PackedVector2Array([poly[0], poly[1], poly[2]]), Color(c2, a), 2.0)

## Горыныч: a crown of flame tongues licks up round the ring, embers rise.
static func _fire(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, c1: Color, c2: Color) -> void:
	for i in n:
		var ang := TAU * float(i) / float(n)
		var d := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-d.y, d.x)
		var fl := (0.22 + 0.12 * sin(t * 13.0 + float(i) * 1.9)) * r * (0.4 + 0.6 * q)
		var b0 := at + d * r * 0.92
		var tip := b0 + d * fl + Vector2(0, -fl * 0.6)
		_fill(c, PackedVector2Array([b0 + nrm * 14.0, tip, b0 - nrm * 14.0]), Color(c1, a * 0.85))
		_fill(c, PackedVector2Array([b0 + nrm * 7.0, b0.lerp(tip, 0.7), b0 - nrm * 7.0]), Color(c2, a * 0.9))
	for i in n:
		var ph := fmod(t * 0.8 + float(i) * 0.29, 1.0)
		var x := sin(float(i) * 2.3) * r
		PaintFx.circle(c, at + Vector2(x + sin(t * 3.0 + float(i)) * 10.0, r * 0.6 - ph * r * 2.0), 3.5 * (1.0 - ph) + 1.0, Color(c2, a * (1.0 - ph)))

## Кощей: bones circle him in green grave-fire, flung out at the start.
static func _bones(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, spin: float, c1: Color, c2: Color) -> void:
	PaintFx.arc(c, at, r * 1.02, 0.0, TAU, 64, Color(c1, a * 0.35), 18.0)
	for i in n:
		var ang := spin * t + TAU * float(i) / float(n)
		var rad := r * (1.0 + 0.6 * (1.0 - q))
		var p := at + Vector2(cos(ang), sin(ang)) * rad
		var bd := Vector2(cos(ang * 2.0 + t * 3.0), sin(ang * 2.0 + t * 3.0)) * 20.0
		PaintFx.line(c, p - bd, p + bd, Color(c2, a), 6.0)
		for e in [p - bd, p + bd]:
			var nn := bd.normalized().orthogonal() * 4.5
			PaintFx.circle(c, e + nn, 5.0, Color(c2, a))
			PaintFx.circle(c, e - nn, 5.0, Color(c2, a))
		PaintFx.circle(c, p, 13.0, Color(c1, a * 0.25))

## Яга: crows wheel round her, sparks fall from their wings.
static func _crows(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, spin: float, c1: Color, c2: Color) -> void:
	for i in n:
		var ang := spin * t * (1.0 if i % 2 == 0 else -1.2) + TAU * float(i) / float(n)
		var rad := r * (0.7 + 0.5 * q) + 14.0 * sin(t * 2.0 + float(i))
		var p := at + Vector2(cos(ang) * rad, sin(ang) * rad * 0.55 - r * 0.25)
		var flap := sin(t * 14.0 + float(i) * 1.7) * 0.6
		var s := maxf(22.0, r * 0.2)
		var wl := p + Vector2(-s, -s * flap)
		var wr := p + Vector2(s, -s * flap)
		_fill(c, PackedVector2Array([wl, p + Vector2(0, -s * 0.12), p + Vector2(0, s * 0.3)]), Color(c2, a))
		_fill(c, PackedVector2Array([wr, p + Vector2(0, s * 0.3), p + Vector2(0, -s * 0.12)]), Color(c2, a))
		PaintFx.circle(c, p + Vector2(0, s * 0.05), s * 0.22, Color(c2, a))
		PaintFx.polyline(c, PackedVector2Array([wl, p + Vector2(0, -s * 0.12), wr]), Color(c1, a), 3.0)
		PaintFx.circle(c, p + Vector2(-s * 0.08, -s * 0.02), 2.5, Color(c1, a))
		PaintFx.circle(c, p + Vector2(0, s * 0.5 + fmod(t * 60.0 + float(i) * 13.0, 30.0)), 2.5, Color(c1, a * 0.8))

## Водяной: ripples run out from his feet and a spray ring rises.
static func _water(c: CanvasItem, at: Vector2, foot: float, r: float, t: float, q: float, a: float, n: int, c1: Color, c2: Color) -> void:
	var g := at + Vector2(0, foot)
	for i in n:
		var ph := fmod(t * 0.8 + float(i) / float(n), 1.0)
		var rx := r * (0.4 + 1.6 * ph)
		var pts := PackedVector2Array()
		for j in 33:
			var u := TAU * float(j) / 32.0
			pts.append(g + Vector2(cos(u) * rx, sin(u) * rx * 0.18))
		PaintFx.polyline(c, pts, Color(c1, a * (1.0 - ph)), 4.0)
	for j in 12:
		var u := float(j) / 11.0 * 2.0 - 1.0
		var hgt := r * (0.9 + 0.4 * sin(t * 6.0 + float(j))) * (1.0 - absf(u) * 0.5) * (0.3 + 0.7 * q)
		var b0 := g + Vector2(u * r * 0.8, 0)
		PaintFx.line(c, b0, b0 + Vector2(u * 18.0, -hgt), Color(c2, a * 0.55), 5.0)
		PaintFx.circle(c, b0 + Vector2(u * 18.0, -hgt), 5.0, Color(c2, a * 0.8))

## Леший: a whirl of leaves spins round him.
static func _leaves(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, spin: float, c1: Color, c2: Color) -> void:
	for i in n:
		var ang := spin * t * 2.0 + TAU * float(i) / float(n)
		var rad := r * (0.55 + 0.6 * fmod(float(i) * 0.618, 1.0)) * (0.6 + 0.4 * q)
		var p := at + Vector2(cos(ang) * rad, sin(ang) * rad * 0.8)
		var dir := Vector2(-sin(ang), cos(ang)).rotated(sin(t * 5.0 + float(i)) * 0.6)
		var nrm := dir.orthogonal()
		var col := c1 if i % 3 != 0 else c2
		var leaf := PackedVector2Array([p - dir * 14.0, p + nrm * 7.0, p + dir * 14.0, p - nrm * 7.0])
		_fill(c, leaf, Color(col, a))
		PaintFx.line(c, p - dir * 14.0, p + dir * 14.0, Color(0.1, 0.08, 0.04, a * 0.8), 1.5)

## Метелица: snow streaks spiral in round her.
static func _blizzard(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, spin: float, c1: Color, c2: Color) -> void:
	for i in n:
		var ph := fmod(t * 0.7 + float(i) * 0.137, 1.0)
		var ang := spin * t + TAU * float(i) / float(n) + ph * 2.0
		var rad := r * (1.5 - 0.9 * ph) * (0.5 + 0.5 * q)
		var p := at + Vector2(cos(ang), sin(ang)) * rad
		var tang := Vector2(-sin(ang), cos(ang))
		PaintFx.line(c, p, p - tang * (26.0 + 14.0 * float(i % 3)), Color(c1 if i % 2 == 0 else c2, a * (0.4 + 0.6 * ph)), 3.0)
		PaintFx.circle(c, p, 3.0, Color(c1, a))

## Соловей: sound arcs pulse out to both sides, feathers fall.
static func _whistle(c: CanvasItem, at: Vector2, r: float, t: float, q: float, a: float, n: int, c1: Color, c2: Color) -> void:
	var m := at + Vector2(0, -r * 0.45)
	for i in n:
		var ph := fmod(t * 1.6 + float(i) / float(n), 1.0)
		var rad := r * (0.4 + 1.2 * ph)
		for side in [0.0, PI]:
			PaintFx.arc(c, m, rad, side - 0.6, side + 0.6, 16, Color(c1, a * (1.0 - ph)), 6.0 * (1.0 - ph) + 2.0)
	for i in 5:
		var ph := fmod(t * 0.5 + float(i) * 0.2, 1.0)
		var p := at + Vector2(sin(float(i) * 2.1) * r * 0.9 + sin(t * 4.0 + float(i)) * 16.0, -r + ph * r * 2.0)
		var d := Vector2(cos(t * 3.0 + float(i)), 1.0).normalized()
		var nrm := d.orthogonal()
		_fill(c, PackedVector2Array([p - d * 16.0, p + nrm * 5.0, p + d * 16.0, p - nrm * 5.0]), Color(c2, a * (1.0 - ph * 0.6)))
		PaintFx.line(c, p - d * 16.0, p + d * 16.0, Color(c1, a * (1.0 - ph * 0.6)), 1.5)
	if q < 1.0:
		PaintFx.arc(c, m, r * (0.3 + 2.0 * q), 0.0, TAU, 48, Color(c1, 0.8 * (1.0 - q)), 8.0 * (1.0 - q) + 2.0)

## Вий: iron lids drag open over a burning eye, grave dust falls round him.
static func _lids(c: CanvasItem, at: Vector2, foot: float, r: float, t: float, q: float, a: float, n: int, c1: Color, c2: Color) -> void:
	var e := at + Vector2(0, -r * 0.2)
	var ew := r * 1.2
	var open := (1.0 - q) * 0.2 + q * 0.6
	var glow := 0.5 + 0.5 * sin(t * 6.0)
	PaintFx.circle(c, e, ew * open * 0.55, Color(c1, a * (0.25 + 0.25 * glow)))
	for s in [-1.0, 1.0]:
		var lid := PackedVector2Array()
		for j in 17:
			var u := float(j) / 16.0 * 2.0 - 1.0
			lid.append(e + Vector2(u * ew, s * ew * open * 0.5 * (1.0 - u * u)))
		for j in range(15, 0, -1):
			var u := float(j) / 16.0 * 2.0 - 1.0
			lid.append(e + Vector2(u * ew, s * (ew * open * 0.5 * (1.0 - u * u) + 26.0 * (1.0 - u * u))))
		_fill(c, lid, Color(c2, a * 0.9))
		lid.append(lid[0])
		PaintFx.polyline(c, lid, Color(0.06, 0.05, 0.06, a), 3.0)
	for i in n:
		var ph := fmod(t * 0.6 + float(i) * 0.31, 1.0)
		var x := (fmod(float(i) * 0.618, 1.0) - 0.5) * r * 2.4
		PaintFx.circle(c, at + Vector2(x, -r * 1.2 + ph * (r * 1.2 + foot)), 3.0, Color(c2.lightened(0.3), a * (1.0 - ph)))
