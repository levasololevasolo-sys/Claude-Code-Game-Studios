## Scripted Родовое древо check (design/gdd/navi-legacy.md §3.1, §3.5, §8):
## starts a run, wins it on виток 0 (summary: «Открыт виток 1», +12 Жар-цвет),
## enters the Застава, finds the tree station by the Капище, opens it, buys
## «Сок корня» and switches it off and on, then opens the Пророк's «Виток Нави»
## list and picks a виток. Saves <out_dir>/legacy-summary-win.png,
## legacy-base-tree.png, legacy-tree-menu.png, legacy-tree-roots.png,
## legacy-prophet-vitki.png and legacy-check-log.txt. Started by world.gd with
## `-- --legacy-check=<dir>`; run it with `--fresh --save=user://legacy_check_save.json`.
extends Node

var out_dir: String = "user://legacy_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[legacy-check] ", s)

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

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var game: Node = get_node("/root/Game")
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	_check(ok, "start rune offer")
	(_d.screen as RuneOfferScreen).take(0)
	await _frames(5)
	_check(Legacy.fx.is_empty() and is_equal_approx(_d.run.max_hp, Tune.f("player_hp")), "empty tree: max hp %d" % roundi(_d.run.max_hp))
	_d.run.bosses = 1
	_d.finish("win")
	# the first clear grants the artifacts on their own screen first
	if await _wait(func() -> bool: return _d.screen is ArtifactAwardScreen, 60):
		await _frames(30)
		(_d.screen as ArtifactAwardScreen).close()
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 200)
	_check(ok, "summary after the win")
	if ok:
		var ls := (_d.screen as RunSummaryScreen).lines()
		var opened := false
		for l in ls:
			opened = opened or l.begins_with("Открыт виток 1:")
		_check(opened, "summary names the opened виток: %s" % [ls])
		_check(Legacy.fern(game.meta) == 12, "first win banks 12 Жар-цвет: %d" % Legacy.fern(game.meta))
		await _frames(30)
		await _shot("legacy-summary-win.png")
		(_d.screen as RunSummaryScreen).close()
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null, 300)
	_check(ok, "the base opens after the summary")
	if not ok:
		_finish()
		return
	var b := _d.base
	var oak: Station = null
	for s in b.stations:
		if s.id() == "oak":
			oak = s
	_check(oak != null, "the tree stands in the yard after a win")
	if oak == null:
		_finish()
		return
	_w.player.scripted = true
	_w.player.position.x = oak.position.x - 40.0
	_w.cam.reset_smoothing()
	await _frames(30)
	await _shot("legacy-base-tree.png")
	game.meta.embers = 5000
	b.use("oak")
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 60)
	_check(ok, "the tree menu opens")
	if ok:
		await _frames(4)
		await _shot("legacy-tree-menu.png")
		(b.screen as ShopScreen).pick(0)
		ok = await _wait(func() -> bool: return b.screen is ShopScreen and (b.screen as ShopScreen).title.ends_with("Корни"), 60)
		_check(ok, "Корни opens from the branch list")
	if ok:
		var sh := b.screen as ShopScreen
		sh.pick(0)
		_check(Legacy.rank(game.meta, "root_hp") == 1 and Legacy.fern(game.meta) == 9 and game.meta.embers == 4850, "«Сок корня» 1: fern %d, embers %d" % [Legacy.fern(game.meta), game.meta.embers])
		sh.alt(0)
		_check(Legacy.is_off(game.meta, "root_hp") and not Legacy.fx.has("hero_hp"), "«Сок корня» switched off")
		sh.alt(0)
		_check(not Legacy.is_off(game.meta, "root_hp") and is_equal_approx(Legacy.max_hp(), Tune.f("player_hp") + 15.0), "back on: max hp %d" % roundi(Legacy.max_hp()))
		sh.pick(2)  # Запасливый род
		sh.sel = 3
		sh.queue_redraw()
		await _frames(4)
		await _shot("legacy-tree-roots.png")
		sh.close()
		await _frames(4)
		if b.screen is ShopScreen:
			(b.screen as ShopScreen).close()
		await _frames(3)
	# the Пророк's виток list: open up to виток 4 to show several laws
	(Navi.state(game.meta))["max"] = 4
	b.screen = null
	b._open_menu("navi")
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 30)
	_check(ok, "the Пророк opens «Виток Нави»")
	if ok:
		var nv := b.screen as ShopScreen
		_check(nv.rows.size() == 6, "витки 0..4 listed and the next one shown: %d" % nv.rows.size())
		nv.pick(2)
		_check(Navi.picked(game.meta) == 2 and Navi.level == 2, "виток 2 picked: Navi.level %d" % Navi.level)
		nv.sel = 2
		nv.queue_redraw()
		await _frames(4)
		await _shot("legacy-prophet-vitki.png")
		nv.close()
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("legacy-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
