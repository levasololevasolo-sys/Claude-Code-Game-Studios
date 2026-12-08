## Дверь «Встреча» (redesign-plan У-11): the meeting behind the door. The
## character on the left (a drawn Застава NPC frame tinted per meetings.json
## art.tint, or a procedural ink figure: figure, hut, pool, sack, mound, bath),
## the event text, then 2-3 option cards. Comic look: thick ink outline
## #0e0a08 on a moonlit blue-violet panel. ChoiceInput: arrows / d-pad / 1-3 /
## mouse choose, Enter / E / A / click take. An option the hero cannot pay is
## shut. Pauses the tree while open. Display only: emits `chosen`.
class_name MeetingScreen
extends Control

## The hero took option `i`.
signal chosen(i: int)

const INK: Color = Color("#0e0a08")
const MOON: Color = Color("#2a2850")
const MOON_HI: Color = Color("#5a5aa8")
const OPT: Vector2 = Vector2(1000, 120)
const OPT_X: float = 760.0
const OPT_TOP: float = 520.0
const OPT_GAP: float = 22.0

## The event row of meetings.json and the hero's run embers.
var event: Dictionary = {}
var embers: int = 0
var selected: int = 0
var input: ChoiceInput
var _t: float = 0.0
var _tex: Texture2D
var _pic: Texture2D
var _boxes: Dictionary = {}

const PANEL_BIG: String = "res://assets/art/ui/panel_big.webp"
const PANEL_CARD: String = "res://assets/art/ui/panel_card.webp"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	get_tree().paused = true
	selected = maxi(0, _first_open())

func _process(dt: float) -> void:
	input.tick(dt)
	_t += dt
	queue_redraw()

func _options() -> Array:
	return event.get("options", [])

## True when option `i` can be taken (its cost is affordable).
func open(i: int) -> bool:
	return i >= 0 and i < _options().size() and MeetingRules.affordable(_options()[i], embers)

func _first_open() -> int:
	for i in _options().size():
		if open(i):
			return i
	return -1

func _unhandled_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, _options().size())):
		get_viewport().set_input_as_handled()

func _gui_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, _options().size(), option_rects())):
		accept_event()

func _apply(r: Dictionary) -> bool:
	var n := _options().size()
	if n == 0:
		return false
	match r.act:
		ChoiceInput.Act.PREV:
			selected = posmod(selected - 1, n)
		ChoiceInput.Act.NEXT:
			selected = posmod(selected + 1, n)
		ChoiceInput.Act.HOVER:
			selected = r.i
		ChoiceInput.Act.CONFIRM:
			take(selected)
		ChoiceInput.Act.PICK:
			take(r.i)
		_:
			return false
	return true

## Option card rects in local px (stacked on the right).
func option_rects() -> Array:
	var out: Array = []
	for i in _options().size():
		out.append(Rect2(Vector2(OPT_X, OPT_TOP + i * (OPT.y + OPT_GAP)), OPT))
	return out

## Takes option `i` when it is open, then closes.
func take(i: int) -> void:
	if not open(i):
		return
	get_tree().paused = false
	chosen.emit(i)
	queue_free()

func _draw() -> void:
	var font: Font = UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.07, 0.86))
	var title := "Встреча: " + String(event.get("name", ""))
	draw_string_outline(UiFont.title(), Vector2(0, 120), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(50), 10, INK)
	draw_string(UiFont.title(), Vector2(0, 120), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(50), Color("#e8dcc0"))
	# the character panel
	var pr := Rect2(150, 200, 520, 760)
	# Visual audit 2026-12-02: the painted carved frame (ui panel_big), the
	# flat navy box only when the skin is missing.
	var frame := _box(PANEL_BIG, 40.0)
	if frame:
		draw_rect(pr, MOON)
		_draw_character(pr)
		draw_style_box(frame, pr.grow(22.0))
	else:
		draw_rect(pr.grow(8.0), INK)
		draw_rect(pr, MOON)
		draw_rect(pr.grow(-14.0), Color(MOON_HI, 0.5), false, 3.0)
		_draw_character(pr)
	draw_multiline_string(font, Vector2(OPT_X, 250), Loc.t(String(event.get("text", ""))), HORIZONTAL_ALIGNMENT_LEFT, OPT.x, UiFont.px(30), 6, Color(0.92, 0.9, 0.84))
	var hint := Loc.t("Enter / E / A / щелчок — выбрать") if _options().size() == 1 else Loc.t("← → / крестовина или 1–%d · Enter / E / A / щелчок — выбрать" % _options().size())
	draw_string(font, Vector2(OPT_X, 490), hint, HORIZONTAL_ALIGNMENT_LEFT, OPT.x, UiFont.px(22), Color(0.7, 0.7, 0.75))
	var rects := option_rects()
	for i in _options().size():
		_draw_option(font, rects[i], _options()[i], i)

func _draw_option(font: Font, r: Rect2, o: Dictionary, i: int) -> void:
	var sel := i == selected
	var ok := open(i)
	var card := _box(PANEL_CARD, 30.0)
	if card:
		card.modulate_color = Color(1.25, 1.15, 1.0) if sel and ok else (Color(0.8, 0.8, 0.85) if not ok else Color.WHITE)
		draw_style_box(card, r.grow(6.0))
		if sel:
			PaintFx.rect(self, r.grow(-10.0), Color("#ffd27a", 0.85 if ok else 0.4), false, 4.0)
	else:
		draw_rect(r.grow(6.0), INK)
		draw_rect(r, MOON.lerp(MOON_HI, 0.3) if sel and ok else MOON)
		if sel:
			draw_rect(r.grow(-8.0), Color("#ffd27a", 0.9 if ok else 0.4), false, 3.0)
	var a := 1.0 if ok else 0.45
	var cost := int((o.get("cost", {}) as Dictionary).get("embers", 0))
	var label := "%d. %s" % [i + 1, Loc.t(String(o.get("label", "")))]
	draw_string_outline(font, r.position + Vector2(28, 48), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 260, UiFont.px(32), 6, Color(INK, a))
	draw_string(font, r.position + Vector2(28, 48), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 260, UiFont.px(32), Color(0.96, 0.93, 0.85, a))
	draw_string(font, r.position + Vector2(28, 92), Loc.t(String(o.get("desc", ""))), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, UiFont.px(24), Color(0.75, 0.78, 0.95, a))
	if cost > 0:
		var cs := "%d углей" % cost if ok else "нужно %d углей" % cost
		draw_string(font, r.position + Vector2(r.size.x - 250, 48), Loc.t(cs), HORIZONTAL_ALIGNMENT_RIGHT, 222, UiFont.px(26), Color("#ffd27a") if ok else Color("#ff7a6a"))

## The character: a tinted drawn NPC frame, else a procedural ink figure.
func _draw_character(pr: Rect2) -> void:
	var art: Dictionary = event.get("art", {})
	if _draw_pic(pr, String(art.get("pic", ""))):
		return
	var npc := String(art.get("npc", ""))
	if npc != "" and _draw_npc(pr, npc, Color(String(art.get("tint", "#ffffff")))):
		return
	var body := Color(String(art.get("body", "#5a5a6a")))
	var trim := Color(String(art.get("trim", "#d8d0c0")))
	var c := pr.position + Vector2(pr.size.x / 2.0, pr.size.y - 120)
	var bob := sin(_t * 1.6) * 6.0
	# moon behind
	draw_circle(pr.position + Vector2(pr.size.x * 0.7, 150), 80.0, Color("#c8c8f0", 0.18))
	draw_rect(Rect2(pr.position + Vector2(14, pr.size.y - 110), Vector2(pr.size.x - 28, 96)), Color("#14122a"))
	match String(art.get("draw", "figure")):
		"hut":
			_hut(c, body, trim, bob)
		"pool":
			_pool(c, body, trim, bob)
		"sack":
			_sack(c, body, trim, bob)
		"mound":
			_mound(c, body, trim)
		"bath":
			_bath(c, body, trim)
		_:
			_figure(c, body, trim, bob)

## The painted scene of the meeting (meetings.json art.pic), cropped to fill
## `pr`. False when it has none: the NPC frame or the ink figure stand in.
func _draw_pic(pr: Rect2, path: String) -> bool:
	if path == "" or not ResourceLoader.exists(path):
		return false
	if _pic == null:
		_pic = load(path) as Texture2D
	var tw := float(_pic.get_width())
	var th := float(_pic.get_height())
	var k := maxf(pr.size.x / tw, pr.size.y / th)
	var src := Rect2(Vector2((tw - pr.size.x / k) * 0.5, (th - pr.size.y / k) * 0.5), pr.size / k)
	draw_texture_rect_region(_pic, pr, src)
	return true

## A 9-slice of a painted ui panel, null when the file is missing.
func _box(path: String, margin: float) -> StyleBoxTexture:
	if not _boxes.has(path):
		var sb: StyleBoxTexture = null
		if ResourceLoader.exists(path):
			sb = StyleBoxTexture.new()
			sb.texture = load(path)
			sb.set_texture_margin_all(margin)
			sb.draw_center = path != PANEL_BIG
		_boxes[path] = sb
	return _boxes[path]

## First idle frame of a Застава NPC sheet, tinted. False when it has no art.
func _draw_npc(pr: Rect2, id: String, tint: Color) -> bool:
	var row: Dictionary = (NpcSprite.registry().get("npcs", {}) as Dictionary).get(id, {})
	if row.is_empty():
		return false
	var idle: Dictionary = (row.get("anims", {}) as Dictionary).get("idle", {})
	var path := NpcSprite.ROOT + String(idle.get("sheet", ""))
	if not ResourceLoader.exists(path):
		return false
	if _tex == null:
		_tex = load(path) as Texture2D  # kept: a texture freed after the draw call renders white
	var tex := _tex
	var cols := maxi(1, int(idle.get("cols", 1)))
	var rows := maxi(1, int(idle.get("rows", 1)))
	var frames := maxi(1, int(idle.get("frames", 1)))
	var f := int(_t * float(idle.get("fps", 8))) % frames
	var cw := float(tex.get_width()) / cols
	var ch := float(tex.get_height()) / rows
	var src := Rect2((f % cols) * cw, (f / cols) * ch, cw, ch)
	var k := minf((pr.size.x - 40.0) / cw, (pr.size.y - 40.0) / ch)
	var sz := Vector2(cw, ch) * k
	var dst := Rect2(pr.position + Vector2((pr.size.x - sz.x) / 2.0, pr.size.y - sz.y - 20.0), sz)
	draw_texture_rect_region(tex, dst, src, tint)
	return true

func _ink_poly(pts: PackedVector2Array, fill: Color, w: float = 8.0) -> void:
	draw_colored_polygon(pts, fill)
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, INK, w, true)

func _figure(c: Vector2, body: Color, trim: Color, bob: float) -> void:
	var top := c + Vector2(0, -430 + bob)
	_ink_poly(PackedVector2Array([c + Vector2(-150, 0), top + Vector2(-70, 140), top + Vector2(70, 140), c + Vector2(150, 0)]), body)
	draw_circle(top + Vector2(0, 80), 78.0, INK)
	draw_circle(top + Vector2(0, 80), 70.0, body.darkened(0.25))
	_ink_poly(PackedVector2Array([top + Vector2(-90, 110), top + Vector2(0, -20), top + Vector2(90, 110)]), body.darkened(0.1))
	if int((event.get("art", {}) as Dictionary).get("eyes", 2)) == 1:  # Лихо Одноглазое
		draw_circle(top + Vector2(0, 88), 22.0, INK)
		draw_circle(top + Vector2(0, 88), 16.0, trim)
		draw_circle(top + Vector2(0, 88), 6.0, INK)
	else:
		for sx in [-1.0, 1.0]:
			draw_circle(top + Vector2(24 * sx, 90), 9.0, trim)
	draw_line(c + Vector2(-110, -40), c + Vector2(110, -40), trim, 6.0)
	draw_line(c + Vector2(190, 0), c + Vector2(170, -470 + bob), INK, 14.0)
	draw_line(c + Vector2(190, 0), c + Vector2(170, -470 + bob), trim.darkened(0.3), 7.0)

func _hut(c: Vector2, body: Color, trim: Color, bob: float) -> void:
	var y := -200.0 + bob
	for sx in [-1.0, 1.0]:
		var hip := c + Vector2(70 * sx, y)
		var knee := c + Vector2(110 * sx, y * 0.45)
		draw_polyline(PackedVector2Array([hip, knee, c + Vector2(80 * sx, 0)]), INK, 22.0)
		draw_polyline(PackedVector2Array([hip, knee, c + Vector2(80 * sx, 0)]), Color("#d8a050"), 11.0)
	var b := c + Vector2(0, y)
	_ink_poly(PackedVector2Array([b + Vector2(-170, 0), b + Vector2(-170, -200), b + Vector2(170, -200), b + Vector2(170, 0)]), body)
	_ink_poly(PackedVector2Array([b + Vector2(-210, -190), b + Vector2(0, -330), b + Vector2(210, -190)]), body.darkened(0.3))
	for k in 4:
		draw_line(b + Vector2(-170, -40 - k * 45), b + Vector2(170, -40 - k * 45), INK, 3.0)
	draw_rect(Rect2(b + Vector2(-45, -150), Vector2(90, 80)), INK)
	draw_rect(Rect2(b + Vector2(-37, -142), Vector2(74, 64)), Color(trim, 0.7 + 0.3 * sin(_t * 3.0)))

func _pool(c: Vector2, body: Color, trim: Color, bob: float) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		pts.append(c + Vector2(cos(a) * 220, sin(a) * 60 - 40))
	_ink_poly(pts, body)
	for k in 3:
		draw_arc(c + Vector2(0, -40), 60.0 + k * 50.0 + fmod(_t * 20.0, 50.0), PI * 1.1, PI * 1.9, 24, Color(trim, 0.4), 2.0)
	var h := c + Vector2(0, -140 + bob)
	draw_circle(h, 62.0, INK)
	draw_circle(h, 54.0, Color("#c8dce0"))
	for sx in [-1.0, 1.0]:
		draw_circle(h + Vector2(18 * sx, -4), 7.0, Color("#2a5060"))
		draw_polyline(PackedVector2Array([h + Vector2(46 * sx, -30), h + Vector2(120 * sx, 40), h + Vector2(180 * sx, 90)]), Color("#1e3a28"), 14.0)

func _sack(c: Vector2, body: Color, trim: Color, bob: float) -> void:
	var w := 1.0 + 0.06 * sin(_t * 5.0)
	_ink_poly(PackedVector2Array([c + Vector2(-150 * w, 0), c + Vector2(-170 * w, -170), c + Vector2(-60, -300 + bob), c + Vector2(60, -300 + bob), c + Vector2(170 * w, -170), c + Vector2(150 * w, 0)]), body)
	draw_line(c + Vector2(-70, -290 + bob), c + Vector2(70, -290 + bob), trim, 10.0)
	_ink_poly(PackedVector2Array([c + Vector2(-50, -300 + bob), c + Vector2(-80, -370 + bob), c + Vector2(80, -370 + bob), c + Vector2(50, -300 + bob)]), body.darkened(0.15), 6.0)

func _mound(c: Vector2, body: Color, trim: Color) -> void:
	var pts := PackedVector2Array()
	for k in 17:
		var a := PI + PI * k / 16.0
		pts.append(c + Vector2(cos(a) * 240, sin(a) * 200))
	_ink_poly(pts, body)
	_ink_poly(PackedVector2Array([c + Vector2(-40, -190), c + Vector2(-30, -330), c + Vector2(30, -330), c + Vector2(40, -190)]), Color("#6a6478"))
	draw_line(c + Vector2(0, -320), c + Vector2(0, -210), trim, 6.0)
	draw_line(c + Vector2(-20, -290), c + Vector2(20, -290), trim, 6.0)
	for k in 5:
		var s := fmod(_t * 0.4 + k * 0.2, 1.0)
		draw_circle(c + Vector2(sin(k * 2.3) * 120, -200 - s * 220), 10.0 * (1.0 - s), Color("#c8c0e0", 0.5 * (1.0 - s)))

func _bath(c: Vector2, body: Color, trim: Color) -> void:
	_ink_poly(PackedVector2Array([c + Vector2(-190, 0), c + Vector2(-190, -230), c + Vector2(190, -230), c + Vector2(190, 0)]), body)
	_ink_poly(PackedVector2Array([c + Vector2(-230, -220), c + Vector2(0, -340), c + Vector2(230, -220)]), body.darkened(0.3))
	draw_rect(Rect2(c + Vector2(-50, -170), Vector2(100, 170)), INK)
	draw_rect(Rect2(c + Vector2(-42, -162), Vector2(84, 162)), Color(trim, 0.35 + 0.15 * sin(_t * 2.0)))
	for k in 6:
		var s := fmod(_t * 0.3 + k / 6.0, 1.0)
		draw_circle(c + Vector2(120 + sin(s * TAU + k) * 30, -330 - s * 260), 24.0 + s * 30.0, Color(0.85, 0.85, 0.95, 0.35 * (1.0 - s)))
