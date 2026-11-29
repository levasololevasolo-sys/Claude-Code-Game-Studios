## A staging direction made visible (review engagement #2 / logic #13): the
## `cue` text of a navi scene step as a comic narration box — a parchment
## rectangle with a dark ink outline and the text in italics — that fades in,
## holds and fades out over `time` s. On a black scene it sits at the middle of
## the screen, over the live base / lair at the bottom (the dialogue box is at
## the top there). The scene waits for `done` (review2 engagement B3): the
## caption ends by time, a tap of the interact key (press and release) ends it
## early, and while the key is held it stays past its time. A press carried
## over from the box before it does not count until it is released, and a
## press in the first `grace()` s does not count either (review3 engagement B8:
## the habitual [E] that closed the box before ended the caption unread).
## Usage: `var c := StoryCaption.make("Огонь гаснет.", 3.0, true); layer.add_child(c)`.
class_name StoryCaption
extends PanelContainer

## The caption is over (time, tap or release after a hold); it fades out and frees itself.
signal done

## Parchment fill and ink of the box (comic narration box).
const PAPER: Color = Color("#E9DDBF")
const INK: Color = Color("#2b1a10")
## Box width and its y on a black scene / over the live scene (1920x1080).
const WIDTH: float = 1200.0
const Y_BLACK: float = 600.0
const Y_LIVE: float = 860.0
## Shear of the italic face (x per y).
const ITALIC: float = 0.3

var text: String = ""
var time: float = 2.0
var on_black: bool = true
## Most seconds a fresh caption ignores the interact key (grace(); StoryScene
## sets it from tuning navi_cue_grace).
var grace_max: float = 0.8
var _t: float = 0.0
var label: Label
## True once `done` was emitted (the caption is fading out).
var over: bool = false
## Key state of the last tick, and whether a press began while the caption showed.
var _down: bool = true
var _armed: bool = false
var _out: float = 0.0

## A caption of `p_text` for `p_time` s; `p_black` places it for a black scene.
static func make(p_text: String, p_time: float, p_black: bool) -> StoryCaption:
	var c := StoryCaption.new()
	c.text = p_text
	c.time = maxf(p_time, 0.1)
	c.on_black = p_black
	return c

## Seconds from the start in which a press of the interact key is ignored:
## min(grace_max, time * 0.3).
func grace() -> float:
	return minf(grace_max, time * 0.3)

## Seconds a caption of `p_text` stays: the step's `t`, at least `min_s`, and
## long enough to read at `cps` characters per s. Pure.
static func duration(p_text: String, t: float, min_s: float, cps: float) -> float:
	return maxf(t, maxf(min_s, float(p_text.length()) / maxf(cps, 1.0)))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(4)
	sb.set_content_margin_all(18)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_offset = Vector2(6, 6)
	add_theme_stylebox_override("panel", sb)
	label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(WIDTH - 60.0, 0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fv := FontVariation.new()
	var base: Font = load(UiFont.PATH_REGULAR) as Font if ResourceLoader.exists(UiFont.PATH_REGULAR) else ThemeDB.fallback_font
	fv.base_font = base
	fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(ITALIC, 1), Vector2.ZERO)
	label.add_theme_font_override("font", fv)
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", INK)
	add_child(label)
	modulate.a = 0.0
	_place.call_deferred()

func _place() -> void:
	size = Vector2(WIDTH, 0)
	reset_size()
	position = Vector2((1920.0 - size.x) / 2.0, (Y_BLACK if on_black else Y_LIVE) - size.y / 2.0)

## One frame of `dt` s with the interact key `down`: true when the caption
## ended on this tick (it emits `done` then). The first tick only reads the
## key, so a press held from the box before is not a tap. Pure over its state.
func tick(dt: float, down: bool) -> bool:
	if over:
		return false
	var first := _t == 0.0 and not _armed and _down
	if first:
		_down = down
	elif down and not _down and _t >= grace():
		_armed = true
	elif not down and _down and _armed:
		_end()
		return true
	_down = down
	_t += dt
	if _t >= time and not (_armed and down):
		_end()
		return true
	return false

func _end() -> void:
	over = true
	done.emit()

func _process(dt: float) -> void:
	if over:
		_out += dt
		modulate.a = clampf(1.0 - _out / 0.2, 0.0, 1.0)
		if _out >= 0.2:
			queue_free()
		return
	tick(dt, Input.is_action_pressed(&"interact"))
	var fade := minf(0.35, time * 0.25)
	modulate.a = clampf(minf(_t, time - _t) / maxf(fade, 0.01), 0.0, 1.0) if not (_armed and _down) else 1.0
	if _t >= time and _armed and _down:
		modulate.a = 1.0
