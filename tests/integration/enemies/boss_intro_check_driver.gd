## Boss intro check (src/enemies/boss_intro.gd, user request 2026-12-01). For
## every lair boss and mini-boss (or `--boss=<id>`): builds its arena, spawns
## it awake with a real (not scripted) hero beside it, and checks that its
## intro shows in a dialogue box (portrait, name, text) instead of a line over
## it, that the box does NOT close by itself after intro_wait s, that the boss
## holds still while it is open, and that one real key press (E, like a
## player) closes each part, after which the fight starts. Saves
## <out_dir>/intro-<id>.png (and -<n> for later parts) and
## boss-intro-check-log.txt. Started by world.gd with
## `-- --boss-intro-check=<dir>`.
extends Node

const LAIR: Dictionary = { "kikimora": 1, "likho": 2, "yaga": 2, "morena": 3, "gorynych": 4, "koschei": 5 }
const MINI: Array[String] = ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]
## Real seconds the box must stay open on its own.
const INTRO_WAIT: float = 4.0

var out_dir: String = "user://boss_intro_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	# This check drives the box like a player: no auto close.
	BossIntro.auto_in_checks = false
	_run.call_deferred()

func _note(s: String) -> void:
	print("[boss-intro-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _wait(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()

func _key(code: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = on
	Input.parse_input_event(e)

## One tap of E, like a player.
func _tap_e() -> void:
	_key(KEY_E, true)
	await _frames(3)
	_key(KEY_E, false)
	await _frames(3)

func _box() -> DialogueBox:
	for n in get_tree().root.find_children("*", "DialogueBox", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			return n as DialogueBox
	return null

func _run() -> void:
	var ids: Array = LAIR.keys() + MINI
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			ids = [a.trim_prefix("--boss=")]
	for id: String in ids:
		await _one(id)
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("boss-intro-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _one(id: String) -> void:
	_note("--- %s" % id)
	var mini := id in MINI
	var lw := Tune.f("lair_room_w")
	if mini:
		_w.tier = int((Tune.table("mini_bosses").get(id, {}) as Dictionary).get("tier", 1))
	else:
		_w.tier = int(LAIR[id])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var layout := { "w": lw, "plats": [] if mini else LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }
	_w.start_room(layout, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = false
	p.hp = 500.0
	p.inv = 99.0
	var boss: LairBoss = MiniBoss.make_mb(id) if mini else LairBoss.make(id)
	if not mini:
		boss.title = String(Tune.row("locations", str(_w.tier)).get("boss_name", id))
		if id == "yaga":
			boss.title = "Баба Яга"
	_w.spawn_enemy(boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, false, 777)
	p.position = Vector2(boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	var opened := await _wait(func() -> bool: return _box() != null, 400)
	_ok(opened, "%s: the intro opens a dialogue box" % id)
	if not opened:
		return
	var part := 0
	while _box() != null:
		var box := _box()
		part += 1
		_ok(box.text.strip_edges() != "" and box.speaker != "", "%s: part %d «%s»: «%s»" % [id, part, box.speaker, box.text])
		if part == 1:
			_ok(box.portrait != null, "%s: the box shows her portrait" % id)
			_ok(boss.line == "" or boss.line_t <= 0.0, "%s: no line flies over her" % id)
		# Not a timer: it is still there after INTRO_WAIT s of real time.
		var t0 := Time.get_ticks_msec()
		var hx := boss.position.x
		while Time.get_ticks_msec() - t0 < int(INTRO_WAIT * 1000.0):
			await get_tree().process_frame
		_ok(is_instance_valid(box) and _box() == box, "%s: part %d still open after %.0f s" % [id, part, INTRO_WAIT])
		_ok(get_tree().paused and absf(boss.position.x - hx) < 0.5 and boss.poster_t > 0.0, "%s: the game waits and she holds still" % id)
		await _shot("intro-%s%s.png" % [id, "" if part == 1 else "-%d" % part])
		await _tap_e()
		await _frames(4)
		_ok(not is_instance_valid(box) or box.is_queued_for_deletion(), "%s: E closes part %d" % [id, part])
		await _frames(6)
		if part > 6:
			break
	_ok(not get_tree().paused and not BossIntro.open_any(get_tree()) and boss.poster_t <= 0.0, "%s: the fight starts after the box" % id)
	var t1 := boss.attack_log.size()
	var moved := await _wait(func() -> bool: return boss.attack_log.size() > t1 or boss.st != "idle", 600)
	_ok(moved, "%s: she acts after the intro (st %s)" % [id, boss.st])
	boss.queue_free()
	await _frames(5)
