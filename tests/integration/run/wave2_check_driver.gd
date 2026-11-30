## Scripted look check of wave 2 (redesign-plan С-7, С-14, С-10, Б-6). In a
## single legacy room: the Доли cards (fates.png), a rune offer with the
## «против Кикиморы» marks (weakness-cards.png), the Коробейник with the Удаль
## counter under the amulet ring (peddler-udal.png) and his goods
## (peddler-shop.png). Started by world.gd with `-- --wave2-check=<dir>`.
extends Node

var out_dir: String = "user://wave2_check"
var _main: World
## QA-03: OK / FAIL lines for the log run_checks.sh reads.
var _lines: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[wave2-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

## Writes wave2-check-log.txt, lets freed screens settle, quits (QA-03).
func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("wave2-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	for i in 10:
		await get_tree().process_frame
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _close(scr: Control) -> void:
	scr.queue_free()
	get_tree().paused = false
	await _frames(2)

func _run() -> void:
	await _frames(3)
	for n in _main.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var p: Player = _main.player
	p.scripted = true
	p.position = Vector2(900.0, Tune.f("ground_y"))
	_main.cam.reset_smoothing()
	# 1. Доли.
	var tbl := FateRules.table()
	var fs := FateScreen.new()
	fs.tbl = tbl
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	fs.ids = FateRules.deal(rng, tbl)
	_main.show_screen(fs, 25)
	await _frames(12)
	_note("fates %s, M_fate %s" % [fs.ids, fs.ids.map(func(i: String) -> float: return FateRules.m_fate([i], tbl))])
	_ok(fs.ids.size() == 3, "three fates dealt")
	await _shot("fates.png")
	await _close(fs)
	# 2. Weakness marks on a rune offer.
	BossWeakRules.target = "kikimora"
	var ro := _main.open_rune_offer("dazhbog")
	await _frames(12)
	_note("offer %s marks %s" % [ro.ids, ro.ids.map(func(i: String) -> String: return BossWeakRules.mark(BossWeakRules.rune_tags(_main.build.row(i)), "kikimora", BossWeakRules.table()))])
	_ok(ro.ids.size() > 0 and ro.ids.all(func(i: String) -> bool: return BossWeakRules.mark(BossWeakRules.rune_tags(_main.build.row(i)), "kikimora", BossWeakRules.table()) != ""), "every card shows its weakness mark")
	await _shot("weakness-cards.png")
	await _close(ro)
	# 3. Коробейник + Удаль.
	var ped := Peddler.new()
	ped.world = _main
	ped.position = Vector2(1060.0, Tune.f("ground_y"))
	_main.add_child(ped)
	p.position.x = 1000.0
	_main.cam.reset_smoothing()
	var udal_on := UdalRules.cfg(Tune.data)
	udal_on["enabled"] = true  # Удаль ships off (ТЗ «Что вырезать»); the shot shows the flag-on line
	p.amulet.udal_text = UdalRules.hud({ "n": 7.0, "got": [0] }, udal_on, 2.0)
	await _frames(20)
	await _shot("peddler-udal.png")
	var ptbl := PeddlerRules.table()
	rng.seed = 11
	var goods := PeddlerRules.pick_goods(rng, ptbl)
	var shop := ShopScreen.new()
	shop.title = "Коробейник — товар с подвохом"
	shop.bank_fn = func() -> String: return "Угли забега 120"
	shop.rows_fn = func() -> Array: return goods.map(func(id: String) -> Dictionary: return PeddlerRules.row_of(id, 2, 120, [], true, ptbl))
	_main.show_screen(shop, 25)
	await _frames(12)
	_note("goods %s" % [goods])
	_ok(goods.size() == 3, "Коробейник lays out three goods")
	await _shot("peddler-shop.png")
	_finish()
