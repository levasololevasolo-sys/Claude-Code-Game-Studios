## Доли at the gate (redesign-plan С-7): 3 cards of the Пряха's lot, each with
## the starting weapon, a gift (gold) and a flaw (red) and the embers
## multiplier of the flaw. Drawn procedurally in the comic look (thick ink
## outline #0e0a08, moonlit blue-violet card). ChoiceInput: arrows / d-pad /
## 1-3 / mouse choose, Enter / E / A / click take. Pauses the tree while open.
## Each card opens with its painted illustration (assets/art/ui/fates/<id>.png,
## 784x536, drawn into an ART window at the card's top); a card without one
## falls back to the drawn spindle of the Пряха.
## Display only: emits `chosen`, the RunDirector applies the card.
class_name FateScreen
extends Control

## The hero kept card `id`.
signal chosen(id: String)

const CARD: Vector2 = Vector2(440, 712)
const GAP: float = 40.0
const TOP: float = 228.0
## Folder of the painted card illustrations, <card id>.png.
const ART_DIR: String = "res://assets/art/ui/fates/"
## The illustration window inside a card, card-local px.
const ART: Rect2 = Rect2(24, 24, 392, 268)
## How far the card's text sits below where it sat before the illustration
## window (the old card was 600 px tall with a 200 px emblem zone).
const SHIFT: float = 112.0
const INK: Color = Color("#0e0a08")
const MOON: Color = Color("#2a2850")
const MOON_HI: Color = Color("#5a5aa8")

## Card ids (FateRules.deal) and the fates table.
var ids: Array[String] = []
var tbl: Dictionary = {}
var selected: int = 0
var input: ChoiceInput
var _art: Dictionary = {}

func _ready() -> void:
	UiArt.warm()  # the painted skin, loaded before the first _draw
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	get_tree().paused = true

func _process(dt: float) -> void:
	input.tick(dt)

func _unhandled_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, ids.size())):
		get_viewport().set_input_as_handled()

func _gui_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, ids.size(), card_rects())):
		accept_event()

func _apply(r: Dictionary) -> bool:
	if ids.is_empty():
		return false
	match r.act:
		ChoiceInput.Act.PREV:
			selected = posmod(selected - 1, ids.size())
		ChoiceInput.Act.NEXT:
			selected = posmod(selected + 1, ids.size())
		ChoiceInput.Act.HOVER:
			if r.i == selected:
				return true
			selected = r.i
		ChoiceInput.Act.CONFIRM:
			take(selected)
			return true
		ChoiceInput.Act.PICK:
			take(r.i)
			return true
		_:
			return false
	queue_redraw()
	return true

## Card rects in local px.
func card_rects() -> Array:
	var out: Array = []
	var total := ids.size() * CARD.x + (ids.size() - 1) * GAP
	var x0 := (size.x - total) / 2.0
	for i in ids.size():
		out.append(Rect2(Vector2(x0 + i * (CARD.x + GAP), TOP), CARD))
	return out

## Keeps card `i` and closes.
func take(i: int) -> void:
	if i < 0 or i >= ids.size():
		return
	get_tree().paused = false
	chosen.emit(ids[i])
	queue_free()

func _draw() -> void:
	var font: Font = UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.07, 0.86))
	var title := Loc.t(Lexicon.ru("lot_title", "Жребий у ворот — тяни жребий"))
	draw_string_outline(UiFont.title(), Vector2(0, 140), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(50), 10, INK)
	draw_string(UiFont.title(), Vector2(0, 140), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(50), Color("#e8dcc0"))
	draw_string(font, Vector2(0, 196), Loc.t("← → / крестовина или 1–%d · Enter / E / A / щелчок — взять" % ids.size()), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(24), Color(0.7, 0.7, 0.75))
	var rects := card_rects()
	for i in ids.size():
		_draw_card(font, rects[i], ids[i], i == selected)

func _draw_card(font: Font, r0: Rect2, id: String, sel: bool) -> void:
	var c := FateRules.card(id, tbl)
	var r := r0 if not sel else Rect2(r0.position - Vector2(0, 14), r0.size)
	draw_rect(r.grow(8.0), INK)
	draw_rect(r, MOON if not sel else MOON.lerp(MOON_HI, 0.25))
	draw_rect(r.grow(-14.0), Color(MOON_HI, 0.8 if sel else 0.45), false, 3.0)
	# the painted frame (assets/art/ui panel_card) over the moon paper
	UiArt.draw_nine(self, r.grow(8.0), "panel_card", 0.6, Color.WHITE if sel else Color(0.78, 0.78, 0.78), false)
	_draw_art(r, id, sel)
	var name_s := String(c.get("name", id))
	_draw_text(font, Rect2(r.position + Vector2(0, SHIFT), r.size - Vector2(0, SHIFT)), c, id, name_s)

## The painted illustration of card `id` in its window, or the spindle.
func _draw_art(r: Rect2, id: String, sel: bool) -> void:
	var win := Rect2(r.position + ART.position, ART.size)
	var tex := art_tex(id)
	draw_rect(win.grow(5.0), INK)
	if tex:
		draw_texture_rect(tex, win, false, Color.WHITE if sel else Color(0.86, 0.86, 0.9))
		draw_rect(win.grow(1.0), Color(MOON_HI, 0.9 if sel else 0.6), false, 2.0)
		return
	draw_rect(win, MOON.darkened(0.25))
	# a spindle and thread — the Пряха's sign
	var top := win.get_center() + Vector2(0, -10)
	draw_line(top + Vector2(0, -60), top + Vector2(0, 60), INK, 12.0)
	draw_line(top + Vector2(0, -60), top + Vector2(0, 60), Color("#c8b48a"), 6.0)
	draw_circle(top + Vector2(0, 10), 34.0, INK)
	draw_circle(top + Vector2(0, 10), 28.0, Color("#B3262E"))
	draw_arc(top + Vector2(0, 10), 18.0, 0.0, TAU, 24, Color("#f0d0c0", 0.6), 3.0)

## The painted illustration of card `id`, null when it has none (cached).
func art_tex(id: String) -> Texture2D:
	if not _art.has(id):
		var path := ART_DIR + id + ".png"
		_art[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _art[id]

## Name, weapon, gift, flaw and the embers line of card `c` laid out in `r`
## (the card below its illustration window, in the old 600 px card's offsets).
func _draw_text(font: Font, r: Rect2, c: Dictionary, id: String, name_s: String) -> void:
	draw_string_outline(font, r.position + Vector2(0, 236), Loc.t(name_s), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t(name_s), r.size.x - 24.0, 40, 24), 8, INK)
	draw_string(font, r.position + Vector2(0, 236), Loc.t(name_s), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t(name_s), r.size.x - 24.0, 40, 24), Color("#f4ecd8"))
	var w := String((Tune.table("weapons").get(String(c.get("weapon", "")), {}) as Dictionary).get("name", c.get("weapon", "")))
	draw_string(font, r.position + Vector2(0, 276), Loc.t("Оружие: " + w), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t("Оружие: " + w), r.size.x - 24.0, 24), Color("#b8c0f0"))
	var g: Dictionary = c.get("gift", {})
	var f: Dictionary = c.get("flaw", {})
	draw_string(font, r.position + Vector2(28, 330), Loc.t("Дар: " + String(g.get("name", ""))), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, UiFont.px(26), Color("#ffd27a"))
	# a long gift text shrinks (never under 18 px) and pushes the flaw down
	# rather than running into it (font task: PT Serif wraps a little sooner)
	var gd := Loc.t(String(g.get("desc", "")))
	var gfs := UiFont.fit_block(font, gd, r.size.x - 56, 22, 66.0)
	draw_multiline_string(font, r.position + Vector2(28, 362), gd, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, gfs, 3, Color(0.88, 0.86, 0.8))
	var fy := maxf(440.0, 362.0 + font.get_multiline_string_size(gd, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, gfs, 3).y + 6.0)
	draw_string(font, r.position + Vector2(28, fy), Loc.t("Изъян: " + String(f.get("name", ""))), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, UiFont.fit(font, Loc.t("Изъян: " + String(f.get("name", ""))), r.size.x - 56, 26), Color("#ff7a6a"))
	var fd := Loc.t(String(f.get("desc", "")))
	draw_multiline_string(font, r.position + Vector2(28, fy + 32.0), fd, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, UiFont.fit_block(font, fd, r.size.x - 56, 22, r.size.y - 30.0 - 40.0 - (fy + 32.0) + 18.0), 3, Color(0.88, 0.86, 0.8))
	var m := FateRules.m_fate([id], tbl)
	draw_string(font, r.position + Vector2(0, r.size.y - 30), Loc.t("Угли забега ×%.1f" % m), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(26), Color("#ffe6a0"))
