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
## room layer (Ward.Z), like the other signs (navi_hazards, braziers),
## so a dark haven or fork still reads; the frame itself stays in the dark.
const SIGN_Z: int = Ward.Z + 1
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
	_sign.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # the 2x board
	_sign.draw.connect(_draw_sign)
	add_child(_sign)
	add_to_group(UiState.HINT_GROUP)
	add_to_group(GROUP)

# The sign plate (ux-designer ТЗ UX-7), laid out in 1080p screen px. Since
# owner 2026-12-02 it is a nailed wooden board (WorldText.board) with the lines
# burnt in, not a dark plate.
## Plate padding x / y, px: the text clears the board's nails and rim.
const PAD: Vector2 = WorldText.BOARD_PAD
## Narrowest plate, px.
const PLATE_MIN_W: float = 220.0
## Safe zone kept from the screen edges, px.
const SAFE: float = 64.0
## The top-left HUD block (Flare wheel, hp bar, coals, weapon card) in screen px.
const HUD_CORNER: Rect2 = Rect2(0.0, 0.0, 470.0, 172.0)
## Vertical step when two plates overlap, px.
const STACK_STEP: float = 36.0
## Gap a plate keeps from the corner minimap, px.
const PLATE_GAP: float = 12.0
## Line sizes: «за следующей комнатой:», the reward, «E — войти» / the note.
const FS_HEAD: int = 18
const FS_REWARD: int = 26
const FS_KEY: int = 22
## Group of the doors whose plates are laid out together.
const GROUP: StringName = &"door_plates"


## Screen margin (px) around the view inside which a door counts as on screen.
const VIEW_MARGIN: float = 320.0

var _was_on_screen: bool = false

func _process(_dt: float) -> void:
	# The plate follows the camera in screen space, so a door in view redraws
	# every frame; one far off screen does not (a level holds ~100 doors, and
	# each plate lays out against its neighbours: redrawing all of them every
	# frame cost ~11 ms on an RTX 3050 PC, perf 2026-11-30).
	var on := on_screen()
	if on or _was_on_screen:
		queue_redraw()
	_was_on_screen = on

## True when the door stands inside the view grown by VIEW_MARGIN.
func on_screen() -> bool:
	if not is_inside_tree():
		return false
	var at := get_global_transform_with_canvas().origin
	return Rect2(Vector2.ZERO, get_viewport_rect().size).grow(VIEW_MARGIN).has_point(at)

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
		_sign_y = (-ART_H - 90.0) if GodGlyph.art("door_danger_1") else -H - 100.0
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

## Draws the sign on the `_sign` child (above the room layer): the type glyph
## (when the door has one), the text lines and the route door's enemy icons.
func _draw_sign() -> void:
	var a := 1.0 if active else 0.35
	if _glyph_s > 0.0:
		GodGlyph.door_icon(_sign, String(info.get("type", "")), String(info.get("god", "")), _glyph_at, _glyph_s, Color(colour(), a))
	_draw_lines(_sign, UiFont.get_font(), _sign_y, a)

## The plate's lines: [{text, size, colour}] — «за следующей комнатой:» (reward
## doors), the label in the sign colour, then the note or «E — войти» (nearest
## door only). Texts are translated.
func plate_lines(a: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_reward_door():
		out.append({ "text": Loc.t("за следующей комнатой:"), "size": FS_HEAD, "colour": Color(0.86, 0.83, 0.76, a) })
	var col := colour().lightened(0.25)
	col.a = a
	out.append({ "text": Loc.t(label()), "size": FS_REWARD, "colour": col })
	# Sign lines: the door's own (next_loc of the route choice: boss, resource,
	# LD-4), then its type's (doors.json "lines", e.g. «Тёмная тропа»).
	var extra: Array = (info.get("lines", []) as Array).duplicate()
	extra.append_array((Tune.table("doors").get(String(info.get("type", "")), {}) as Dictionary).get("lines", []))
	for l: Variant in extra:
		out.append({ "text": Loc.t(String(l)), "size": FS_HEAD, "colour": Color(1, 1, 1, a) })
	if note != "":
		out.append({ "text": Loc.t(note), "size": FS_KEY, "colour": Color(1, 1, 1, a) })
	elif near and active and GameSettings.prompts_on:
		out.append({ "text": GameSettings.prompt("E — войти"), "size": FS_KEY, "colour": Color(1.0, 0.86, 0.5, a) })
	return out

## Plate size for lines of widths `ws` and heights `hs`: text plus PAD, at least
## PLATE_MIN_W wide. Pure.
static func plate_size(ws: Array[float], hs: Array[float]) -> Vector2:
	var w := 0.0
	var h := 0.0
	for x in ws:
		w = maxf(w, x)
	for y in hs:
		h += y
	return Vector2(maxf(w + PAD.x * 2.0, PLATE_MIN_W), h + PAD.y * 2.0)

## Plate rect of size `sz` centred on screen x `cx`, bottom at `bottom`, kept
## inside [SAFE, screen − SAFE] (x and the top edge). Pure.
static func plate_rect(cx: float, bottom: float, sz: Vector2, screen: Vector2) -> Rect2:
	var lo := SAFE + sz.x * 0.5
	var hi := screen.x - SAFE - sz.x * 0.5
	var x := clampf(cx, lo, hi) if lo <= hi else screen.x * 0.5
	var y := maxf(bottom - sz.y, SAFE)
	return Rect2(x - sz.x * 0.5, y, sz.x, sz.y)

## Vertical offsets that pull overlapping plates apart: in order, each plate
## rises STACK_STEP px until it clears every plate placed before it. Pure.
static func separate(rects: Array[Rect2]) -> Array[float]:
	var out: Array[float] = []
	var placed: Array[Rect2] = []
	for r in rects:
		var dy := 0.0
		var q := r
		for _i in 8:
			var hit := false
			for p in placed:
				if p.intersects(q):
					hit = true
					break
			if not hit:
				break
			dy -= STACK_STEP
			q = Rect2(r.position + Vector2(0, dy), r.size)
		placed.append(q)
		out.append(dy)
	return out

## This door's plate in screen px before separation (text_y = local y of its
## bottom), with the line heights in `hs`.
func _screen_plate(font: Font, text_y: float, lines: Array[Dictionary], hs: Array[float]) -> Rect2:
	# text measures are cached per line set (texts, sizes, text scale)
	var key := str(UiFont.px(100))
	for l in lines:
		key += "|%s@%d" % [l.text, int(l.size)]
	if key != _measure_key:
		_measure_key = key
		_measure_ws.clear()
		_measure_hs.clear()
		for l in lines:
			_measure_ws.append(font.get_string_size(String(l.text), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(int(l.size))).x)
			_measure_hs.append(font.get_height(UiFont.px(int(l.size))))
	var ws: Array[float] = _measure_ws.duplicate()
	hs.append_array(_measure_hs)
	var at := get_global_transform_with_canvas() * Vector2(0, text_y)
	var r := plate_rect(at.x, at.y, plate_size(ws, hs), get_viewport_rect().size)
	r = clear_of(r, Minimap.covered(get_tree()), get_viewport_rect().size)  # owner bug 2026-12-02: the lair sign under the minimap
	# Visual audit 2026-12-02: nor over the hero's corner of the HUD (Flare
	# wheel, hp bar, weapon card): signs of left doors sat on the hp bar.
	return clear_of(r, HUD_CORNER, get_viewport_rect().size)

## Plate `r` moved off the screen area `block` (the corner minimap; Rect2() =
## none): straight under it (the door stays under its sign, and the top band
## holds the HUD banners), or to its left when under it would leave the
## screen. Unchanged when they do not touch. Pure.
static func clear_of(r: Rect2, block: Rect2, screen: Vector2) -> Rect2:
	if block.size == Vector2.ZERO or not r.intersects(block.grow(PLATE_GAP)):
		return r
	var below := block.end.y + PLATE_GAP
	if below + r.size.y <= screen.y - SAFE:
		return Rect2(Vector2(r.position.x, below), r.size)
	return Rect2(Vector2(maxf(block.position.x - PLATE_GAP - r.size.x, SAFE), r.position.y), r.size)

var _measure_key: String = ""
var _measure_ws: Array[float] = []
var _measure_hs: Array[float] = []

## Draws the plate on `ci` (the sign child, above the room layer) in screen space (UX-7): fill, the lines centred, clamped to
## the safe zone with the camera, lifted when it overlaps a neighbour's plate.
func _draw_lines(ci: CanvasItem, font: Font, text_y: float, a: float) -> void:
	if UiState.modal_open:
		return  # UX-8: no world hint under a modal screen
	if not on_screen():
		return
	font = WorldText.font()
	var lines := plate_lines(a)
	var hs: Array[float] = []
	var mine := _screen_plate(font, text_y, lines, hs)
	_plate_y = text_y
	# lay out with the other doors' plates, ordered by screen x then id
	var doors: Array = get_tree().get_nodes_in_group(GROUP).filter(func(d: Node) -> bool:
		return d is Door and d.is_inside_tree() and d.visible and not d.is_queued_for_deletion() and (d == self or (d as Door).on_screen()))
	doors.sort_custom(func(p: Door, q: Door) -> bool:
		var px := p.get_global_transform_with_canvas().origin.x
		var qx := q.get_global_transform_with_canvas().origin.x
		return px < qx if px != qx else p.get_instance_id() < q.get_instance_id())
	var rects: Array[Rect2] = []
	var me := -1
	for d: Door in doors:
		if d == self:
			me = rects.size()
			rects.append(mine)
		else:
			var dh: Array[float] = []
			rects.append(d._screen_plate(font, d._plate_y, d.plate_lines(1.0), dh))
	var dy := separate(rects)[me] if me >= 0 else 0.0
	var r := Rect2(mine.position + Vector2(0, dy), mine.size)
	var screen := ci.get_global_transform_with_canvas().affine_inverse()
	ci.draw_set_transform_matrix(screen)
	WorldText.board(ci, r, a, screen)
	var y := r.position.y + PAD.y
	for i in lines.size():
		var l: Dictionary = lines[i]
		var fs := int(l.size)
		var base := y + font.get_ascent(UiFont.px(fs))
		var col: Color = l.colour
		WorldText.carved(ci, Vector2(r.position.x, base), String(l.text), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(fs), WorldText.on_wood(Color(col, 1.0)), col.a)
		y += hs[i]
	var icons: Array = info.get("icons", [])
	if not icons.is_empty():  # route door (LD-4): roster icons over the plate
		_draw_icons(ci, icons, Vector2(r.get_center().x, r.position.y - ICON_PX * 0.5 - 4.0), a)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

## Local y of the plate's bottom from the last draw (neighbours lay out with it).
var _plate_y: float = -H - 100.0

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
## Painted (assets/art/gods door_danger_<0 shut | 1 idle | 2 hero near> and
## sign_danger) when the art is there, else drawn.
func _draw_danger(col: Color, a: float) -> void:
	var t := float(Time.get_ticks_msec()) / 1000.0
	var ink := Color("#0e0a08")
	var pulse := 0.75 + 0.25 * sin(t * 4.0)
	for i in 5:
		draw_circle(Vector2(0, -H * 0.5), 120.0 - i * 18.0, Color(col, 0.04 * (i + 1) * a * pulse))
	var art := GodGlyph.art("door_danger_%d" % ((2 if near else 1) if active else 0))
	if art:
		var sz := art.get_size() * (ART_H / art.get_height())
		draw_texture_rect(art, Rect2(Vector2(-sz.x * 0.5, -sz.y), sz), false, Color(1, 1, 1, 1) if active else Color(0.6, 0.6, 0.65, 1.0))
		var sg := GodGlyph.art("sign_danger")
		var sc0 := Vector2(0, -sz.y - 38.0 - 4.0 * pulse)
		if sg:
			var ss := Vector2(64, 64) * (1.0 + 0.04 * pulse)
			draw_texture_rect(sg, Rect2(sc0 - ss * 0.5, ss), false, Color(1, 1, 1, a))
		else:
			_draw_danger_sign(sc0, col, a)
		queue_redraw()
		return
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
	_draw_danger_sign(Vector2(0, -H - 52.0), col, a)
	queue_redraw()

## The drawn red diamond warning sign centred at `c`.
func _draw_danger_sign(c: Vector2, col: Color, a: float) -> void:
	var ink := Color("#0e0a08")
	var plate := PackedVector2Array([c + Vector2(0, -30), c + Vector2(30, 0), c + Vector2(0, 30), c + Vector2(-30, 0)])
	draw_colored_polygon(plate, Color(col, a))
	var sc := plate.duplicate()
	sc.append(plate[0])
	draw_polyline(sc, ink, 6.0)
	draw_line(c + Vector2(0, -14), c + Vector2(0, 6), Color(ink, a), 6.0)
	draw_circle(c + Vector2(0, 15), 3.5, Color(ink, a))
