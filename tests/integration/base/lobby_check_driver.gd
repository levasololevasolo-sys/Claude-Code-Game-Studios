## Scripted look at the base yard «Застава» (lobby fix 2026-11-30): gets to the
## base the way a player does after a death, shoots the yard at play zoom in
## segments, then each NPC's dialogue box with its portrait (100% and 150% text)
## and one real talk through Base.use. Saves PNGs and lobby-check-log.txt to
## <out_dir>. Started by world.gd with `-- --lobby-check=<dir>`; run it with
## `--fresh --save=user://lobby_check_save.json`.
extends Node

var out_dir: String = "user://lobby_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

const NPCS: Array[String] = ["dolya", "bayun", "chur", "morena", "sova", "potap", "prorok", "ofenya"]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[lobby-check] ", s)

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

func _station_x(id: String) -> float:
	for s in _d.base.stations:
		if s.id() == id:
			return s.position.x
	return 0.0

func _close_all() -> void:
	for i in 80:
		if _d.base.screen == null and _d.base.story == null and not _d.base._talking:
			return
		if _d.base.screen and _d.base.screen.has_method("close"):
			_d.base.screen.call("close")
		else:
			await _press(KEY_ENTER)
		await _frames(6)

## A dialogue box of `npc` built the way Base._npc_box builds it.
func _box_of(npc: String, text: String, opts: PackedStringArray = PackedStringArray()) -> DialogueBox:
	var st := _d.base._station(npc)
	var box := DialogueBox.new()
	box.speaker = String(st.row.get("name", npc)) if st else npc
	box.text = text
	box.options = opts
	box.portrait = NpcPortrait.for_npc(npc)
	if st:
		st.set_talking(true)
	_d.base._show(box)
	return box

## A choice box of Пряха (the Мокошь offer layout: line, two buttons, hint).
func _choice(suffix: String) -> void:
	await _walk_to(_station_x("dolya") - 120.0)
	_w.cam.reset_smoothing()
	await _frames(8)
	var box := _box_of("dolya", "Тяну. Не упирайся.", PackedStringArray(["Остаться", "Уйти"]))
	await _frames(6)
	await _shot("dialogue-choice%s.png" % suffix)
	box.close()
	_d.base._station("dolya").set_talking(false)
	_d.base.screen = null
	await _frames(4)

func _portraits(suffix: String) -> void:
	for npc in NPCS:
		if _d.base._station(npc) == null:
			_note("no station %s" % npc)
			continue
		await _walk_to(_station_x(npc) - 120.0)
		_w.cam.reset_smoothing()
		await _frames(8)
		var box := _box_of(npc, "Мур... Голова у нечисти — слабое место. Целься по ней — и швыряй её подальше, пока не опомнилась.")
		await _frames(6)
		await _shot("dialogue-%s%s.png" % [npc, suffix])
		box.close()
		var st := _d.base._station(npc)
		if st:
			st.set_talking(false)
		_d.base.screen = null
		await _frames(4)

func _run() -> void:
	_d = _w.director
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
		await _frames(5)
		_d.run.killer_id = "crawler"
		# a boss already beaten opens the late stations (Пророк, Офеня), so every NPC is looked at
		if _d.game.meta.bosses.is_empty():
			_d.game.meta.bosses = { "kikimora": 1 }
		_d.finish("dead")
		ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 200)
		await _frames(30)
		(_d.screen as RunSummaryScreen).close()
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null and _d.base.planned, 900)
	_check(ok, "the base opens")
	if not ok:
		_finish()
		return
	await _frames(60)
	await _close_all()
	# the first view, as the player lands in the yard
	await _frames(30)
	await _shot("yard-arrival.png")
	var w := float(Tune.table("base").get("width", 2700))
	var xs := [300.0, 760.0, 1240.0, 1720.0, 2200.0, w - 300.0]
	for i in xs.size():
		await _walk_to(xs[i])
		_w.cam.reset_smoothing()
		await _frames(20)
		await _shot("yard-%d.png" % i)
	# overview
	await _walk_to(1350.0)
	var zoom := _w.cam.zoom
	_w.cam.zoom = Vector2.ONE * 0.72
	_w.cam.limit_left = -200
	_w.cam.reset_smoothing()
	await _frames(6)
	await _shot("yard-overview.png")
	_w.cam.zoom = zoom
	_w.cam.limit_left = 0
	# one real talk: Кот Баюн through Base.use (the station plate must not show under the box)
	await _walk_to(_station_x("bayun") - 120.0)
	_d.base.use("bayun")
	ok = await _wait(func() -> bool: return _d.base.screen is DialogueBox, 60)
	_check(ok, "Баюн's dialogue opens through Base.use")
	await _frames(8)
	await _shot("dialogue-bayun-real.png")
	await _close_all()
	await _portraits("")
	await _choice("")
	GameSettings.text_mult = 1.5
	UiFont.rescale_tree(get_tree().root)
	await _frames(4)
	await _walk_to(760.0)
	_w.cam.reset_smoothing()
	await _frames(20)
	await _shot("yard-150.png")
	await _portraits("-150")
	await _choice("-150")
	_finish()

func _finish() -> void:
	_note("lobby check done: %d fail(s)" % _fail)
	var f := FileAccess.open(out_dir.path_join("lobby-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
