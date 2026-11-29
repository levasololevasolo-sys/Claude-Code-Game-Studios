## A one-button story prompt (design/narrative/story-layers.md §6.1 step 9:
## «[E] Посмотреть вниз»): the interact glyph and the label low on the screen,
## nothing else. Waits as long as it takes; confirm (E / Enter / pad A, after
## the ChoiceInput lockout) or a click closes it. Never pauses the tree itself
## (the StoryScene that shows it holds the pause).
class_name StoryPrompt
extends Control

## Emitted when the player pressed.
signal closed

## The label after the glyph.
var label: String = ""
var input: ChoiceInput
var _t: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))

func _process(dt: float) -> void:
	input.tick(dt)
	_t += dt
	queue_redraw()

func _unhandled_input(ev: InputEvent) -> void:
	if input.read(ev, 1).act == ChoiceInput.Act.CONFIRM:
		get_viewport().set_input_as_handled()
		press()

func _gui_input(ev: InputEvent) -> void:
	if input.read(ev, 1, [Rect2(Vector2.ZERO, size)]).act == ChoiceInput.Act.PICK:
		accept_event()
		press()

## The player pressed: closes the prompt.
func press() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()

func _draw() -> void:
	var fs := 40
	var a := clampf(_t * 2.0, 0.0, 1.0) * (0.75 + 0.25 * sin(_t * 3.0))
	var w := InputGlyph.prompt_w("E", "A", label, fs)
	InputGlyph.draw_prompt(self, Vector2((size.x - w) * 0.5, 900), "E", "A", label, fs, Color(0.95, 0.9, 0.8, a), 6)
