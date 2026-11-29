## Lair reward (GDD room-generation §3.16, gods-and-runes §3.3): cards of up to
## 3 different gods; the chosen god then opens its usual rune offer. Arrows / d-pad /
## stick / hover / 1-3 choose; Enter / E / pad A / click take (ChoiceInput). Pauses the tree while open. 1920x1080 layout (ADR-0004).
## Placeholder look until the UI theme exists.
class_name GodChoiceScreen
extends Control

## Emitted with the chosen god id.
signal chosen(god: String)

## UX-4 / SD-03: the card grew 120 px in height (and 60 in width) for the
## status line, the four slot runes, duos, legend and the consequence.
const CARD: Vector2 = Vector2(440, 680)
const GAP: float = 48.0
const TOP: float = 256.0
## Slots listed on a card, in order (SD-03: Удар, Рывок, Вспышка, Свойство).
const PREVIEW_SLOTS: Array[String] = ["strike", "dash", "flare", "passive"]
const C_GOLD: Color = Color("#FFC94A")

## God ids on the cards (DoorRules.lair_gods()).
var gods: Array[String] = []
## Gods the hero already holds (the card says «новый бог» for the others).
var held: Array[String] = []
## The hero's build (display only: the card previews what this god gives);
## null = an empty build (the start offer, tests).
var build: RunBuild
## Title line, e.g. the beaten boss.
var title: String = "Хозяин повержен — выбери бога"
var selected: int = 0
## Keyboard / gamepad / mouse reader with the confirm lockout (BUG-0002, BUG-0003).
var input: ChoiceInput

func _ready() -> void:
	if build == null:
		build = RunBuild.make()
	UiArt.style("panel_card")  # load the card frame now, not in _draw
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	get_tree().paused = true

func _process(dt: float) -> void:
	input.tick(dt)

func _unhandled_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, gods.size())):
		get_viewport().set_input_as_handled()

func _gui_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, gods.size(), card_rects())):
		accept_event()

## Applies a ChoiceInput intent; true if it was used.
func _apply(r: Dictionary) -> bool:
	if gods.is_empty():
		return false
	match r.act:
		ChoiceInput.Act.PREV:
			selected = posmod(selected - 1, gods.size())
		ChoiceInput.Act.NEXT:
			selected = posmod(selected + 1, gods.size())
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

## Unraised card rects in local px (drawing and mouse hit tests).
func card_rects() -> Array:
	var out: Array = []
	var total := gods.size() * CARD.x + (gods.size() - 1) * GAP
	var x0 := (size.x - total) / 2.0
	for i in gods.size():
		out.append(Rect2(Vector2(x0 + i * (CARD.x + GAP), TOP), CARD + Vector2(0.0, UiFont.lift(130))))
	return out

## Chooses card `i` and closes.
func take(i: int) -> void:
	get_tree().paused = false
	chosen.emit(gods[i])
	queue_free()

## Title and hint of the screen. With one god there is nothing to choose (the
## first run opens only Купала): it reads as a gift, not a «1 of 1» choice
## (QA bot report 2026-11-28). Pure.
static func heading(ids: Array[String], choose_title: String) -> Dictionary:
	if ids.size() == 1:
		var nm := String((Tune.table("gods").get(ids[0], {}) as Dictionary).get("name", ids[0]))
		return { "title": "Хозяин повержен — %s дарит руну" % nm,
			"hint": "Новые боги откроются в следующих забегах · Enter / E / A / щелчок — принять дар" }
	return { "title": choose_title,
		"hint": "Выбранный бог даст выбор своих рун · ← → / крестовина или 1–%d · Enter / E / A / щелчок" % ids.size() }

## What a card of god `g` shows for build `b` (SD-03, UX-4). Pure on `b`:
## {slots: [{slot, label, rune, name, have, level, replace, replace_level}],
##  duos: [partner god ids, at most 3], duo_more: int, legend: rune name or "",
##  against: «против …» or "", runes_held: int, consequence: text}.
## `boss_mark` is BossWeakRules.mark's text for this god ("" = none).
static func preview(b: RunBuild, g: String, gods_tbl: Dictionary, boss_mark: String = "") -> Dictionary:
	var slots: Array = []
	var held_n := 0
	for slot in PREVIEW_SLOTS:
		var rid := ""
		for id: String in b.table:
			var r := b.row(id)
			if id.begins_with("_") or String(r.get("god", "")) != g or String(r.get("slot", "")) != slot or not bool(r.get("implemented", true)):
				continue
			if rid == "" or (b.has(id) and not b.has(rid)):
				rid = id
		if rid == "":
			continue
		var row := { "slot": slot, "label": String(RunBuild.SLOT_LABEL.get(slot, slot)), "rune": rid,
			"name": String(b.row(rid).get("name", rid)), "have": b.has(rid), "level": b.level(rid),
			"replace": "", "replace_level": 0 }
		if row.have:
			held_n += 1
		elif slot in RunBuild.SINGLE_SLOTS and String(b.slots.get(slot, "")) != "":
			var old := String(b.slots[slot])
			row.replace = String(b.row(old).get("name", old))
			row.replace_level = b.level(old)
		slots.append(row)
	for id: String in b.passives:
		if b.god_of(id) == g and not slots.any(func(x: Dictionary) -> bool: return x.rune == id):
			held_n += 1
	var partners: Array[String] = []
	for d in b.duos_for(g):
		for pg: Variant in b.row(d).get("gods", []):
			if String(pg) != g and not String(pg) in partners:
				partners.append(String(pg))
	var leg := GodLegends.offerable(b, g)
	var nm := String((gods_tbl.get(g, {}) as Dictionary).get("name", g))
	var cons := "усилит твои руны %s (%d)" % [nm, held_n] if held_n > 0 else "новый бог: новый слот статуса"
	return { "slots": slots, "duos": partners.slice(0, 3), "duo_more": maxi(partners.size() - 3, 0),
		"legend": String(b.row(leg).get("name", leg)) if leg != "" else "", "against": boss_mark,
		"runes_held": held_n, "consequence": cons }

## BossWeakRules.mark of god `g` against the boss the hero is heading to ("" = none).
static func boss_mark_of(g: String) -> String:
	if BossWeakRules.target == "":
		return ""
	return BossWeakRules.mark([g], BossWeakRules.target, BossWeakRules.table())

func _draw() -> void:
	var font: Font = UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.04, 0.85))
	var hd := heading(gods, title)
	draw_string(font, Vector2(0, 160), Loc.t(String(hd.title)), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(48), Color("#f0e2c0"))
	draw_string(font, Vector2(0, 215), Loc.t(String(hd.hint)), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(24), Color(0.7, 0.7, 0.65))
	var rects := card_rects()
	for i in gods.size():
		var g := gods[i]
		var row: Dictionary = Tune.table("gods").get(g, {})
		var col := Enemy.god_colour(g)
		var r := Rect2((rects[i] as Rect2).position - Vector2(0, 16.0 if i == selected else 0.0), (rects[i] as Rect2).size)
		if UiArt.draw_panel(self, r, "panel_card", Color(1, 1, 1, 1) if i == selected else Color(0.78, 0.78, 0.78)):
			if i == selected:
				draw_rect(r.grow(-14.0), Color(col, 0.9), false, 4.0)
		else:
			draw_rect(r, Color(0.07, 0.09, 0.1, 0.96))
			draw_rect(r, col if i == selected else Color(col, 0.55), false, 6.0 if i == selected else 3.0)
		_draw_card(font, r, g, row, col)

## One card's content (UX-4 + SD-03): number, portrait, name, status word and
## its definition, the four slot runes, duos, legend, boss mark, consequence.
func _draw_card(font: Font, r: Rect2, g: String, row: Dictionary, col: Color) -> void:
	var cx := r.position.x + r.size.x / 2.0
	var pad := 28.0
	var inner := r.size.x - pad * 2.0
	# UX-1: larger text spreads the card's rows by k from the name down (the
	# card grows, card_rects) and shrinks the portrait to make room above.
	var k := GameSettings.text_mult
	var ny := 222.0 - UiFont.lift(37)
	var yy := func(v: float) -> float: return ny + (v - 222.0) * k
	if gods.size() > 1:
		draw_string(font, r.position + Vector2(0, 46), Loc.t("%d" % (gods.find(g) + 1)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(28), col)
	if not GodGlyph.draw_portrait(self, g, Vector2(cx, r.position.y + 115 - UiFont.lift(15)), 70.0 - UiFont.lift(25)):
		GodGlyph.draw(self, g, Vector2(cx, r.position.y + 115 - UiFont.lift(15)), 56.0 - UiFont.lift(20), col)
	draw_string(font, r.position + Vector2(0, ny), Loc.t(String(row.get("name", g))), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(UiFont.fit(font, Loc.t(String(row.get("name", g))), inner, 40)), Color("#f4ecd8"))
	draw_string(font, r.position + Vector2(0, float(yy.call(256.0))), Loc.t(String(row.get("word", ""))), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(UiFont.fit(font, Loc.t(String(row.get("word", ""))), inner, 26)), col)
	var desc := Loc.t(String(row.get("word_desc", "")))
	if desc != "":
		draw_multiline_string(font, r.position + Vector2(pad, float(yy.call(286.0))), desc, HORIZONTAL_ALIGNMENT_CENTER, inner, UiFont.px(20), 2, Color(0.86, 0.84, 0.78))
	var pv := preview(build, g, Tune.table("gods"), boss_mark_of(g))
	var y := r.position.y + float(yy.call(340.0))
	for sr: Dictionary in pv.slots:
		var ic := Vector2(r.position.x + pad + 24.0, y)
		if bool(sr.have):
			draw_rect(Rect2(ic - Vector2(27, 27), Vector2(54, 54)), C_GOLD, false, 3.0)
		if not GodGlyph.draw_icon(self, "rune", String(sr.rune), ic, 24.0):
			draw_circle(ic, 20.0, Color(col, 0.35))
		var tx := r.position.x + pad + 60.0
		var tw := r.end.x - pad - tx
		draw_string(font, Vector2(tx, y - 4), Loc.t(String(sr.label)) + " · " + Loc.t(String(sr.name)), HORIZONTAL_ALIGNMENT_LEFT, tw, UiFont.px(UiFont.fit(font, Loc.t(String(sr.label)) + " · " + Loc.t(String(sr.name)), tw, 18)), Color("#f4ecd8"))
		var sub := ""
		var sc := Color(0.7, 0.72, 0.68)
		if bool(sr.have):
			sub = Loc.t("есть") + (" · " + Loc.t("ур.%d") % int(sr.level) if int(sr.level) > 0 else "")
			sc = C_GOLD
		elif String(sr.replace) != "":
			sub = Loc.t("заменит: %s ур.%d") % [Loc.t(String(sr.replace)), int(sr.replace_level)]
		draw_string(font, Vector2(tx, y + 18 * k), sub, HORIZONTAL_ALIGNMENT_LEFT, tw, UiFont.px(UiFont.fit(font, sub, tw, 18)), sc)
		y += 54.0 * k
	y = r.position.y + float(yy.call(568.0))
	if not (pv.duos as Array).is_empty():
		var dx := r.position.x + pad
		draw_string(font, Vector2(dx, y), Loc.t("Дуэты:"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(18), Color(0.8, 0.8, 0.75))
		dx += font.get_string_size(Loc.t("Дуэты:"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(18)).x + 18.0
		for pg: String in pv.duos:
			GodGlyph.draw(self, pg, Vector2(dx, y - 6), 12.0, Enemy.god_colour(pg))
			dx += 30.0
		if int(pv.duo_more) > 0:
			draw_string(font, Vector2(dx - 6, y), "+%d" % int(pv.duo_more), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(18), Color(0.8, 0.8, 0.75))
	if String(pv.legend) != "":
		draw_string(font, Vector2(r.position.x + pad, y), Loc.t("Легенда: %s") % Loc.t(String(pv.legend)), HORIZONTAL_ALIGNMENT_RIGHT, inner, UiFont.px(UiFont.fit(font, Loc.t("Легенда: %s") % Loc.t(String(pv.legend)), inner * 0.6, 18)), C_GOLD)
	if String(pv.against) != "":
		draw_string(font, Vector2(r.position.x + pad, y + 30 * k), Loc.t(String(pv.against)), HORIZONTAL_ALIGNMENT_CENTER, inner, UiFont.px(UiFont.fit(font, Loc.t(String(pv.against)), inner, 20)), C_GOLD)
	draw_string(font, r.position + Vector2(pad, r.size.y - 34), Loc.t(String(pv.consequence)), HORIZONTAL_ALIGNMENT_CENTER, inner, UiFont.px(UiFont.fit(font, Loc.t(String(pv.consequence)), inner, 20)), Color(0.8, 0.88, 0.78) if int(pv.runes_held) == 0 else C_GOLD)
