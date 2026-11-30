## «Нить дня» results (ТЗ GD-09): after the run summary of a day's run, the
## date, this run (ярус, время, убийства), the day's best kept in
## meta.extra.daily and whether this run set it. Display only: emits `closed`.
## Enter / E / A / click closes (ChoiceInput). Drawn procedurally in the comic
## look (ink outline #0e0a08, moonlit card). Pauses the tree while open.
class_name DailyScreen
extends Control

## The player closed the screen.
signal closed

const CARD: Rect2 = Rect2(560, 220, 800, 640)
const INK: Color = Color("#0e0a08")
const MOON: Color = Color("#2a2850")
const GOLD: Color = Color("#e0c27a")

## Day seed (YYYYMMDD), this run's result and the day's best (DailyRules), new best.
var day: int = 0
var res: Dictionary = {}
var best: Dictionary = {}
var new_best: bool = false
var input: ChoiceInput

func _ready() -> void:
	UiArt.warm()  # the painted skin, loaded before the first _draw
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	get_tree().paused = true

func _process(dt: float) -> void:
	input.tick(dt)

func _unhandled_input(ev: InputEvent) -> void:
	if input.read(ev, 1).act == ChoiceInput.Act.CONFIRM:
		get_viewport().set_input_as_handled()
		close()

func _gui_input(ev: InputEvent) -> void:
	if input.read(ev, 1, [CARD]).act == ChoiceInput.Act.PICK:
		accept_event()
		close()

## Closes the screen and unpauses.
func close() -> void:
	get_tree().paused = false
	closed.emit()
	queue_free()

## «Ярус 3 · 12:05 · убийств 140» for result `r` ({} = «—»). Pure.
static func result_line(r: Dictionary) -> String:
	if r.is_empty():
		return "—"
	var s := roundi(float(r.get("time", 0.0)))
	return "Ярус %d · %d:%02d · убийств %d" % [int(r.get("tier", 1)), floori(s / 60.0), s % 60, int(r.get("kills", 0))]

## The text lines of the screen, top to bottom (also logged by checks).
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append(Loc.t("Нить дня · %s") % DailyRules.date_text(day))
	out.append(Loc.t("Этот забег: ") + Loc.t(result_line(res)))
	out.append(Loc.t("Лучший за день: ") + Loc.t(result_line(best)))
	out.append(Loc.t("Новый лучший результат дня!") if new_best else Loc.t("Завтра — новая нить."))
	return out

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.02, 0.75))
	draw_rect(CARD.grow(6), INK)
	draw_rect(CARD, MOON)
	UiArt.draw_nine(self, CARD.grow(6), "panel_card", 0.7, Color.WHITE, false)  # the painted frame over the moon paper
	var font := UiFont.get_font()
	var ls := lines()
	var y := CARD.position.y + 110.0
	for i in ls.size():
		var fs := 46 if i == 0 else 32
		var col := GOLD if i == 0 or (i == 3 and new_best) else Color(0.92, 0.9, 0.84)
		draw_string_outline(font, Vector2(CARD.position.x, y), ls[i], HORIZONTAL_ALIGNMENT_CENTER, CARD.size.x, UiFont.px(fs), 10, INK)
		draw_string(font, Vector2(CARD.position.x, y), ls[i], HORIZONTAL_ALIGNMENT_CENTER, CARD.size.x, UiFont.px(fs), col)
		y += 120.0 if i == 0 else 100.0
	var hint := Loc.t("Enter / A — дальше")
	draw_string(font, Vector2(CARD.position.x, CARD.end.y - 40.0), hint, HORIZONTAL_ALIGNMENT_CENTER, CARD.size.x, UiFont.px(24), Color(0.7, 0.68, 0.6))
