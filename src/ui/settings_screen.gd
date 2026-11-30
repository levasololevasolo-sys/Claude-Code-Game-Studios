## Settings screen (design/ux/settings.md, first functional cut): tabs
## Управление (rebinding, two keyboard / mouse slots and one pad slot per
## action, swap on conflict, reset), Звук (bus volumes), Экран (shake and flash
## toggles, window / VSync / FPS cap, «Меньше эффектов»), Доступность (И-10,
## И-14: damage numbers, colourblind profile, game speed, less motion,
## contrast wind-ups), Сложность (GDD difficulty §3.3). Every change is applied and saved
## at once (Settings autoload; difficulty through the Game autoload). Esc / pad B
## closes it (or cancels a capture); LB / RB or Q / R switch tabs.
## Placeholder look until the UI art pass. 1920x1080 layout (ADR-0004).
class_name SettingsScreen
extends Control

## Emitted when the screen closes.
signal closed

const TABS: Array[String] = ["Управление", "Звук", "Экран", "Доступность", "Сложность"]

## The settings model (the Settings autoload by default; tests may inject one).
var settings: GameSettings
## The Game autoload (difficulty); null hides nothing, the tab just does nothing.
var game: Node
var tabs: TabContainer
## Capture in progress: {action, device, slot} or {} (waiting for a key).
var capture: Dictionary = {}
## Last message under the controls (swap, refusal, unbound warning).
var status: Label
var _slot_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _diff_desc: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	theme = PauseMenu.make_theme()
	if settings == null:
		settings = get_node_or_null("/root/Settings") as GameSettings
	if game == null:
		game = get_node_or_null("/root/Game")
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.05, 0.96)
	bg.size = size
	add_child(bg)
	var title := Label.new()
	title.text = Loc.t("Настройки")
	UiFont.size_to(title, 52)
	UiFont.title_to(title)
	title.add_theme_color_override("font_color", Color("#f0e2c0"))
	title.position = Vector2(160, 60)
	add_child(title)
	tabs = TabContainer.new()
	tabs.position = Vector2(160, 150)
	tabs.size = Vector2(1600, 780)
	add_child(tabs)
	tabs.add_child(_controls_tab())
	tabs.add_child(_sound_tab())
	tabs.add_child(_screen_tab())
	tabs.add_child(_access_tab())
	tabs.add_child(_difficulty_tab())
	for i in TABS.size():
		tabs.set_tab_title(i, TABS[i])
	var back := Button.new()
	back.text = Loc.t("Назад")
	back.custom_minimum_size = Vector2(260, 64)
	back.position = Vector2(1500, 960)
	back.pressed.connect(close)
	add_child(back)
	var hint := Label.new()
	hint.text = Loc.t("LB / RB или Q / R: вкладки · Esc / B: назад")
	UiFont.size_to(hint, 22)
	hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	hint.position = Vector2(160, 975)
	add_child(hint)
	refresh()
	(_slot_buttons.get("move_left:kbm:0") as Button).grab_focus.call_deferred()

# ---------------- tabs ----------------

func _controls_tab() -> Control:
	# Scrolls with the focus: every row and «Сбросить управление» stay reachable
	# at any window size (review P1-10).
	var sc := ScrollContainer.new()
	sc.name = "controls"
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	for h: String in ["Действие", "Клавиша", "Вторая", "Геймпад"]:
		var l := Label.new()
		l.text = Loc.t(h)
		l.add_theme_color_override("font_color", Color(0.75, 0.72, 0.6))
		grid.add_child(l)
	for a: String in GameSettings.ACTIONS:
		var l := Label.new()
		l.text = Loc.t(String(GameSettings.LABELS[a]))
		l.custom_minimum_size = Vector2(420, 0)
		grid.add_child(l)
		for spec: Array in [["kbm", 0], ["kbm", 1], ["pad", 0]]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(300, 50)
			b.pressed.connect(begin_capture.bind(a, String(spec[0]), int(spec[1])))
			grid.add_child(b)
			_slot_buttons["%s:%s:%d" % [a, spec[0], spec[1]]] = b
	v.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var reset := Button.new()
	reset.text = Loc.t("Сбросить управление")
	reset.pressed.connect(reset_controls)
	row.add_child(reset)
	status = Label.new()
	UiFont.size_to(status, 24)
	status.add_theme_color_override("font_color", Color("#e0c27a"))
	row.add_child(status)
	v.add_child(row)
	return sc

func _sound_tab() -> Control:
	var grid := GridContainer.new()
	grid.name = "sound"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 30)
	for b: String in GameSettings.BUSES:
		var l := Label.new()
		l.text = Loc.t(String(GameSettings.BUS_LABELS[b]))
		l.custom_minimum_size = Vector2(380, 0)
		grid.add_child(l)
		var s := HSlider.new()
		s.name = b
		s.min_value = 0
		s.max_value = 100
		s.step = 5
		s.custom_minimum_size = Vector2(700, 40)
		s.value = roundf(float(settings.volumes.get(b, 1.0)) * 100.0) if settings else 100.0
		var pct := Label.new()
		pct.text = Loc.t("%d%%" % int(s.value))
		s.value_changed.connect(func(val: float) -> void:
			pct.text = Loc.t("%d%%" % int(val))
			set_volume(b, val / 100.0))
		grid.add_child(s)
		grid.add_child(pct)
	# «Звук тьмы» (З-6, accessibility; was «Фильтр тьмы», CD-7): off = the music never goes dull in the dark.
	var dl := Label.new()
	dl.text = Loc.t("Звук тьмы")
	grid.add_child(dl)
	var dc := CheckButton.new()
	dc.name = "dark_filter"
	dc.text = Loc.t("Глухой звук при малом заряде")
	dc.button_pressed = bool(settings.get("dark_filter")) if settings else true
	dc.toggled.connect(func(on: bool) -> void: set_toggle("dark_filter", on))
	grid.add_child(dc)
	grid.add_child(Control.new())
	return grid

func _screen_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "screen"
	v.add_theme_constant_override("separation", 24)
	for spec: Array in [["shake", "Тряска экрана"], ["flash", "Яркие вспышки (выкл.: приглушены)"]]:
		var c := CheckButton.new()
		c.name = String(spec[0])
		c.text = Loc.t(String(spec[1]))
		c.button_pressed = bool(settings.get(spec[0])) if settings else true
		c.toggled.connect(func(on: bool) -> void: set_toggle(String(spec[0]), on))
		v.add_child(c)
	# «Частицы: много / мало / выкл» (vfx-spec §5); ambient air changes from the next room.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var lab := Label.new()
	lab.text = Loc.t("Частицы")
	row.add_child(lab)
	var ob := OptionButton.new()
	ob.name = "particles"
	for lv: int in [VfxRules.LEVEL_HIGH, VfxRules.LEVEL_LOW, VfxRules.LEVEL_OFF]:
		ob.add_item(VfxRules.LEVEL_NAMES[lv], lv)
	ob.select(ob.get_item_index(int(settings.particles) if settings else VfxRules.LEVEL_HIGH))
	ob.item_selected.connect(func(i: int) -> void: set_particles(ob.get_item_id(i)))
	row.add_child(ob)
	v.add_child(row)
	# «Глубина тьмы» (CD-7): eases the darkness, never switches it off.
	var dnames: Array[String] = []
	for r: Dictionary in LightRules.depth_rows(GameSettings.access_table()):
		dnames.append(Loc.t(String(r.get("name", ""))))
	v.add_child(_option("dark_depth", "Глубина тьмы", dnames, int(settings.dark_depth_step) if settings else LightRules.DEPTH_NORMAL,
		func(i: int) -> void: set_value("dark_depth_step", i)))
	# «Цвет телеграфов» (fix-plan P1-2): the colour of every enemy wind-up
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 24)
	var tlab := Label.new()
	tlab.text = Loc.t("Цвет угрозы (замахи врагов)")
	trow.add_child(tlab)
	var tb := OptionButton.new()
	tb.name = "threat"
	for i in GameSettings.THREAT_NAMES.size():
		tb.add_item(GameSettings.THREAT_NAMES[i], i)
	tb.select(int(settings.threat_col) if settings else 0)
	tb.item_selected.connect(func(i: int) -> void: set_threat(i))
	trow.add_child(tb)
	var sw := ColorRect.new()
	sw.name = "threat_swatch"
	sw.custom_minimum_size = Vector2(48, 32)
	sw.color = GameSettings.THREATS[int(settings.threat_col) if settings else 0]
	tb.item_selected.connect(func(i: int) -> void: sw.color = GameSettings.THREATS[i])
	trow.add_child(sw)
	v.add_child(trow)
	# Display (И-10): window, VSync, FPS cap and the «Меньше эффектов» preset.
	v.add_child(_check("fullscreen", "Полный экран", func(on: bool) -> void: set_value("fullscreen", on)))
	v.add_child(_check("vsync", "Вертикальная синхронизация (VSync)", func(on: bool) -> void: set_value("vsync", on)))
	var caps: Array = GameSettings.access_table().get("fps_caps", [0, 30, 60, 120, 144])
	var names: Array[String] = []
	for c: Variant in caps:
		names.append("без ограничения" if int(c) == 0 else "%d" % int(c))
	var cur := 0
	for i in caps.size():
		if settings and int(caps[i]) == settings.fps_cap:
			cur = i
	v.add_child(_option("fps_cap", "Предел кадров в секунду", names, cur, func(i: int) -> void: set_value("fps_cap", int(caps[i]))))
	var langs: Array[String] = []
	for l: String in Loc.LANGS:
		langs.append(String(Loc.LANG_NAMES.get(l, l)))
	v.add_child(_option("language", "Язык / Language", langs, Loc.lang_index(), func(i: int) -> void:
		set_value("language", Loc.LANGS[i])
		queue_redraw()))
	v.add_child(_check("low_vfx", "Меньше эффектов (реже трава, меньше частиц при ударах)", func(on: bool) -> void: set_value("low_vfx", on)))
	return v

func _access_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "access"
	v.add_theme_constant_override("separation", 24)
	v.add_child(_text_scale_row())
	v.add_child(_check("numbers", "Цифры урона (крит виден всегда)", func(on: bool) -> void: set_value("numbers", on)))
	var profs: Array = GameSettings.access_table().get("profiles", [])
	var names: Array[String] = []
	for pr: Variant in profs:
		names.append(String((pr as Dictionary).get("name", "?")))
	var row := _option("cb_profile", "Цвет угрозы для дальтоников", names, int(settings.cb_profile) if settings else 0,
		func(i: int) -> void: set_value("cb_profile", i))
	var sw := ColorRect.new()
	sw.name = "cb_swatch"
	sw.custom_minimum_size = Vector2(48, 32)
	sw.color = GameSettings.threat_of(int(settings.threat_col) if settings else 0, int(settings.cb_profile) if settings else 0, GameSettings.access_table())
	(row.get_node("cb_profile") as OptionButton).item_selected.connect(func(i: int) -> void:
		sw.color = GameSettings.threat_of(int(settings.threat_col) if settings else 0, i, GameSettings.access_table()))
	row.add_child(sw)
	v.add_child(row)
	# Game speed 60..100 % (accessibility.json game_speed).
	var g: Dictionary = GameSettings.access_table().get("game_speed", {})
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 24)
	var sl := Label.new()
	sl.text = Loc.t("Скорость игры")
	sl.custom_minimum_size = Vector2(380, 0)
	srow.add_child(sl)
	var s := HSlider.new()
	s.name = "game_speed"
	s.min_value = float(g.get("min", 60))
	s.max_value = float(g.get("max", 100))
	s.step = float(g.get("step", 5))
	s.custom_minimum_size = Vector2(600, 40)
	s.value = roundf((settings.game_speed if settings else 1.0) * 100.0)
	var pct := Label.new()
	pct.text = Loc.t("%d%%" % int(s.value))
	s.value_changed.connect(func(val: float) -> void:
		pct.text = Loc.t("%d%%" % int(val))
		set_value("game_speed", val / 100.0))
	srow.add_child(s)
	srow.add_child(pct)
	v.add_child(srow)
	v.add_child(_check("reduce_motion", "Меньше движения (слабая тряска, без волны парирования и пульсаций)", func(on: bool) -> void: set_value("reduce_motion", on)))
	v.add_child(_check("hc_windups", "Контрастные замахи (толстый контур угрозы)", func(on: bool) -> void: set_value("hc_windups", on)))
	return v

## «Размер текста» (UX-1): a switcher 100 / 115 / 130 / 150 % (←/→ or the
## d-pad on it, a click steps forward) and a live sample at 22·k.
func _text_scale_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var l := Label.new()
	l.text = Loc.t("Размер текста")
	l.custom_minimum_size = Vector2(380, 0)
	row.add_child(l)
	var b := Button.new()
	b.name = "text_scale"
	b.custom_minimum_size = Vector2(220, 0)
	b.text = text_scale_label(GameSettings.text_mult)
	b.pressed.connect(func() -> void: step_text_scale(1))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev.is_action_pressed("ui_left"):
			step_text_scale(-1)
			b.accept_event()
		elif ev.is_action_pressed("ui_right"):
			step_text_scale(1)
			b.accept_event())
	row.add_child(b)
	var sample := Label.new()
	sample.name = "text_sample"
	sample.text = Loc.t("Слабость: куриный бог")
	UiFont.size_to(sample, 22)
	sample.add_theme_color_override("font_color", Color("#FFC94A"))
	row.add_child(sample)
	return row

## «‹ 130 % ›» for text scale `k`.
static func text_scale_label(k: float) -> String:
	return "‹ %d %% ›" % roundi(k * 100.0)

## Moves the text scale `dir` steps through GameSettings.TEXT_SCALES (wraps),
## applies and saves; the whole UI re-sizes live (UiFont.rescale_tree).
func step_text_scale(dir: int) -> void:
	if settings == null:
		return
	var vals := GameSettings.TEXT_SCALES
	var i := vals.find(GameSettings.clamp_text_scale(settings.text_scale))
	set_value("text_scale", vals[posmod(i + dir, vals.size())])
	var b := find_child("text_scale", true, false) as Button
	if b:
		b.text = text_scale_label(GameSettings.text_mult)

## A named CheckButton bound to the model field `key`.
func _check(key: String, text: String, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.name = key
	c.text = Loc.t(text)
	# a long toggle name wraps inside the panel at 150 % text instead of widening
	# the row past it (font task: PT Serif is a little wider than Philosopher)
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.button_pressed = bool(settings.get(key)) if settings else false
	c.toggled.connect(cb)
	return c

## A label + named OptionButton row.
func _option(key: String, text: String, items: Array[String], selected: int, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var lab := Label.new()
	lab.text = Loc.t(text)
	row.add_child(lab)
	var ob := OptionButton.new()
	ob.name = key
	for i in items.size():
		ob.add_item(items[i], i)
	ob.select(clampi(selected, 0, maxi(items.size() - 1, 0)))
	ob.item_selected.connect(cb)
	row.add_child(ob)
	return row

## Sets one model field (accessibility / display), applies and saves.
func set_value(key: String, val: Variant) -> void:
	if settings:
		settings.set(key, val)
		settings.apply()
		settings.save()

## Sets the threat colour index, applies and saves.
func set_threat(i: int) -> void:
	if settings:
		settings.threat_col = clampi(i, 0, GameSettings.THREATS.size() - 1)
		settings.apply()
		settings.save()

func _difficulty_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "difficulty"
	v.add_theme_constant_override("separation", 20)
	var t := Difficulty.table()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var group := ButtonGroup.new()
	for id in Difficulty.order(t):
		var b := Button.new()
		b.text = Loc.t(Difficulty.name_of(id, t))
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(320, 80)
		b.pressed.connect(set_difficulty.bind(id))
		row.add_child(b)
		_diff_buttons[id] = b
	v.add_child(row)
	_diff_desc = Label.new()
	_diff_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diff_desc.custom_minimum_size = Vector2(1400, 0)
	v.add_child(_diff_desc)
	var note := Label.new()
	note.text = Loc.t("Сменить можно в любой момент. Враги, что уже в комнате, сохраняют своё здоровье. Пепел после победы действует поверх сложности.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(1400, 0)
	UiFont.size_to(note, 22)
	note.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	v.add_child(note)
	return v

# ---------------- actions ----------------

## Waits for the next key / mouse button (keyboard slots) or pad button.
func begin_capture(action: String, device: String, slot: int) -> void:
	capture = { "action": action, "device": device, "slot": slot }
	(_slot_buttons["%s:%s:%d" % [action, device, slot]] as Button).text = Loc.t("Нажмите…")
	status.text = Loc.t("«%s»: нажмите %s (Esc: отмена)" % [GameSettings.LABELS[action], "клавишу или кнопку мыши" if device == "kbm" else "кнопку геймпада"])

## Feeds one event to a running capture; true when it was used.
func feed_capture(ev: InputEvent) -> bool:
	if capture.is_empty():
		return false
	var pressed := (ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo) \
		or (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) \
		or (ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed) \
		or GameSettings.is_trigger_press(ev)
	if not pressed:
		return false
	if PauseMenu.is_open_event(ev) or (ev is InputEventJoypadButton and capture.device == "kbm" and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		capture = {}
		status.text = Loc.t("Отменено")
		refresh()
		return true
	var code := GameSettings.code_of(ev)
	if GameSettings.device_of(code) != capture.device:
		status.text = Loc.t("Это не %s" % ("клавиатура или мышь" if capture.device == "kbm" else "геймпад"))
		return true
	var c := capture
	capture = {}
	var r := settings.rebind(c.action, c.slot, code, c.device)
	if not r.ok:
		status.text = Loc.t("Эта кнопка занята меню" if r.reason == "reserved" else "Не получилось назначить")
	elif not (r.swapped as Dictionary).is_empty():
		var sw: Dictionary = r.swapped
		status.text = Loc.t("«%s» было у «%s» — теперь у него «%s»" % [GameSettings.label_of(code), GameSettings.LABELS[sw.action], GameSettings.label_of(String(sw.code))])
	else:
		status.text = Loc.t("«%s»: %s" % [GameSettings.LABELS[c.action], GameSettings.label_of(code)])
	refresh()
	return true

## Back to the default keys.
func reset_controls() -> void:
	settings.reset_controls()
	settings.apply()
	settings.save()
	status.text = Loc.t("Управление сброшено")
	refresh()

## Sets a bus volume (0..1), applies and saves.
func set_volume(bus: String, v: float) -> void:
	if settings:
		settings.volumes[bus] = clampf(v, 0.0, 1.0)
		settings.apply_audio()
		settings.save()

## Sets "shake", "flash" or "dark_filter", applies and saves.
func set_toggle(key: String, on: bool) -> void:
	if settings:
		settings.set(key, on)
		settings.apply()
		settings.save()

## Sets the «Частицы» level (0..2), applies and saves.
func set_particles(lv: int) -> void:
	if settings:
		settings.particles = VfxRules.clamp_level(lv)
		settings.apply()
		settings.save()

## Sets the difficulty through the Game autoload (meta save).
func set_difficulty(id: String) -> void:
	if game and game.has_method("set_difficulty"):
		game.call("set_difficulty", id)
	else:
		Difficulty.current = id
	refresh()

## Redraws button texts from the model.
func refresh() -> void:
	if settings:
		for key: String in _slot_buttons:
			var p := key.split(":")
			(_slot_buttons[key] as Button).text = GameSettings.label_of(settings.code_at(p[0], p[1], int(p[2])))
		var un := settings.unbound_actions()
		if not un.is_empty() and status.text == "":
			status.text = Loc.t("Без клавиши: " + ", ".join(un.map(func(a: String) -> String: return String(GameSettings.LABELS[a]))))
	var t := Difficulty.table()
	for id: String in _diff_buttons:
		var b := _diff_buttons[id] as Button
		b.set_pressed_no_signal(id == Difficulty.current)
		b.text = ("● " if id == Difficulty.current else "") + Loc.t(Difficulty.name_of(id, t))
	if _diff_desc:
		var lv: Dictionary = (t.get("levels", {}) as Dictionary).get(Difficulty.current, {})
		var stats: PackedStringArray = []
		for sl: String in DifficultyChoiceScreen.stat_lines(Difficulty.current, t):
			stats.append(Loc.t(sl))
		_diff_desc.text = Loc.t("Сейчас: %s.") % Loc.t(Difficulty.name_of(Difficulty.current, t)) + " " + Loc.t(String(lv.get("desc", ""))) + "\n" + " · ".join(stats)

## Switches to tab `i` (clamped).
func show_tab(i: int) -> void:
	tabs.current_tab = clampi(i, 0, TABS.size() - 1)

## Closes the screen.
func close() -> void:
	closed.emit()
	queue_free()

func _input(ev: InputEvent) -> void:
	# Capture runs before the GUI so the pressed key never also moves the focus.
	if feed_capture(ev):
		get_viewport().set_input_as_handled()

func _unhandled_input(ev: InputEvent) -> void:
	var back := PauseMenu.is_open_event(ev) or (ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B)
	if back:
		get_viewport().set_input_as_handled()
		close()
		return
	var k := ev as InputEventKey
	var jb := ev as InputEventJoypadButton
	var step := 0
	if k and k.pressed and not k.echo:
		step = -1 if k.keycode == KEY_Q else (1 if k.keycode == KEY_R else 0)
	elif jb and jb.pressed:
		step = -1 if jb.button_index == JOY_BUTTON_LEFT_SHOULDER else (1 if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER else 0)
	if step != 0:
		show_tab(posmod(tabs.current_tab + step, TABS.size()))
		get_viewport().set_input_as_handled()
