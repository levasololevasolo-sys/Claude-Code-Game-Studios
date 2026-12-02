## A station menu of the base (Потап's armor, Сова's amulets, Капище Рода):
## a list of rows, the bank on top (economy-and-meta §3.6), the last row leaves.
## Rows come from `rows_fn` (re-read after every pick): {text, sub, enabled,
## note, price?, taken? (a thin gold frame and a gold sub: «куплено»)}. Up/down/left/right, d-pad, stick, number keys and the mouse move the
## highlight; Enter / E / pad A / B / a click picks (ChoiceInput, BUG-0002,
## BUG-0003); Esc leaves. Pauses the tree while open. 1920x1080 layout.
class_name ShopScreen
extends Control

## Emitted when the player leaves.
signal closed
## Emitted when the highlight moves to row `i` (armor try-on).
signal hovered(i: int)

const ROW_H: float = 92.0
const TOP: float = 250.0
const LEFT: float = 360.0
const WIDTH: float = 1200.0
const C_PANEL: Color = Color("#21170F", 0.92)
const C_RED: Color = Color("#B3262E")
const C_LINEN: Color = Color("#F2EAD8")
const C_DIM: Color = Color("#A99C86")
const C_GOLD: Color = Color("#FFC94A")
## A currency the bank is short of (price tags).
const C_SHORT: Color = Color("#E0604A")

## Menu title, e.g. "Кузнец Потап — Доспех".
var title: String = ""
## () -> Array[Dictionary] of rows.
var rows_fn: Callable
## (i) -> void, called when row i is picked (not for the leave row).
var pick_fn: Callable
## () -> String, the bank line.
var bank_fn: Callable
## (i) -> void, a second action on row i (T / pad X), e.g. the tree's toggle;
## invalid = none. `alt_hint` is added to the key line.
var alt_fn: Callable
var alt_hint: String = ""
var sel: int = 0
var input: ChoiceInput
var rows: Array = []
## Last result line ("Куплено", reason).
var status: String = ""
## First row shown: a list longer than MAX_ROWS scrolls with the highlight.
var top_i: int = 0
## Rows shown at once without scrolling; a scrolling list shows one fewer.
const MAX_ROWS: int = 8

func _ready() -> void:
	UiArt.warm()  # the painted skin, loaded before the first _draw
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	get_tree().paused = true
	refresh()

func _process(dt: float) -> void:
	input.tick(dt)

## Re-reads the rows.
func refresh() -> void:
	rows = rows_fn.call() if rows_fn.is_valid() else []
	sel = clampi(sel, 0, rows.size())
	top_i = scroll_top(sel, top_i, rows.size() + 1, MAX_ROWS)
	queue_redraw()

## Rows visible at once for `n` entries (all of them up to `max_rows`). Pure.
static func window(n: int, max_rows: int) -> int:
	return n if n <= max_rows else max_rows - 1

## First visible row keeping `sel` in view, moving `top` as little as possible. Pure.
static func scroll_top(sel: int, top: int, n: int, max_rows: int) -> int:
	var w := window(n, max_rows)
	if sel < top:
		top = sel
	elif sel >= top + w:
		top = sel - w + 1
	return clampi(top, 0, maxi(0, n - w))

func _rects() -> Array:
	var out: Array = []
	var w := window(rows.size() + 1, MAX_ROWS)
	for i in rows.size() + 1:
		var on := i >= top_i and i < top_i + w
		out.append(Rect2(LEFT, TOP + (i - top_i) * ROW_H, WIDTH, ROW_H - 10.0) if on else Rect2(-9999, -9999, 0, 0))
	return out

func _move(d: int) -> void:
	sel = posmod(sel + d, rows.size() + 1)
	top_i = scroll_top(sel, top_i, rows.size() + 1, MAX_ROWS)
	hovered.emit(sel)
	queue_redraw()

func _unhandled_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k and k.pressed and not k.echo:
		var code := k.keycode if k.keycode != KEY_NONE else k.physical_keycode
		if code == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
			return
		if code == KEY_UP or code == KEY_W:
			_move(-1)
			return
		if code == KEY_DOWN or code == KEY_S:
			_move(1)
			return
		if code == KEY_T and alt_fn.is_valid():
			get_viewport().set_input_as_handled()
			alt(sel)
			return
	var b := ev as InputEventJoypadButton
	if b and b.pressed and b.button_index == JOY_BUTTON_X and alt_fn.is_valid():
		get_viewport().set_input_as_handled()
		alt(sel)
		return
	if b and b.pressed and (b.button_index == JOY_BUTTON_DPAD_UP or b.button_index == JOY_BUTTON_DPAD_DOWN):
		_move(-1 if b.button_index == JOY_BUTTON_DPAD_UP else 1)
		return
	var r := input.read(ev, rows.size() + 1)
	match r.act:
		ChoiceInput.Act.PREV:
			_move(-1)
		ChoiceInput.Act.NEXT:
			_move(1)
		ChoiceInput.Act.CONFIRM:
			get_viewport().set_input_as_handled()
			pick(sel)
		ChoiceInput.Act.PICK:
			get_viewport().set_input_as_handled()
			pick(int(r.i))

func _gui_input(ev: InputEvent) -> void:
	var r := input.read(ev, rows.size() + 1, _rects())
	if r.act == ChoiceInput.Act.HOVER and int(r.i) != sel:
		sel = int(r.i)
		hovered.emit(sel)
		queue_redraw()
	elif r.act == ChoiceInput.Act.PICK:
		accept_event()
		pick(int(r.i))

## Picks row `i` (the row after the last one leaves).
func pick(i: int) -> void:
	sel = i
	if i >= rows.size():
		close()
		return
	var row: Dictionary = rows[i]
	Audio.play(&"ui_forge_buy" if bool(row.get("enabled", true)) else &"ui_error_clank")
	if not bool(row.get("enabled", true)):
		status = String(row.get("note", ""))
	else:
		status = ""
		if pick_fn.is_valid():
			pick_fn.call(i)
	refresh()

## The second action on row `i` (not the leave row), then the rows are re-read.
func alt(i: int) -> void:
	if i >= rows.size() or not alt_fn.is_valid():
		return
	alt_fn.call(i)
	status = ""
	refresh()

## Draws a row's price tags right-aligned on its name line (UX review
## 2026-11-29, affordability): `parts` = ShopRules.price_parts. A currency
## the bank holds: a filled gold diamond and linen text; a short one: a hollow
## red diamond and red «have/need» (shape and colour both differ).
## When the full tags would run into the row's name (`left` = where the name
## ends), each tag falls back to its "short" text (short resource name, no
## «добывается» hint).
func _draw_price(font: Font, r: Rect2, parts: Array, left: float = 0.0) -> void:
	var x := r.end.x - 20.0
	var key := "text"
	var full := 0.0
	for p: Dictionary in parts:
		full += font.get_string_size(Loc.t(String(p.get("text", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 36.0
	if x - full < left:
		key = "short"
	for i in range(parts.size() - 1, -1, -1):
		var p: Dictionary = parts[i]
		var ok := bool(p.get("ok", true))
		var txt := String(p.get(key, p.get("text", "")))
		var tw := font.get_string_size(Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26)).x
		x -= tw
		draw_string(font, Vector2(x, r.position.y + 37), Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26), C_LINEN if ok else C_SHORT)
		var c := Vector2(x - 14.0, r.position.y + 28)
		var dia := PackedVector2Array([c + Vector2(0, -8), c + Vector2(7, 0), c + Vector2(0, 8), c + Vector2(-7, 0), c + Vector2(0, -8)])
		if ok:
			draw_colored_polygon(dia, C_GOLD)
		else:
			draw_polyline(dia, C_SHORT, 2.5)
		x -= 36.0

## Leaves the menu and unpauses.
func close() -> void:
	get_tree().paused = false
	closed.emit()
	queue_free()

func _draw() -> void:
	var font: Font = UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.04, 0.55))
	var n := rows.size() + 1
	var w := window(n, MAX_ROWS)
	var h := TOP + w * ROW_H + 40.0
	var panel := Rect2(LEFT - 40, 110, WIDTH + 80, h - 70)
	if not UiArt.draw_nine(self, panel, "panel_big", 0.5):
		draw_rect(panel, C_PANEL)
		draw_rect(panel, C_RED, false, 4.0)
		draw_rect(panel.grow(-8), Color("#E9DFC9", 0.5), false, 1.5)
	draw_string(UiFont.title(), Vector2(LEFT, 170), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, WIDTH, UiFont.px(44), C_GOLD)
	if bank_fn.is_valid():
		# RX-01 / RX-06 (visual-audit 2026-12-02): the bank line sits on a dark
		# ink plate over the frame's top ornament and moss, and steps its size
		# down so it never runs past the panel's right edge.
		var bank := Loc.t(String(bank_fn.call()))
		var bfs := 26
		while bfs > 18 and font.get_string_size(bank, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(bfs)).x > WIDTH - 20.0:
			bfs -= 1
		var bw := font.get_string_size(bank, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(bfs)).x
		_ink_plate(Rect2(LEFT - 14, 218 - font.get_ascent(UiFont.px(bfs)) - 8, bw + 28, font.get_height(UiFont.px(bfs)) + 14))
		draw_string(font, Vector2(LEFT, 218), bank, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, UiFont.px(bfs), C_LINEN.lerp(C_DIM, 0.4))
	var rects := _rects()
	if top_i > 0:
		draw_string(font, Vector2(LEFT, TOP - 14), Loc.t("▲"), HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, UiFont.px(24), C_GOLD)
	if top_i + w < n:
		draw_string(font, Vector2(LEFT, TOP + w * ROW_H + 14), Loc.t("▼ ещё %d" % (n - top_i - w)), HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, UiFont.px(24), C_GOLD)
	for i in range(top_i, top_i + w):
		var r: Rect2 = rects[i]
		var on := i == sel
		var row: Dictionary = rows[i] if i < rows.size() else { "text": "Уйти", "sub": "Esc", "enabled": true }
		var en := bool(row.get("enabled", true))
		if on:
			draw_rect(r, Color(1.0, 0.79, 0.29, 0.14))
			draw_rect(r, C_GOLD, false, 3.0)
		elif bool(row.get("taken", false)):
			draw_rect(r.grow(-2), C_GOLD, false, 1.5)  # «куплено» (road pack): a thin gold frame
		var name_t := Loc.t(String(row.get("text", "")))
		draw_string(font, r.position + Vector2(20, 38), name_t, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 40, UiFont.px(30), C_LINEN if en else C_DIM)
		_draw_price(font, r, row.get("price", []), r.position.x + 44.0 + font.get_string_size(name_t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(30)).x)
		var sub := String(row.get("sub", ""))
		if not en and String(row.get("note", "")) != "":
			sub += "   — " + String(row.note)
		draw_string(font, r.position + Vector2(20, 70), Loc.t(sub), HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 40, UiFont.px(22), (C_GOLD if bool(row.get("taken", false)) else C_DIM) if en or String(row.get("note", "")) == "" else Color("#C2502A"))
	if status != "":
		# RX-14: inside the frame on an ink plate (on the border it was unreadable)
		var stw := minf(font.get_string_size(Loc.t(status), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26)).x, WIDTH - 260.0)
		_ink_plate(Rect2(LEFT - 14, h + 4 - font.get_ascent(UiFont.px(26)) - 8, stw + 28, font.get_height(UiFont.px(26)) + 14))
		draw_string(font, Vector2(LEFT, h + 4), Loc.t(status), HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 260.0, UiFont.px(26), Color("#ff8a5c"))
	draw_string(font, Vector2(0, 1040), Loc.t("↑↓ / ←→ выбрать · Enter / E / A — взять · Esc — уйти") + ((" · " + Loc.t(alt_hint)) if alt_hint != "" else ""), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(24), C_DIM)

## A dark painted ink plate under a line of text drawn over the frame art.
func _ink_plate(r: Rect2) -> void:
	var t := PaintFx.tex("fx_stroke")
	if t:
		draw_texture_rect(t, r.grow_individual(10, 2, 10, 2), false, Color(0.05, 0.03, 0.02, 0.85))
	else:
		draw_rect(r, Color(0.05, 0.03, 0.02, 0.8))
