## Scripted loot check (design/gdd/loot-and-chests.md AC 5-10). Plays a fresh
## run into the Swamp level, lays one chest of every look (plain, sturdy,
## ornate, cache) on the hero's floor and checks: the grade shows before
## opening, opening shakes first and gives the loot only at the pop, the loot
## bursts out as motes that reach the hero, the embers of an ordinary chest are
## the grade share of chest_embers, weapons on the floor have a rarity beam and
## light the darkness, a kill sends its embers to the hero.
## Saves <out_dir>/loot-chests-surface.png (closed chests under the moon),
## loot-chests-cave.png (the same, underground darkness), loot-chest-shake.png,
## loot-chest-flash.png, loot-chest-motes.png, loot-chest-popup.png,
## loot-weapons-cave.png (c / r / e / l beams in the dark), loot-kill.png and
## loot-check-log.txt.
## Started by world.gd with `-- --loot-check=<dir> --fresh --save=user://loot.json`.
extends Node

var out_dir: String = "user://loot_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	RunDirector.level_seed_override = 7007
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[loot-check] ", s)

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

func _secs(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()

## A flat run of floor from the hero: x positions of `n` spots `dx` apart on the
## hero's floor (each within 4 px of the start floor).
func _floor_spots(n: int, dx: float) -> Array[Vector2]:
	var lr := _w.level_room
	var p := _w.player
	var y0 := p.position.y
	var out: Array[Vector2] = []
	for dir: float in [1.0, -1.0]:
		out.clear()
		for i in n:
			var x := p.position.x + dir * (110.0 + i * dx)
			var fy := lr.floor_below(Vector2(x, y0 - 30.0))
			if absf(fy - y0) > 4.0:
				break
			out.append(Vector2(x, fy))
		if out.size() == n:
			return out
	return out

func _kill_all() -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not e.prop and e.position.distance_to(_w.player.position) < 1400.0:
			e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, e.position.x, 0.0))

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok, "the run reaches the Swamp level")
	if not ok:
		_finish()
		return
	var p := _w.player
	p.scripted = true
	p.inv = 1.0e6
	await _frames(20)
	# Find a room with a long flat floor for 4 chests.
	var spots := _floor_spots(4, 150.0)
	var tries := 0
	var lr := _w.level_room
	while spots.size() < 4 and tries < (lr.level.rooms as Array).size():
		var r := lr.room_rect(tries)
		_tp(Vector2(r.position.x + 80.0, lr.floor_below(Vector2(r.position.x + 80.0, r.position.y + 40.0))))
		await _frames(2)
		spots = _floor_spots(4, 150.0)
		tries += 1
	_check(spots.size() == 4, "found a floor for 4 chests (room try %d)" % tries)
	if spots.size() < 4:
		_finish()
		return
	_kill_all()
	await _secs(1.5)
	var looks := [["plain", false], ["sturdy", false], ["ornate", false], ["", true]]
	var chests: Array[Chest] = []
	for i in 4:
		var c := Chest.new()
		c.world = _w
		c.rich = bool(looks[i][1])
		if String(looks[i][0]) != "":
			c.grade = String(looks[i][0])
		c.position = spots[i]
		_w.add_child(c)
		chests.append(c)
	_check(chests[0].look_key() == "plain" and chests[1].look_key() == "sturdy" and chests[2].look_key() == "ornate" and chests[3].look_key() == "cache", "every chest look is set before opening")
	_check(chests[1].title() == "Окованный сундук" and chests[2].title() == "Узорчатый сундук", "grade names: %s, %s" % [chests[1].title(), chests[2].title()])
	var mid := (spots[0] + spots[3]) * 0.5
	_tp(Vector2(spots[1].x + 40.0, spots[1].y))
	await _frames(1)
	_w.cam.position = mid
	await _frames(30)
	_w.darkness.force_surface = 1
	await _secs(1.2)
	await _shot("loot-chests-surface.png")
	_w.darkness.force_surface = 0
	await _secs(1.4)
	await _shot("loot-chests-cave.png")
	# Open the sturdy chest: shake first, loot at the pop.
	var c := chests[1]
	var e0 := _d.run.embers
	var r0 := int(_d.run.res.get("gears", 0))
	c.open()
	await _secs(0.25)
	_check(c.is_open and not c.looted and _d.run.embers == e0, "the chest shakes before giving loot (embers %d)" % _d.run.embers)
	await _shot("loot-chest-shake.png")
	var lifted := await _wait(func() -> bool: return c.looted, 120)
	_check(lifted, "the lid pops after the shake")
	var ge := _d.run.embers - e0
	var m := ChestLoot.norm_mult("sturdy", _d.run.tier, Navi.level, Tune.table("loot").grades)
	var want := Tune.f("chest_embers") * Difficulty.embers_mult() * m
	_check(absf(ge - want) <= 1.0, "sturdy chest gave %d embers (want %.1f ± 1)" % [ge, want])
	_check(int(_d.run.res.get("gears", 0)) > r0, "sturdy chest gave болотное железо (%d → %d)" % [r0, int(_d.run.res.get("gears", 0))])
	var fx := LootFx.of(_w)
	await _frames(4)
	_check(fx.motes.size() > 0, "loot bursts out as %d motes" % fx.motes.size())
	await _shot("loot-chest-flash.png")
	await _secs(0.3)
	await _shot("loot-chest-motes.png")
	var got := await _wait(func() -> bool: return fx.motes.is_empty(), 400)
	_check(got and fx.collected > 0, "the motes reach the hero (%d collected)" % fx.collected)
	_check(fx.popups.size() > 0, "a «+N» popup shows over the hero")
	await _shot("loot-chest-popup.png")
	# Open the rest; the ornate one in the dark.
	for k in [0, 2, 3]:
		chests[k].open()
	await _secs(0.62)
	await _shot("loot-chests-open-cave.png")
	await _secs(2.5)
	for k in 4:
		_check(chests[k].looted, "%s chest gave its loot" % chests[k].look_key())
	# Weapons on the floor in the dark: c / r / e / l.
	for wd in _w.get_children():
		if wd is WeaponDrop:
			wd.queue_free()
	for c2 in chests:
		c2.queue_free()
	await _frames(2)
	var rars := ["c", "r", "e", "l"]
	var drops: Array[WeaponDrop] = []
	for i in 4:
		var wpn := _d.drop_from("boss", spots[i], "arm", rars[i])
		_check(wpn != null and wpn.rarity() == rars[i], "a %s weapon drops" % rars[i])
	for wd in _w.get_children():
		if wd is WeaponDrop:
			drops.append(wd)
	_tp(Vector2(spots[0].x - 260.0, spots[0].y))
	await _frames(1)
	_w.cam.position = mid
	await _secs(1.2)
	var lit := 0
	for wd in drops:
		lit += 1 if not wd.light_spots().is_empty() else 0
	_check(lit == 4 and _w.darkness.spot_count >= 4, "weapons light the darkness (%d spots)" % _w.darkness.spot_count)
	_check(float(drops[3].beam().get("h", 0)) > float(drops[1].beam().get("h", 0)), "a legendary beam stands taller than a rare one")
	await _shot("loot-weapons-cave.png")
	# A kill: its embers fly to the hero.
	_w.darkness.force_surface = 1
	var en: Enemy = null
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not e.prop:
			en = e
			break
	if en:
		_tp(Vector2(en.position.x - 220.0, lr.floor_below(Vector2(en.position.x - 220.0, en.position.y - 40.0))))
		await _secs(0.5)
		var n0 := fx.motes.size()
		en.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, en.position.x, 0.0))
		await _secs(0.3)
		_check(fx.motes.size() > n0, "a kill bursts %d motes" % (fx.motes.size() - n0))
		await _shot("loot-kill.png")
	else:
		_check(false, "an enemy left for the kill shot")
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("loot-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	get_tree().quit(1 if _fail > 0 else 0)
