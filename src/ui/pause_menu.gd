## Pause menu (design/ux/settings.md, first functional cut): Продолжить /
## (Карта) / (Сборка, fix-plan P1-11) / Приёмы / Кодекс (UX-6) / Настройки / На заставу. Esc / pad Start opens it (World) and closes it;
## arrows / d-pad / stick move the focus, Enter / pad A press. Pauses the tree.
## «На заставу» asks first (developer decision 2026-11-27), then ends the run
## with outcome "quit" (economy-and-meta §5.1, same as a death: the bank gets
## the death_keep share of the run's embers, fix-plan P1-6); disabled outside a run.
## Placeholder look until the UI art pass. 1920x1080 layout (ADR-0004).
class_name PauseMenu
extends Control

## Emitted when the player leaves the run for the base.
signal quit_to_base
## Emitted when the menu closes (any way).
signal closed

## False in the base and in the legacy checks: the quit button is disabled.
var can_quit: bool = true
## The open settings screen (null when the buttons show).
var settings_screen: SettingsScreen
var _box: VBoxContainer
var _buttons: Array[Button] = []
## Opens the full level map (graph-mode levels, level-structure §3.6); invalid = no «Карта».
var on_map: Callable
## Builds the «Сборка» page of the run (invalid = no «Сборка» button).
var make_build_page: Callable
## The open «Сборка» page (null when the buttons show).
var build_page: BuildPage
var _settings_btn: Button
## The save: «Приёмы» read its mastered_<lesson> flags, «Кодекс» its story.
var meta: MetaState
## The open «Приёмы» page and «Кодекс» (null when the buttons show).
var moves_page: MovesPage
var codex_screen: CodexScreen
var _moves_btn: Button
var _codex_btn: Button
var _build_btn: Button
var _quit_btn: Button
## The «are you sure» panel of «На заставу» (null until asked).
var confirm_box: VBoxContainer

## Text of the quit confirmation.
const CONFIRM_TEXT: String = "Забег будет потерян. Часть углей сгорит, как при гибели."

## True for the event that opens or closes the menu (Esc, pad Start).
static func is_open_event(ev: InputEvent) -> bool:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE)
	if ev is InputEventJoypadButton:
		var b := ev as InputEventJoypadButton
		return b.pressed and b.button_index == JOY_BUTTON_START
	return false

## Shared look of the functional menus: bigger default font, readable buttons.
static func make_theme() -> Theme:
	var th := Theme.new()
	UiFont.theme_size(th, 30)
	th.default_font = UiFont.get_font()
	UiArt.skin(th)
	return th

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	theme = make_theme()
	get_tree().paused = true
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.04, 0.82)
	bg.size = size
	add_child(bg)
	var title := Label.new()
	title.text = Loc.t("Пауза")
	UiFont.size_to(title, 64)
	UiFont.title_to(title)
	title.add_theme_color_override("font_color", Color("#f0e2c0"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 220)
	title.size = Vector2(1920, 90)
	add_child(title)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 18)
	_box.position = Vector2(760, 370)
	_box.custom_minimum_size = Vector2(400, 0)
	add_child(_box)
	_add("Продолжить", close)
	if on_map.is_valid():
		_add("Карта", func() -> void:
			close()
			on_map.call())
	if make_build_page.is_valid():
		_build_btn = _add("Сборка", open_build)
	_moves_btn = _add("Приёмы", open_moves)
	_codex_btn = _add("Кодекс", open_codex)
	_codex_btn.disabled = meta == null
	_settings_btn = _add("Настройки", open_settings)
	var q := _add("На заставу", ask_quit)
	_quit_btn = q
	q.disabled = not can_quit
	if not can_quit:
		q.tooltip_text = Loc.t("Вы уже в заставе")
	var hint := Label.new()
	hint.text = Loc.t("Esc / Start: вернуться в игру")
	UiFont.size_to(hint, 22)
	hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Review r2 D27: the hint sits under the last button (in the column, after
	# a gap), not at a fixed y that a 4th or 5th button runs into.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	_box.add_child(gap)
	_box.add_child(hint)
	BuildInfo.add_label(self)  # DO-02: the build stamp, bottom-right
	_buttons[0].grab_focus.call_deferred()

func _add(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = Loc.t(text)
	b.custom_minimum_size = Vector2(400, 64)
	b.pressed.connect(cb)
	_box.add_child(b)
	_buttons.append(b)
	return b

func _unhandled_input(ev: InputEvent) -> void:
	if settings_screen == null and build_page == null and moves_page == null and codex_screen == null and is_open_event(ev):
		get_viewport().set_input_as_handled()
		if confirm_box:
			cancel_quit()
		else:
			close()

## Shows the confirmation of «На заставу» (focus on «Остаться»).
func ask_quit() -> void:
	if not can_quit:
		return
	_box.visible = false
	confirm_box = VBoxContainer.new()
	confirm_box.add_theme_constant_override("separation", 18)
	confirm_box.position = Vector2(660, 420)
	confirm_box.custom_minimum_size = Vector2(600, 0)
	var l := Label.new()
	l.text = Loc.t(CONFIRM_TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # UX-18: long translations wrap
	l.custom_minimum_size = Vector2(600, 0)
	l.add_theme_color_override("font_color", Color("#e0c27a"))
	confirm_box.add_child(l)
	var yes := Button.new()
	yes.text = Loc.t("Да, на заставу")
	yes.custom_minimum_size = Vector2(600, 72)
	yes.pressed.connect(_quit)
	confirm_box.add_child(yes)
	var no := Button.new()
	no.text = Loc.t("Остаться")
	no.custom_minimum_size = Vector2(600, 72)
	no.pressed.connect(cancel_quit)
	confirm_box.add_child(no)
	add_child(confirm_box)
	no.grab_focus.call_deferred()

## Closes the confirmation, back to the buttons.
func cancel_quit() -> void:
	if confirm_box:
		confirm_box.queue_free()
		confirm_box = null
	_box.visible = true
	_quit_btn.grab_focus()

## Closes the menu and unpauses.
func close() -> void:
	get_tree().paused = false
	closed.emit()
	queue_free()

## Shows the settings screen over the buttons; closing it returns here.
func open_settings() -> SettingsScreen:
	settings_screen = SettingsScreen.new()
	_box.visible = false
	settings_screen.closed.connect(func() -> void:
		settings_screen = null
		_box.visible = true
		_settings_btn.grab_focus())
	add_child(settings_screen)
	return settings_screen

## Shows the «Сборка» page over the buttons; closing it returns here.
func open_build() -> BuildPage:
	if not make_build_page.is_valid():
		return null
	build_page = make_build_page.call()
	_box.visible = false
	build_page.closed.connect(func() -> void:
		build_page = null
		_box.visible = true
		_build_btn.grab_focus())
	add_child(build_page)
	return build_page

## Shows «Приёмы» (UX-6): every lesson with its key; Esc / B / Enter return here.
func open_moves() -> MovesPage:
	moves_page = MovesPage.new()
	moves_page.done_ids = mastered_ids(meta.story.flags if meta else {})
	_box.visible = false
	moves_page.closed.connect(func() -> void:
		moves_page = null
		_box.visible = true
		_moves_btn.grab_focus())
	add_child(moves_page)
	return moves_page

## Opens the same «Летопись Нави» as the base (CodexScreen); Esc / B return
## here, the game stays paused.
func open_codex() -> CodexScreen:
	if meta == null:
		return null
	codex_screen = CodexScreen.new()
	codex_screen.meta = meta
	_box.visible = false
	codex_screen.closed.connect(func() -> void:
		get_tree().paused = true  # CodexScreen unpauses on close; the pause holds
		codex_screen = null
		_box.visible = true
		_codex_btn.grab_focus())
	add_child(codex_screen)
	return codex_screen

## Lesson ids the save counts as mastered: "mastered_<id>" flags (UX-6). A save
## from before them (no mastered_ flag at all) counts every taught
## "lesson_<id>" as mastered. Pure.
static func mastered_ids(flags: Dictionary) -> Array:
	var out: Array = []
	var legacy := true
	for k: String in flags:
		if k.begins_with("mastered_"):
			legacy = false
			out.append(k.trim_prefix("mastered_"))
	if legacy:
		for k: String in flags:
			if k.begins_with("lesson_"):
				out.append(k.trim_prefix("lesson_"))
	return out

func _quit() -> void:
	if not can_quit:
		return
	get_tree().paused = false
	quit_to_base.emit()
	closed.emit()
	queue_free()


## «Приёмы» (UX-6): the 7 lessons of tutorial.json with the key bound now
## (InputGlyph); not mastered first with «ещё не получилось», mastered with ✓.
## Esc / Enter / pad B / A close it. Display only.
class MovesPage extends Control:
	signal closed
	## Mastered lesson ids.
	var done_ids: Array = []
	var rows: Array = []

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		size = Vector2(1920, 1080)
		rows = TutorialRules.moves(Tune.table("tutorial").get("steps", []), done_ids)

	func _unhandled_input(ev: InputEvent) -> void:
		var k := ev as InputEventKey
		var b := ev as InputEventJoypadButton
		var shut := (k and k.pressed and not k.echo and k.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_E]) \
			or (b and b.pressed and b.button_index in [JOY_BUTTON_B, JOY_BUTTON_A, JOY_BUTTON_START])
		if shut:
			get_viewport().set_input_as_handled()
			closed.emit()
			queue_free()

	## Label of the first binding of `action` on the device used last.
	static func key_of(action: String) -> String:
		var dev := "pad" if InputGlyph.pad_first() else "kbm"
		var st := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
		var code := String(st.call("code_at", action, dev, 0)) if st else ""
		if code == "" and st:
			code = String(st.call("code_at", action, "kbm", 0))
		return GameSettings.label_of(code)

	func _draw() -> void:
		var font := UiFont.get_font()
		var pr := Rect2(360, 150, 1200, 780)
		if not UiArt.draw_panel(self, pr, "panel_card"):
			draw_rect(pr, Color(0.07, 0.09, 0.1, 0.96))
		draw_string(UiFont.title(), Vector2(pr.position.x, pr.position.y + 80), Loc.t("Приёмы"), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, UiFont.px(48), Color("#f0e2c0"))
		var y := pr.position.y + 150.0
		var pad := InputGlyph.pad_first()
		for r: Dictionary in rows:
			var key := key_of(String(r.action))
			var x := pr.position.x + 70.0
			x += InputGlyph.draw_glyph(self, Vector2(x, y), key, 26, pad) + 20.0
			var txt := Loc.t(String(r.text)).replace("\n", " — ").replace("{key}", key)
			var done := bool(r.done)
			draw_string(font, Vector2(x, y + 9), txt, HORIZONTAL_ALIGNMENT_LEFT, pr.end.x - 250.0 - x, UiFont.px(24), Color("#f4ecd8") if not done else Color(0.75, 0.8, 0.72))
			if done:
				draw_string(font, Vector2(pr.end.x - 220, y + 10), "✓", HORIZONTAL_ALIGNMENT_RIGHT, 150, UiFont.px(34), Color("#9dd67a"))
			else:
				draw_string(font, Vector2(pr.end.x - 300, y + 8), Loc.t("ещё не получилось"), HORIZONTAL_ALIGNMENT_RIGHT, 230, UiFont.px(20), Color("#FFC94A"))
			y += 74.0
		draw_string(font, Vector2(pr.position.x, pr.end.y - 40), Loc.t("Esc / B: назад"), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, UiFont.px(22), Color(0.7, 0.7, 0.65))
