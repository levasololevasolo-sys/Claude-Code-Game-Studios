## Regression check of the hang of 2026-12-02 «зайти в Навь»: on a save with
## finished runs (the owner's, tests/fixtures/saves/gate_hang_v5.json) the hero
## dies, the base opens, and the gate is used ROUNDS times in a row the way a
## player does it: through Base.use("gate"), at different moments of the
## background build of the next level, then the Доли and the start rune are
## picked and the first room plays a few seconds. A frame over MAX_FRAME_MS
## between the gate and the first screen fails it, so does a step that never
## comes; a full hang by the watchdog (no "DONE" line).
## Started by world.gd with `-- --gate-check=<dir>`; run it with
## `--fresh --save=user://ci_gate.json`.
extends Node

const FIXTURE: String = "res://tests/fixtures/saves/gate_hang_v5.json"
const ROUNDS: int = 4
## The longest frame allowed from the gate to the Доли screen. Before the fix
## one frame there took 6-8 s in this check (each room's LevelArt._draw scanned
## the whole level grid); with it about 1 s, headless, in CI.
const MAX_FRAME_MS: int = 3000

var out_dir: String = "user://gate_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	var game: Node = get_node("/root/Game")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if d is Dictionary and (d as Dictionary).get("meta") is Dictionary:
		game.meta = MetaState.from_dict((d as Dictionary).meta)
	_run.call_deferred()
	get_tree().physics_frame.connect(_mark)
	get_tree().process_frame.connect(_mark)

var _mt: int = 0
## The longest gap between two engine frame stages since the last reset: a
## freeze the player sees, wherever in the frame it sits.
var _max_gap: int = 0

func _mark() -> void:
	var t := Time.get_ticks_msec()
	if _mt > 0:
		_max_gap = maxi(_max_gap, t - _mt)
	_mt = t

func _note(s: String) -> void:
	_log.append(s)
	print("[gate-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Closes whatever choice screen the director shows by taking its first card,
## until none is up for a few frames. Returns the screen classes it closed.
func _pick_all() -> PackedStringArray:
	var seen: PackedStringArray = []
	for i in 8:
		if not await _wait(func() -> bool: return _d.screen != null, 90):
			break
		var s: Control = _d.screen
		seen.append(s.get_script().get_global_name() if s.get_script() else s.get_class())
		await _frames(3)
		if s.has_method("take"):
			s.call("take", 0)
		elif s.has_method("pick"):
			s.call("pick", 0)
		elif s.has_signal("chosen") and "ids" in s:
			s.emit_signal("chosen", String((s.get("ids") as Array)[0]))
		else:
			break
		await _frames(3)
	return seen

func _to_base() -> bool:
	_d.run.killer_id = "crawler"
	_d.finish("dead")
	var ok := await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 300)
	if ok:
		(_d.screen as RunSummaryScreen).close()
	return await _wait(func() -> bool: return _d.phase == "base" and _d.base != null, 300)

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  %d %s" % [Time.get_ticks_msec(), s]))
	var game: Node = get_node("/root/Game")
	_check(game.meta.runs >= 4, "the owner's save is loaded: runs %d" % game.meta.runs)
	await _pick_all()
	for r in ROUNDS:
		var ok := await _to_base()
		_check(ok, "round %d: the base opens after a death" % r)
		if not ok:
			break
		# 0: at once (the level still builds), then later and later
		await _frames(r * 20)
		var b := _d.base
		# a base story scene (Навьи after a death) runs first: click through it
		for i in 120:
			if b.story == null:
				break
			for n: Node in get_tree().root.find_children("*", "DialogueBox", true, false):
				(n as DialogueBox).close()
			await _frames(15)
		var t0 := Time.get_ticks_msec()
		_max_gap = 0
		b.use("gate")
		ok = await _wait(func() -> bool: return _d.phase != "base" and _d.run != null and _d.screen != null, 600)
		_check(ok, "round %d: the gate leads into Навь in %d ms (phase %s, screen %s)" % [r, Time.get_ticks_msec() - t0, _d.phase, _d.screen])
		if not ok:
			break
		_check(_max_gap <= MAX_FRAME_MS, "round %d: no frame from the gate to the first screen took over %d ms (longest %d ms)" % [r, MAX_FRAME_MS, _max_gap])
		if r == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("gate-first-screen.png"))
		var seen := await _pick_all()
		_note("round %d: screens %s" % [r, seen])
		await _frames(180)
		_check(_d.screen == null and not get_tree().paused, "round %d: the first room plays after the picks (screen %s, paused %s)" % [r, _d.screen, get_tree().paused])
	_finish()

func _finish() -> void:
	var f := FileAccess.open(out_dir.path_join("gate-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
	_note("DONE: %d FAIL" % _fail)
	CheckExit.quit(self, 1 if _fail > 0 else 0)
