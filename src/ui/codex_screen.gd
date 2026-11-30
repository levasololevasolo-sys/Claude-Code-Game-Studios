## «Летопись Нави» (fix-plan P1-14, Hades-style codex) at Ведунья Сова: five
## pages — Боги, Нечисть, Места, Находки, Нити. An entry opens when the save
## has met it (story.gods_seen, story.met, story.places, read lore lines,
## story.threads / story.threads_k); a closed one shows «???». «Находки» (ТЗ
## N-6, were «Грамоты») show Пряха's answer under a find once the thread it
## answers is open too (StoryRules.lore_answer). ←/→ (Q/E, bumpers) turn the page,
## ↑/↓ (d-pad) pick an entry, Esc / pad B close. Display only. 1920x1080 layout.
class_name CodexScreen
extends Control

signal closed

## Every tab; "polon" (ransomed captives, ransom-captives.md §3.11) shows
## only once someone is ransomed (shown_tabs).
const TABS: Array[String] = ["gods", "foes", "places", "letters", "threads", "polon"]
const TAB_NAME: Dictionary = { "gods": "Боги", "foes": "Нечисть", "places": "Места", "letters": "Находки", "threads": "Нити", "polon": "Полоняне" }
const LIST_X: float = 220.0
const LIST_W: float = 520.0
const TOP: float = 250.0
const ROW_H: float = 44.0
const ROWS: int = 16
const C_GOLD: Color = Color("#FFC94A")
const C_LINEN: Color = Color("#F2EAD8")
const C_DIM: Color = Color("#8a7f6c")

var meta: MetaState
var tab: int = 0
var sel: int = 0
var top_i: int = 0
var entries: Array[Dictionary] = []
## The tabs shown now (shown_tabs(meta)); `tab` indexes this list.
var tabs: Array[String] = []

## TABS without "polon" while nobody is ransomed. Pure.
static func shown_tabs(meta: MetaState) -> Array[String]:
	var out: Array[String] = []
	for t in TABS:
		if t != "polon" or (meta != null and RansomRules.count(meta) > 0):
			out.append(t)
	return out

## Entries of page `tab_id` for `meta`: [{title, text, known}]. Reads the data
## tables (gods, enemies, locations, dialogue); pure on meta.
static func page(tab_id: String, meta: MetaState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var st := meta.story
	var dlg := Tune.table("dialogue")
	match tab_id:
		"gods":
			var g: Dictionary = Tune.table("gods")
			for id: String in g:
				if id.begins_with("_") or not g[id] is Dictionary:
					continue
				var known: bool = (st.get("gods_seen", {}) as Dictionary).has(id)
				out.append({ "title": String(g[id].get("name", id)), "known": known,
					"text": String(g[id].get("tip", "")) + ("\nСлово: %s" % g[id].word if g[id].has("word") else "") })
		"foes":
			var e: Dictionary = Tune.table("enemies")
			var met: Dictionary = st.get("met", {})
			var kb: Dictionary = st.get("killed_by_count", {})
			var foes := Tune.table("codex_foes")
			var lore_cfg: Dictionary = Tune.data.get("lore", {})
			for id: String in e:
				if id.begins_with("_") or not e[id] is Dictionary or id in ["statue", "kostnik"]:
					continue
				var n := int(met.get(id, 0))
				out.append({ "title": String(e[id].get("name", id)), "known": n > 0,
					"text": foe_text(id, n, int(kb.get(id, 0)), foes, e, lore_cfg, meta.lore_level) })
			# «Закон нечисти» (СВ-2 У-7): the rules open in steps (LoreRule).
			out.append_array(LoreRule.codex_entries(meta, e, Tune.data.get("lore", {})))
			var locs: Dictionary = Tune.table("locations")
			for t: String in locs:
				if not locs[t] is Dictionary:
					continue
				var b := String(locs[t].get("boss", ""))
				var n := int(met.get(b, 0))
				out.append({ "title": String(locs[t].get("boss_name", b)), "known": n > 0,
					"text": "Хозяин. Владения: %s.\nПовержен: %d\nПобед над тобой: %d" % [locs[t].get("name", t), n, int((st.get("deaths_by", {}) as Dictionary).get(b, 0))] })
			out.append_array(host_entries(meta))
		"places":
			var locs: Dictionary = Tune.table("locations")
			var keys: Dictionary = dlg.get("locations", {})
			for t: String in locs:
				if not locs[t] is Dictionary:
					continue
				var key := String(keys.get(t, ""))
				var known: bool = (st.get("places", {}) as Dictionary).has(key)
				var res := String(locs[t].get("res_name", ""))
				out.append({ "title": String(locs[t].get("name", t)), "known": known,
					"text": "Хозяин: %s\nДобыча: %s" % [locs[t].get("boss_name", "?"), res] })
		"letters":
			for l: Dictionary in dlg.get("lore_lines", []):
				var known: bool = (st.said as Dictionary).has(String(l.id))
				var txt := Loc.t(String(l.get("ru", "")))
				var ans := StoryRules.lore_answer(st, l, dlg.get("thread_lines", []))
				if ans != "":
					txt += "\n\n%s: «%s»" % [Loc.t(String((dlg.get("names", {}) as Dictionary).get("dolya", "Пряха"))), Loc.t(ans)]
				out.append({ "title": "Находка: " + _place_name(String(l.get("location", "")), dlg), "known": known, "text": txt })
		"threads":
			for l: Dictionary in dlg.get("thread_lines", []):
				var loc := String(l.get("location", ""))
				var known := StoryRules.thread_open(st, l)
				var ru: Variant = l.get("ru", "")
				var title := "Нить: %s, %d" % [_place_name(loc, dlg), int(l.get("k", 1))]
				if l.has("killer"):  # ТЗ N-2: the thread of a pair «place × killer»
					title = "Нить: %s · %s" % [_place_name(loc, dlg), killer_name(String(l.killer))]
				out.append({ "title": title, "known": known,
					"text": "\n\n".join(PackedStringArray(ru)) if ru is Array else String(ru) })
			out.append_array(DolyaThreads.codex_entries(meta, DolyaThreads.table()))  # paid Нити Доли, dolya-late-threads.md §3.9
		"polon":
			out.append_array(RansomRules.codex_entries(meta, RansomRules.table()))
	return out

## r4 ТЗ-WB-02: the Летопись text of one kind of нечисть. Step 1 (killed at
## least once): the omen (what the eye sees) and its family, with the family's
## remedy once that law is read (lore step 2). Step 2 (n ≥ lore.habit_kills, the
## same threshold as the family laws): the folk belief. Then the counters.
## `foes` = codex_foes.json, `enemies` = enemies.json, `cfg` = tuning lore,
## `fam_levels` = MetaState.lore_level. Each piece goes through Loc.t here, so
## the joined text reads in one language. Pure.
## Example: foe_text("crawler", 1, 0, foes, enemies, cfg, {}) ->
## "Низкая туша…\nСемья: Заложные утопленники\nПовержено: 1\nСколько раз убивал тебя: 0".
static func foe_text(id: String, n: int, killed_by: int, foes: Dictionary, enemies: Dictionary, cfg: Dictionary, fam_levels: Dictionary) -> String:
	var row: Dictionary = foes.get(id, {}) if foes.get(id) is Dictionary else {}
	var lines: PackedStringArray = []
	if row.has("omen_ru"):
		lines.append(Loc.t(String(row.omen_ru)))
	var fam := LoreRule.family_of(id, enemies)
	if fam == "":
		lines.append(Loc.t("Семья: не разгадана"))
	else:
		var fr: Dictionary = (LoreRule.lore_table(enemies).get("families", {}) as Dictionary).get(fam, {})
		var fl := Loc.t("Семья: %s") % Loc.t(String(fr.get("name", fam)))
		if int(fam_levels.get(fam, 0)) >= 2:
			var trig := String((fr.get("lore_rule", {}) as Dictionary).get("trigger", ""))
			var rem: Dictionary = (cfg.get("remedies", {}) as Dictionary).get(trig, {})
			if rem.has("name"):
				fl += Loc.t(" — средство: %s") % Loc.t(String(rem.name))
		lines.append(fl)
	if n >= int(cfg.get("habit_kills", 10)) and row.has("folk_ru"):
		lines.append(Loc.t(String(row.folk_ru)))
	lines.append(Loc.t("Повержено: %d\nСколько раз убивал тебя: %d") % [n, killed_by])
	return "\n".join(lines)

## «Сказ о стороже» (design/gdd/mini-boss-rewards.md; r4 ТЗ-WB-01 renamed the
## mini-boss category «Хозяин места» to «Сторож тропы»): one entry per Сторож, open once its Печать is on the save (MetaState.hosts): the lore, the
## trophy and the bylina line. Pure on meta and mini_bosses.json.
static func host_entries(meta: MetaState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tbl := Tune.table(MiniBossRules.TABLE)
	for t in range(1, 6):
		var id := MiniBossRules.id_for_tier(tbl, t)
		if id == "":
			continue
		var r := MiniBossRules.row(tbl, id)
		var tr: Dictionary = r.get("trophy", {})
		out.append({ "title": "Сказ о стороже: %s" % r.get("name", id), "known": id in meta.hosts,
			"text": "%s\n\nТрофей: «%s».\n\n«%s»" % [r.get("lore", ""), tr.get("name", ""), r.get("line", "")] })
	return out

## The shown name of killer id `id` (run.killer_id): a lair boss's
## boss_name, a Хозяин места's name, an enemy's name, «Ловушка» for "trap".
static func killer_name(id: String) -> String:
	if id == "trap":
		return "Ловушка"
	var locs: Dictionary = Tune.table("locations")
	for t: String in locs:
		if locs[t] is Dictionary and String(locs[t].get("boss", "")) == id:
			return String(locs[t].get("boss_name", id))
	var mb: Variant = Tune.table(MiniBossRules.TABLE).get(id)
	if mb is Dictionary and (mb as Dictionary).has("name"):
		return String(mb.name)
	var e: Variant = Tune.table("enemies").get(id)
	return String((e as Dictionary).get("name", id)) if e is Dictionary else id

## «Топь Кикиморы» for dialogue location key "swamp".
static func _place_name(key: String, dlg: Dictionary) -> String:
	var keys: Dictionary = dlg.get("locations", {})
	for t: String in keys:
		if String(keys[t]) == key:
			return String((Tune.table("locations").get(t, {}) as Dictionary).get("name", key))
	return key

## Opened / all entries of a page (the tab counter).
static func counts(list: Array[Dictionary]) -> Vector2i:
	var n := 0
	for e: Dictionary in list:
		if e.known:
			n += 1
	return Vector2i(n, list.size())

func _ready() -> void:
	UiArt.warm()  # the painted skin, loaded before the first _draw
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	get_tree().paused = true
	show_tab(0)

## Shows page `i` (wraps), first entry selected.
func show_tab(i: int) -> void:
	tabs = shown_tabs(meta)
	tab = posmod(i, tabs.size())
	entries = page(tabs[tab], meta) if meta else []
	sel = 0
	top_i = 0
	queue_redraw()

func _move(d: int) -> void:
	if entries.is_empty():
		return
	sel = clampi(sel + d, 0, entries.size() - 1)
	top_i = ShopScreen.scroll_top(sel, top_i, entries.size(), ROWS)
	queue_redraw()

func _unhandled_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k and k.pressed:
		var code := k.keycode if k.keycode != KEY_NONE else k.physical_keycode
		match code:
			KEY_ESCAPE:
				close()
			KEY_LEFT, KEY_Q, KEY_A:
				show_tab(tab - 1)
			KEY_RIGHT, KEY_E, KEY_D:
				show_tab(tab + 1)
			KEY_UP, KEY_W:
				_move(-1)
			KEY_DOWN, KEY_S:
				_move(1)
			_:
				return
		get_viewport().set_input_as_handled()
		return
	var b := ev as InputEventJoypadButton
	if b and b.pressed:
		match b.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START:
				close()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_LEFT:
				show_tab(tab - 1)
			JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_RIGHT:
				show_tab(tab + 1)
			JOY_BUTTON_DPAD_UP:
				_move(-1)
			JOY_BUTTON_DPAD_DOWN:
				_move(1)
			_:
				return
		get_viewport().set_input_as_handled()

## Closes and unpauses.
func close() -> void:
	get_tree().paused = false
	closed.emit()
	queue_free()

func _draw() -> void:
	var font := UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.025, 0.02, 0.96))
	if not UiArt.draw_nine(self, Rect2(160, 70, 1600, 940), "panel_big", 0.5):
		draw_rect(Rect2(160, 70, 1600, 940), Color("#B3262E"), false, 4.0)
	draw_string(UiFont.title(), Vector2(0, 140), Loc.t("Летопись Нави"), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(56), C_GOLD)
	var x := 260.0
	for i in tabs.size():
		var lst := page(tabs[i], meta) if meta else ([] as Array[Dictionary])
		var c := counts(lst)
		var label := "%s %d/%d" % [Loc.t(String(TAB_NAME[tabs[i]])), c.x, c.y]
		var w := font.get_string_size(Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(28)).x + 40
		var r := Rect2(x, 170, w, 48)
		if i == tab:
			draw_rect(r, Color(1.0, 0.79, 0.29, 0.16))
			draw_rect(r, C_GOLD, false, 2.0)
		draw_string(font, r.position + Vector2(20, 34), Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(28), C_LINEN if i == tab else C_DIM)
		x += w + 16
	for i in range(top_i, mini(entries.size(), top_i + ROWS)):
		var e: Dictionary = entries[i]
		var y := TOP + 20 + (i - top_i) * ROW_H
		if i == sel:
			draw_rect(Rect2(LIST_X, y - 30, LIST_W, ROW_H - 4), Color(1.0, 0.79, 0.29, 0.14))
		draw_string(font, Vector2(LIST_X + 14, y), Loc.t(String(e.title) if e.known else "???"), HORIZONTAL_ALIGNMENT_LEFT, LIST_W - 28, UiFont.px(26), C_LINEN if e.known else C_DIM)
	if top_i + ROWS < entries.size():
		draw_string(font, Vector2(LIST_X + 14, TOP + 20 + ROWS * ROW_H), Loc.t("▼ ещё %d" % (entries.size() - top_i - ROWS)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(22), C_GOLD)
	if sel < entries.size():
		var e: Dictionary = entries[sel]
		var dx := LIST_X + LIST_W + 60
		if not UiArt.draw_nine(self, Rect2(dx - 30, TOP - 20, 1700 - dx, 700), "panel_card", 0.6):
			draw_rect(Rect2(dx - 30, TOP - 20, 1700 - dx, 700), Color(0.09, 0.07, 0.05, 0.9))
		draw_string(font, Vector2(dx, TOP + 30), Loc.t(String(e.title) if e.known else "???"), HORIZONTAL_ALIGNMENT_LEFT, 1640 - dx, UiFont.px(36), C_GOLD if e.known else C_DIM)
		var body := String(e.text) if e.known else "Ещё не встречено. Нить приведёт."
		if e.known and String(e.get("glyph", "")) != "":
			LoreRule.draw_glyph(self, String(e.glyph), Vector2(1600, TOP + 20), 30.0, 1.0)
		draw_multiline_string(font, Vector2(dx, TOP + 90), Loc.t(body), HORIZONTAL_ALIGNMENT_LEFT, 1640 - dx, UiFont.px(28), -1, C_LINEN if e.known else C_DIM)
	draw_string(font, Vector2(0, 1040), Loc.t("←→ / Q E — страница · ↑↓ — запись · Esc — закрыть"), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(24), C_DIM)
