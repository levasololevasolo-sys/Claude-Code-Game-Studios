## The rune offer screen (GDD gods-and-runes §3.3-3.4, §3.14): 3 cards (4 with
## «Широкий выбор»), each with the god's colour and sign, the slot label and
## what it replaces ("Заменит: …"). Arrows / d-pad / stick / mouse hover / 1-4
## choose; Enter / E / pad A / click take (ChoiceInput: lockout, never J/Space). Pauses the
## tree while open (architecture §4 «Пауза»). Laid out for 1920x1080 (ADR-0004).
## Cards are procedural until the UI theme exists; the rune icon (GodGlyph) is drawn large.
class_name RuneOfferScreen
extends Control

## Emitted after the hero took the rune `id`.
signal chosen(id: String)

const CARD: Vector2 = Vector2(400, 560)
const GAP: float = 36.0
const TOP: float = 272.0
## The «Уйти» card id of the paid third reforge (redesign-plan С-4).
const LEAVE: String = "_leave"
## Comic ink of the frames (art bible: thick dark outline).
const INK: Color = Color("#0e0a08")

## Build that receives the rune (injected).
var build: RunBuild
## The hero (for «Передышка» healing), may be null.
var hero: Player
## Rune ids on the cards (RuneOffer.build_offer()).
var ids: Array[String] = []
## Door god shown in the title.
var god: String = ""
## "take" = take a new rune; "surica" = raise the level of a held rune (§3.10);
## "forge" = a Горн Сварога upgrade (gods-expansion §3.12, ids of svarog.json).
var mode: String = "take"
var selected: int = 0
## God voice over the cards (dialogue/gods.md, StoryRules.god_line): who speaks
## (god id) and the line; empty = none.
var voice_god: String = ""
var voice_text: String = ""
## Keyboard / gamepad / mouse reader with the confirm lockout (BUG-0002, BUG-0003).
var input: ChoiceInput
## rune_nums.json (labels of the number line).
var _nums_cfg: Dictionary = {}
## Rarity per card id (redesign-plan С-3, RuneRarity.roll_offer); a card
## without one is Простая in take mode, the held rarity in surica mode.
var rarity: Dictionary = {}
## Health a forge card costs (С-4 third reforge, DoorRules.svarog_third_cost); 0 = free.
var hp_cost: int = 0
## rune_rarity.json.
var _rar_tbl: Dictionary = {}
## Rerolls left this run (Капище «Второй взгляд» + Родовое древо «Третий взгляд»); 0 = none shown.
var rerolls: int = 0
## () -> {ids, rarity}: a fresh offer of the same size (the RunDirector counts the spend).
var reroll_fn: Callable

func _ready() -> void:
	UiArt.style("panel_card")  # load the card frame now, not in _draw
	_nums_cfg = Tune.table("rune_nums")
	_rar_tbl = Tune.table("rune_rarity")
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	get_tree().paused = true

func _process(dt: float) -> void:
	input.tick(dt)

func _unhandled_input(ev: InputEvent) -> void:
	var rr := (ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo
		and (ev as InputEventKey).physical_keycode == KEY_R) \
		or (ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_Y)
	if rr and not input.locked():
		if reroll():
			get_viewport().set_input_as_handled()
		return
	if _apply(input.read(ev, ids.size())):
		get_viewport().set_input_as_handled()

func _gui_input(ev: InputEvent) -> void:
	if _apply(input.read(ev, ids.size(), card_rects())):
		accept_event()

## Applies a ChoiceInput intent; true if it was used.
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

## Rerolls the cards (take mode, a reroll left): new ids and rarities from
## reroll_fn, the highlight back to the first card. True when it rerolled.
func reroll() -> bool:
	if mode != "take" or rerolls <= 0 or not reroll_fn.is_valid():
		return false
	var d: Dictionary = reroll_fn.call()
	var nids: Array = d.get("ids", [])
	if nids.is_empty():
		return false
	ids.assign(nids)
	rarity = d.get("rarity", {})
	rerolls -= 1
	selected = 0
	queue_redraw()
	return true

## Card width for `n` cards on a `w` px screen: CARD.x, narrower when 5+ cards
## would not fit (Широкая крона + Широкий выбор). Pure.
static func card_w(n: int, w: float) -> float:
	if n <= 0:
		return CARD.x
	return minf(CARD.x, (w - 2.0 * GAP - (n - 1) * GAP) / n)

## Unraised card rects in local px (drawing and mouse hit tests).
func card_rects() -> Array:
	var out: Array = []
	var cw := card_w(ids.size(), size.x)
	var total := ids.size() * cw + (ids.size() - 1) * GAP
	var x0 := (size.x - total) / 2.0
	for i in ids.size():
		out.append(Rect2(Vector2(x0 + i * (cw + GAP), TOP + UiFont.lift(70)), Vector2(cw, CARD.y)))
	return out

## Takes card `i`: the rune goes into the build, the screen closes.
func take(i: int) -> void:
	var id := ids[i]
	if mode == "forge":
		if id != LEAVE:
			build.take_forge(id)
			if hp_cost > 0 and hero:  # С-4: the third reforge is paid in blood, never below 1 hp
				hero.hp = maxf(1.0, hero.hp - float(hp_cost))
		get_tree().paused = false
		chosen.emit(id)
		queue_free()
		return
	if mode == "surica":
		build.level_up(id)
		get_tree().paused = false
		chosen.emit(id)
		queue_free()
		return
	var replaced := build.take(id, String(rarity.get(id, "")))
	if id == "rest" and hero:
		hero.hp = minf(Legacy.max_hp(), hero.hp + float(build.row(id).get("heal", Tune.f("rest_heal"))))
	if hero and build.price(id).has("hp"):
		# Чёрная сделка: the blood price is paid at once, never below 1 hp.
		hero.hp = maxf(1.0, hero.hp - float(build.price(id).hp))
	Events.rune_taken.emit(id, build.slot_of(id), replaced)
	get_tree().paused = false
	chosen.emit(id)
	queue_free()

## The numbers of rune `row` at `level` (0 = not taken yet, shown at level 1;
## else «N → M» for the next level), in game words from rune_nums.json `cfg`
## (review r2 D22: «горение 3 с», «урон +50%», not «сила 1»). `tune` gives the
## status times (tuning.json <status>_time); `id` picks per-rune overrides.
## Without cfg.formats the old «label N» form is used. Pure.
static func nums_line(row: Dictionary, level: int, cfg: Dictionary, tune: Dictionary = {}, id: String = "") -> String:
	if not cfg.has("formats"):
		return _labels_line(row, level, cfg)
	var formats: Dictionary = cfg.get("formats", {})
	var per_rune: Dictionary = (cfg.get("rune", {}) as Dictionary).get(id, {})
	var out: PackedStringArray = []
	for f: String in row:
		if out.size() >= int(cfg.get("max", 2)):
			break
		var v: Variant = row[f]
		if (v is float or v is int) and per_rune.has(f):
			v = [v]  # a single number with its own words (the duos of ТЗ SD-01)
		if not v is Array or (v as Array).is_empty():
			continue
		var spec: Dictionary = per_rune.get(f, formats.get(f, {}))
		var k := 1.0
		if f == "amount" and per_rune.get(f) == null:
			var st := String(row.get("status", ""))
			var by_status: Dictionary = (cfg.get("status", {}) as Dictionary).get(st, {})
			if not by_status.is_empty():
				spec = by_status
				if bool(spec.get("time", false)):
					k = float(tune.get(st + "_time", 0.0))
					if k <= 0.0:
						continue  # no time known: a bare number says nothing
		if spec.is_empty():
			continue
		var a: Array = v
		if level <= 0 and is_zero_approx(float(a[0])):
			continue  # «0» on a new rune says nothing
		var as_ := String(spec.get("as", "plain"))
		var cur := _value_text(float(a[clampi(level - 1, 0, a.size() - 1)]) * k, as_)
		var txt := cur
		if level > 0 and level < a.size():
			var nxt := _value_text(float(a[level]) * k, as_)
			if nxt != cur:
				txt = "%s → %s" % [cur, nxt]
		out.append(String(spec.get("fmt", "{v}")).replace("{v}", txt))
	return ", ".join(out)

## Level text of a card: «ур. 1» for a new rune (what taking it gives),
## «ур. L → L+1» for a rune already held at level L, matching the run summary's
## «ур. N» (review r2 D22). Pure.
static func level_text(level: int, max_level: int = 3) -> String:
	if level <= 0:
		return "ур. 1"
	if level >= max_level:
		return "ур. %d" % level
	return "ур. %d → %d" % [level, level + 1]

## One number in the words of mode `as_` (see rune_nums.json _note). Pure.
static func _value_text(v: float, as_: String) -> String:
	match as_:
		"plain_plus":
			return "+" + _num(v)
		"ceil":
			return str(ceili(v))
		"pct":
			return "%+d%%" % roundi((v - 1.0) * 100.0)
		"pct_raw":
			return "%d%%" % roundi(v)
		"share":
			return "%d%%" % roundi(v * 100.0)
		"share_plus":
			return "+%d%%" % roundi(v * 100.0)
		"less":
			return "−%d%%" % roundi((1.0 - v) * 100.0)
		"x":
			return "×" + _num(v)
		"sec":
			return Loc.t("%s с") % _num(v)  # QA-05: the seconds unit is translated
	return _num(v)

## The old «label N» number line (rune_nums.json labels only). Pure.
static func _labels_line(row: Dictionary, level: int, cfg: Dictionary) -> String:
	var labels: Dictionary = cfg.get("labels", {})
	var out: PackedStringArray = []
	for f: String in row:
		if out.size() >= int(cfg.get("max", 2)):
			break
		var v: Variant = row[f]
		if not labels.has(f) or not v is Array or (v as Array).is_empty():
			continue
		var a: Array = v
		var cur := _num(a[clampi(level - 1, 0, a.size() - 1)])
		if level <= 0 and is_zero_approx(float(a[0])):
			continue  # «0» on a new rune says nothing
		if level <= 0:
			out.append("%s %s" % [labels[f], cur])
		elif level < a.size():
			out.append("%s %s → %s" % [labels[f], cur, _num(a[level])])
		else:
			out.append("%s %s" % [labels[f], cur])
	return ", ".join(out)

static func _num(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, roundf(f)) else ("%.2f" % f).rstrip("0")

## The small line over a card's name (review r2 D26: the title already names
## the giving god, so a card of that god does not repeat it): the gods of a
## Union or of another god, then the level (`level` -1 = none, forge). `name_of`
## maps a god id to its name. Pure.
static func card_head(gods: Array, title_god: String, card_mode: String, level: int, name_of: Callable) -> String:
	var parts: PackedStringArray = []
	if card_mode != "forge" and (gods.size() > 1 or (gods.size() == 1 and String(gods[0]) != title_god)):
		parts.append(" + ".join(PackedStringArray(gods.map(func(x: Variant) -> String: return String(name_of.call(String(x)))))))
	if level >= 0:
		parts.append(level_text(level, RunBuild.MAX_LEVEL))
	return " · ".join(parts)

## Text of the "what happens to the slot" line of a card.
func replace_line(id: String) -> String:
	if mode == "forge":
		if id == LEAVE:
			return "Сохранить здоровье"
		var fam := String(_row(id).get("family", "any"))
		var fams: Dictionary = Tune.table("svarog").get("families", {})
		return "Для любого оружия" if fam == "any" else "Для оружия: %s" % String(fams.get(fam, fam))
	if mode == "surica":
		return "Уровень %d → %d" % [build.level(id), build.level(id) + 1]
	var slot := build.slot_of(id)
	match slot:
		"strike", "dash", "flare", "aura":
			var old: String = build.slots[slot]
			if old == "":
				return "Слот пуст"
			return "Заменит: %s (ур. %d)" % [build.row(old).get("name", old), build.level(old)]
		"duo":
			var gs: Array = build.row(id).get("gods", [])
			return "Союз: %s + %s" % [_god_name(String(gs[0])), _god_name(String(gs[1]))]
		"passive":
			return "Новое свойство"
	return ""

## The procedural card frame of rarity rank `rk` (redesign-plan С-3) in colour
## `c` over a thick comic ink line: 0 Простая a plain bone line; 1 Светлая
## adds corner studs; 2 Золотая a double line, corner diamonds and a kokoshnik
## peak on top; 3 Былинная a glow, teeth along the top and bottom edges and
## corner stars. `lit` = the selected card (full strength). Static, no state.
static func draw_rarity_frame(ci: CanvasItem, r: Rect2, rk: int, c: Color, lit: bool) -> void:
	var a := 1.0 if lit else 0.8
	var fc := Color(c, a)
	if rk >= 3:
		for k in 4:
			ci.draw_rect(r.grow(10.0 + k * 6.0), Color(c, 0.12 * a), false, 6.0)
	ci.draw_rect(r.grow(2.0), INK, false, 11.0)
	ci.draw_rect(r.grow(2.0), fc, false, 4.0 if rk == 0 else 5.5)
	if rk >= 2:
		var inner := r.grow(-10.0)
		ci.draw_rect(inner, INK, false, 6.0)
		ci.draw_rect(inner, fc, false, 2.5)
		# the kokoshnik peak hangs under the card: the slot label sits above it
		var bot := Vector2(r.get_center().x, r.end.y)
		var peak := PackedVector2Array([bot + Vector2(-46, -2), bot + Vector2(0, 30), bot + Vector2(46, -2)])
		ci.draw_colored_polygon(peak, fc)
		ci.draw_polyline(PackedVector2Array([peak[0], peak[1], peak[2], peak[0]]), INK, 5.0)
		ci.draw_circle(bot + Vector2(0, 10), 6.0, INK)
	if rk >= 3:
		# teeth along the bottom and both sides (the top edge stays clear for the label)
		var nb := int(r.size.x / 40.0)
		for k in nb:
			var x := r.position.x + (k + 0.5) * r.size.x / nb
			_tooth(ci, Vector2(x, r.end.y + 2.0), Vector2(0, 1), fc)
		var ns := int(r.size.y / 44.0)
		for k in ns:
			var y := r.position.y + (k + 0.5) * r.size.y / ns
			_tooth(ci, Vector2(r.position.x - 2.0, y), Vector2(-1, 0), fc)
			_tooth(ci, Vector2(r.end.x + 2.0, y), Vector2(1, 0), fc)
	if rk >= 1:
		for p: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			if rk == 1:
				ci.draw_circle(p, 12.0, INK)
				ci.draw_circle(p, 7.5, fc)
			else:
				var s := 16.0 if rk == 2 else 21.0
				var pts := PackedVector2Array()
				var spikes := 4 if rk == 2 else 8
				for k in spikes * 2:
					var ang := PI * k / spikes - PI / 2.0
					pts.append(p + Vector2.from_angle(ang) * (s if k % 2 == 0 else s * (0.45 if rk == 2 else 0.5)))
				var ring := pts.duplicate()
				ring.append(pts[0])
				ci.draw_polyline(ring, INK, 7.0)
				ci.draw_colored_polygon(pts, fc)
				ci.draw_circle(p, 3.5, INK)

## One inked frame tooth at `at`, pointing along `dir` (Былинная frame).
static func _tooth(ci: CanvasItem, at: Vector2, dir: Vector2, c: Color) -> void:
	var side := Vector2(-dir.y, dir.x) * 9.0
	var t := PackedVector2Array([at - side, at + dir * 15.0, at + side])
	ci.draw_colored_polygon(t, c)
	ci.draw_polyline(t, INK, 3.0)

## Chernobog's price in words (gods-expansion §3.8).
static func price_text(pr: Dictionary) -> String:
	var parts: PackedStringArray = []
	if pr.has("hp"):
		parts.append("%d здоровья сейчас" % int(pr.hp))
	if pr.has("hp_per_use"):
		parts.append("%d здоровья за рывок сквозь врагов" % int(pr.hp_per_use))
	if pr.has("embers"):
		parts.append("%d углей" % int(pr.embers))
	if pr.has("hurt_mult"):
		parts.append("ты получаешь +%d%% урона" % roundi((float(pr.hurt_mult) - 1.0) * 100.0))
	return ", ".join(parts)

func _god_name(g: String) -> String:
	return String((Tune.table("gods").get(g, {}) as Dictionary).get("name", g))

## The card's row: a rune, or a forge upgrade in forge mode.
func _row(id: String) -> Dictionary:
	if id == LEAVE:
		return { "name": "Уйти", "desc": "Горн остынет. Здоровье останется при тебе." }
	return build.forge_row(id) if mode == "forge" else build.row(id)

## Rarity shown on card `id` (С-3): the rolled one in take mode, the held one
## in surica mode, "" for cards without rarity (duos, legend, rest, forge).
func card_rarity(id: String) -> String:
	if mode == "forge":
		return ""
	if mode == "surica":
		return build.rarity_of(id)
	if rarity.has(id):
		return String(rarity[id])
	return RuneRarity.BASE if build.slot_of(id) in RuneRarity.RARE_SLOTS else ""

func _card_god(id: String) -> String:
	if mode == "forge":
		return "svarog"
	var r := build.row(id)
	if r.has("god"):
		return String(r.god)
	var gs: Array = r.get("gods", [])
	return String(gs[0]) if not gs.is_empty() else "rod"

func _draw() -> void:
	var font: Font = UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.04, 0.82))
	var title := "Дар бога: %s — выбери руну" % _god_name(god) if god != "" else "Выбери руну"
	if mode == "surica":
		title = "Сурица — подними уровень своей руны"
	if mode == "forge":
		title = "Горн Сварога — перекуй своё оружие" if hp_cost <= 0 else "Третья перековка — за %d здоровья" % hp_cost
	if voice_text != "":
		var vc := Enemy.god_colour(voice_god)
		if voice_god != god:  # D26: the title names the giving god already
			draw_string(font, Vector2(0, 58 + UiFont.lift(4)), Loc.t(_god_name(voice_god)), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(24), Color(vc, 0.9))
		draw_string_outline(font, Vector2(0, 98 + UiFont.lift(14)), ("«%s»" % Loc.t(voice_text)), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.fit(font, ("«%s»" % Loc.t(voice_text)), size.x - 80.0, 32), 6, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(0, 98 + UiFont.lift(14)), ("«%s»" % Loc.t(voice_text)), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.fit(font, ("«%s»" % Loc.t(voice_text)), size.x - 80.0, 32), vc.lerp(Color("#f4ecd8"), 0.55))
	draw_string(UiFont.title(), Vector2(0, 150 + UiFont.lift(40)), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(48), Color("#f0e2c0"))
	var hint := Loc.t("← → / крестовина или 1–%d · Enter / E / A / щелчок — взять" % ids.size())
	if mode == "take" and rerolls > 0:
		hint += Loc.t(" · R / Y — переброс (осталось %d)" % rerolls)
	draw_string(font, Vector2(0, 200 + UiFont.lift(62)), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.fit(font, hint, size.x - 80.0, 24), Color(0.7, 0.7, 0.65))
	var rects := card_rects()
	for i in ids.size():
		var r: Rect2 = rects[i]
		_draw_card(font, r, ids[i], i)
		# the slot label stays on one line for every card (review r2 D12: the
		# lifted card's label ran into the hint line)
		var g := _card_god(ids[i])
		var slot := "forge" if mode == "forge" else build.slot_of(ids[i])
		var lbl := ("Уйти" if ids[i] == LEAVE else "Перековка") if mode == "forge" else Loc.t(String(RunBuild.SLOT_LABEL.get(slot, slot)))
		draw_string(font, r.position + Vector2(0, -16), Loc.t("%d · %s" % [i + 1, lbl]),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(26), Enemy.god_colour(g))

func _draw_card(font: Font, r: Rect2, id: String, i: int) -> void:
	var row := _row(id)
	var g := _card_god(id)
	var col := Enemy.god_colour(g)
	var slot := "forge" if mode == "forge" else build.slot_of(id)
	if UiArt.draw_panel(self, r, "panel_card", Color(1, 1, 1, 1) if i == selected else Color(0.78, 0.78, 0.78)):
		if i == selected:  # a glow round the painted frame, not a box inside it
			draw_rect(r.grow(5.0), Color(col, 0.9), false, 4.0)
	else:
		draw_rect(r, Color(0.07, 0.09, 0.1, 0.96))
		draw_rect(r, col if i == selected else Color(col, 0.55), false, 6.0 if i == selected else 3.0)
	draw_rect(Rect2(r.position + Vector2(14, 14), Vector2(r.size.x - 28, 40)), Color(col, 0.25))
	var rar := card_rarity(id)
	if rar != "":
		draw_rarity_frame(self, r, RuneRarity.rank(rar, _rar_tbl), RuneRarity.colour(rar, _rar_tbl), i == selected)
		var rn := RuneRarity.display_name(rar, _rar_tbl)
		draw_string_outline(font, r.position + Vector2(0, 44), Loc.t(rn), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t(rn), r.size.x - 40.0, 26), 7, INK)
		draw_string(font, r.position + Vector2(0, 44), Loc.t(rn), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t(rn), r.size.x - 40.0, 26), RuneRarity.colour(rar, _rar_tbl))
	var gr := row.get("gods", [g]) as Array
	var dy := 0.0
	if id == LEAVE:
		draw_arc(r.position + Vector2(r.size.x / 2.0, 150), 64.0, PI * 0.2, PI * 1.8, 32, INK, 16.0)
		draw_arc(r.position + Vector2(r.size.x / 2.0, 150), 64.0, PI * 0.2, PI * 1.8, 32, Color(0.75, 0.72, 0.66), 8.0)
		dy = 10.0
	elif mode == "forge":
		# a painted forge picture per upgrade (boons_svarog sheet), else the sign
		var pic := GodGlyph.art("boon_svarog_%d" % (absi(id.hash()) % 8))
		if pic:
			draw_texture_rect(pic, Rect2(r.position + Vector2(r.size.x / 2.0 - 100.0, 50.0), Vector2(200, 200)), false)
			dy = 40.0
		else:
			GodGlyph.svarog_icon(self, r.position + Vector2(r.size.x / 2.0, 150), 70.0, col)
			dy = 10.0
	elif GodGlyph.draw_icon(self, "rune", id, r.position + Vector2(r.size.x / 2.0, 150), 100.0):
		dy = 40.0  # the large rune icon carries the god sign(s)
	else:
		for k in gr.size():
			var gc := r.position + Vector2(r.size.x / 2.0 + (k - (gr.size() - 1) / 2.0) * 120.0, 150)
			GodGlyph.draw(self, String(gr[k]), gc, 52.0, Enemy.god_colour(String(gr[k])))
	draw_string(font, r.position + Vector2(0, 240 + dy), Loc.t(card_head(gr, god, mode, build.level(id) if mode != "forge" and not build.slot_of(id) in ["duo", "legend", "rest"] else -1, _god_name)),
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(24), Color(col, 0.9))
	draw_string(font, r.position + Vector2(0, 290 + dy * 0.8), Loc.t(String(row.get("name", id))), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t(String(row.get("name", id))), r.size.x - 40.0, 34), Color("#f4ecd8"))
	# UX-1: the description keeps clear of the numbers line under it.
	var desc_y := 345 + dy * 0.6
	var low_y := r.size.y - 98.0 - float(UiFont.px(22))
	var dfs := UiFont.fit_block(font, Loc.t(String(row.get("desc", ""))), r.size.x - 48, 24, low_y - desc_y + font.get_ascent(UiFont.px(24)))
	draw_multiline_string(font, r.position + Vector2(24, desc_y), Loc.t(String(row.get("desc", ""))), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 48, dfs, 4, Color(0.85, 0.85, 0.8))
	if mode == "forge" and hp_cost > 0 and id != LEAVE:
		draw_string(font, r.position + Vector2(0, r.size.y - 64), Loc.t("Цена: %d здоровья" % hp_cost), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(22), Color("#ff6a6a"))
	if mode != "forge":  # review P1-4: the numbers, and what the next level gives
		# С-3: the numbers of this card's rarity
		var nl := nums_line(RuneRarity.scaled_row(row, rar, _rar_tbl) if rar != "" else row, build.level(id), _nums_cfg, Tune.data, id)
		if nl != "":
			draw_string(font, r.position + Vector2(16, r.size.y - (98 if not (build.price(id) if mode == "take" else {}).is_empty() else 68)), Loc.t(nl), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 32, UiFont.fit(font, Loc.t(nl), r.size.x - 40.0, 22), Color("#ffe6a0"))
	var pr := build.price(id) if mode == "take" else {}
	if not pr.is_empty():
		draw_string(font, r.position + Vector2(0, r.size.y - 64), Loc.t("Цена: " + price_text(pr)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.fit(font, Loc.t("Цена: " + price_text(pr)), r.size.x - 40.0, 22), Color("#ff6a6a"))
	if mode != "forge" and id != LEAVE:  # С-14: «против Кикиморы» under the card
		var wm := BossWeakRules.mark(BossWeakRules.rune_tags(row), BossWeakRules.target, BossWeakRules.table())
		if wm != "":
			draw_weak_mark(self, font, Vector2(r.position.x + r.size.x / 2.0, r.end.y + 34), wm, r.size.x - 8.0)
	var line := replace_line(id)
	var lc := Color("#ffb070") if line.begins_with("Заменит") or line.begins_with("Уровень") else Color(0.7, 0.8, 0.7)
	# long «Заменит: …» lines shrink to fit the card (review P1-4)
	var fs := UiFont.fit(font, Loc.t(line), r.size.x - 24, 24)
	draw_string(font, r.position + Vector2(0, r.size.y - 30), Loc.t(line), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, lc)

## The С-14 ribbon «против X» (gold on green) or «не против X» (dull red), centred at `c`.
## `max_w` caps the ribbon (a card's width): larger text shrinks to fit (UX-1).
static func draw_weak_mark(ci: CanvasItem, font: Font, c: Vector2, text: String, max_w: float = INF) -> void:
	var good := not text.begins_with("не ")
	var fs := UiFont.fit(font, Loc.t(text), max_w - 36.0, 24)
	var w := minf(font.get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 36.0, max_w)
	var h := maxf(34.0, font.get_height(fs) + 6.0)
	var rr := Rect2(c - Vector2(w / 2.0, h * 0.6), Vector2(w, h))
	ci.draw_rect(rr.grow(3.0), INK)
	ci.draw_rect(rr, Color("#2c3a24") if good else Color("#3a2224"))
	ci.draw_string(font, Vector2(rr.position.x, rr.position.y + (h + font.get_ascent(fs) - font.get_descent(fs)) * 0.5), Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color("#e8d070") if good else Color("#d08a80"))
