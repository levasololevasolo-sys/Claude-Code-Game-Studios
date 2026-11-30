## Player settings (GDD difficulty §3.6, design/ux/settings.md): key bindings,
## bus volumes and the screen-shake / flash toggles, kept in user://settings.cfg
## (ConfigFile), not in the save. Autoload name: Settings (after Audio, whose
## buses it sets). The model is plain data so tests drive it without a tree:
##   bindings: action -> { "kbm": [code, code], "pad": [code] }
##   code: "key:<physical keycode>", "mouse:<button>", "pad:<button>",
##   "padaxis:<trigger axis>" (LT / RT pressed past half), "" = empty.
## Left-stick motions are not rebindable and always stay in the InputMap.
## Difficulty is NOT here: it belongs to the save (MetaState.difficulty).
## `--settings=<path>` points the file elsewhere (checks never touch the player's).
class_name GameSettings
extends Node

## Emitted after any change was applied (UI refresh).
signal changed

const DEFAULT_PATH: String = "user://settings.cfg"
## Format of settings.cfg; a newer file is ignored (defaults), an older one migrates.
const FORMAT: int = 1
## Rebindable actions in menu order with their labels.
const ACTIONS: Array[String] = ["move_left", "move_right", "move_up", "move_down", "jump", "strike", "dash", "flare", "sub", "swap", "parry", "aim", "interact", "map"]
const LABELS: Dictionary = { "move_left": "Влево", "move_right": "Вправо", "move_up": "Вверх / удар вверх",
	"move_down": "Вниз / удар вниз", "jump": "Прыжок", "strike": "Удар", "dash": "Рывок / перекат",
	"flare": "Вспышка", "sub": "Доп. оружие", "swap": "Смена руки", "parry": "Парирование", "aim": "Прицел", "interact": "Взять / говорить", "map": "Карта" }
## Slots per device kind.
const SLOTS: Dictionary = { "kbm": 2, "pad": 1 }
## Keys and buttons owned by the menus (pause, debug); binding them is refused.
const RESERVED: Array[String] = ["key:%d" % KEY_ESCAPE, "key:%d" % KEY_F3, "pad:%d" % JOY_BUTTON_START]
const BUSES: Array[String] = ["Master", "SFX", "Music", "UI"]
const BUS_LABELS: Dictionary = { "Master": "Общая громкость", "SFX": "Звуки", "Music": "Музыка", "UI": "Интерфейс" }

## Screen shake on (World.add_shake reads it); off = no shake at all.
static var shake_on: bool = true
## Full screen flashes on (World.add_flash reads it); off = flash × flash_off_mult.
static var flash_on: bool = true
## «Звук тьмы» (З-6, was «Фильтр тьмы»): low charge muffles music and ambience (DarkAudio reads it).
static var dark_filter_on: bool = true
## «Глубина тьмы» (CD-7): 0 Сумрак, 1 Обычная, 2 Кромешная (LightRules.depth; Darkness reads it).
static var dark_depth: int = 1
## «Частицы» level: 2 много, 1 мало, 0 выкл (VfxRules; Vfx and Atmosphere read it).
static var particles_level: int = 2
## «Цвет телеграфов» (fix-plan P1-2): one threat colour for every enemy wind-up
## and boss danger zone, never a biome colour. Index into THREATS.
static var threat_index: int = 0
const THREATS: Array[Color] = [Color("#ff3a2a"), Color("#ff2bd6"), Color("#22d8ff"), Color("#ffe14a")]
const THREAT_NAMES: Array[String] = ["Красный", "Пурпурный", "Голубой", "Жёлтый"]

## Floating damage numbers on (И-14: off by default; a crit's gold number
## always shows, the hit itself reads through the flash and the enemy's flinch).
static var numbers_on: bool = false
## Colourblind threat profile (И-10, accessibility.json "profiles"); 0 = off.
static var cb_index: int = 0
## Game speed, 0.6..1.0 (И-10; Engine.time_scale).
static var speed: float = 1.0
## «Меньше движения» (И-10): weaker shake, no parry screen wave, no HUD pulses.
static var reduce_motion_on: bool = false
## «Контрастные замахи» (И-10): thick wind-up outlines and rims.
static var hc_windups_on: bool = false
## «Меньше эффектов» preset (И-10): fewer grass tufts, particles capped.
static var low_vfx_on: bool = false
## «Размер текста» (UX-1): multiplier every UI font size goes through
## (UiFont.px). Applied copy of `text_scale`.
static var text_mult: float = 1.0
## The allowed text sizes, 100 / 115 / 130 / 150 % (docs/ui-style-guide.md §5).
const TEXT_SCALES: Array[float] = [1.0, 1.15, 1.3, 1.5]

## Nearest allowed text scale to `v` (a broken or hand-edited value snaps). Pure.
static func clamp_text_scale(v: float) -> float:
	var best := TEXT_SCALES[0]
	for t in TEXT_SCALES:
		if absf(t - v) < absf(best - v):
			best = t
	return best

## The current threat colour: a colourblind profile's when one is on, else the
## player's pick (THREATS[threat_index]).
static func threat() -> Color:
	return threat_of(threat_index, cb_index, access_table())

## Threat colour for pick `idx` under profile `cb` of table `t`. Pure.
static func threat_of(idx: int, cb: int, t: Dictionary) -> Color:
	var profs: Array = t.get("profiles", [])
	if cb > 0 and cb < profs.size() and (profs[cb] as Dictionary).has("threat"):
		return Color(String(profs[cb].threat))
	return THREATS[clampi(idx, 0, THREATS.size() - 1)]

## assets/data/accessibility.json (via Tune when it is up, else read directly).
static func access_table() -> Dictionary:
	var tl := Engine.get_main_loop() as SceneTree
	var tune := tl.root.get_node_or_null("Tune") if tl else null
	if tune:
		return tune.call("table", "accessibility")
	if _access.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/accessibility.json"))
		_access = v if v is Dictionary else {}
	return _access
static var _access: Dictionary = {}

## Screen-shake multiplier: 1, or accessibility.json "reduce_motion_shake"
## under «Меньше движения». Pure on the flag and table.
static func shake_mult(reduce: bool, t: Dictionary) -> float:
	return float(t.get("reduce_motion_shake", 0.3)) if reduce else 1.0

## Particle level actually used: the «Частицы» pick, capped by the low-VFX
## preset (accessibility.json low_vfx.particles_cap). Pure.
static func particles_of(level: int, low: bool, t: Dictionary) -> int:
	if not low:
		return level
	return mini(level, int((t.get("low_vfx", {}) as Dictionary).get("particles_cap", 1)))

## Game speed clamped to the json range and step (percent -> 0.6..1.0). Pure.
static func clamp_speed(v: float, t: Dictionary) -> float:
	var g: Dictionary = t.get("game_speed", {})
	var lo := float(g.get("min", 60)) / 100.0
	var hi := float(g.get("max", 100)) / 100.0
	var st := maxf(float(g.get("step", 5)) / 100.0, 0.01)
	return clampf(snappedf(v, st), lo, hi)

var path: String = DEFAULT_PATH
var bindings: Dictionary = {}
## Bus -> volume 0..1 over the audio.json level (1 = as configured, 0 = muted).
var volumes: Dictionary = {}
var shake: bool = true
var flash: bool = true
var dark_filter: bool = true
## «Глубина тьмы» step (CD-7), see LightRules.DEPTH_DEFAULTS.
var dark_depth_step: int = 1
var particles: int = 2
var threat_col: int = 0
## Instance values of the static flags above (saved; apply() copies them).
var numbers: bool = false
var cb_profile: int = 0
var game_speed: float = 1.0
var reduce_motion: bool = false
var hc_windups: bool = false
var low_vfx: bool = false
## Text size multiplier, one of TEXT_SCALES (saved as access/text_scale).
var text_scale: float = 1.0
## Display: 0 windowed, 1 fullscreen; VSync; FPS cap (0 = none).
var fullscreen: bool = false
var vsync: bool = true
var fps_cap: int = 0
## Language of the text (Т-12): "ru" source, "en" from assets/l10n/strings.csv.
## `--lang=<code>` on the command line overrides it for one run (checks).
var language: String = "ru"
var _lang_override: String = ""
## `--text-scale=<k>` overrides the saved text size for one run (UX-1 checks); 0 = none.
var _text_override: float = 0.0

func _init() -> void:
	reset_all()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--settings="):
			path = a.trim_prefix("--settings=")
		elif a.begins_with("--lang="):
			_lang_override = a.trim_prefix("--lang=")
		elif a.begins_with("--text-scale="):
			_text_override = clamp_text_scale(float(a.trim_prefix("--text-scale=")))
	InputSetup.register()
	load_file(path)
	apply()

# ---------------- model ----------------

## Default bindings from InputSetup (keys, then mouse; one pad button).
static func default_bindings() -> Dictionary:
	var out := {}
	for action: String in ACTIONS:
		var kbm: Array = []
		for code: int in InputSetup.KEYS.get(action, []):
			kbm.append("key:%d" % code)
		if InputSetup.MOUSE.has(action):
			kbm.append("mouse:%d" % int(InputSetup.MOUSE[action]))
		kbm.resize(SLOTS.kbm)
		for i in kbm.size():
			if kbm[i] == null:
				kbm[i] = ""
		var pad: Array = ["pad:%d" % int(InputSetup.PADS[action])] if InputSetup.PADS.has(action) else [""]
		if InputSetup.PAD_AXES.has(action):
			pad = ["padaxis:%d" % int(InputSetup.PAD_AXES[action])]
		out[action] = { "kbm": kbm, "pad": pad }
	return out

## Every setting back to its default.
func reset_all() -> void:
	reset_controls()
	volumes = {}
	for b in BUSES:
		volumes[b] = 1.0
	shake = true
	dark_filter = true
	dark_depth_step = 1
	flash = true
	particles = 2
	numbers = false
	cb_profile = 0
	game_speed = 1.0
	reduce_motion = false
	hc_windups = false
	low_vfx = false
	text_scale = 1.0
	fullscreen = false
	vsync = true
	language = "ru"
	fps_cap = 0

## Key bindings back to the defaults (the «Сбросить» button).
func reset_controls() -> void:
	bindings = default_bindings()

## "kbm" for keyboard and mouse codes, "pad" for gamepad codes, "" if unknown.
static func device_of(code: String) -> String:
	if code.begins_with("key:") or code.begins_with("mouse:"):
		return "kbm"
	if code.begins_with("pad:") or code.begins_with("padaxis:"):
		return "pad"
	return ""

## Code of a pressed key / mouse button / pad button event, "" for anything else.
static func code_of(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var pk := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return "key:%d" % pk if pk != KEY_NONE else ""
	if ev is InputEventMouseButton:
		return "mouse:%d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventJoypadButton:
		return "pad:%d" % (ev as InputEventJoypadButton).button_index
	if is_trigger_press(ev):
		return "padaxis:%d" % (ev as InputEventJoypadMotion).axis
	return ""

## True for an LT / RT motion pressed past half (sticks are never bound here).
static func is_trigger_press(ev: InputEvent) -> bool:
	var m := ev as InputEventJoypadMotion
	return m != null and (m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT) and m.axis_value >= 0.5

## InputEvent of a code (null for "" or an unknown kind).
static func event_of(code: String) -> InputEvent:
	var n := int(code.get_slice(":", 1))
	if code.begins_with("key:"):
		var k := InputEventKey.new()
		k.physical_keycode = n as Key
		return k
	if code.begins_with("mouse:"):
		var m := InputEventMouseButton.new()
		m.button_index = n as MouseButton
		return m
	if code.begins_with("pad:"):
		var j := InputEventJoypadButton.new()
		j.button_index = n as JoyButton
		return j
	if code.begins_with("padaxis:"):
		var t := InputEventJoypadMotion.new()
		t.axis = n as JoyAxis
		t.axis_value = 1.0
		return t
	return null

## Player-facing name of a code («K», «Пробел», «ЛКМ», «A»); «—» when empty.
static func label_of(code: String) -> String:
	if code == "":
		return "—"
	var n := int(code.get_slice(":", 1))
	if code.begins_with("mouse:"):
		return { MOUSE_BUTTON_LEFT: "ЛКМ", MOUSE_BUTTON_RIGHT: "ПКМ", MOUSE_BUTTON_MIDDLE: "СКМ",
			MOUSE_BUTTON_XBUTTON1: "Мышь 4", MOUSE_BUTTON_XBUTTON2: "Мышь 5" }.get(n, "Мышь %d" % n)
	if code.begins_with("padaxis:"):
		return { JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT" }.get(n, "Ось %d" % n)
	if code.begins_with("pad:"):
		return { JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
			JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_BACK: "Back",
			JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_DPAD_UP: "Крест ↑",
			JOY_BUTTON_DPAD_DOWN: "Крест ↓", JOY_BUTTON_DPAD_LEFT: "Крест ←", JOY_BUTTON_DPAD_RIGHT: "Крест →" }.get(n, "Кнопка %d" % n)
	var names := { KEY_SPACE: "Пробел", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_ENTER: "Enter",
		KEY_TAB: "Tab", KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓", KEY_BACKSPACE: "Backspace" }
	return names.get(n, OS.get_keycode_string(n as Key))

## Code in slot `slot` of `device` for `action` ("" when empty or unknown).
func code_at(action: String, device: String, slot: int) -> String:
	var row: Dictionary = bindings.get(action, {})
	var arr: Array = row.get(device, [])
	return String(arr[slot]) if slot >= 0 and slot < arr.size() else ""

## First other place holding `code`: {action, slot} or {} (conflict detection).
func find_conflict(action: String, slot: int, code: String) -> Dictionary:
	var dev := device_of(code)
	if code == "" or dev == "":
		return {}
	for a: String in ACTIONS:
		var arr: Array = (bindings.get(a, {}) as Dictionary).get(dev, [])
		for i in arr.size():
			if String(arr[i]) == code and not (a == action and i == slot):
				return { "action": a, "slot": i }
	return {}

## Binds `code` to slot `slot` of `action` (its device follows from the code).
## On a conflict the two places swap: the other action gets this slot's old
## code (possibly empty). Returns {ok, reason, swapped: {action, slot, code}}.
## Refused: unknown action or code, a pad code in a keyboard slot (and back),
## a reserved menu key.
func bind(action: String, slot: int, code: String, device: String = "") -> Dictionary:
	var dev := device_of(code)
	if not bindings.has(action) or dev == "":
		return { "ok": false, "reason": "unknown" }
	if device != "" and device != dev:
		return { "ok": false, "reason": "device" }
	if code in RESERVED:
		return { "ok": false, "reason": "reserved" }
	if slot < 0 or slot >= int(SLOTS[dev]):
		return { "ok": false, "reason": "slot" }
	var old := code_at(action, dev, slot)
	var out := { "ok": true, "reason": "", "swapped": {} }
	var c := find_conflict(action, slot, code)
	if not c.is_empty():
		bindings[c.action][dev][c.slot] = old
		out.swapped = { "action": c.action, "slot": c.slot, "code": old }
	bindings[action][dev][slot] = code
	return out

## Empties one slot (the player may leave a second key unused).
func clear_slot(action: String, device: String, slot: int) -> void:
	if bindings.has(action) and slot >= 0 and slot < int(SLOTS.get(device, 0)):
		bindings[action][device][slot] = ""

## Actions without any keyboard / mouse binding (warned about on the screen).
func unbound_actions() -> Array[String]:
	var out: Array[String] = []
	for a in ACTIONS:
		if code_at(a, "kbm", 0) == "" and code_at(a, "kbm", 1) == "":
			out.append(a)
	return out

# ---------------- file ----------------

## Everything as a ConfigFile (also the in-memory form tests round-trip).
func to_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "format", FORMAT)
	for a: String in ACTIONS:
		cfg.set_value("input", a + ".kbm", PackedStringArray(bindings[a].kbm))
		cfg.set_value("input", a + ".pad", PackedStringArray(bindings[a].pad))
	for b in BUSES:
		cfg.set_value("audio", b, float(volumes.get(b, 1.0)))
	cfg.set_value("screen", "shake", shake)
	cfg.set_value("screen", "flash", flash)
	cfg.set_value("audio", "dark_filter", dark_filter)
	cfg.set_value("screen", "dark_depth", dark_depth_step)
	cfg.set_value("screen", "particles", particles)
	cfg.set_value("screen", "threat", threat_col)
	cfg.set_value("access", "numbers", numbers)
	cfg.set_value("access", "cb_profile", cb_profile)
	cfg.set_value("access", "game_speed", game_speed)
	cfg.set_value("access", "reduce_motion", reduce_motion)
	cfg.set_value("access", "hc_windups", hc_windups)
	cfg.set_value("access", "text_scale", text_scale)
	cfg.set_value("display", "low_vfx", low_vfx)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "fps_cap", fps_cap)
	cfg.set_value("display", "language", language)
	return cfg

## Reads a ConfigFile over the defaults: missing or malformed values keep the
## default, unknown codes are dropped, a newer format is ignored entirely.
func from_config(cfg: ConfigFile) -> void:
	reset_all()
	if int(cfg.get_value("meta", "format", FORMAT)) > FORMAT:
		push_warning("Settings: settings file is from a newer version, using defaults")
		return
	for a: String in ACTIONS:
		for dev: String in ["kbm", "pad"]:
			var v: Variant = cfg.get_value("input", a + "." + dev) if cfg.has_section_key("input", a + "." + dev) else null  # GG-01: no ERROR per missing bind
			if not (v is PackedStringArray or v is Array):
				continue
			var arr: Array = []
			for i in int(SLOTS[dev]):
				var code := String(v[i]) if i < v.size() else ""
				arr.append(code if code == "" or device_of(code) == dev else "")
			bindings[a][dev] = arr
	for b in BUSES:
		volumes[b] = clampf(float(cfg.get_value("audio", b, 1.0)), 0.0, 1.0)
	shake = bool(cfg.get_value("screen", "shake", true))
	flash = bool(cfg.get_value("screen", "flash", true))
	dark_filter = bool(cfg.get_value("audio", "dark_filter", true))
	dark_depth_step = clampi(int(cfg.get_value("screen", "dark_depth", 1)), 0, LightRules.depth_rows(access_table()).size() - 1)
	particles = VfxRules.clamp_level(int(cfg.get_value("screen", "particles", 2)))
	threat_col = clampi(int(cfg.get_value("screen", "threat", 0)), 0, THREATS.size() - 1)
	var at := access_table()
	numbers = bool(cfg.get_value("access", "numbers", false))
	cb_profile = clampi(int(cfg.get_value("access", "cb_profile", 0)), 0, maxi((at.get("profiles", []) as Array).size() - 1, 0))
	game_speed = clamp_speed(float(cfg.get_value("access", "game_speed", 1.0)), at)
	reduce_motion = bool(cfg.get_value("access", "reduce_motion", false))
	hc_windups = bool(cfg.get_value("access", "hc_windups", false))
	text_scale = clamp_text_scale(float(cfg.get_value("access", "text_scale", 1.0)))
	low_vfx = bool(cfg.get_value("display", "low_vfx", false))
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	vsync = bool(cfg.get_value("display", "vsync", true))
	fps_cap = maxi(0, int(cfg.get_value("display", "fps_cap", 0)))
	language = String(cfg.get_value("display", "language", "ru"))
	if not Loc.LANGS.has(language):
		language = "ru"

## Loads `p`; a missing or broken file leaves the defaults. True when read.
func load_file(p: String) -> bool:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(p):
		reset_all()
		return false
	if cfg.load(p) != OK:
		push_warning("Settings: %s is broken, using defaults" % p)
		reset_all()
		return false
	from_config(cfg)
	return true

## Writes the settings to `path`. False on failure.
func save() -> bool:
	var err := to_config().save(path)
	if err != OK:
		push_error("Settings: cannot write %s (%s)" % [path, error_string(err)])
	return err == OK

# ---------------- applying ----------------

## Applies everything to the engine (InputMap, buses, toggles) and saves nothing.
func apply() -> void:
	apply_input()
	apply_audio()
	shake_on = shake
	flash_on = flash
	dark_filter_on = dark_filter
	dark_depth = dark_depth_step
	threat_index = threat_col
	numbers_on = numbers
	cb_index = cb_profile
	reduce_motion_on = reduce_motion
	hc_windups_on = hc_windups
	low_vfx_on = low_vfx
	var text_was := text_mult
	text_mult = _text_override if _text_override > 0.0 else clamp_text_scale(text_scale)
	Loc.set_lang(_lang_override if _lang_override != "" else language)
	particles_level = particles_of(particles, low_vfx, access_table())
	speed = clamp_speed(game_speed, access_table())
	if is_inside_tree():
		Engine.time_scale = speed
		apply_display()
	changed.emit()
	# Live text size (UX-1): re-size every tracked Control and theme, redraw
	# every custom-drawn node. Only when the size actually changed.
	if is_inside_tree() and text_mult != text_was:
		UiFont.rescale_tree(get_tree().root)

## Window mode, VSync and the FPS cap (И-10 display settings). Touches the
## window only when it differs, and never under a headless run.
func apply_display() -> void:
	Engine.max_fps = fps_cap
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var cur := DisplayServer.window_get_mode()
	var is_full := cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen != is_full:
		DisplayServer.window_set_mode(want)
	var vs := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vs:
		DisplayServer.window_set_vsync_mode(vs)

## Replaces the key, mouse, pad-button and trigger events of every action; stick motions stay.
func apply_input() -> void:
	for a: String in ACTIONS:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.3)
		for ev in InputMap.action_get_events(a):
			var m := ev as InputEventJoypadMotion
			if m == null or m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT:
				InputMap.action_erase_event(a, ev)
		for dev: String in ["kbm", "pad"]:
			for code: Variant in bindings[a][dev]:
				var ev := event_of(String(code))
				if ev:
					InputMap.action_add_event(a, ev)

## Bus volume = audio.json level + linear_to_db(volume); 0 mutes the bus.
func apply_audio() -> void:
	var base: Dictionary = Tune.table("audio").get("buses", {})
	for b in BUSES:
		var i := AudioServer.get_bus_index(b)
		if i < 0:
			continue
		var v := float(volumes.get(b, 1.0))
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, float(base.get(b, 0.0)) + linear_to_db(maxf(v, 0.001)))

## Sets one action's slot, applies and saves (the screen's single entry point).
func rebind(action: String, slot: int, code: String, device: String = "") -> Dictionary:
	var r := bind(action, slot, code, device)
	if r.ok:
		apply()
		save()
	return r
