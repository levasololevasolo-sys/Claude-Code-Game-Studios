## A door of the fork (GDD room-generation §3.8): frame, reward sign above it
## and the line «за следующей комнатой: …». Inert while `active` is false. The
## RunDirector decides what entering it does; the door only shows and reports
## whether the hero stands in front of it. Placeholder look.
class_name Door
extends Node2D

## {type, god} (DoorRules), or a route door type: lair, haven, next_loc, base.
var info: Dictionary = {}
var active: bool = true
## Hero is in front (set by the director each tick; shows the E hint).
var near: bool = false
## Extra text line (e.g. confirm prompt).
var note: String = ""

const W: float = 96.0
const H: float = 170.0
## Height of a painted door, px (its top carries the god's sign).
const ART_H: float = 200.0
## z of the sign (glyph, text, enemy icons) relative to the door: above the
## room's darkness (Darkness.Z), like the other signs (navi_hazards, braziers),
## so a dark haven or fork still reads; the frame itself stays in the dark.
const SIGN_Z: int = Darkness.Z + 1
## Width of the sign text box, px, centred on the door; a longer line wraps
## (Door.wrap) instead of running into the next door's sign.
const SIGN_W: float = 180.0

## Child canvas item the sign draws on (its `draw` signal calls _draw_sign).
var _sign: Node2D
## Where _draw last put the sign: text baseline y, glyph centre and size
## (size 0 = no glyph), set before the sign redraws.
var _sign_y: float = -H - 100.0
var _glyph_at: Vector2 = Vector2.ZERO
var _glyph_s: float = 0.0

func _ready() -> void:
	_sign = Node2D.new()
	_sign.name = "Sign"
	_sign.z_index = SIGN_Z
	_sign.draw.connect(_draw_sign)
	add_child(_sign)

## Text under the sign (doors.json label).
func label() -> String:
	var type := String(info.get("type", ""))
	var row: Dictionary = Tune.table("doors").get(type, {})
	var text := String(row.get("label", type))
	if text.contains("%s"):
		text = text % String(info.get("arg", _god_name(String(info.get("god", "")))))
	return text

## Colour of the sign: the god's colour, else doors.json.
func colour() -> Color:
	var g := String(info.get("god", ""))
	if info.get("type") == "god" and g != "":
		return Enemy.god_colour(g)
	var c := String((Tune.table("doors").get(String(info.get("type", "")), {}) as Dictionary).get("colour", "#cccccc"))
	return Color(c if c != "" else "#cccccc")

## True when it is a reward door (the line starts «за следующей комнатой:»).
func is_reward_door() -> bool:
	return String(info.get("type", "")) in ["god", "rod", "surica", "loot", "heal", "arms", "svarog", "crossroads", "miniboss", "meet"]

## Горн Сварога (gods-expansion §3.12): a stone forge mouth around the door,
## coals glowing inside, sparks rising. Drawn under the frame.
func _draw_forge(col: Color, a: float) -> void:
	var t := float(Time.get_ticks_msec()) / 1000.0
	for i in 6:
		draw_circle(Vector2(0, -H * 0.45), 150.0 - i * 20.0, Color(col, 0.035 * (i + 1) * a))
	var stone := Color("#4a3a30")
	var pts := PackedVector2Array()
	for k in 13:
		var ang := PI + k * PI / 12.0
		pts.append(Vector2(cos(ang) * (W / 2.0 + 26.0), -H + 10.0 + sin(ang) * 34.0))
	pts.append(Vector2(W / 2.0 + 26.0, 0))
	pts.append(Vector2(-W / 2.0 - 26.0, 0))
	draw_colored_polygon(pts, Color(stone, a))
	for k in 6:
		var y := -H + 30.0 + k * 26.0
		draw_line(Vector2(-W / 2.0 - 26.0, y), Vector2(-W / 2.0 - 2.0, y), Color(0.15, 0.1, 0.08, a), 2.0)
		draw_line(Vector2(W / 2.0 + 2.0, y + 13.0), Vector2(W / 2.0 + 26.0, y + 13.0), Color(0.15, 0.1, 0.08, a), 2.0)
	for k in 7:
		var sx := sin(t * 1.7 + k * 2.1) * 30.0
		var sy := -fmod(t * 60.0 + k * 37.0, 200.0)
		draw_circle(Vector2(sx, -H * 0.2 + sy), 2.5, Color(1.0, 0.75, 0.3, (1.0 + sy / 200.0) * a))
	queue_redraw()

## Перекрёсток (С-9): dark threads of Недоля hang over the door and sway,
## ink-outlined, a knot on each. Procedural (no art yet).
func _draw_threads(sz: Vector2, a: float) -> void:
	var t := float(Time.get_ticks_msec()) / 1000.0
	var ink := Color("#0e0a08")
	var red := Color("#7a1e2a")
	for k in 5:
		var x0 := (k - 2) * sz.x * 0.18
		var pts := PackedVector2Array()
		var ln := sz.y * (0.45 + 0.1 * float(k % 3))
		for j in 9:
			var f := float(j) / 8.0
			pts.append(Vector2(x0 + sin(t * 1.3 + k * 1.7 + f * 4.0) * 7.0 * f, -sz.y + f * ln))
		draw_polyline(pts, Color(ink, 0.9 * a), 5.0)
		draw_polyline(pts, Color(red, 0.85 * a), 2.0)
		draw_circle(pts[5], 5.0, Color(ink, a))
		draw_circle(pts[5], 3.0, Color(red, a))
	queue_redraw()

func _god_name(g: String) -> String:
	return String((Tune.table("gods").get(g, {}) as Dictionary).get("name", g))

func _draw() -> void:
	var col := colour()
	var a := 1.0 if active else 0.35
	var type := String(info.get("type", ""))
	_glyph_s = 0.0
	if type == MiniBossRules.TYPE:
		_draw_danger(col, a)
		_sign_y = -H - 100.0
		_redraw_sign()
		return
	var art := GodGlyph.door_art(type, String(info.get("god", "")), (2 if near else 1) if active else 0)
	var text_y := -H - 100.0
	if art:
		text_y = -ART_H - (16.0 if type == "god" or type == "svarog" else 72.0)
		# painted door (assets/art/gods): bottom on the floor, ART_H px tall,
		# a glow of the sign colour behind it when the hero stands in front
		var sz := art.get_size() * (ART_H / art.get_height())
		if near and active:
			for i in 4:
				draw_circle(Vector2(0, -sz.y * 0.5), sz.x * (0.75 - i * 0.12), Color(col, 0.05 * (i + 1)))
		draw_texture_rect(art, Rect2(Vector2(-sz.x * 0.5, -sz.y), sz), false, Color(1, 1, 1, a) if active else Color(0.55, 0.55, 0.6, 1.0))
		if type == CrossroadsRules.TYPE:
			_draw_threads(sz, a)
		if type != "god" and type != "svarog":
			_glyph_at = Vector2(0, -sz.y - 34)
			_glyph_s = 26.0
	else:
		if type == "svarog":
			_draw_forge(col, a)
		draw_rect(Rect2(-W / 2.0, -H, W, H), Color(0.05, 0.06, 0.07, 0.95 * a))
		draw_rect(Rect2(-W / 2.0, -H, W, H), Color(col, a), false, 4.0 if near else 2.5)
		draw_rect(Rect2(-W / 2.0 + 10, -H + 12, W - 20, H - 12), Color(col, 0.18 * a))
		if type == CrossroadsRules.TYPE:
			_draw_threads(Vector2(W, H), a)
		_glyph_at = Vector2(0, -H - 52)
		_glyph_s = 30.0
	_sign_y = text_y
	_redraw_sign()

func _redraw_sign() -> void:
	if _sign != null:
		_sign.queue_redraw()

## Draws the sign on the `_sign` child (above the darkness): the type glyph
## (when the door has one), the text lines and the route door's enemy icons.
func _draw_sign() -> void:
	var a := 1.0 if active else 0.35
	if _glyph_s > 0.0:
		GodGlyph.door_icon(_sign, String(info.get("type", "")), String(info.get("god", "")), _glyph_at, _glyph_s, Color(colour(), a))
	_draw_lines(_sign, ThemeDB.fallback_font, _sign_y, a)

## The sign text: «за следующей комнатой:», the label, the note or «E — войти».
func _draw_lines(ci: CanvasItem, font: Font, text_y: float, a: float) -> void:
	var lines: PackedStringArray = []
	if is_reward_door():
		lines.append("за следующей комнатой:")
	lines.append(label())
	# Sign lines: the door's own (next_loc of the route choice: boss, resource),
	# then its type's (doors.json "lines", e.g. «Тёмная тропа»).
	var extra: Array = (info.get("lines", []) as Array).duplicate()
	extra.append_array((Tune.table("doors").get(String(info.get("type", "")), {}) as Dictionary).get("lines", []))
	for l: Variant in extra:
		lines.append(String(l))
	if note != "":
		lines.append(note)
	elif near and active:
		lines.append("E — войти")
	# translated, then wrapped at SIGN_W so a long line never runs into the
	# next door's sign (rows: [text, font size, colour])
	var rows: Array = []
	for i in lines.size():
		var fs := 13 if i == 0 and is_reward_door() else 15
		var col := Color(1, 1, 1, a) if i > 0 or not is_reward_door() else Color(0.8, 0.8, 0.75, a)
		for part in Door.wrap(font, Loc.t(lines[i]), fs, SIGN_W):
			rows.append([part, fs, col])
	for i in rows.size():
		ci.draw_string(font, Vector2(-SIGN_W * 0.5, text_y - (rows.size() - 1 - i) * 18), String(rows[i][0]), HORIZONTAL_ALIGNMENT_CENTER, SIGN_W, int(rows[i][1]), rows[i][2])
	var icons: Array = info.get("icons", [])
	if not icons.is_empty():
		_draw_icons(ci, icons, Vector2(0, text_y - rows.size() * 18 - ICON_PX * 0.5 - 4.0), a)

## `text` split at spaces into lines no wider than `w` px in `font` at size
## `fs` (a single word wider than `w` stays whole on its own line).
static func wrap(font: Font, text: String, fs: int, w: float) -> PackedStringArray:
	var out: PackedStringArray = []
	var cur := ""
	for word in text.split(" ", false):
		var tryl := word if cur == "" else cur + " " + word
		if cur != "" and font.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			out.append(cur)
			cur = word
		else:
			cur = tryl
	if cur != "" or out.is_empty():
		out.append(cur)
	return out

## Size of one enemy icon on a route door, px.
const ICON_PX: float = 44.0

## Route door (TZ LD-4): the first idle frame of up to three roster kinds of
## the location behind it, side by side, centred on `c`. A kind without drawn
## art gets a small dark disc.
func _draw_icons(ci: CanvasItem, ids: Array, c: Vector2, a: float) -> void:
	var n := ids.size()
	var gap := ICON_PX + 8.0
	for i in n:
		var p := c + Vector2((float(i) - (n - 1) * 0.5) * gap, 0.0)
		ci.draw_circle(p, ICON_PX * 0.56, Color(0.03, 0.04, 0.05, 0.75 * a))
		var fr := Door.icon_frame(String(ids[i]))
		if fr.is_empty():
			ci.draw_circle(p, ICON_PX * 0.2, Color(0.6, 0.6, 0.6, a))
			continue
		var src: Rect2 = fr.src
		var k := ICON_PX / maxf(src.size.x, src.size.y)
		var sz := src.size * k
		ci.draw_texture_rect_region(fr.tex, Rect2(p - sz * 0.5, sz), src, Color(1, 1, 1, a))

static var _icon_cache: Dictionary = {}

## {tex, cell, src} of kind `id`'s first idle frame (DrawnEnemyVisual
## registry), {} when it has no drawn sheet. `src` is the frame's opaque part
## (the cell trimmed of its transparent margin), so the figure fills the icon.
static func icon_frame(id: String) -> Dictionary:
	if _icon_cache.has(id):
		return _icon_cache[id]
	var out := {}
	var sk := DrawnEnemyVisual.sheet_kind(id)
	if sk != "":
		var row: Dictionary = (DrawnEnemyVisual.registry().get("kinds", {}) as Dictionary).get(sk, {})
		var path := DrawnEnemyVisual.ROOT + "%s/%s_idle.png" % [sk, sk]
		var cell: Array = row.get("cell", [])
		if cell.size() == 2 and ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			var cv := Vector2(float(cell[0]), float(cell[1]))
			var src := Rect2(Vector2.ZERO, cv)
			var img := tex.get_image()
			if img != null:
				if img.is_compressed():
					img.decompress()
				var used := img.get_region(Rect2i(Vector2i.ZERO, Vector2i(cv))).get_used_rect()
				if used.size.x > 0 and used.size.y > 0:
					src = Rect2(used)
			out = { "tex": tex, "cell": cv, "src": src }
	_icon_cache[id] = out
	return out

## Опасная дверь (redesign-plan БС-1): a dark gate with claw-torn planks and a
## red ink-outlined warning sign above it, pulsing; the Хозяин's eyes in the gap.
func _draw_danger(col: Color, a: float) -> void:
	var t := float(Time.get_ticks_msec()) / 1000.0
	var ink := Color("#0e0a08")
	var pulse := 0.75 + 0.25 * sin(t * 4.0)
	for i in 5:
		draw_circle(Vector2(0, -H * 0.5), 120.0 - i * 18.0, Color(col, 0.04 * (i + 1) * a * pulse))
	var arch := PackedVector2Array([Vector2(-W / 2.0, 0), Vector2(-W / 2.0, -H + 24.0), Vector2(-W / 4.0, -H), Vector2(W / 4.0, -H), Vector2(W / 2.0, -H + 24.0), Vector2(W / 2.0, 0)])
	draw_colored_polygon(arch, Color(0.07, 0.04, 0.05, 0.96 * a))
	var closed := arch.duplicate()
	closed.append(arch[0])
	draw_polyline(closed, ink, 7.0)
	draw_polyline(closed, Color(col, a), 3.0 if not near else 4.5)
	for k in 3:
		var x0 := -W * 0.3 + k * W * 0.3
		draw_line(Vector2(x0, -H * 0.15), Vector2(x0 + 14.0, -H * 0.75), Color(ink, a), 5.0)
		draw_line(Vector2(x0, -H * 0.15), Vector2(x0 + 14.0, -H * 0.75), Color(col.darkened(0.3), 0.8 * a), 2.0)
	var ey := -H * 0.55
	draw_circle(Vector2(-10, ey), 4.0, Color(1.0, 0.85, 0.4, a * pulse))
	draw_circle(Vector2(10, ey), 4.0, Color(1.0, 0.85, 0.4, a * pulse))
	var c := Vector2(0, -H - 52.0)
	var plate := PackedVector2Array([c + Vector2(0, -30), c + Vector2(30, 0), c + Vector2(0, 30), c + Vector2(-30, 0)])
	draw_colored_polygon(plate, Color(col, a))
	var sc := plate.duplicate()
	sc.append(plate[0])
	draw_polyline(sc, ink, 6.0)
	draw_line(c + Vector2(0, -14), c + Vector2(0, 6), Color(ink, a), 6.0)
	draw_circle(c + Vector2(0, 15), 3.5, Color(ink, a))
	queue_redraw()
