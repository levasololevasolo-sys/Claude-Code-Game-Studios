## Scripted check of the found NPCs (rescue.json, owner 2026-12-01) on a fresh
## save with the rule on (`--rescue`): the run reaches the swamp's first trail
## shrine and Потап's MeetingScreen opens before its reward (rescue-potap.png),
## the flag is set; the hero dies and lands in a yard with only the Пряха, the
## Капище and Потап (yard-*.png, the cat and Сова not yet there), and Потап's
## own first line is the one picked for him (dialogue-potap.png).
## Started by world.gd with `-- --rescue-check=<dir> --rescue`.
extends Node

var out_dir: String = "user://rescue_check"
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
	print("[rescue-check] ", s)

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

## Closes whatever screen the director shows (option 0 / close / Enter) until none is left.
func _clear_screens() -> void:
	for i in 60:
		var s: Control = _d.screen
		if s == null or not is_instance_valid(s):
			return
		if s is RuneOfferScreen:
			(s as RuneOfferScreen).take(0)
		elif s is MeetingScreen:
			(s as MeetingScreen).take(0)
		elif s.has_method("close"):
			s.call("close")
		else:
			s.queue_free()
		await _frames(6)

func _station_ids() -> Array:
	var out: Array = []
	for s in _d.base.stations:
		out.append(s.id())
	return out

func _run() -> void:
	_d = _w.director
	var m: MetaState = _d.game.meta
	await _wait(func() -> bool: return _d.screen != null, 300)
	await _clear_screens()
	_check(RescueRules.enforce, "the rule is on under --rescue")
	_check(m.runs == 0 and not m.story.flags.has("found_potap"), "a fresh save has not met Потап")
	_check(String(_d._loc().get("land", "")) == "swamp", "the first location is the swamp")
	# the first trail's shrine of the swamp (graph mode: room_k = fork + 2)
	_d.run.room_k = 2
	_d.run.reward = { "type": "loot", "god": "" }
	_d._collect()
	var ok := await _wait(func() -> bool: return _d.screen is MeetingScreen, 120)
	_check(ok, "Потап's meeting opens at the swamp's room 2 shrine")
	await _frames(20)
	await _shot("rescue-potap.png")
	_check(m.story.flags.has("found_potap"), "Потап is marked found")
	if ok:
		(_d.screen as MeetingScreen).take(0)
	await _frames(10)
	await _clear_screens()
	# the shrine at room 3 has the cat; skip it, die, go home
	_d.run.killer_id = "crawler"
	_d.finish("dead")
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 300)
	await _frames(20)
	if ok:
		(_d.screen as RunSummaryScreen).close()
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null and _d.base.planned, 900)
	_check(ok, "the base opens")
	if not ok:
		_finish()
		return
	var ids := _station_ids()
	_note("stations: %s" % [ids])
	_check("dolya" in ids and "chur" in ids and "gate" in ids, "the Пряха, the Капище and the gate stand")
	_check("potap" in ids, "Потап moved to the Застава")
	for id in ["bayun", "sova", "prorok", "ofenya"]:
		_check(not id in ids, "%s is not in the yard yet" % id)
	var line := String((_d.base.picked.get("potap", {}) as Dictionary).get("id", ""))
	_check(line == "potap_first", "Потап's own first line is picked: %s" % line)
	await _frames(60)
	for i in 40:
		if _d.base.screen == null and _d.base.story == null:
			break
		if _d.base.screen and _d.base.screen.has_method("close"):
			_d.base.screen.call("close")
		await _frames(6)
	var w := float(Tune.table("base").get("width", 2700))
	var xs := [400.0, 1000.0, 1800.0, w - 400.0]
	for i in xs.size():
		await _walk_to(xs[i])
		_w.cam.reset_smoothing()
		await _frames(20)
		await _shot("yard-%d.png" % i)
	var px := 0.0
	for s in _d.base.stations:
		if s.id() == "potap":
			px = s.position.x
	await _walk_to(px - 120.0)
	_w.cam.reset_smoothing()
	_d.base.use("potap")
	ok = await _wait(func() -> bool: return _d.base.screen is DialogueBox, 90)
	_check(ok, "Потап talks")
	await _frames(10)
	await _shot("dialogue-potap.png")
	_check(m.story.said.has("potap_first"), "potap_first is recorded as said")
	_finish()

func _finish() -> void:
	_note("rescue check done: %d fail(s)" % _fail)
	var f := FileAccess.open(out_dir.path_join("rescue-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
