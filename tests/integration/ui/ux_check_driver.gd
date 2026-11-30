## ux-designer ТЗ UX-2 / UX-3 / UX-7 / UX-8 look check (and QA-09 BUG-0006).
## Run on a fresh save with the onboarding gate on:
##   -- --ux-check=<dir> --unlock-flow --save=user://<name>.json --fresh
## Sequence: rune offer over a weapon drop (modal/rune-offer-clean) -> the first
## run's HUD at 0 s (firstrun/00s) -> the first ember (after-ember) -> room 2
## (room2: the timer and its hint) -> three fork doors (doors/fork-3) and a door
## 20 px from the frame edge (door-edge) -> the god choice (modal/god-choice-
## clean) -> death and the summary (modal/summary-clean) -> the base's first
## visit (base/first-visit) -> after Пряха (after-pryakha) -> run 2 (firstrun/
## run2-start). Writes ux-check-log.txt; FAIL lines on broken expectations.
extends Node

var out_dir: String = "user://ux_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	for sub in ["firstrun", "base", "doors", "modal"]:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(sub))
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[ux-check] ", s)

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

## A weapon drop right by the hero (a world hint that must hide under modals).
func _drop() -> WeaponDrop:
	var wd := WeaponDrop.new()
	wd.world = _w
	wd.weapon = Weapon.from_dict({ "id": "blade", "q": 2 })
	wd.position = _w.player.position + Vector2(60, 0)
	_w.add_child(wd)
	return wd

func _clear_build() -> void:
	var b := _w.player.build
	for s: String in b.slots:
		b.slots[s] = ""

func _door(x: float, info: Dictionary) -> Door:
	var d := Door.new()
	d.info = info
	d.position = Vector2(x, _w.player.position.y)
	_w.add_child(d)
	return d

func _walk_to(x: float) -> void:
	var p := _w.player
	p.scripted = true
	for i in 900:
		var dx := x - p.position.x
		if absf(dx) < 30.0:
			break
		p.fake = { "move_right": dx > 0.0, "move_left": dx < 0.0 }
		await get_tree().physics_frame
	p.fake = {}
	p.scripted = false

func _base_marks() -> Dictionary:
	var out := {}
	for s in _d.base.stations:
		if s.news_mark != "":
			out[s.id()] = s.news_mark
	return out

func _close_dialogue() -> void:
	for i in 60:
		if _d.base.screen == null and not _d.base._talking:
			return
		await _press(KEY_ENTER)
		await _frames(4)

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	_check(ok, "the start rune offer opens")
	_check(UnlockFlow.enforce and UnlockFlow.runs == 0, "the onboarding gate is on, run 0")
	var wd := _drop()
	await _frames(10)
	_check(UiState.modal_open, "UiState.modal_open under the rune offer")
	await _shot("modal/rune-offer-clean.png")
	(_d.screen as RuneOfferScreen).take(0)
	await _frames(5)
	_check(not UiState.modal_open, "the flag drops when the offer closes")
	wd.queue_free()
	_clear_build()  # a real first run has no rune yet (the offer comes after kills)
	_w.player.shield = 0.0
	_d.run.embers = 0
	await _frames(30)
	await _shot("firstrun/00s.png")
	_d.run.embers += 3
	await _frames(6)
	await _shot("firstrun/after-ember.png")
	await _frames(30)
	var fl := _w.level_flow()
	if fl and fl.level.rooms.size() > 1:
		var r: Dictionary = fl.level.rooms[1]
		_w.player.position = fl.lr.cell_floor(Vector2i(int(r.x) * fl.lr.mw + 8, int(r.y) * fl.lr.mh + 7))
		# the timer hint lasts timer_hint_s of real time; xvfb's software GL runs ~10 fps
		await _wait(func() -> bool: return fl.cur_room == 1, 60)
		await _frames(3)
		_check(fl.cur_room == 1, "the hero is in room 2")
		for h in get_tree().get_nodes_in_group(RoosterHut.GROUP):
			h._shown_t = minf(h._shown_t, 0.5)  # software GL: frames are slow, show the hint's first second
			h._hud.queue_redraw()
			_note("rooster: rooms seen %d, hint shown %.2f s, staged %s, flag %s" % [h._rooms_seen.size(), h._shown_t, HudReveal.staged(), HudReveal.flags().has("hint_rooster")])
	await _shot("firstrun/room2.png")
	# --- doors
	var p := _w.player
	p.scripted = true
	var doors: Array[Door] = []
	var gods := ["perun", "mokosh", "veles"]
	for i in 3:
		doors.append(_door(p.position.x - 150.0 + i * 150.0, { "type": "god", "god": gods[i] }))
	doors[1].near = true
	await _frames(20)
	await _shot("doors/fork-3.png")
	for d in doors:
		d.queue_free()
	await _frames(2)
	var inv := p.get_global_transform_with_canvas().affine_inverse()
	var ex := p.to_global(inv * Vector2(20, 0)).x  # 20 px from the frame's left edge
	var de := _door(ex, { "type": "god", "god": "perun" })
	await _frames(20)
	var sx := de.get_global_transform_with_canvas().origin.x
	_note("edge door at screen x %.0f" % sx)
	await _shot("doors/door-edge.png")
	de.queue_free()
	p.scripted = false
	# --- god choice
	wd = _drop()
	await _frames(5)
	_d._lair_choice()
	ok = await _wait(func() -> bool: return _d.screen is GodChoiceScreen, 200)
	_check(ok, "the god choice opens")
	await _frames(20)
	_check(UiState.modal_open, "UiState.modal_open under the god choice")
	await _shot("modal/god-choice-clean.png")
	(_d.screen as GodChoiceScreen).take(0)
	await _frames(5)
	ok = await _wait(func() -> bool: return _d.screen is RuneOfferScreen, 200)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	await _frames(10)
	# --- summary
	_d.run.killer_id = "crawler"
	_d.finish("dead")
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 300)
	_check(ok, "the summary opens")
	await _frames(30)
	await _shot("modal/summary-clean.png")
	if is_instance_valid(wd):
		wd.queue_free()
	for i in 20:  # close it the player's way (Enter: «на заставу»)
		if not (_d.screen is RunSummaryScreen):
			break
		await _press(KEY_ENTER)
		await _frames(5)
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null and _d.base.planned, 900)
	_check(ok, "the base after the summary")
	await _frames(60)
	var m := _base_marks()
	_note("base marks: %s" % m)
	_check(m.values().count("focus") == 1, "exactly one «!» on the first visit")
	var px := 0.0
	for s in _d.base.stations:
		if s.id() == "dolya":
			px = s.position.x
	await _walk_to(px - 260.0)
	# the base fades in after the summary; wait for it and for any story scene
	await _wait(func() -> bool: return _d.base.story == null and _d.base.screen == null, 900)
	await _frames(150)
	_note("base view: darkness %s, cam %s, hero %s, modal %d, scene %s" % [
		(_w.darkness.base if _w.darkness else -9.0), (_w.cam.get_screen_center_position() if _w.cam else Vector2.ZERO),
		_w.player.position, get_tree().get_nodes_in_group("modal_screens").size(), is_instance_valid(_w.scene_node)])
	for c in _w.get_children():
		if c is CanvasLayer:
			_note("  layer %s %d visible %s kids %s" % [c.name, (c as CanvasLayer).layer, (c as CanvasLayer).visible, c.get_children().map(func(k: Node) -> String: return k.get_class() + ":" + String(k.name))])
	await _shot("base/first-visit.png")
	_d.base.use("dolya")
	await _frames(10)
	await _close_dialogue()
	await _frames(10)
	# Кудель Пряхи (ТЗ-LO-01): after a run her talk ends in her menu; close it.
	if _d.base.screen is ShopScreen:
		(_d.base.screen as ShopScreen).close()
	await _frames(30)
	m = _base_marks()
	_note("base marks after Пряха: %s" % m)
	_check(String(m.get("bayun", "")) == "focus" or (m.values().count("focus") == 1 and not m.has("dolya")), "the «!» moved on after Пряха")
	await _shot("base/after-pryakha.png")
	_d.base.use("gate")
	ok = await _wait(func() -> bool: return _d.run != null and _d.phase != "base", 900)
	_check(ok, "run 2 starts")
	for i in 60:
		if _d.screen is RuneOfferScreen:
			(_d.screen as RuneOfferScreen).take(0)
		elif _d.screen != null and _d.screen.has_method("take"):
			_d.screen.call("take", 0)
		await _frames(5)
		if _d.screen == null:
			break
	await _frames(20)
	_check(UnlockFlow.runs == 1, "run 2 counts one finished run")
	await _shot("firstrun/run2-start.png")
	await _frames(400)
	await _shot("firstrun/run2-omen-folded.png")
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("ux-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().quit(1 if _fail > 0 else 0)
