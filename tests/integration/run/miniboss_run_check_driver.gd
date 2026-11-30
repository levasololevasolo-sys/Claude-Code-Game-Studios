## Mini-boss run check (redesign-plan БС-1, design/gdd/mini-boss-rewards.md):
## a real run on the graph-mode Swamp (seed 7007, the save's second run).
## Checks the dangerous door shows on one fork with its red sign, that going
## through it puts Водяной into the trail's arena, that he wakes with his
## poster, falls and kneels, that the trophy lies where he fell and Ждан takes
## it (RunState.trophies), that the Печать is on the save (MetaState.hosts,
## story flag), that the trail's shrine pays «Хозяйская доля» with the first
## kill bonus, and that the lair boss (Кикимора) is armed by the trophy:
## badge on the bar, Надлом at break_start, weakness from phase 1, boss mods.
## Saves <out_dir>/mbrun-door.png, mbrun-boss.png, mbrun-trophy.png,
## mbrun-lair.png and mbrun-check-log.txt. Started by world.gd with
## `-- --mbrun-check=<dir>`; run it with `--fresh --save=user://mb_save.json`.
extends Node

const SEED: int = 7007

var out_dir: String = "user://mbrun_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	RunDirector.level_seed_override = SEED
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[mbrun-check] ", s)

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
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame
	return cond.call()

func _frames(n: int) -> void:
	for i in n:
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("mbrun-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok, "the Swamp is one graph level")
	if not ok:
		_finish()
		return
	var fl := _d.flow
	var slot := _d.mb_slot
	_check(slot.x >= 0, "a dangerous door is planned: fork %d gate %d" % [slot.x + 1, slot.y + 1])
	if slot.x < 0:
		_finish()
		return
	var fork: Dictionary = _d.level.forks[slot.x]
	_tp(_w.level_room.room_rect(int(fork.room)).get_center())
	ok = await _wait(func() -> bool: return fl.gates_set(slot.x), 200)
	var cross_ok := true
	var n_mb := 0
	for g: Dictionary in fl.forks[slot.x].gates:
		if String(g.info.get("type", "")) == MiniBossRules.TYPE:
			n_mb += 1
		if String(g.info.get("type", "")) == CrossroadsRules.TYPE:
			cross_ok = false
	var gate: Dictionary = fl.forks[slot.x].gates[slot.y]
	_check(ok and String(gate.info.get("type", "")) == MiniBossRules.TYPE and n_mb == 1, "fork %d shows one dangerous door «%s»" % [slot.x + 1, (gate.door as Door).label()])
	_check(cross_ok, "no Перекрёсток door in the same fork")
	_check(_d.run.tier in _d.run.mb_tiers, "the door is spent for this location")
	_tp((gate.door as Door).position + Vector2(-90, 0))
	await _frames(20)
	await _shot("mbrun-door.png")
	fl.choose(slot.x, slot.y)
	await _frames(5)
	var mb := _d.miniboss
	_check(mb != null and is_instance_valid(mb) and mb.mb_id == "vodyanoy", "Водяной waits behind the door")
	if mb == null:
		_finish()
		return
	_tp(mb.position + Vector2(-300, 0))
	ok = await _wait(func() -> bool: return not mb.asleep and mb.introduced, 300)
	_check(ok, "he wakes with his intro (poster %s)" % mb.poster_on)
	await _wait(func() -> bool: return mb.poster_t <= 0.0, 400)
	await _wait(func() -> bool: return mb.is_winding(), 400)
	await _frames(10)
	await _shot("mbrun-boss.png")
	var embers0 := _d.run.embers
	mb.hurt(Hit.make(Hit.Kind.STRIKE, mb.hp + 10.0, mb.position.x - 10.0, 0.0))
	await _frames(10)
	_check(mb.dead, "he kneels at 0 hp")
	_check("vodyanoy" in _d.game.meta.hosts and _d.game.meta.story.flags.has("host_vodyanoy"), "the Печать is on the save at the kill")
	var tp: TrophyPickup = null
	for c in _w.get_children():
		if c is TrophyPickup:
			tp = c
	_check(tp != null and tp.mb_id == "vodyanoy" and not tp.choice, "the trophy lies where he fell (no choice before all five)")
	if tp:
		_tp(Vector2(tp.position.x - 60.0, tp.position.y))
		await _frames(20)
		await _shot("mbrun-trophy.png")
		tp.take(0)
	_check(not TrophyRules.held_entry(_d.run.trophies, "vodyanoy").is_empty(), "Ждан holds «Ключ-родник» (%s)" % [_d.run.trophies])
	# the trail's shrine pays the share
	var tr: Dictionary = _d.level.forks[slot.x].trails[slot.y]
	var si := (_d.level.shrines as Array).find(int(tr.shrine))
	await _wait(func() -> bool: return not BossFinisher.busy(get_tree()), 900)
	var want := TrophyRules.reward(true, Tune.table(MiniBossRules.TABLE).reward, Difficulty.embers_mult())
	_d._on_shrine(si)
	await _frames(5)
	_check(_d.run.embers - embers0 == int(want.embers), "Хозяйская доля: +%d embers (want %d, first kill)" % [_d.run.embers - embers0, int(want.embers)])
	if _d.screen:
		_d.screen.queue_free()
	await _frames(5)
	# the lair: Кикимора armed by the trophy
	_d.phase = "level"
	_d._on_lair_door()
	ok = await _wait(func() -> bool: return _first_boss() != null, 300)
	var lb := _first_boss()
	_check(lb != null and lb.trophy_name != "", "the lair boss shows the trophy «%s» on her bar" % (lb.trophy_name if lb else ""))
	if lb:
		_check(lb.weak_from == 1, "weakness label from phase 1")
		_check(lb.break_meter() != null and lb.break_meter().fill >= 0.35 - 0.001, "Надлом starts at %.2f" % (lb.break_meter().fill if lb.break_meter() else -1.0))
		_check(is_equal_approx(lb.stat("water_slow"), 0.85) and is_equal_approx(lb.stat("water_dps"), 0.0), "Ключ-родник: her water slows 0.85, no dps")
		_check(lb.stat("p2_mark_t") > float(Tune.table("bosses").kikimora.p2_mark_t), "the grab warning is longer (%.2f)" % lb.stat("p2_mark_t"))
		_tp(lb.position + Vector2(-420, 0))
		await _wait(func() -> bool: return lb.introduced and lb.poster_t <= 0.0, 500)
		await _frames(20)
		await _shot("mbrun-lair.png")
	_finish()

func _first_boss() -> LairBoss:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is LairBoss and not e is MiniBoss:
			return e
	return null
