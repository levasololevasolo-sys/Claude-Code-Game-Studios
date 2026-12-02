## Regression check of the crash of 2026-12-01: on the save of that session
## (tests/fixtures/saves/pryakha_crash_v4.json: 4 runs, two bosses beaten,
## Кудель rewards claimed) the hero dies, the summary closes, the base opens and
## the hero walks straight to the Пряха while the next run's level is being
## built on a worker thread, talks to her and opens «Кудель» (and «Нити» when
## open). The game closed there: LevelGen.build on the worker read Tune tables
## while the base first-loaded others on the main thread. To widen the window
## the check starts a fresh background build before every visit, ROUNDS times,
## and also makes Tune drop its cache (every table then loads again under the
## running worker). A crash fails the check by its exit code; script errors by
## the watchdog. Saves <out_dir>/pryakha-kudel.png and pryakha-check-log.txt.
## Started by world.gd with `-- --pryakha-check=<dir>`; run it with
## `--fresh --save=user://ci_pryakha.json`.
extends Node

const FIXTURE: String = "res://tests/fixtures/saves/pryakha_crash_v4.json"
const ROUNDS: int = 12

var out_dir: String = "user://pryakha_check"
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

func _note(s: String) -> void:
	_log.append(s)
	print("[pryakha-check] ", s)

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

func _station_x(id: String) -> float:
	for row: Dictionary in Tune.table("base").stations:
		if row.id == id:
			return float(row.x) - 60.0
	return 0.0

## Closes dialogue boxes until a menu (or nothing) is up.
func _talk_through(b: Base) -> void:
	for i in 6:
		if not await _wait(func() -> bool: return b.screen != null, 30):
			return
		if b.screen is DialogueBox:
			await _frames(2)
			(b.screen as DialogueBox).close()
			await _frames(2)
		else:
			return

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var game: Node = get_node("/root/Game")
	_check(game.meta.runs == 4 and Base.kudel_open(game.meta), "the crash save is loaded: runs %d, the Пряха keeps the Кудель" % game.meta.runs)
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	await _frames(5)
	_d.run.killer_id = "crawler"
	_d.finish("dead")
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 200)
	_check(ok, "summary after the death")
	(_d.screen as RunSummaryScreen).close()
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null, 200)
	_check(ok, "the base opens after the summary")
	if not ok:
		_finish()
		return
	var b := _d.base
	var p := _w.player
	p.scripted = true
	for r in ROUNDS:
		# the next run's level builds on a worker while the hero is at the Пряха
		_d.prebuild(randi() % 2147483647, 1)
		if r % 3 == 1:
			Tune._lock.lock()
			Tune._tables.clear()  # every table loads again, under the worker
			Tune._lock.unlock()
		p.position.x = _station_x("dolya")
		await _frames(3)
		if b.nearest() == null or b.nearest().id() != "dolya":
			_check(false, "round %d: hero stands at the Пряха" % r)
			break
		b.use("dolya")
		await _talk_through(b)
		if b.screen is ShopScreen:
			var sc := b.screen as ShopScreen
			if r == 0:
				_check(String(sc.rows[0].text) == "Кудель", "the Пряха's menu offers «Кудель»")
			sc.pick(0)
			await _wait(func() -> bool: return b.screen is ShopScreen and (b.screen as ShopScreen).title == "Кудель Пряхи", 30)
			if r == 0 and b.screen is ShopScreen:
				await _frames(4)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(out_dir.path_join("pryakha-kudel.png"))
			if b.screen is ShopScreen:
				(b.screen as ShopScreen).pick(0)  # takes the first waiting reward, if any
				await _frames(2)
				if b.screen is ShopScreen:
					(b.screen as ShopScreen).close()
		await _wait(func() -> bool: return b.screen == null, 30)
		p.position.x = _station_x("dolya") - 600.0
		await _frames(2)
	_check(true, "%d visits to the Пряха with a level building in the background" % ROUNDS)
	_check(Tune.off_main_calls == 0, "no Tune table was read off the main thread (%d)" % Tune.off_main_calls)
	_finish()

func _finish() -> void:
	var f := FileAccess.open(out_dir.path_join("pryakha-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
	_note("DONE: %d FAIL" % _fail)
	CheckExit.quit(self, 1 if _fail > 0 else 0)
