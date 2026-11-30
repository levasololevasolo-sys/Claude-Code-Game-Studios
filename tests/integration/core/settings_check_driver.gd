## Scripted settings check (GDD difficulty, design/ux/settings.md): waits for
## the run, opens the pause menu with Esc, opens Настройки, rebinds jump to K
## through the controls tab (dash had K: they swap), checks the InputMap and the
## file, sets the difficulty to «Навь» on its tab, checks the Difficulty helper
## and the save, then shows the new-save difficulty choice and takes «Навь».
## Then walks the full settings menu: every volume bus, Графика (FPS cap 240,
## counter, post-processing passes on and off, the window-size revert box),
## Эффекты (shake, hit stop, key prompts with a rebound key), the stick dead
## zone and the per-tab «По умолчанию».
## Saves <out_dir>/pause-menu.png, settings-controls.png, settings-difficulty.png,
## difficulty-choice.png, pause-quit-confirm.png and settings-check-log.txt. Started by world.gd with
## `-- --settings-check=<dir>`; run it with `--fresh --save=user://settings_save.json`.
## The settings file goes to user://settings_check.cfg (never the player's).
extends Node

const CHECK_CFG: String = "user://settings_check.cfg"

var out_dir: String = "user://settings_check"
var _w: World
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[settings-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame

func _find(cls: Variant) -> Node:
	for n in get_tree().root.find_children("*", "", true, false):
		if is_instance_of(n, cls):
			return n
	return null

func _run() -> void:
	var st := get_node("/root/Settings") as GameSettings
	var game := get_node("/root/Game")
	st.path = CHECK_CFG
	st.reset_all()
	st.apply()
	for i in 600:
		if _w.director and _w.director.phase == "fight" and _w.player:
			break
		await get_tree().process_frame
	await _frames(30)
	# The run opens with its own screens (god / rune offer): take the first card.
	for i in 20:
		if not get_tree().paused:
			break
		for n in get_tree().root.find_children("*", "Control", true, false):
			if n.has_method("take") and n.is_inside_tree():
				_note("closing start screen %s" % n.get_class() if n.get_script() == null else "closing start screen %s" % (n.get_script() as Script).get_global_name())
				n.call("take", 0)
				break
		await _frames(30)
	# A new save runs at «Былина»; a reused --save keeps the level this check set
	# last time («Навь»), so the expectation follows the save.
	var want := Difficulty.normalize(String(game.meta.difficulty), Difficulty.table())
	_check(Difficulty.current == want, "check runs at the save's level «%s» (no choice screen under a check flag)" % want)
	_check(_find(DifficultyChoiceScreen) == null, "no difficulty choice under a check flag")
	_note("before Esc: phase %s, paused %s, can_pause %s, focus %s" % [_w.director.phase, get_tree().paused, _w.can_pause(), get_viewport().gui_get_focus_owner()])
	await _key(KEY_ESCAPE)
	await _frames(5)
	var pm := _find(PauseMenu) as PauseMenu
	_check(pm != null and get_tree().paused, "Esc opens the pause menu and pauses")
	if pm == null:
		_finish()
		return
	await _frames(10)
	await _shot("pause-menu.png")
	# «Сборка» page (fix-plan P1-11) and the loot line with a «+N» pop.
	var bp := pm.open_build()
	_check(bp != null and not pm._box.visible, "«Сборка» opens over the buttons")
	await _frames(10)
	await _shot("pause-build.png")
	if bp:
		bp.close()
	await _frames(3)
	_check(pm.build_page == null and pm._box.visible, "«Назад» returns to the buttons")
	pm.close()
	await _frames(3)
	_check(_w.run_hud != null, "loot line is up")
	_w.director.run.embers += 7
	_w.director.run.add_res(String(_w.director._loc().get("res", "gears")), 2)
	await _frames(2)
	# UX-2: the embers show from the first ember on (HudReveal.embers), not before.
	_check(_w.run_hud._entries.size() >= 1, "loot line shows the embers after the first ember")
	_check(_w.run_hud._pops.size() >= 2, "both rises pop «+N» (%s)" % str(_w.run_hud._pops))
	await _shot("hud-loot-pop.png")
	await _key(KEY_ESCAPE)
	await _frames(5)
	pm = _find(PauseMenu) as PauseMenu
	if pm == null:
		_finish()
		return
	pm.ask_quit()
	await _frames(5)
	_check(pm.confirm_box != null and pm.can_quit, "«На заставу» asks first")
	await _shot("pause-quit-confirm.png")
	pm.cancel_quit()
	await _frames(3)
	_check(pm.confirm_box == null and _w.director.run != null, "«Остаться» keeps the run")
	var ss := pm.open_settings()
	await _frames(5)
	ss.show_tab(0)
	ss.begin_capture("jump", "kbm", 0)
	await _key(KEY_K)
	await _frames(5)
	_check(st.code_at("jump", "kbm", 0) == "key:%d" % KEY_K, "jump slot 1 is K")
	_check(st.code_at("dash", "kbm", 1) == "key:%d" % KEY_SPACE, "conflict swapped: dash got Space")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	_check(InputMap.event_is_action(k, "jump") and not InputMap.event_is_action(k, "dash"), "InputMap: K is jump, not dash")
	var sp := InputEventKey.new()
	sp.physical_keycode = KEY_SPACE
	_check(InputMap.event_is_action(sp, "dash") and not InputMap.event_is_action(sp, "jump"), "InputMap: Space is dash, not jump")
	var re := GameSettings.new()
	_check(re.load_file(CHECK_CFG) and re.code_at("jump", "kbm", 0) == "key:%d" % KEY_K, "settings file holds jump = K")
	re.free()
	await _frames(10)
	await _shot("settings-controls.png")
	ss.show_tab(SettingsScreen.TABS.find("Звук"))  # Звук: bus sliders (the «Фильтр тьмы» toggle is gone, owner 2026-11-30)
	await _frames(5)
	_check(ss.find_child("dark_filter", true, false) == null, "Звук tab has no «Фильтр тьмы» toggle any more")
	await _shot("settings-sound.png")
	# Settings menu: every bus, Amb included; a volume reaches its bus.
	for bus: String in GameSettings.BUSES:
		_check(ss.find_child(bus, true, false) is HSlider, "Звук has the «%s» slider" % GameSettings.BUS_LABELS[bus])
	(ss.find_child("Amb", true, false) as HSlider).value = 50
	var amb := AudioServer.get_bus_index(&"Amb")
	var amb_base := float((Tune.table("audio").get("buses", {}) as Dictionary).get("Amb", 0.0))
	_check(amb >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(amb), amb_base + linear_to_db(0.5)), "«Окружение» 50 %% sets Amb to %.1f dB" % (amb_base + linear_to_db(0.5)))
	(ss.find_child("Amb", true, false) as HSlider).value = 100
	# Графика: window, FPS cap up to 240, counter, post-processing passes.
	ss.show_tab(SettingsScreen.TABS.find("Графика"))
	await _frames(5)
	await _shot("settings-graphics.png")
	for key: String in ["window_mode", "resolution", "vsync", "fps_cap", "show_fps", "brightness", "particles", "low_vfx"] + Array(GameSettings.POST_KEYS):
		_check(ss.find_child(key, true, false) != null, "Графика has «%s»" % key)
	var caps := ss.find_child("fps_cap", true, false) as OptionButton
	_check(caps != null and caps.get_item_text(caps.item_count - 1) == "240", "FPS cap goes up to 240")
	var pf := get_tree().get_first_node_in_group(PostFx.GROUP) as PostFx
	_check(pf != null, "the run has its post-processing layer")
	for key: String in GameSettings.POST_KEYS:
		ss.set_value(key, false)
	ss.set_value("brightness", 1.0)
	await _frames(3)
	_check(pf != null and not pf._rect.visible, "every pass off: the post layer is hidden")
	await _shot("settings-post-off.png")
	ss.set_value("post_vignette", true)
	await _frames(2)
	_check(pf != null and pf._rect.visible and is_zero_approx(float(pf._mat.get_shader_parameter("glow"))), "vignette back on alone: layer shown, bloom still 0")
	for key: String in GameSettings.POST_KEYS:
		ss.set_value(key, true)
	ss.set_value("show_fps", true)
	await _frames(2)
	var fl := _find(FpsLabel) as FpsLabel
	_check(fl != null and fl.visible, "«Счётчик кадров» shows the FPS label")
	ss.set_value("show_fps", false)
	ss.set_value("fps_cap", 240)
	_check(Engine.max_fps == 240, "FPS cap 240 reaches the engine")
	ss.set_value("fps_cap", 0)
	# Display revert: a new window size waits for «Оставить», else comes back.
	ss.set_display("resolution", Vector2i(1600, 900))
	await _frames(3)
	_check(ss.revert_box != null, "a new window size asks «Оставить?»")
	await _shot("settings-display-revert.png")
	ss.revert_display()
	await _frames(3)
	_check(ss.revert_box == null and st.resolution == GameSettings.DEFAULT_RES, "«Вернуть» brings the old size back")
	# Эффекты: strength sliders reach the world.
	ss.show_tab(SettingsScreen.TABS.find("Эффекты"))
	await _frames(5)
	await _shot("settings-effects.png")
	ss.set_value("shake_amount", 0.0)
	_w.shake = 0.0
	_w.add_shake(20.0)
	_check(_w.shake == 0.0, "shake 0 %: add_shake does nothing")
	ss.set_value("shake_amount", 0.5)
	_w.add_shake(20.0)
	_check(is_equal_approx(_w.shake, 10.0), "shake 50 %%: 20 px becomes 10 (got %.1f)" % _w.shake)
	_w.shake = 0.0
	ss.set_value("shake_amount", 1.0)
	ss.set_value("hitstop", 0.5)
	_w.hitstop = 0.0
	_w.request_hitstop(0.2)
	_check(is_equal_approx(_w.hitstop, 0.1), "hit stop 50 %: 0.2 s becomes 0.1")
	_w.hitstop = 0.0
	ss.set_value("hitstop", 1.0)
	ss.set_value("prompts", false)
	_check(GameSettings.prompt("E — взять") == "", "key prompts off: «E — взять» is not drawn")
	ss.set_value("prompts", true)
	st.rebind("interact", 0, "key:%d" % KEY_F)
	_check(GameSettings.prompt("E — взять") == "F — взять", "a rebound «Взять» shows its key (%s)" % GameSettings.prompt("E — взять"))
	st.reset_controls()
	st.apply()
	ss.refresh()
	# Управление: dead zone reaches the InputMap.
	ss.show_tab(SettingsScreen.TABS.find("Управление"))
	await _frames(3)
	ss.set_value("deadzone", 0.45)
	_check(is_equal_approx(InputMap.action_get_deadzone("move_left"), 0.45), "dead zone 45 % reaches move_left")
	ss.set_value("deadzone", 0.3)
	(ss.find_child("controls", true, false) as ScrollContainer).scroll_vertical = 0
	await _frames(3)
	await _shot("settings-controls-pad.png")
	# «По умолчанию» resets only the open tab.
	ss.show_tab(SettingsScreen.TABS.find("Эффекты"))
	ss.set_value("shake_amount", 0.2)
	st.volumes["Music"] = 0.4
	ss.reset_tab(SettingsScreen.TABS.find("Эффекты"))
	_check(is_equal_approx(st.shake_amount, 1.0) and is_equal_approx(float(st.volumes.Music), 0.4), "«По умолчанию» on Эффекты leaves the sound alone")
	st.volumes["Music"] = 1.0
	st.apply_audio()
	var re2 := GameSettings.new()
	re2.load_file(CHECK_CFG)
	_check(is_equal_approx(re2.shake_amount, 1.0), "the file holds the reset value")
	re2.free()
	ss.show_tab(SettingsScreen.TABS.find("Доступность"))
	await _frames(3)
	_check(not GameSettings.numbers_on, "damage numbers are off by default (И-14)")
	ss.set_value("cb_profile", 1)
	ss.set_value("game_speed", 0.8)
	await _frames(5)
	_check(GameSettings.threat() == Color("#ffd21f") and is_equal_approx(Engine.time_scale, 0.8), "deutan threat colour and 80 % speed in force")
	await _shot("settings-access.png")
	ss.set_value("cb_profile", 0)
	ss.set_value("game_speed", 1.0)
	ss.show_tab(SettingsScreen.TABS.find("Сложность"))
	await _frames(3)
	ss.set_difficulty("nav")
	await _frames(10)
	_check(Difficulty.current == "nav" and String(game.get("meta").difficulty) == "nav", "difficulty is «Навь» in the helper and the meta")
	_check(is_equal_approx(Difficulty.f("enemy_dmg"), 1.3) and is_equal_approx(Difficulty.f("heal"), 0.75), "«Навь» numbers in force")
	var sv := SaveFile.read(String(game.get("save_path")))
	_check(int(sv.get("version", 0)) == SaveFile.VERSION and String((sv.get("meta", {}) as Dictionary).get("difficulty", "")) == "nav", "save v%d holds difficulty nav" % SaveFile.VERSION)
	await _shot("settings-difficulty.png")
	ss.close()
	await _frames(3)
	pm.close()
	await _frames(3)
	_check(not get_tree().paused, "closing the pause menu unpauses")
	var dc := DifficultyChoiceScreen.new()
	var got := [""]
	dc.chosen.connect(func(id: String) -> void: got[0] = id)
	_w.show_screen(dc, 40)
	await _frames(5)
	_check(dc.ids[dc.selected] == "bylina", "choice screen preselects «Былина»")
	await _key(KEY_RIGHT)
	await _frames(5)
	await _shot("difficulty-choice.png")
	await get_tree().create_timer(Tune.f("screen_input_lock") + 0.1).timeout
	await _key(KEY_ENTER)
	await _frames(3)
	_check(got[0] == "nav", "choice screen: → then Enter takes «Навь»")
	# «На заставу» for real: the run ends as "quit", its embers go to the bank.
	var bank0: int = game.get("meta").embers
	_w.director.run.embers = 7
	var pm2 := _w.open_pause()
	await _frames(3)
	pm2.ask_quit()
	await _frames(3)
	pm2._quit()
	await _frames(10)
	_check(_w.director.phase == "summary" and game.get("meta").embers == bank0 + roundi(7 * Tune.f("death_keep")), "quit ends the run and banks death_keep of its 7 embers")
	st.reset_controls()
	st.apply()
	_check(InputMap.event_is_action(sp, "jump") and st.code_at("jump", "kbm", 0) == "key:%d" % KEY_SPACE, "reset gives jump back Space")
	_finish()

func _finish() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CHECK_CFG))
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("settings-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
