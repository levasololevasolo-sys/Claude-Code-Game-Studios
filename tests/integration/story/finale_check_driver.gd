## Scripted check of the true end (redesign Н-1, prologue-and-endings §4-5)
## and Баюн's былина on the summary (Н-3 / И-7). A save with 4 wins, the truth
## seen, the Змей freed and Офеня told starts a run; the driver wins it with
## the needle broken (RunDirector._win), confirms every box with Enter, walks
## the hero left over the whole bridge, presses «Пропустить» for Мирон, takes
## «Перейти мост» and checks the flags (finale_seen, ending_crossed,
## epilogue_seen) and the summary's 3 былина lines. Saves <out_dir>/
## finale-chamber.png, finale-bridge.png, finale-mid.png, finale-miron.png,
## finale-souls.png, finale-choice.png, finale-epilogue.png,
## finale-summary.png and finale-check-log.txt.
## Started by world.gd with `-- --finale-check=<dir>`; run it with
## `--fresh --save=user://finale_save.json`.
extends Node

var out_dir: String = "user://finale_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0
var _beats: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	var meta: MetaState = get_node("/root/Game").meta
	meta.runs = 12
	meta.wins = 4
	for f: String in ["prologue_seen", "won_1", "hero_named", "koschei_truth_seen", "gorynych_freed", "ofenya_told"]:
		meta.story.flags[f] = true
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[finale-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _press_enter() -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_ENTER
	k.physical_keycode = KEY_ENTER
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().process_frame
	var u := InputEventKey.new()
	u.keycode = KEY_ENTER
	u.physical_keycode = KEY_ENTER
	u.pressed = false
	Input.parse_input_event(u)

func _finale() -> Finale:
	for c in _w.get_children():
		if c is Finale:
			return c
	return null

func _run() -> void:
	_d = _w.director
	var ok := await _wait(func() -> bool: return _d != null and _d.run != null and _d.phase in ["fight", "level", "clear", "doors"], 1800)
	_check(ok, "a run started")
	if not ok:
		return _finish()
	await _wait(func() -> bool: return _d.screen == null, 600)
	_d.run.needle = true
	_d.run.tier = 5
	_d._win()
	await _frames(2)
	var fin := _finale()
	_check(fin != null, "a needle win after 4 wins stages the Finale (bridge_whole)")
	if fin == null:
		return _finish()
	fin.beat.connect(func(b: String) -> void: _beats.append(b))
	# AU-01: the theme of each beat (Audio hooked the beat first, so it is set)
	var mus: Dictionary = {}
	var music: MusicPlayer = get_node("/root/Audio").get("music") as MusicPlayer
	fin.beat.connect(func(b: String) -> void: mus[b] = music.current if music else "?")
	if fin.stage == "chamber":  # the first beat is out before the driver hooks in
		mus["chamber"] = music.current if music else "?"
	var shots := {}
	var meta: MetaState = get_node("/root/Game").meta
	for i in 20000:
		fin = _finale()
		if fin == null:
			break
		var p := _w.player
		if i % 300 == 0:
			_note("t %d stage %s souls %.2f paused %s cur %s" % [i, fin.stage, fin.souls_k, get_tree().paused, fin.scene.current if fin.scene else null])
		if fin.stage == "walk" and p:
			if not shots.has("bridge"):
				await _frames(20)
				await _shot("finale-bridge.png")
				shots["bridge"] = true
			p.scripted = true
			p.fake = { "move_left": true }
		if fin.serpent > 0.0 and not shots.has("serpent"):  # Б6: his back over the river
			shots["serpent"] = true
			for w in 180:
				if fin.serpent >= 0.99:
					break
				await get_tree().process_frame
			_check(fin.serpent >= 0.99, "the finale's Змей rises all the way (%.2f)" % fin.serpent)
			_check(fin._serp != null and fin._serp.has_art(), "the finale's Змей draws the painted rise frames")
			await _shot("finale-serpent.png")
		if _beats.has("mid") and not shots.has("mid"):
			await _frames(30)
			await _shot("finale-mid.png")
			shots["mid"] = true
		if fin.stage == "ask":
			if not shots.has("miron"):
				await _frames(10)
				await _shot("finale-miron.png")
				shots["miron"] = true
			fin.press_pass()
		if fin.stage == "souls" and not shots.has("souls") and fin.souls_k > 0.35:
			await _shot("finale-souls.png")
			shots["souls"] = true
		var sc := fin.scene
		if sc and is_instance_valid(sc.current):
			var cur := sc.current
			var tag := ""
			if fin.stage == "chamber" and not shots.has("chamber") and cur is DialogueBox:
				tag = "chamber"
			elif cur is DialogueBox and not (cur as DialogueBox).options.is_empty() and not shots.has("choice"):
				tag = "choice"
			elif fin.stage == "epilogue_base" or (fin.stage == "epilogue" and not shots.has("epilogue")):
				if not shots.has("epilogue"):
					tag = "epilogue"
			await _frames(25)
			if tag != "":
				await _shot("finale-%s.png" % tag)
				shots[tag] = true
			if is_instance_valid(cur):
				await _press_enter()
			await _frames(4)
		else:
			await get_tree().physics_frame
	_note("music by beat: %s" % [mus])
	for pair: Array in [["chamber", "story_chamber"], ["walk", "story_bridge"], ["souls", "finale"], ["ending", "finale"], ["epilogue", "base"]]:
		_check(String(mus.get(pair[0], "?")) == pair[1], "finale %s -> %s (heard %s)" % [pair[0], pair[1], mus.get(pair[0], "?")])
	_check(not mus.values().any(func(v: Variant) -> bool: return String(v).contains("koschei")), "no koschei theme in the finale")
	_check(_beats.has("mid"), "the hero stopped at the mark in the middle")
	_check(_beats.has("ask") and _beats.has("souls"), "Мирон was let through and the souls walked")
	_check(meta.story.flags.has("ending_crossed"), "«Перейти мост» set ending_crossed")
	_check(not meta.story.flags.has("ending_stayed"), "only one ending flag")
	_check(meta.story.flags.has("finale_seen") and meta.story.flags.has("epilogue_seen"), "finale_seen and epilogue_seen set")
	# the first full clear may hand out artifacts first (ArtifactAwardScreen)
	ok = false
	for k in 1200:
		if _d.screen is RunSummaryScreen:
			ok = true
			break
		if _d.screen != null and k % 60 == 59:
			await _press_enter()
		await get_tree().process_frame
	_check(ok, "the summary follows the finale")
	if ok:
		var scr := _d.screen as RunSummaryScreen
		var tale := scr.bylina()
		_note("bylina: %s" % " / ".join(tale))
		_check(tale.size() == 3, "Баюн's былина has 3 lines")
		await _frames(30)
		await _shot("finale-summary.png")
		_check(music != null and music.stinger_log.has("stg_run_win"), "stg_run_win plays on the summary of a win")
		_check(music != null and music.current == "base", "the summary ducks the epilogue theme, not stops it (current %s)" % (music.current if music else "?"))
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("finale-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
