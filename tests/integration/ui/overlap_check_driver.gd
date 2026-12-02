## Build check 2026-12-02 (b77e462b), three interface overlaps on the owner's PC:
##   1. HUD: the amulet meter's «L — Вспышка» line lay over the loot line
##      («Болотное железо N»);
##   2. main menu: the control hint lay over «Выйти»;
##   3. after a death, the base kept the dead run's «Сияние» rune: its light ring
##      around the hero and its medallion on the build bar.
## Started by world.gd with `-- --overlap-check=<dir>` (a check run, no menu).
## Writes overlap-check-log.txt and screenshots; FAIL lines on overlaps.
extends Node

var out_dir: String = "user://overlap_check"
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
	print("[overlap-check] ", s)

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

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _press(key: Key) -> void:
	var k := InputEventKey.new()
	k.keycode = key
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().process_frame
	var u := InputEventKey.new()
	u.keycode = key
	Input.parse_input_event(u)
	await get_tree().process_frame

## Screen rect (1080p px) of the amulet meter's text lines, both shown.
func _meter_rect() -> Rect2:
	var a := _w.amulet_hud
	return Rect2(a.position + AmuletHud.text_box().position, AmuletHud.text_box().size)

## Screen rect of the loot line's first entry.
func _loot_rect() -> Rect2:
	var r := _w.run_hud
	return Rect2(r.position + RunHud.text_box().position, RunHud.text_box().size)

func _hud(tag: String) -> void:
	var p := _w.player
	p.shield = 0.0
	p.amulet.charge = p.amulet.ready_at()  # the meter's «L — Вспышка» line shows
	_d.run.embers = 12
	_d.run.res = { "gears": 5 }  # «Болотное железо 5»
	await _frames(40)
	var m := _meter_rect()
	var l := _loot_rect()
	_note("%s: meter text %s, loot line %s" % [tag, m, l])
	_check(m.end.y <= l.position.y, "%s: «Вспышка» clears the loot line" % tag)
	await _shot("hud-%s.png" % tag)

func _menu() -> void:
	var filled := func(i: int) -> Dictionary:
		return { "runs": 12 + i, "embers": 340, "difficulty": "" }
	var mm := MainMenu.new()
	mm.summary_of = filled
	mm.last = 1
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	layer.add_child(mm)
	await _frames(20)
	var hint := mm._hint.get_global_rect()
	var worst := 0.0
	for c in mm._box.get_children():
		if c is Button:
			var r := (c as Button).get_global_rect()
			_note("menu: «%s» %s" % [(c as Button).text, r])
			if r.intersects(hint):
				worst = maxf(worst, r.intersection(hint).size.y)
	_note("menu: hint %s" % hint)
	_check(worst == 0.0, "main menu: the hint clears every button")
	_check(hint.end.y <= 1080.0, "main menu: the hint stays on screen")
	await _shot("menu-main.png")
	layer.queue_free()
	await _frames(2)

func _run() -> void:
	_d = _w.director
	# a run with a rune in every slot, «Сияние» included
	var ok := await _wait(func() -> bool: return _d.run != null and _w.player != null)
	_check(ok, "the run starts")
	if _d.screen != null and _d.screen.has_method("take"):
		_d.screen.call("take", 0)
	await _frames(10)
	_w.build.slots["aura"] = "perun_a"
	_w.build.slots["strike"] = "perun_s"
	await _hud("text-100")
	GameSettings.text_mult = GameSettings.TEXT_SCALES[GameSettings.TEXT_SCALES.size() - 1]
	_w._place_text_hud()  # what the Settings «changed» signal does in the game
	await _hud("text-150")
	var wr := Rect2(_w.weapon_hud.position, Vector2(10, 10))
	_check(wr.position.x >= _meter_rect().end.x, "text-150: the weapon panel clears the «Вспышка» lines")
	GameSettings.text_mult = 1.0
	_w._place_text_hud()
	await _menu()
	# --- death -> the base
	_d.run.killer_id = "crawler"
	_d.finish("dead")
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 300)
	_check(ok, "the summary opens")
	await _frames(10)
	for i in 20:
		if not (_d.screen is RunSummaryScreen):
			break
		await _press(KEY_ENTER)
		await _frames(5)
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null, 900)
	_check(ok, "the base after the death")
	await _frames(60)
	var runes := 0
	for s: String in _w.build.slots:
		if String(_w.build.slots[s]) != "":
			runes += 1
	_check(runes == 0, "the base: no rune of the dead run (%d left)" % runes)
	_check(_w.player.build == _w.build, "the base: the hero holds the base build")
	_check(LightAura.active_ids(_w.build).is_empty(), "the base: no «Сияние» light ring")
	await _shot("base-after-death.png")
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("overlap-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	get_tree().quit(1 if _fail > 0 else 0)
