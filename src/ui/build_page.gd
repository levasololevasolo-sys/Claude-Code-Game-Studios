## «Сборка» page of the pause menu (fix-plan P1-11, Hades-style boon list): the
## three combat slots with rune, level and god sign; properties, unions and the
## legend; both weapons; the amulet (Flare shape); which god's state the
## secondary weapon carries (moved here from the weapon HUD); the run's loot.
## Display only: built from the injected build, hero weapons and RunState.
## Esc / pad B / «Назад» close it. 1920x1080 layout.
class_name BuildPage
extends Control

signal closed

var build: RunBuild
var weapon: Weapon
var sub: Weapon
var amulet_id: String = ""
var run: RunState
## «Секреты n/m» of the level (UX-2), "" when none. Set by World.open_pause.
var secrets: String = ""
var _rows: Array[Dictionary] = []
## Loaded row icons by path (the amulet medallion).
var _icons: Dictionary = {}
var _back: Button

const X0: float = 460.0
## Two-column layout at larger text (UX-1): column lefts and text width.
const X1: float = 110.0
const X2: float = 1000.0
const TW1: float = 600.0
const Y0: float = 200.0
const ROW_H: float = 62.0

## Rows of the page: {head: bool, god, label, text, sub, colour}. Reads only the
## data tables (gods, amulets); pure on its arguments otherwise.
## `secrets` is the level's «Секреты n/m» line (UX-2 moved it here from the
## omen banner), "" when the level has none.
static func rows(b: RunBuild, w: Weapon, s: Weapon, amulet: String, r: RunState, secrets: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var gods: Dictionary = Tune.table("gods")
	out.append({ "head": true, "text": "Руны" })
	for slot: String in RunBuild.SINGLE_SLOTS:
		var id: String = b.slots.get(slot, "") if b else ""
		var lab := String(RunBuild.SLOT_LABEL[slot])
		if id == "":
			out.append({ "god": "", "label": lab, "text": "—", "sub": "пусто", "colour": Color(1, 1, 1, 0.4) })
			continue
		var row := b.row(id)
		var g := String(row.get("god", ""))
		out.append({ "god": g, "label": lab, "text": "%s %s" % [Loc.t(String(row.get("name", id))), "●".repeat(b.level(id)) + "○".repeat(RunBuild.MAX_LEVEL - b.level(id))],
			"sub": String(row.get("desc", "")), "colour": Enemy.god_colour(g) })
	if b:
		for id: String in b.passives + b.duos + b.legends:
			var row := b.row(id)
			var g := String(row.get("god", ""))
			out.append({ "god": g, "label": String(RunBuild.SLOT_LABEL.get(b.slot_of(id), "")), "text": String(row.get("name", id)),
				"sub": String(row.get("desc", "")), "colour": Enemy.god_colour(g) if g != "" else Color("#ffd27a") })
	out.append({ "head": true, "text": "Снаряжение" })
	if w:
		out.append({ "god": "", "label": "Оружие", "text": "%s %s" % [Loc.t(w.title()), w.stars()], "sub": String(w.row().get("kind_name", w.body().get("name", ""))), "colour": w.colour() })
	var sg := b.slot_god("strike") if b else ""
	var gname := String((gods.get(sg, {}) as Dictionary).get("name", "")) if sg != "" and sg != "rod" else ""
	if s:
		out.append({ "god": "", "label": "Доп.", "text": "%s %s" % [Loc.t(s.title()), s.stars()],
			"sub": "несёт состояние бога слота Удар: %s" % (gname if gname != "" else "нет"), "colour": s.colour() })
	else:
		out.append({ "god": "", "label": "Доп.", "text": "нет", "sub": "", "colour": Color(1, 1, 1, 0.4) })
	var am: Dictionary = Tune.table("amulets").get(amulet, {}) if amulet != "" else {}
	if not am.is_empty():
		# review r2 D17: the same painted medallion as on the HUD ring, by its name
		out.append({ "god": "", "label": "Оберег", "text": String(am.get("name", amulet)), "sub": "форма Вспышки · знак в круге заряда",
			"colour": Color("#e0c27a"), "icon": AmuletHud.icon_path(amulet) })
	if r:
		out.append({ "head": true, "text": "Добыча забега" })
		var parts: PackedStringArray = []
		for e: Dictionary in RunHud.entries(r.embers, r.res):
			parts.append("%s %d" % [e.label, int(e.n)])
		out.append({ "god": "", "label": "", "text": "   ".join(parts), "sub": (Loc.t("убито врагов: %d") % r.kills) + (("   ·   " + Loc.t(secrets)) if secrets != "" else ""), "colour": Color("#ff9a4a") })
	return out

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	_rows = rows(build, weapon, sub, amulet_id, run, secrets)
	for r: Dictionary in _rows:  # textures load here, not in the draw callback
		var ip := String(r.get("icon", ""))
		if ip != "" and ResourceLoader.exists(ip):
			_icons[ip] = load(ip)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.04, 1.0)  # covers the pause title
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.draw.connect(_paint.bind(bg))
	_back = Button.new()
	_back.text = Loc.t("Назад")
	_back.custom_minimum_size = Vector2(300, 64)
	_back.position = Vector2(810, 960)
	_back.pressed.connect(close)
	add_child(_back)
	_back.grab_focus.call_deferred()

func _unhandled_input(ev: InputEvent) -> void:
	var back := PauseMenu.is_open_event(ev)
	if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B:
		back = true
	if back:
		get_viewport().set_input_as_handled()
		close()

## Closes the page (the pause buttons show again).
func close() -> void:
	closed.emit()
	queue_free()

func _paint(ci: CanvasItem) -> void:
	var font := UiFont.get_font()
	# UX-11 (visual-audit 2026-12-02): the page sits on the menu skin's big
	# panel like the codex, not on a bare flat fill.
	UiArt.draw_nine(ci, Rect2(60, 40, 1800, 1010), "panel_big", 0.5, Color(1, 1, 1, 0.95))
	ci.draw_string(UiFont.title(), Vector2(0, 130), Loc.t("Сборка"), HORIZONTAL_ALIGNMENT_CENTER, 1920, UiFont.px(56), Color("#f0e2c0"))
	var y := Y0
	var k := GameSettings.text_mult  # UX-1: rows spread with the text size
	var rh := ROW_H * k + 20.0 * (k - 1.0)
	# Larger text (UX-1): two columns, «Руны» left and the rest right, so the
	# page stays on one screen; text lines get the column's width.
	var two := k > 1.0
	var x0 := X1 if two else X0
	var tw := TW1 if two else 790.0
	var heads := 0
	var rows_col := _rows.size()
	if two:
		rows_col = 0
		for r: Dictionary in _rows:
			rows_col += 1 if not r.get("head", false) else 0
		rows_col = ceili(rows_col / 2.0) + 2
	if rows_col * rh > 960.0 - Y0:  # a big build: rows close up
		rh = maxf(40.0 * k, (960.0 - Y0) / rows_col)
	for r: Dictionary in _rows:
		if r.get("head", false):
			heads += 1
			if two and heads == 2:
				x0 = X2
				y = Y0
			y += 14 * k
			ci.draw_string(font, Vector2(x0, y + 26 * k), Loc.t(String(r.text)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26), Color(0.75, 0.72, 0.62))
			ci.draw_line(Vector2(x0, y + 36 * k), Vector2(x0 + (TW1 + 210.0 if two else 1000.0), y + 36 * k), Color(1, 1, 1, 0.15), 2)
			y += 46 * k
			continue
		var col: Color = r.colour
		var g := String(r.god)
		if g != "":
			GodGlyph.draw(ci, g, Vector2(x0 + 22, y + 24 * k), 18, col)
		var tex: Texture2D = _icons.get(String(r.get("icon", "")))
		if tex:
			ci.draw_texture_rect(tex, Rect2(Vector2(x0 - 4, y - 4 + 12.0 * (k - 1.0)), Vector2(52, 52)), false)
		ci.draw_string(font, Vector2(x0 + 56, y + 24 * k), Loc.t(String(r.label)), HORIZONTAL_ALIGNMENT_LEFT, 150, UiFont.fit(font, Loc.t(String(r.label)), 136.0, 22), Color(1, 1, 1, 0.55))
		ci.draw_string(font, Vector2(x0 + 210, y + 24 * k), Loc.t(String(r.text)), HORIZONTAL_ALIGNMENT_LEFT, tw, UiFont.px(26), col)
		if String(r.sub) != "":
			ci.draw_string(font, Vector2(x0 + 210, y + 50 * k), Loc.t(String(r.sub)), HORIZONTAL_ALIGNMENT_LEFT, tw, UiFont.px(18), Color(1, 1, 1, 0.6))
		y += rh
