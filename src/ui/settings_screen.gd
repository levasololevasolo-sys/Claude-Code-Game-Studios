## Settings screen (design/ux/settings.md): six tabs, every change applied and
## saved at once (Settings autoload; difficulty through the Game autoload).
##   Звук        — общая, музыка, звуки, окружение, интерфейс (0–100 %, шаг 5,
##                 a sample of the channel plays), «Звук тьмы», «Звук в фоне».
##   Графика     — режим окна, разрешение (with a 10 s «Оставить?» revert),
##                 VSync, предел кадров (до 240), счётчик кадров, яркость,
##                 частицы, «Меньше эффектов», each post-processing pass.
##   Эффекты     — сила тряски, яркость вспышек, стоп-кадр, красная кромка,
##                 язык, цифры урона, подсказки обучения и клавиш.
##   Управление  — мёртвая зона стика, вибрация (+ проба), rebinding (two
##                 keyboard / mouse slots and one pad slot per action, swap on
##                 conflict), сброс.
##   Доступность — размер текста, цвет угрозы, профиль дальтоников, контрастные
##                 замахи, глубина тьмы, скорость игры, меньше движения.
##   Сложность   — GDD difficulty §3.3.
## The focused row's description shows under the tabs. «По умолчанию» resets
## the open tab. Esc / pad B closes it (or cancels a capture / the revert box);
## LB / RB or Q / R switch tabs. 1920x1080 layout (ADR-0004).
class_name SettingsScreen
extends Control

## Emitted when the screen closes.
signal closed

const TABS: Array[String] = ["Звук", "Графика", "Эффекты", "Управление", "Доступность", "Сложность"]
## Seconds the «Оставить эти настройки?» box waits before it reverts.
const REVERT_S: float = 10.0
## Sound played as the sample of each volume slider ("" = the channel is
## already audible: music and ambience play under the menu).
const SAMPLES: Dictionary = { "Master": &"ui_confirm", "SFX": &"hit", "UI": &"ui_hover_wood" }
## Minimum seconds between two samples while a slider is dragged.
const SAMPLE_GAP: float = 0.18
const LABEL_W: float = 520.0
const GOLD: Color = Color("#e0c27a")

## The settings model (the Settings autoload by default; tests may inject one).
var settings: GameSettings
## The Game autoload (difficulty); null hides nothing, the tab just does nothing.
var game: Node
var tabs: TabContainer
## Capture in progress: {action, device, slot} or {} (waiting for a key).
var capture: Dictionary = {}
## Last message under the controls (swap, refusal, unbound warning).
var status: Label
## Description of the focused row.
var desc: Label
## The display revert box while it waits, else null; `revert_left` its seconds.
var revert_box: Control
var revert_left: float = 0.0
var _revert_from: Dictionary = {}
var _revert_label: Label
var _slot_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _diff_desc: Label
var _sample_t: float = 0.0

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
	# The drawn frame behind the tabs (assets/art/ui panel_big); without the
	# picture UiArt.draw_panel draws nothing and the plain background stays.
	var frame := Control.new()
	frame.name = "frame"
	frame.size = size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func() -> void: UiArt.draw_panel(frame, Rect2(110, 110, 1700, 860), "panel_big"))
	add_child(frame)
	var title := Label.new()
	title.text = Loc.t("Настройки")
	UiFont.size_to(title, 52)
	UiFont.title_to(title)
	title.add_theme_color_override("font_color", Color("#f0e2c0"))
	title.position = Vector2(160, 40)
	add_child(title)
	tabs = TabContainer.new()
	tabs.position = Vector2(200, 165)
	tabs.size = Vector2(1520, 690)
	add_child(tabs)
	for i in TABS.size():
		tabs.add_child(_build_tab(i))
		tabs.set_tab_title(i, Loc.t(TABS[i]))
	tabs.tab_changed.connect(func(_i: int) -> void: _focus_tab.call_deferred())
	desc = Label.new()
	desc.name = "desc"
	desc.position = Vector2(200, 862)
	desc.size = Vector2(1520, 56)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiFont.size_to(desc, 22)
	desc.add_theme_color_override("font_color", Color(0.82, 0.8, 0.72))
	add_child(desc)
	var reset := Button.new()
	reset.name = "reset_tab"
	reset.text = Loc.t("По умолчанию")
	reset.custom_minimum_size = Vector2(320, 64)
	reset.position = Vector2(1140, 975)
	reset.pressed.connect(func() -> void: reset_tab(tabs.current_tab))
	add_child(reset)
	var back := Button.new()
	back.text = Loc.t("Назад")
	back.custom_minimum_size = Vector2(260, 64)
	back.position = Vector2(1500, 975)
	back.pressed.connect(close)
	add_child(back)
	var hint := Label.new()
	hint.text = Loc.t("LB / RB или Q / R: вкладки · Esc / B: назад")
	UiFont.size_to(hint, 22)
	hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	hint.position = Vector2(160, 990)
	add_child(hint)
	refresh()
	_focus_tab.call_deferred()

func _process(dt: float) -> void:
	_sample_t = maxf(0.0, _sample_t - dt)
	if revert_box == null:
		return
	revert_left -= dt
	if revert_left <= 0.0:
		revert_display()
	elif _revert_label:
		_revert_label.text = revert_text(revert_left)

# ---------------- building ----------------

func _build_tab(i: int) -> Control:
	match TABS[i]:
		"Звук":
			return _sound_tab()
		"Графика":
			return _graphics_tab()
		"Эффекты":
			return _effects_tab()
		"Управление":
			return _controls_tab()
		"Доступность":
			return _access_tab()
	return _difficulty_tab()

## Rebuilds tab `i` from the model (after «По умолчанию», a revert, a language change).
func rebuild_tab(i: int) -> void:
	var old := tabs.get_child(i)
	var fresh := _build_tab(i)
	tabs.remove_child(old)
	old.queue_free()
	tabs.add_child(fresh)
	tabs.move_child(fresh, i)
	for k in TABS.size():
		tabs.set_tab_title(k, Loc.t(TABS[k]))
	tabs.current_tab = i
	refresh()
	_focus_tab.call_deferred()

## A scrolling page with a column of rows; returns the column.
func _page(page_name: String) -> Array:
	var sc := ScrollContainer.new()
	sc.name = page_name
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	sc.add_child(v)
	return [sc, v]

## A gold section heading.
func _heading(v: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = Loc.t(text)
	UiFont.size_to(l, 26)
	l.add_theme_color_override("font_color", GOLD)
	v.add_child(l)

## A row: the name on the left (LABEL_W), `ctl` and any `extra` after it.
## Focus or the mouse on the control shows `about` under the tabs.
func _row(v: VBoxContainer, text: String, about: String, ctl: Control, extra: Array = []) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.custom_minimum_size = Vector2(0, 52)
	var l := Label.new()
	l.text = Loc.t(text)
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	row.add_child(ctl)
	for e: Control in extra:
		row.add_child(e)
	_describe(ctl, about)
	v.add_child(row)
	return row

func _describe(ctl: Control, about: String) -> void:
	var t := Loc.t(about)
	ctl.focus_entered.connect(func() -> void: desc.text = t)
	ctl.mouse_entered.connect(func() -> void: desc.text = t)

## A named slider row min..max step, shown as `fmt` % value; `cb` gets the value.
func _slider(v: VBoxContainer, key: String, text: String, about: String, lo: float, hi: float, step: float,
		val: float, fmt: String, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.name = key
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(560, 40)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value = val
	var out := Label.new()
	out.name = key + "_value"
	out.custom_minimum_size = Vector2(140, 0)
	out.text = fmt % val
	s.value_changed.connect(func(x: float) -> void:
		out.text = fmt % x
		cb.call(x))
	_row(v, text, about, s, [out])
	return s

## A named CheckButton row bound to the model field `key`.
func _toggle(v: VBoxContainer, key: String, text: String, about: String, cb: Callable = Callable()) -> CheckButton:
	var c := CheckButton.new()
	c.name = key
	c.text = Loc.t("вкл.") if bool(settings.get(key)) else Loc.t("выкл.")
	c.button_pressed = bool(settings.get(key)) if settings else false
	c.toggled.connect(func(on: bool) -> void:
		c.text = Loc.t("вкл.") if on else Loc.t("выкл.")
		if cb.is_valid():
			cb.call(on)
		else:
			set_value(key, on))
	_row(v, text, about, c)
	return c

## A named OptionButton row; `translate` false keeps the items as given
## (language names are always shown in their own language).
func _choice(v: VBoxContainer, key: String, text: String, about: String, items: Array[String], selected: int,
		cb: Callable, extra: Array = [], translate: bool = true) -> OptionButton:
	var ob := OptionButton.new()
	ob.name = key
	ob.custom_minimum_size = Vector2(560, 0)
	for i in items.size():
		ob.add_item(Loc.t(items[i]) if translate else items[i], i)
	ob.select(clampi(selected, 0, maxi(items.size() - 1, 0)))
	ob.item_selected.connect(cb)
	_row(v, text, about, ob, extra)
	return ob

# ---------------- tabs ----------------

func _sound_tab() -> Control:
	var p := _page("sound")
	var v: VBoxContainer = p[1]
	var about := { "Master": "Громкость всей игры.", "Music": "Музыка локаций и боссов; окружение звучит через неё.",
		"SFX": "Удары, шаги, враги, способности и реплики.", "Amb": "Звуки мира: ветер, вода, лес, пещеры.",
		"UI": "Щелчки и шорохи меню." }
	for b: String in GameSettings.BUSES:
		_slider(v, b, String(GameSettings.BUS_LABELS[b]), String(about.get(b, "")), 0, 100, 5,
			roundf(float(settings.volumes.get(b, 1.0)) * 100.0), "%d %%", func(x: float) -> void: set_volume(b, x / 100.0))
	_heading(v, "Дополнительно")
	_toggle(v, "dark_filter", "Звук тьмы", "При малом заряде оберега музыка и окружение глохнут. Выкл.: звук всегда чистый.")
	_toggle(v, "bg_audio", "Звук в фоне", "Выкл.: игра молчит, пока её окно не в фокусе.")
	return p[0]

func _graphics_tab() -> Control:
	var p := _page("graphics")
	var v: VBoxContainer = p[1]
	_heading(v, "Экран")
	_choice(v, "window_mode", "Режим окна", "В окне, полный экран без рамки (быстрое переключение) или эксклюзивный (может дать больше кадров).",
		GameSettings.WINDOW_MODES, settings.window_mode, func(i: int) -> void: set_display("window_mode", i))
	var res := resolutions()
	var names: Array[String] = []
	var cur := 0
	for i in res.size():
		names.append("%d × %d" % [res[i].x, res[i].y])
		if res[i] == settings.resolution:
			cur = i
	var rb := _choice(v, "resolution", "Разрешение окна", "Размер окна в оконном режиме. В полноэкранном игра идёт в разрешении монитора.",
		names, cur, func(i: int) -> void: set_display("resolution", res[i]))
	rb.disabled = settings.window_mode != 0
	_toggle(v, "vsync", "Вертикальная синхронизация (VSync)", "Убирает разрывы кадра. Выкл.: меньше задержка ввода, возможны разрывы.")
	var caps: Array = GameSettings.access_table().get("fps_caps", [0, 30, 60, 120, 144, 240])
	var cnames: Array[String] = []
	var ci := 0
	for i in caps.size():
		cnames.append("без ограничения" if int(caps[i]) == 0 else "%d" % int(caps[i]))
		if int(caps[i]) == settings.fps_cap:
			ci = i
	_choice(v, "fps_cap", "Предел кадров в секунду", "Больше не рисовать. С VSync предел выше частоты монитора не действует.",
		cnames, ci, func(i: int) -> void: set_value("fps_cap", int(caps[i])))
	_toggle(v, "show_fps", "Счётчик кадров", "Число кадров в секунду в правом верхнем углу (F3 в игре).")
	_slider(v, "brightness", "Яркость", "Знак Нави на тёмном фоне должен быть едва виден. 100 % — как нарисовано.",
		70, 130, 5, roundf(settings.brightness * 100.0), "%d %%", func(x: float) -> void: set_value("brightness", x / 100.0))
	_heading(v, "Эффекты изображения")
	var lv: Array[String] = []
	for l: int in [VfxRules.LEVEL_HIGH, VfxRules.LEVEL_LOW, VfxRules.LEVEL_OFF]:
		lv.append(VfxRules.LEVEL_NAMES[l])
	var lvl_ids := [VfxRules.LEVEL_HIGH, VfxRules.LEVEL_LOW, VfxRules.LEVEL_OFF]
	_choice(v, "particles", "Частицы", "Искры, пыль, листья и воздух локации. Воздух меняется со следующей комнаты.",
		lv, lvl_ids.find(settings.particles), func(i: int) -> void: set_particles(int(lvl_ids[i])))
	_toggle(v, "low_vfx", "Меньше эффектов", "Реже трава, меньше частиц при ударах: для слабых компьютеров.")
	_toggle(v, "post_bloom", "Свечение (bloom)", "Мягкий ореол вокруг огня, глаз и света.")
	_toggle(v, "post_grade", "Цветокоррекция", "Тёплый свет и холодные тени локации. Выкл.: чистые цвета.")
	_toggle(v, "post_vignette", "Виньетка", "Затемнение по краям экрана.")
	_toggle(v, "post_grain", "Зерно плёнки", "Лёгкий шум в тёмных местах.")
	return p[0]

func _effects_tab() -> Control:
	var p := _page("effects")
	var v: VBoxContainer = p[1]
	_heading(v, "Бой")
	_slider(v, "shake_amount", "Сила тряски экрана", "0 % — экран не трясётся совсем.", 0, 100, 10,
		roundf(settings.shake_amount * 100.0), "%d %%", func(x: float) -> void: set_value("shake_amount", x / 100.0))
	var fmin := roundf(GameSettings.flash_min() * 100.0)
	_slider(v, "flash_amount", "Яркость вспышек", "Вспышки ударов, оберега и ранений. Совсем убрать нельзя: вспышка оберега освещает тьму.",
		fmin, 100, 5, roundf(settings.flash_amount * 100.0), "%d %%", func(x: float) -> void: set_value("flash_amount", x / 100.0))
	_slider(v, "hitstop", "Стоп-кадр при ударе", "Короткая заморозка в миг сильного удара и парирования.", 50, 100, 5,
		roundf(settings.hitstop * 100.0), "%d %%", func(x: float) -> void: set_value("hitstop", x / 100.0))
	_toggle(v, "hurt_edge", "Красная кромка при ранении", "Красные края экрана при уроне и пульс при малом здоровье.")
	_toggle(v, "numbers", "Цифры урона", "Числа над врагами. Золотое число крита видно всегда.")
	_heading(v, "Интерфейс")
	var langs: Array[String] = []
	for l: String in Loc.LANGS:
		langs.append(String(Loc.LANG_NAMES.get(l, l)))
	_choice(v, "language", "Язык / Language", "Язык текста игры.", langs, Loc.lang_index(), func(i: int) -> void:
		set_value("language", Loc.LANGS[i])
		_rebuild_all.call_deferred(), [], false)
	_toggle(v, "tutorial", "Подсказки обучения", "Строка урока в первых забегах: какую кнопку нажать.")
	_toggle(v, "prompts", "Подсказки клавиш в мире", "«E — взять», «E — войти» у предметов и дверей. Клавиша берётся из ваших настроек.")
	return p[0]

func _controls_tab() -> Control:
	# Scrolls with the focus: every row and «Сбросить управление» stay reachable
	# at any window size (review P1-10).
	var p := _page("controls")
	var v: VBoxContainer = p[1]
	_heading(v, "Геймпад")
	_slider(v, "deadzone", "Мёртвая зона стика", "Насколько отклонить стик, чтобы герой пошёл. Больше — если персонаж ползёт сам.",
		5, 60, 5, roundf(settings.deadzone * 100.0), "%d %%", func(x: float) -> void: set_value("deadzone", x / 100.0))
	var test := Button.new()
	test.name = "rumble_test"
	test.text = Loc.t("Проверить")
	test.pressed.connect(func() -> void: settings.rumble("test"))
	_describe(test, "Короткая вибрация с выбранной силой.")
	_slider(v, "vibration", "Вибрация", "Отдача геймпада при ранении, ударах и вспышке. 0 % — выкл.", 0, 100, 10,
		roundf(settings.vibration * 100.0), "%d %%", func(x: float) -> void: set_value("vibration", x / 100.0))
	(v.get_child(v.get_child_count() - 1) as HBoxContainer).add_child(test)
	_heading(v, "Кнопки")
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
			_describe(b, "Enter / A — назначить другую клавишу. Занятая клавиша меняется местами.")
			grid.add_child(b)
			_slot_buttons["%s:%s:%d" % [a, spec[0], spec[1]]] = b
	v.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var reset := Button.new()
	reset.name = "reset_controls"
	reset.text = Loc.t("Сбросить кнопки")
	reset.pressed.connect(reset_controls)
	row.add_child(reset)
	status = Label.new()
	UiFont.size_to(status, 24)
	status.add_theme_color_override("font_color", GOLD)
	row.add_child(status)
	v.add_child(row)
	return p[0]

func _access_tab() -> Control:
	var p := _page("access")
	var v: VBoxContainer = p[1]
	_heading(v, "Чтение")
	v.add_child(_text_scale_row())
	_heading(v, "Цвет и контраст")
	var sw := ColorRect.new()
	sw.name = "threat_swatch"
	sw.custom_minimum_size = Vector2(48, 32)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.color = GameSettings.THREATS[settings.threat_col]
	var tnames: Array[String] = []
	tnames.assign(GameSettings.THREAT_NAMES)
	var tb := _choice(v, "threat", "Цвет угрозы (замахи врагов)", "Один цвет для замаха любого врага и опасной зоны босса.",
		tnames, settings.threat_col, func(i: int) -> void: set_threat(i), [sw])
	var profs: Array = GameSettings.access_table().get("profiles", [])
	var names: Array[String] = []
	for pr: Variant in profs:
		names.append(String((pr as Dictionary).get("name", "?")))
	var cb_sw := ColorRect.new()
	cb_sw.name = "cb_swatch"
	cb_sw.custom_minimum_size = Vector2(48, 32)
	cb_sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb_sw.color = GameSettings.threat_of(settings.threat_col, settings.cb_profile, GameSettings.access_table())
	_choice(v, "cb_profile", "Цвет угрозы для дальтоников", "Заменяет цвет угрозы на различимый при выбранном типе зрения.",
		names, settings.cb_profile, func(i: int) -> void:
			set_value("cb_profile", i)
			cb_sw.color = GameSettings.threat_of(settings.threat_col, i, GameSettings.access_table()), [cb_sw])
	tb.item_selected.connect(func(i: int) -> void:
		sw.color = GameSettings.THREATS[i]
		cb_sw.color = GameSettings.threat_of(i, settings.cb_profile, GameSettings.access_table()))
	_toggle(v, "hc_windups", "Контрастные замахи", "Толстый контур угрозы вокруг замахнувшегося врага.")
	var dnames: Array[String] = []
	for r: Dictionary in LightRules.depth_rows(GameSettings.access_table()):
		dnames.append(String(r.get("name", "")))
	_choice(v, "dark_depth", "Глубина тьмы", "Насколько темно вдали от света. Тьма слабеет, но не пропадает.",
		dnames, settings.dark_depth_step, func(i: int) -> void: set_value("dark_depth_step", i))
	_heading(v, "Темп и движение")
	var g: Dictionary = GameSettings.access_table().get("game_speed", {})
	_slider(v, "game_speed", "Скорость игры", "Замедляет весь мир, чтобы успевать реагировать.", float(g.get("min", 60)), float(g.get("max", 100)),
		float(g.get("step", 5)), roundf(settings.game_speed * 100.0), "%d %%", func(x: float) -> void: set_value("game_speed", x / 100.0))
	_toggle(v, "reduce_motion", "Меньше движения", "Слабая тряска, без волны парирования и пульсаций интерфейса.")
	return p[0]

## «Размер текста» (UX-1): a switcher 100 / 115 / 130 / 150 % (←/→ or the
## d-pad on it, a click steps forward) and a live sample at 22·k.
func _text_scale_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var l := Label.new()
	l.text = Loc.t("Размер текста")
	l.custom_minimum_size = Vector2(LABEL_W, 0)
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
	_describe(b, "Размер всех надписей игры. ← → или щелчок.")
	return row

func _difficulty_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "difficulty"
	v.add_theme_constant_override("separation", 20)
	_diff_buttons = {}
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
		_describe(b, "Сложность врагов и лечения. Сюжет и награды не меняются.")
		row.add_child(b)
		_diff_buttons[id] = b
	v.add_child(row)
	_diff_desc = Label.new()
	_diff_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diff_desc.custom_minimum_size = Vector2(1360, 0)
	v.add_child(_diff_desc)
	var note := Label.new()
	note.text = Loc.t("Сменить можно в любой момент. Враги, что уже в комнате, сохраняют своё здоровье. Пепел после победы действует поверх сложности.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(1360, 0)
	UiFont.size_to(note, 22)
	note.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	v.add_child(note)
	return v

func _rebuild_all() -> void:
	var cur := tabs.current_tab
	for i in TABS.size():
		rebuild_tab(i)
	tabs.current_tab = cur
	(find_child("reset_tab", true, false) as Button).text = Loc.t("По умолчанию")

## Window sizes for «Разрешение»: the table's sizes that fit the screen, plus
## the saved one when it is not among them.
func resolutions() -> Array[Vector2i]:
	var scr := Vector2i.ZERO
	if DisplayServer.get_name() != "headless":
		scr = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var out := GameSettings.resolutions_for(GameSettings.access_table(), scr)
	if settings and not out.has(settings.resolution):
		out.append(settings.resolution)
	return out

## Focus the first control of the open tab.
func _focus_tab() -> void:
	if not is_inside_tree() or capture.size() > 0:
		return
	var page := tabs.get_current_tab_control()
	if page == null:
		return
	for n in page.find_children("*", "Control", true, false):
		var c := n as Control
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled):
			c.grab_focus()
			return

# ---------------- actions ----------------

## «‹ 130 % ›» for text scale `k`.
static func text_scale_label(k: float) -> String:
	return "‹ %d %% ›" % roundi(k * 100.0)

## «Оставить? Возврат через 7 с» for `left` seconds. Pure.
static func revert_text(left: float) -> String:
	return Loc.f("Оставить эти настройки экрана? Возврат через %d с", [ceili(maxf(left, 0.0))])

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

## Sets one model field, applies and saves.
func set_value(key: String, val: Variant) -> void:
	if settings:
		settings.set(key, val)
		settings.apply()
		settings.save()
	if key == "vibration":
		settings.rumble("test")

## Window mode or size: applied at once, saved only after «Оставить» (or
## reverted after REVERT_S s, so a mode the monitor cannot show never sticks).
func set_display(key: String, val: Variant) -> void:
	if settings == null:
		return
	if revert_box == null:
		_revert_from = { "window_mode": settings.window_mode, "resolution": settings.resolution }
	settings.set(key, val)
	settings.apply()
	var rb := find_child("resolution", true, false) as OptionButton
	if rb:
		rb.disabled = settings.window_mode != 0
	if settings.window_mode == int(_revert_from.window_mode) and settings.resolution == _revert_from.resolution:
		_close_revert()
		return
	_open_revert()

func _open_revert() -> void:
	revert_left = REVERT_S
	if revert_box:
		return
	var holder := Control.new()
	holder.name = "revert_box"
	holder.size = size
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.size = size
	holder.add_child(dim)
	var box := PanelContainer.new()
	box.position = Vector2(510, 380)
	box.custom_minimum_size = Vector2(900, 280)
	holder.add_child(box)
	var m := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 56)
	box.add_child(m)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 28)
	m.add_child(v)
	_revert_label = Label.new()
	_revert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_revert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_revert_label.text = revert_text(revert_left)
	v.add_child(_revert_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	var keep := Button.new()
	keep.name = "keep"
	keep.text = Loc.t("Оставить")
	keep.custom_minimum_size = Vector2(260, 64)
	keep.pressed.connect(keep_display)
	row.add_child(keep)
	var back := Button.new()
	back.name = "revert"
	back.text = Loc.t("Вернуть")
	back.custom_minimum_size = Vector2(260, 64)
	back.pressed.connect(revert_display)
	row.add_child(back)
	v.add_child(row)
	add_child(holder)
	revert_box = holder
	keep.grab_focus.call_deferred()

## «Оставить»: the new window mode / size is saved.
func keep_display() -> void:
	if settings:
		settings.save()
	_close_revert()
	rebuild_tab(TABS.find("Графика"))

## «Вернуть» or the timer: the previous window mode / size come back.
func revert_display() -> void:
	if settings and not _revert_from.is_empty():
		settings.window_mode = int(_revert_from.window_mode)
		settings.resolution = _revert_from.resolution
		settings.apply()
		settings.save()
	_close_revert()
	rebuild_tab(TABS.find("Графика"))

func _close_revert() -> void:
	if revert_box:
		revert_box.queue_free()
	revert_box = null
	_revert_label = null
	_revert_from = {}

## Resets the tab `i` to its defaults (the «По умолчанию» button).
func reset_tab(i: int) -> void:
	if settings == null:
		return
	match TABS[clampi(i, 0, TABS.size() - 1)]:
		"Звук":
			settings.reset_sound()
		"Графика":
			_revert_from = {}
			settings.reset_graphics()
		"Эффекты":
			settings.reset_effects()
		"Управление":
			settings.reset_controls()
			settings.reset_pad()
		"Доступность":
			settings.reset_access()
		"Сложность":
			return  # the save's level is a choice, not a default
	settings.apply()
	settings.save()
	rebuild_tab(i)
	if status and TABS[i] == "Управление":
		status.text = Loc.t("Управление сброшено")

## Sets the threat colour index, applies and saves.
func set_threat(i: int) -> void:
	if settings:
		settings.threat_col = clampi(i, 0, GameSettings.THREATS.size() - 1)
		settings.apply()
		settings.save()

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

## Sets a bus volume (0..1), applies, saves and plays the channel's sample.
func set_volume(bus: String, v: float) -> void:
	if settings:
		settings.volumes[bus] = clampf(v, 0.0, 1.0)
		settings.apply_audio()
		settings.save()
	var id: StringName = SAMPLES.get(bus, &"")
	var au := get_node_or_null("/root/Audio")
	if id != &"" and _sample_t <= 0.0 and au and au.has_method("play"):
		au.call("play", id)
		_sample_t = SAMPLE_GAP

## Sets a boolean model field, applies and saves (kept for older callers).
func set_toggle(key: String, on: bool) -> void:
	set_value(key, on)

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
			var b := _slot_buttons[key] as Button
			if not is_instance_valid(b):
				continue
			var p := key.split(":")
			b.text = GameSettings.label_of(settings.code_at(p[0], p[1], int(p[2])))
		var un := settings.unbound_actions()
		if status and not un.is_empty() and status.text == "":
			status.text = Loc.t("Без клавиши: " + ", ".join(un.map(func(a: String) -> String: return String(GameSettings.LABELS[a]))))
	var t := Difficulty.table()
	for id: String in _diff_buttons:
		var b := _diff_buttons[id] as Button
		if not is_instance_valid(b):
			continue
		b.set_pressed_no_signal(id == Difficulty.current)
		b.text = ("● " if id == Difficulty.current else "") + Loc.t(Difficulty.name_of(id, t))
	if _diff_desc and is_instance_valid(_diff_desc):
		var lv: Dictionary = (t.get("levels", {}) as Dictionary).get(Difficulty.current, {})
		var stats: PackedStringArray = []
		for sl: String in DifficultyChoiceScreen.stat_lines(Difficulty.current, t):
			stats.append(Loc.t(sl))
		_diff_desc.text = Loc.t("Сейчас: %s.") % Loc.t(Difficulty.name_of(Difficulty.current, t)) + " " + Loc.t(String(lv.get("desc", ""))) + "\n" + " · ".join(stats)

## Switches to tab `i` (clamped).
func show_tab(i: int) -> void:
	tabs.current_tab = clampi(i, 0, TABS.size() - 1)

## Closes the screen (an open revert box puts the old window back first).
func close() -> void:
	if revert_box:
		revert_display()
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
		if revert_box:
			revert_display()
			return
		close()
		return
	var k := ev as InputEventKey
	var jb := ev as InputEventJoypadButton
	var step := 0
	if k and k.pressed and not k.echo:
		step = -1 if k.keycode == KEY_Q else (1 if k.keycode == KEY_R else 0)
	elif jb and jb.pressed:
		step = -1 if jb.button_index == JOY_BUTTON_LEFT_SHOULDER else (1 if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER else 0)
	if step != 0 and revert_box == null:
		show_tab(posmod(tabs.current_tab + step, TABS.size()))
		get_viewport().set_input_as_handled()
