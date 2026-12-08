## Main menu (design/ux/main-menu.md): the first screen of a normal launch.
## «Продолжить» (when a slot has a save; focused by default, loads the last
## slot), «Нить дня» (ТЗ GD-09: the day's shared-seed run on that slot, once
## it has 3 finished runs and no run waiting; DailyRules.offered), «Новая
## игра» (pick one of 5 slots, overwriting asks first),
## «Настройки», «Выйти». The slot list shows runs, embers and difficulty, and
## Delete / pad Y on a slot erases it after a confirmation. Emits `start` with
## the slot and whether it is a new game; World then runs the usual flow
## (difficulty choice and prologue on a new save, then the base «Застава»).
## Placeholder look until the art pass. 1920x1080 layout (ADR-0004).
class_name MainMenu
extends Control

## The player picked slot `slot` (1..Game.SLOTS); `new_game` wipes it first.
signal start(slot: int, new_game: bool)
## «Нить дня» (ТЗ GD-09) on slot `slot`: the day's shared-seed run.
signal daily(slot: int)

## Slot facts, injectable for tests: Callable(i) -> Dictionary ({} = empty).
var summary_of: Callable = SaveSlots.slot_summary
## The game's name as the logo shows it: project.godot's application/config/name
## (also the window title and the export's product name), never translated.
const TITLE_FALLBACK: String = "Chur: Last Light of Nav"
## The painted logo and menu key art (tools/asset-pipeline/navart/menu_art.py);
## without them the menu shows the title text and the village.
const LOGO: String = "res://assets/art/ui/logo_chur.webp"
const KEYART: String = "res://assets/art/ui/keyart_menu.webp"
## Logo box on the 1920x1080 menu (the art is 1321x486, kept in aspect).
const LOGO_POS: Vector2 = Vector2(130, 92)
const LOGO_SIZE: Vector2 = Vector2(742, 273)
## The button list's usual top, the highest it may move to when the page has no
## title (under the subtitle) and with a title (under the title), px.
const BOX_TOP: float = 500.0
const BOX_TOP_MIN: float = 420.0
const BOX_TOP_TITLED: float = 500.0
## The control hint stays under the buttons by HINT_GAP and above HINT_BOTTOM
## (build check 2026-12-02: with «Продолжить», «Нить дня» and «Загрузить» the
## list ran past y 1000 and the hint lay over «Выйти»), px.
const HINT_GAP: float = 16.0
const HINT_BOTTOM: float = 1056.0

## Last used slot (0 = none), injectable for tests.
var last: int = -1
var _box: VBoxContainer
var _title: Label
var _hint: Label
var _page: String = "main"
var _mode: String = ""
var _confirm_slot: int = 0
var settings_screen: SettingsScreen

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	theme = PauseMenu.make_theme()
	if last < 0:
		last = SaveSlots.last_slot()
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.04, 1.0)
	bg.size = size
	add_child(bg)
	# the menu key art (cloud order У1: the bridge, Ждан, the Змей; its left 60 % is
	# painted dark for the menu), else the painted village dimmed for the text
	var bg_paths: Array[String] = [KEYART]
	if not ResourceLoader.exists(KEYART):
		bg_paths = ["res://assets/art/backgrounds/hub/far_1.webp", "res://assets/art/backgrounds/hub/mid_1.webp"]
	for path: String in bg_paths:
		if ResourceLoader.exists(path):
			var pic := TextureRect.new()
			pic.texture = load(path) as Texture2D
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			pic.size = size
			pic.modulate = Color.WHITE if path == KEYART else Color(0.5, 0.5, 0.55)
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(pic)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.03, 0.04, 0.85))
	grad.set_color(1, Color(0.02, 0.03, 0.04, 0.1))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 64
	gt.height = 8
	var left := TextureRect.new()
	left.texture = gt
	left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left.size = Vector2(size.x * 0.6, size.y)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	var painted := ResourceLoader.exists(LOGO)
	if painted:
		# the painted logo (У1): «CHUR: Last Light of Nav», carved old gold
		var art := TextureRect.new()
		art.name = "Logo"
		art.texture = load(LOGO) as Texture2D
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		art.size = LOGO_SIZE
		art.position = LOGO_POS
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
	else:
		var logo := Label.new()
		logo.name = "Logo"
		logo.text = game_title()
		UiFont.size_to(logo, 88)
		UiFont.title_to(logo)
		logo.add_theme_color_override("font_color", Color("#e0c27a"))
		logo.position = Vector2(160, 200)
		add_child(logo)
	var sub := Label.new()
	sub.text = Loc.t("сказ о павшем богатыре")
	UiFont.size_to(sub, 30)
	sub.add_theme_color_override("font_color", Color(0.7, 0.68, 0.6))
	sub.position = Vector2(170, 372 if painted else 330)
	add_child(sub)
	_title = Label.new()
	UiFont.size_to(_title, 40)
	UiFont.title_to(_title)
	_title.add_theme_color_override("font_color", Color("#f0e2c0"))
	_title.position = Vector2(160, 430)
	add_child(_title)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	_box.position = Vector2(160, BOX_TOP)
	_box.custom_minimum_size = Vector2(760, 0)
	add_child(_box)
	_hint = Label.new()
	UiFont.size_to(_hint, 22)
	_hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.55))
	_hint.position = Vector2(160, 1000)
	add_child(_hint)
	_box.minimum_size_changed.connect(_relayout)
	_hint.minimum_size_changed.connect(_relayout)
	BuildInfo.add_label(self)  # DO-02: the build stamp, bottom-right
	show_main()

## True when any slot holds a save.
func any_save() -> bool:
	for i in range(1, SaveSlots.SLOTS + 1):
		if not (summary_of.call(i) as Dictionary).is_empty():
			return true
	return false

## Slot to continue: the last used one if it has a save, else the first with one (0 = none).
func continue_slot() -> int:
	if last >= 1 and playable(summary_of.call(last)):
		return last
	for i in range(1, SaveSlots.SLOTS + 1):
		if playable(summary_of.call(i)):
			return i
	return 0

## A slot summary that «Продолжить» may load (not empty, newer or broken).
static func playable(s: Dictionary) -> bool:
	return not s.is_empty() and not s.has("foreign") and not s.has("broken")

## One line about a slot: «Слот 2 · 12 забегов · угли 340 · Былина» or «Слот 2 · Пусто».
static func slot_line(i: int, s: Dictionary) -> String:
	if s.is_empty():
		return "Слот %d · Пусто" % i
	if bool(s.get("foreign", false)):
		return "Слот %d · из новой версии игры (не трогаем)" % i
	if bool(s.get("broken", false)):
		return "Слот %d · повреждён" % i
	if bool(s.get("restored", false)):  # QA-08: the file was broken, its backup is read
		return "Слот %d · восстановлен из резервной копии" % i
	var diff := String(s.get("difficulty", ""))
	var levels: Dictionary = Difficulty.table().get("levels", {})
	var dname := String((levels.get(diff, {}) as Dictionary).get("name", "")) if diff != "" else ""
	# QA-05: each part is translated before the glue (Loc.t of the whole line misses)
	var parts := PackedStringArray([Loc.f("Слот %d", [i]), Loc.f("забегов %d", [int(s.get("runs", 0))]), Loc.f("угли %d", [int(s.get("embers", 0))])])
	if dname != "":
		parts.append(Loc.t(dname))
	return " · ".join(parts)

## Tops of the button list and of the hint for a list `box_h` px and a hint
## `hint_h` px tall: the hint always sits HINT_GAP under the last button; a
## list too long for the screen moves up, no higher than `top_min`. Returns
## Vector2(box_y, hint_y). Pure (tests/unit/ui/main_menu_layout_test.gd).
static func layout_y(box_h: float, hint_h: float, top_min: float = BOX_TOP_MIN) -> Vector2:
	var box_y := clampf(HINT_BOTTOM - hint_h - HINT_GAP - box_h, top_min, BOX_TOP)
	return Vector2(box_y, box_y + box_h + HINT_GAP)

## Places the list and the hint for the current page (layout_y).
func _relayout() -> void:
	if _box == null or _hint == null:
		return
	var bh := _box.get_combined_minimum_size().y
	_box.size.y = bh  # a page with fewer rows shrinks the box back
	var top_min := BOX_TOP_MIN if _title == null or _title.text == "" else BOX_TOP_TITLED
	var ys := layout_y(bh, _hint.get_combined_minimum_size().y, top_min)
	_box.position.y = ys.x
	_hint.position.y = ys.y

func _clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()

func _add(text: String, cb: Callable, small: bool = false) -> Button:
	var b := Button.new()
	b.text = Loc.t(text)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(760 if small else 480, 64)
	# the press (ui_confirm_gold) and the focus move (ui_move) sound through
	# Audio's hooks on every button / focus change; playing them here doubled them
	b.pressed.connect(func() -> void: cb.call())
	_box.add_child(b)
	return b

func _sound(id: StringName) -> void:
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play"):
		au.call("play", id)

## The first page: Продолжить / Новая игра / Настройки / Выйти.
func show_main() -> void:
	_page = "main"
	_clear()
	_title.text = ""
	var cs := continue_slot()
	var first: Button = null
	if cs > 0:
		first = _add("Продолжить", func() -> void: _go(cs, false))
		first.tooltip_text = Loc.t(slot_line(cs, summary_of.call(cs)))
		var info := Label.new()
		info.text = "   " + Loc.t(slot_line(cs, summary_of.call(cs)))
		UiFont.size_to(info, 20)
		info.add_theme_color_override("font_color", Color(0.65, 0.63, 0.56))
		_box.add_child(info)
	if cs > 0 and DailyRules.offered(summary_of.call(cs), UnlockFlow.table()):
		var db := _add("Нить дня", func() -> void:
			daily.emit(cs)
			queue_free())
		db.tooltip_text = Loc.t("Общий сид дня %s: те же Доли, развилки и руны у всех") % DailyRules.date_text(DailyRules.today())
	var ng := _add("Новая игра", func() -> void: show_slots("new"))
	if any_save():
		_add("Загрузить", func() -> void: show_slots("load"))
	_add("Настройки", open_settings)
	_add("Выйти", func() -> void: get_tree().quit())
	_hint.text = Loc.t("↑ ↓ / мышь / крестовина · Enter / A — выбрать")
	_relayout.call_deferred()
	_focus.call_deferred(first if first else ng)

## The slot list: `mode` "new" (any slot; a full one asks to overwrite) or "load" (full slots).
func show_slots(mode: String) -> void:
	_page = "slots"
	_mode = mode
	_clear()
	_title.text = Loc.t("Новая игра: выбери слот" if mode == "new" else "Загрузить: выбери слот")
	var first: Button = null
	for i in range(1, SaveSlots.SLOTS + 1):
		var s: Dictionary = summary_of.call(i)
		var b := _add(slot_line(i, s), _pick.bind(i), true)
		b.set_meta("slot", i)
		if mode == "load" and s.is_empty():
			b.disabled = true
		elif first == null:
			first = b
	_hint.text = Loc.t("Enter / A — выбрать · Delete / Y — удалить слот · Esc / B — назад")
	_relayout.call_deferred()
	if first:
		_focus.call_deferred(first)

func _pick(i: int) -> void:
	var full := not (summary_of.call(i) as Dictionary).is_empty()
	if _mode == "new" and full:
		_ask("Перезаписать слот %d? Прогресс в нём пропадёт." % i, "Перезаписать", func() -> void: _go(i, true))
	else:
		_go(i, _mode == "new")

## A yes / no question on the page.
func _ask(question: String, yes: String, cb: Callable) -> void:
	_page = "confirm"
	_clear()
	_title.text = Loc.t(question)
	_add(yes, cb)
	var no := _add("Отмена", func() -> void: show_slots(_mode))
	_focus.call_deferred(no)
	_hint.text = Loc.t("Esc / B — отмена")
	_relayout.call_deferred()

func _focus(b: Button) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()

func _go(slot: int, new_game: bool) -> void:
	start.emit(slot, new_game)
	queue_free()

## Settings over the menu; closing returns here.
func open_settings() -> SettingsScreen:
	settings_screen = SettingsScreen.new()
	_box.visible = false
	settings_screen.closed.connect(func() -> void:
		settings_screen = null
		_box.visible = true
		show_main())
	add_child(settings_screen)
	return settings_screen

func _unhandled_input(ev: InputEvent) -> void:
	if settings_screen != null:
		return
	var back := (ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_ESCAPE) \
		or (ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B)
	var del := (ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_DELETE) \
		or (ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_Y)
	if back and _page != "main":
		get_viewport().set_input_as_handled()
		_sound(&"ui_close")
		if _page == "confirm":
			show_slots(_mode)
		else:
			show_main()
	elif del and _page == "slots":
		var f := get_viewport().gui_get_focus_owner()
		if f and f.has_meta("slot") and not (summary_of.call(int(f.get_meta("slot"))) as Dictionary).is_empty():
			get_viewport().set_input_as_handled()
			var i := int(f.get_meta("slot"))
			_ask("Удалить слот %d навсегда?" % i, "Удалить", func() -> void:
				SaveSlots.delete_slot(i)
				show_slots(_mode))

## The game's name for the logo: application/config/name, TITLE_FALLBACK when unset.
static func game_title() -> String:
	var n := String(ProjectSettings.get_setting("application/config/name", ""))
	return n if n != "" else TITLE_FALLBACK
