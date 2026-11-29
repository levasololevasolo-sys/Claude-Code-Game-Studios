## Button prompts drawn as glyphs (UX review 2026-11-29; redesign И-13 / И-11):
## a keyboard key cap and the gamepad face button side by side, the glyph of
## the device used last drawn bright, the other one dimmed. Drawn
## procedurally in the comic look: thick dark ink outline #0e0a08, parchment
## cap for keys, a round moonlit button for the pad. Text is passed in by the
## caller (player-facing strings stay with the screen that owns them).
## `note(ev)` keeps the last device; screens that show prompts call it from
## their input handlers.
class_name InputGlyph
extends RefCounted

const INK: Color = Color("#0e0a08")
const CAP: Color = Color("#E9DFC9")
const CAP_TEXT: Color = Color("#2b1a10")
const PAD: Color = Color("#3A3F6B")
const PAD_TEXT: Color = Color("#F2EAD8")

## True when the last input came from a gamepad (null event history: true
## when a pad is connected).
static var pad: bool = false
static var _seen: bool = false

## Notes the device of `ev` (keys and mouse buttons = keyboard, pad buttons
## and a pushed stick = gamepad).
static func note(ev: InputEvent) -> void:
	var p := device_of(ev)
	if p >= 0:
		pad = p == 1
		_seen = true

## 1 for a gamepad event, 0 for keyboard / mouse, -1 when it says nothing
## (mouse motion, released stick). Pure (tested).
static func device_of(ev: InputEvent) -> int:
	if ev is InputEventJoypadButton:
		return 1 if (ev as InputEventJoypadButton).pressed else -1
	if ev is InputEventJoypadMotion:
		return 1 if absf((ev as InputEventJoypadMotion).axis_value) > 0.5 else -1
	if ev is InputEventKey or ev is InputEventMouseButton:
		return 0 if ev.is_pressed() else -1
	return -1

## True when the pad glyph should be the bright one.
static func pad_first() -> bool:
	if _seen:
		return pad
	return not Input.get_connected_joypads().is_empty()

## Width of a key cap / pad button glyph for `label` at font size `fs`.
static func glyph_w(label: String, fs: int, is_pad: bool) -> float:
	var f: Font = ThemeDB.fallback_font
	var tw := f.get_string_size(Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x
	return fs * 1.35 if is_pad else maxf(fs * 1.35, tw + fs * 0.8)

## Draws one glyph with its left edge at `pos.x`, vertically centred on
## `pos.y`; returns its width. `on` false draws it dimmed.
static func draw_glyph(ci: CanvasItem, pos: Vector2, label: String, fs: int, is_pad: bool, on: bool = true) -> float:
	var f: Font = ThemeDB.fallback_font
	var w := glyph_w(label, fs, is_pad)
	var h := fs * 1.35
	var a := 1.0 if on else 0.62
	var tsz := int(fs * 0.8)
	var ts := f.get_string_size(Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(tsz))
	var base := Vector2(pos.x + (w - ts.x) * 0.5, pos.y + ts.y * 0.32)
	if is_pad:
		var c := Vector2(pos.x + w * 0.5, pos.y)
		ci.draw_circle(c, h * 0.5 + 3.0, Color(INK, a))
		ci.draw_circle(c, h * 0.5 - 1.0, Color(PAD, a))
		ci.draw_arc(c, h * 0.5 - 4.0, PI * 1.1, PI * 1.9, 10, Color(1, 1, 1, 0.25 * a), 2.0)
		ci.draw_string(f, base, Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(tsz), Color(PAD_TEXT, a))
	else:
		var r := Rect2(pos.x, pos.y - h * 0.5, w, h)
		ci.draw_rect(r.grow(3.0), Color(INK, a))
		ci.draw_rect(r, Color(CAP, a))
		ci.draw_rect(Rect2(r.position.x, r.end.y - 4.0, r.size.x, 4.0), Color(0.55, 0.45, 0.32, a))
		ci.draw_string(f, base, Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(tsz), Color(CAP_TEXT, a))
	return w

## Total width of a prompt: key glyph, pad glyph, gap, text.
static func prompt_w(key: String, pad_label: String, text: String, fs: int) -> float:
	var f: Font = ThemeDB.fallback_font
	return glyph_w(key, fs, false) + fs * 0.35 + glyph_w(pad_label, fs, true) + fs * 0.5 + f.get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x

## Draws «[key] (pad) text» starting at `pos` (left, vertical centre); the
## glyph of the device used last is bright. `outline` > 0 rings the text with
## ink for drawing over the game world. Returns the width.
static func draw_prompt(ci: CanvasItem, pos: Vector2, key: String, pad_label: String, text: String, fs: int, colour: Color, outline: int = 0) -> float:
	var f: Font = ThemeDB.fallback_font
	var pf := pad_first()
	var x := pos.x
	x += draw_glyph(ci, Vector2(x, pos.y), key, fs, false, not pf) + fs * 0.35
	x += draw_glyph(ci, Vector2(x, pos.y), pad_label, fs, true, pf) + fs * 0.5
	var ts := f.get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs))
	var base := Vector2(x, pos.y + ts.y * 0.3)
	if outline > 0:
		ci.draw_string_outline(f, base, Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs), outline, INK)
	ci.draw_string(f, base, Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs), colour)
	return x - pos.x + ts.x
