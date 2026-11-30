## Scripted check of DarkAudio (redesign-plan З-6, З-4, З-7, З-11). In a dark
## room: charge 0 -> the Music / Amb low-pass is near filter.lo and an enemy
## outside the light is heard (presence loop playing); charge 100 -> the filter
## is open; the Flare -> «звуковой рассвет» (filter off, reverb wet > 0); a rune
## taken -> its god motif and rarity sting play; the generic Audio rows are
## muted while the room is live. Saves dark-audio-0.png / -dawn.png with an ink
## panel of the measured values, and dark-audio-log.txt.
## Started by world.gd with `-- --dark-audio-check=<dir>`.
extends Node

const HERO_X: float = 1200.0

var out_dir: String = "user://dark_audio_check"
var log_lines: PackedStringArray = []
var _main: World
var _fails: int = 0
var _panel: Control
var _da: DarkAudio
var _text: String = ""

func _ready() -> void:
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(ok: bool, s: String) -> void:
	_fails += 0 if ok else 1
	log_lines.append(("OK   " if ok else "FAIL ") + s)
	print("[dark-audio-check] ", ("OK   " if ok else "FAIL "), s)

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func _music_lp() -> AudioEffectLowPassFilter:
	var bi := AudioServer.get_bus_index(&"Music")
	var k := DarkAudio._effect(bi, "AudioEffectLowPassFilter")
	return AudioServer.get_bus_effect(bi, k) as AudioEffectLowPassFilter if k >= 0 else null

func _lp_on(bus: StringName) -> bool:
	var bi := AudioServer.get_bus_index(bus)
	var k := DarkAudio._effect(bi, "AudioEffectLowPassFilter")
	return k >= 0 and AudioServer.is_bus_effect_enabled(bi, k)

func _reverb_wet() -> float:
	var bi := AudioServer.get_bus_index(&"Music")
	var k := DarkAudio._effect(bi, "AudioEffectReverb")
	return (AudioServer.get_bus_effect(bi, k) as AudioEffectReverb).wet if k >= 0 and AudioServer.is_bus_effect_enabled(bi, k) else 0.0

func _playing(file_part: String) -> bool:
	for c in _da.get_children():
		var s: AudioStream = c.get("stream")
		if bool(c.get("playing")) and s != null and s.resource_path.contains(file_part):
			return true
		if bool(c.get("playing")) and String(c.get_meta(&"file", "")).contains(file_part):
			return true
	return false

func _run() -> void:
	var p: Player = _main.player
	for c in _main.darkness.get_children():
		if c is DarkAudio:
			_da = c
	_note(_da != null, "DarkAudio lives under the room's Darkness")
	if _da == null:
		_finish()
		return
	_make_panel()
	p.scripted = true
	p.position = Vector2(HERO_X, Tune.f("ground_y"))
	p.hp = 1000.0
	if p.build == null:
		p.build = RunBuild.make()
	for n in _main.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var e := _main.spawn_enemy(EnemyRoster.make("wolf"), Vector2(HERO_X + 380.0, Tune.f("ground_y")), -1, true, 3)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	_main.cam.reset_smoothing()
	_note(not Audio.has_sound(&"flare") and not Audio.has_sound(&"rune_chime"), "generic flare / rune_chime muted while the room is live")
	# 1. Charge 0: dull world, the wolf in the dark is heard.
	p.amulet.charge = 0.0
	for i in 8:  # real frames: the first ones after the room load are long
		await _wait(0.2)
	var lp := _music_lp()
	# the floor comes from dark_audio.json filter.lo (1600 Hz since audio-director A-07)
	var lo := float((DarkAudio.load_config(DarkAudio.CONFIG_PATH).get("filter", {}) as Dictionary).get("lo", 900.0))
	_note(lp != null and _lp_on(&"Music") and lp.cutoff_hz < lo * 1.2, "charge 0: Music low-pass on at %.0f Hz (target %.0f, charge %.1f, time_scale %.2f)" % [lp.cutoff_hz if lp else -1.0, lo, p.amulet.charge, Engine.time_scale])
	_note(_lp_on(&"Amb"), "charge 0: Amb low-pass on")
	# the voice fades in (presence.fade) and the pick runs every presence.poll s: give it a few polls
	for i in 10:
		if _da.heard.size() == 1 and _playing("presence_growl"):
			break
		# the scripted hero and the frozen wolf can be pushed apart by the room's floor and
		# features while the room settles: put them back 380 px apart before each poll
		p.position = Vector2(HERO_X, Tune.f("ground_y"))
		p.velocity = Vector2.ZERO
		e.position = Vector2(HERO_X + 380.0, Tune.f("ground_y"))
		await _wait(0.2)
	var hc := p.position - Vector2(0, Player.H / 2.0)
	var lit := NavLight.in_light(e.position, hc, _main.darkness.light_r, _main.nav_light.circles()) if _main.nav_light else false
	_note(_da.heard.size() == 1 and _playing("presence_growl"), "wolf outside the light heard: %d voice(s), growl loop %s (wolf %.0f px away, lit %s, extra lights %d)" % [_da.heard.size(), _playing("presence_growl"), e.global_position.distance_to(p.global_position), lit, _main.nav_light.circles().size() if _main.nav_light else -1])
	_text = "ЗАРЯД 0%%\nсрез Music %.0f Гц\nAmb %s\nслышно врагов: %d (%s)" % [lp.cutoff_hz, "фильтр" if _lp_on(&"Amb") else "открыт", _da.heard.size(), "рык" if _playing("presence_growl") else "—"]
	_panel.queue_redraw()
	await _shot("dark-audio-0.png")
	# 2. Charge rises: ladder steps, filter opens.
	for c in [20.0, 40.0, 60.0, 80.0]:
		p.amulet.charge = c
		await _wait(0.12)
	_note(_playing("ladder_note"), "charge steps play the ladder note")
	p.amulet.charge = 100.0
	await _wait(0.2)
	_note(_playing("charge_full"), "charge 100 plays the full-charge chord")
	for i in 20:
		if not _lp_on(&"Music"):
			break
		await _wait(0.2)
	_note(not _lp_on(&"Music"), "charge 100: Music filter open (off), cutoff %.0f Hz" % _da.cutoff)
	# 3. The Flare: dawn.
	p.amulet.charge = 0.0
	await _wait(1.2)
	p.build.take("perun_f", "gold")
	Events.flare_fired.emit("ring", 1.0)
	await _wait(0.25)
	var wet := _reverb_wet()
	_note(not _lp_on(&"Music") and wet > 0.05, "Flare dawn: filter off at charge 0, reverb wet %.2f" % wet)
	_note(_playing("flare_perun"), "Flare plays Перун's Flare motif")
	_text = "ВСПЫШКА: звуковой рассвет\nсрез Music открыт\nреверб %.2f\nмотив: Перун" % wet
	_panel.queue_redraw()
	await _shot("dark-audio-dawn.png")
	# 4. A rune taken: god motif and rarity sting; a duo plays both motifs.
	p.build.take("zhiva_s", "epic")
	Events.rune_taken.emit("zhiva_s", "strike", "")
	await _wait(0.1)
	_note(_playing("god_zhiva") and _playing("rune_epic"), "rune taken: Жива motif + epic sting")
	Events.rune_taken.emit("duo_firestorm", "duo", "")
	await _wait(0.1)
	_note(_playing("god_kupala") and _playing("god_perun"), "duo: two motifs at once")
	_finish()

func _make_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	_panel = Control.new()
	_panel.position = Vector2(60, 300)
	_panel.size = Vector2(620, 280)
	_panel.draw.connect(_draw_panel)
	layer.add_child(_panel)
	add_child(layer)

## Comic panel: thick dark ink outline, moonlit blue-violet paper.
func _draw_panel() -> void:
	var r := Rect2(Vector2.ZERO, _panel.size)
	_panel.draw_rect(r.grow(8), Color("#0e0a08"))
	_panel.draw_rect(r, Color("#2a2c4e"))
	_panel.draw_rect(r.grow(-10), Color("#3b3f6e"), false, 3.0)
	var f := ThemeDB.fallback_font
	var y := 52.0
	for ln in _text.split("\n"):
		_panel.draw_string_outline(f, Vector2(28, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 10, Color("#0e0a08"))
		_panel.draw_string(f, Vector2(28, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#dfe4ff"))
		y += 54.0
	# Cutoff gauge, log scale 900 Hz .. 20 kHz.
	var k := clampf(log(maxf(_da.cutoff, 900.0) / 900.0) / log(20000.0 / 900.0), 0.0, 1.0) if _da else 0.0
	var g := Rect2(28, _panel.size.y - 44, _panel.size.x - 56, 22)
	_panel.draw_rect(g.grow(4), Color("#0e0a08"))
	_panel.draw_rect(g, Color("#1a1b33"))
	_panel.draw_rect(Rect2(g.position, Vector2(g.size.x * k, g.size.y)), Color("#9fb6ff"))

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	log_lines.append("screenshot " + file)

func _finish() -> void:
	log_lines.append("DONE: %d failed checks" % _fails)
	var file := FileAccess.open(out_dir.path_join("dark-audio-log.txt"), FileAccess.WRITE)
	file.store_string("\n".join(log_lines) + "\n")
	file.close()
	get_tree().quit(1 if _fails > 0 else 0)
