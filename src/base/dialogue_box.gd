## The base dialogue box (living-world §1.1; art bible 4.6 panel colours): the
## speaker's name and one line. Enter / E / pad A / B or a click on the box
## closes it after the ChoiceInput lockout; J / Space never do (BUG-0003).
## With `options` (prologue-and-endings §7 choices) it shows buttons instead:
## ← → / d-pad / mouse pick one, confirm emits `picked` and closes.
## Pauses the tree while open (`pause` false: the scene behind keeps moving).
## 1920x1080 layout. With a `portrait` (the speaker's drawn bust, NpcSprite)
## it shows it left in a 240x280 frame rising 80 px above the box and moves the
## name and text right (design/ux/dialogue-box.md §2).
class_name DialogueBox
extends Control

## Emitted when the player closes the box.
signal closed
## Emitted with the chosen option index (boxes with options only), before closed.
signal picked(i: int)

const BOX: Rect2 = Rect2(Vector2(260, 730), Vector2(1400, 270))
const OPT: Vector2 = Vector2(360, 56)
## Portrait frame (dialogue-box.md §2: 240x280, 80 px above the box).
const PORTRAIT: Rect2 = Rect2(Vector2(284, 650), Vector2(240, 280))

## Top edge of the box when `top` is set, px.
const TOP_Y: float = 48.0
## Left inset of the speaker name on the painted parchment: the header tab
## carries a knot emblem at its left end (UX review 2026-11-29: the name ran
## over it), px from the box edge.
const NAME_X_PAPER: float = 178.0

## True: the box sits at the top of the screen (in-world story scenes, where
## the speakers stand in the lower third the bottom box would cover; UX review
## 2026-11-29. The dialogue-box.md §2 camera lift cannot work there: the room's
## camera limit holds the floor at the bottom).
var top: bool = false
## Speaker name and the line.
var speaker: String = ""
var text: String = ""
## Button labels of a choice; empty = a plain line.
var options: PackedStringArray = []
var selected: int = 0
## Pauses the tree while open.
var pause: bool = true
## Speaker name colour.
var speaker_colour: Color = Color("#FFC94A")
## The speaker's portrait bust (square), null = none.
var portrait: Texture2D
var input: ChoiceInput
var _label: Label
## True when the painted parchment box is drawn (dark ink then).
var _paper: bool = false
const INK: Color = Color("#2b1a10")
## Extra box height a choice needs for its wrapped line and buttons, px
## (the bottom box grows up, the top box down; 0 for a plain line).
var _grow: float = 0.0
## Size of one option button at the current text scale, px.
var _opt: Vector2 = OPT

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	if pause:
		get_tree().paused = true
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiFont.size_to(_label, 34)
	# painted parchment (approved art): dark ink; loaded here, not in _draw
	_paper = UiArt.style("dialogue_box") != null
	UiArt.style("portrait_frame")
	UiArt.style("button_normal")
	UiArt.style("button_hover")
	_label.add_theme_color_override("font_color", INK if _paper else Color("#F2EAD8"))
	_label.text = Loc.t(text)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	var tw := BOX.size.x - 80.0 - _text_dx()
	var text_h := 130.0
	if not options.is_empty():
		# the line wraps to as many rows as it needs; the buttons sit under it
		# and the box grows to hold both (death-scene-nd_kos2.png: they overlapped)
		var font := _label.get_theme_font("font")
		var fs := UiFont.px(34)
		text_h = font.get_multiline_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, tw, fs).y + 6.0
		var widest := 0.0
		for o in options:
			widest = maxf(widest, ThemeDB.fallback_font.get_string_size(Loc.t(o), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(28)).x)
		_opt = Vector2(maxf(OPT.x, widest + 48.0), OPT.y * UiFont.px(28) / 28.0)
		_grow = choice_box_h(text_h, _opt.y, _opt_margin()) - BOX.size.y
	_label.position = box().position + Vector2(40 + _text_dx(), 90)
	_label.size = Vector2(tw, text_h)

func _process(dt: float) -> void:
	input.tick(dt)

func _input(ev: InputEvent) -> void:
	var was := InputGlyph.pad_first()
	InputGlyph.note(ev)
	if InputGlyph.pad_first() != was:
		queue_redraw()

## The box rect on screen, px (bottom, or the top with `top`).
func box() -> Rect2:
	var h := BOX.size.y + _grow
	return Rect2(Vector2(BOX.position.x, TOP_Y if top else BOX.end.y - h), Vector2(BOX.size.x, h))

## Height of a choice box: the 90 px header, the line (`text_h`), a 14 px gap,
## the buttons (`opt_h`) and `margin` under them for the confirm hint — never
## less than the plain box. Pure.
static func choice_box_h(text_h: float, opt_h: float, margin: float) -> float:
	return maxf(BOX.size.y, 90.0 + text_h + 14.0 + opt_h + margin)

## Space under the option buttons for the «выбрать · решить» hint, px
## (grows with the text scale).
func _opt_margin() -> float:
	return 44.0 + float(UiFont.px(30) - 30)

## The portrait frame on screen, px (rises 80 px above the box; hangs below a top box).
func portrait_rect() -> Rect2:
	if top:
		return Rect2(Vector2(PORTRAIT.position.x, TOP_Y + 60.0), PORTRAIT.size)
	return Rect2(Vector2(PORTRAIT.position.x, box().position.y + PORTRAIT.position.y - BOX.position.y), PORTRAIT.size)

## Left inset of the speaker name, px from the box edge.
func _name_x() -> float:
	if portrait:
		return 40.0 + _text_dx()
	return NAME_X_PAPER if _paper else 40.0

func _unhandled_input(ev: InputEvent) -> void:
	var r := input.read(ev, maxi(options.size(), 1))
	match r.act:
		ChoiceInput.Act.CONFIRM:
			get_viewport().set_input_as_handled()
			confirm()
		ChoiceInput.Act.PREV, ChoiceInput.Act.NEXT:
			if not options.is_empty():
				selected = posmod(selected + (-1 if r.act == ChoiceInput.Act.PREV else 1), options.size())
				queue_redraw()
				get_viewport().set_input_as_handled()
		ChoiceInput.Act.PICK:
			if not options.is_empty() and int(r.i) >= 0:
				selected = int(r.i)
				get_viewport().set_input_as_handled()
				confirm()

func _gui_input(ev: InputEvent) -> void:
	var rects: Array = option_rects() if not options.is_empty() else [box()]
	var r := input.read(ev, maxi(options.size(), 1), rects)
	if r.act == ChoiceInput.Act.PICK:
		accept_event()
		if not options.is_empty():
			selected = int(r.i)
		confirm()
	elif r.act == ChoiceInput.Act.HOVER and not options.is_empty() and int(r.i) != selected:
		selected = int(r.i)
		queue_redraw()

## Left shift of the name and text when a portrait is shown, px.
func _text_dx() -> float:
	return portrait_rect().end.x - box().position.x - 10.0 if portrait else 0.0

## Button rects of the options, screen px.
func option_rects() -> Array:
	var out: Array = []
	var total := options.size() * _opt.x + (options.size() - 1) * 40.0
	# centred under the text (clear of the portrait)
	var left := box().position.x + 40.0 + _text_dx()
	var x0 := left + (box().end.x - 40.0 - left - total) / 2.0
	for i in options.size():
		out.append(Rect2(Vector2(x0 + i * (_opt.x + 40.0), box().end.y - _opt.y - _opt_margin()), _opt))
	return out

## Confirms: picks the selected option (if any) and closes.
func confirm() -> void:
	if not options.is_empty():
		picked.emit(selected)
	close()

## Closes the box and unpauses.
func close() -> void:
	if pause:
		get_tree().paused = false
	closed.emit()
	queue_free()

func _draw() -> void:
	var font: Font = UiFont.get_font()
	if not (_paper and UiArt.draw_panel(self, box(), "dialogue_box")):
		draw_rect(box(), Color("#21170F", 0.93))
		draw_rect(box(), Color("#B3262E"), false, 4.0)
		draw_rect(box().grow(-8), Color("#E9DFC9", 0.5), false, 1.5)
	if portrait:
		var pr := portrait_rect()
		draw_rect(pr.grow(4), Color("#120D12"))
		draw_rect(pr, Color("#2A1E18"))
		var ts := portrait.get_size()
		var sw := ts.y * pr.size.x / pr.size.y
		draw_texture_rect_region(portrait, pr, Rect2((ts.x - sw) * 0.5, 0.0, sw, ts.y))
		if not UiArt.draw_panel(self, pr.grow(14), "portrait_frame"):
			draw_rect(pr, Color("#B3262E"), false, 4.0)
			draw_rect(pr.grow(-7), Color("#E9DFC9", 0.45), false, 1.5)
	# the name sits on the parchment's dark header tab: light either way
	draw_string_outline(UiFont.title(), box().position + Vector2(_name_x(), 62), Loc.t(speaker), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(36), 6, Color(0.08, 0.05, 0.03))
	draw_string(UiFont.title(), box().position + Vector2(_name_x(), 62), Loc.t(speaker), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(36), speaker_colour)
	if options.is_empty():
		# UX review 2026-11-29: the old «Enter / E / A — дальше» read faint;
		# now the key and pad glyphs in full ink, the last-used device bright.
		_draw_hint("дальше", "", 0.0)
		return
	var rects := option_rects()
	for i in options.size():
		var r: Rect2 = rects[i]
		var on := i == selected
		if not UiArt.draw_panel(self, r, "button_hover" if on else "button_normal"):
			draw_rect(r, Color("#3A2616") if on else Color("#21170F"))
			draw_rect(r, Color("#FFC94A") if on else Color("#A99C86", 0.6), false, 3.0 if on else 1.5)
		var base := Vector2(0, r.size.y * 0.5 + UiFont.px(28) * 0.35)
		draw_string_outline(font, r.position + base, Loc.t(options[i]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(28), 5, Color(0.08, 0.05, 0.03))
		draw_string(font, r.position + base, Loc.t(options[i]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(28), Color("#F2EAD8"))
	_draw_hint("решить", "← → выбрать ·", 26.0)

## Draws the confirm hint at the box's lower right: `pre` text, then the E key
## and pad A glyphs and `what`. `dy` moves it down, px.
func _draw_hint(what: String, pre: String, dy: float) -> void:
	var font: Font = UiFont.get_font()
	var fs := 30
	var col := INK if _paper else Color("#F2EAD8")
	var right := box().end.x - (110.0 if _paper else 40.0)
	var y := box().end.y - (58.0 if _paper else 30.0) + dy
	var w := InputGlyph.prompt_w("E", "A", what, fs)
	var x := right - w
	if pre != "":
		var pw := font.get_string_size(Loc.t(pre + " "), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x
		draw_string(font, Vector2(x - pw, y + fs * 0.32), Loc.t(pre), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs), col)
	InputGlyph.draw_prompt(self, Vector2(x, y), "E", "A", what, fs, col)
