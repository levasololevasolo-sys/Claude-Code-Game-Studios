## Scripted loot check (design/gdd/loot-and-chests.md AC 5-10). Plays a fresh
## run into the Swamp level, lays one chest of every look (plain, sturdy,
## ornate, cache) on the hero's floor and checks: the grade shows before
## opening, opening shakes first and gives the loot only at the pop, the loot
## bursts out as motes that reach the hero, the embers of an ordinary chest are
## the grade share of chest_embers, weapons on the floor have a rarity beam
## (taller for rarer), a kill sends its embers to the hero.
## Saves <out_dir>/loot-chests.png (closed chests at the Swamp's night),
## loot-chest-shake.png, loot-chest-flash.png, loot-chest-motes.png,
## loot-chest-popup.png, loot-chests-open.png, loot-weapons.png (c / r / e / l
## beams), loot-kill.png and loot-check-log.txt.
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

## A floor point in the leftmost gap between the props at spots[ids]: the hero
## faces right there, so the follow camera (it leads the way he faces) frames
## the rest of them too.
func _between(spots: Array[Vector2], ids: Array) -> Vector2:
	var xs: Array[float] = []
	for i: int in ids:
		xs.append(spots[i].x)
	xs.sort()
	_w.player.face = 1
	return Vector2((xs[0] + xs[1]) * 0.5, spots[int(ids[0])].y)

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
	_check(chests[0].z_index < p.z_index and chests[0].get_node("Tag").z_index > p.z_index, "the hero draws over a chest, its name tag over the hero")
	var mid := (spots[0] + spots[3]) * 0.5
	_tp(Vector2(spots[1].x + 40.0, spots[1].y))
	await _frames(1)
	_w.cam.position = mid
	await _frames(30)
	await _secs(1.2)
	await _shot("loot-chests.png")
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
	await _shot("loot-chests-open.png")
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
		_d.run.arms_auto = 0  # the run's auto-drop cap is not what this checks
		var wpn := _d.drop_from("boss", spots[i], "arm", rars[i])
		_check(wpn != null and wpn.rarity() == rars[i], "a %s weapon drops" % rars[i])
	for wd in _w.get_children():
		if wd is WeaponDrop:
			drops.append(wd)
	_tp(Vector2(spots[0].x - 260.0, spots[0].y))
	await _frames(1)
	_w.cam.position = mid
	await _secs(1.2)
	_check(drops.size() == 4, "4 weapons lie on the floor")
	_check(float(drops[3].beam().get("h", 0)) > float(drops[1].beam().get("h", 0)), "a legendary beam stands taller than a rare one")
	await _shot("loot-weapons.png")
	# Owner 2026-11-30: the hero over the drop, one line over the head, the
	# comparison card at the screen edge (not over the fight).
	_check(drops[3].z_index < p.z_index, "the hero draws over a weapon on the floor")
	_kill_all()
	_tp(drops[3].position)
	await _frames(1)
	_w.cam.position = drops[3].position
	await _secs(0.3)
	var card := _w.loot_card
	_check(card.visible and card.drop == drops[3] and not card.expanded, "the HUD card shows the weapon by the hero (compact)")
	_check(card.get_global_rect().position.x < 200.0, "the card sits at the left screen edge (x %d)" % int(card.position.x))
	await _shot("loot-card.png")
	await _secs(0.6)
	_check(card.expanded, "the card opens the tip and lore after a moment with no enemy near")
	await _shot("loot-card-full.png")
	_tp(Vector2(spots[0].x - 260.0, spots[0].y))
	await _frames(2)
	_check(not card.visible, "the card hides when the hero walks off")
	# A kill: its embers fly to the hero.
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
	await _location_chests(spots, mid)
	await _props(spots)
	await _challenges(spots, mid)
	_finish()

## Location chest art (navart/chests.py frames): a forest sturdy chest and a
## bridge plain one open through their 5 frames (closed, the lid rattles, 45°
## with the light, thrown back, open and empty).
func _location_chests(spots: Array[Vector2], mid: Vector2) -> void:
	_kill_all()
	for wd in _w.get_children():
		if wd is WeaponDrop:
			wd.queue_free()
	await _secs(0.3)
	var keys := [["forest", ChestLoot.STURDY], ["bridge", ChestLoot.PLAIN]]
	var lc: Array[Chest] = []
	for i in keys.size():
		var c := Chest.new()
		c.world = _w
		c.land = String(keys[i][0])
		c.grade = String(keys[i][1])
		c.position = spots[i + 1]
		_w.add_child(c)
		lc.append(c)
	for c in lc:
		_check(Chest.frames_of(c.frames_key()).size() == 5, "%s chest wears its 5 location frames" % c.frames_key())
	_tp(Vector2(spots[0].x - 60.0, spots[0].y))
	await _frames(1)
	_w.cam.position = (spots[1] + spots[2]) * 0.5
	await _secs(0.8)
	await _shot("loot-land-closed.png")
	var st := float(Tune.table("loot").chest_anim.get("shake_t", 0.5))
	for c in lc:
		c.open()
	var rattled := false
	while lc[0].open_t < st:
		rattled = rattled or Chest.frame_at(lc[0].open_t, lc[0]._anim) == 1
		if rattled and not FileAccess.file_exists(out_dir.path_join("loot-land-rattle.png")):
			await _shot("loot-land-rattle.png")
		await get_tree().process_frame
	_check(rattled, "the lid rattles up before the pop")
	_check(Chest.frame_at(lc[0].open_t, lc[0]._anim) == 2, "the lid pops to 45° first")
	await _shot("loot-land-pop.png")
	_note("frame at pop shot: %d (%.3f s after the pop)" % [Chest.frame_at(lc[0].open_t, lc[0]._anim), lc[0].open_t - st])
	await _secs(0.25)
	_check(Chest.frame_at(lc[0].open_t, lc[0]._anim) == 3, "the lid stands thrown back after the pop")
	await _shot("loot-land-back.png")
	await _secs(1.2)
	_check(lc[0].looted and lc[1].looted and Chest.frame_at(lc[0].open_t, lc[0]._anim) == 4, "both rest open and empty")
	await _shot("loot-land-open.png")
	for c in lc:
		c.queue_free()
	await _frames(2)
	await _chest_gallery(spots)

## Every painted chest strip that has arrived (index.json), closed, in a 6-wide
## grid above the floor, under the level light (loot-land-all.png).
func _chest_gallery(spots: Array[Vector2]) -> void:
	var idx: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/props/chest/index.json"))
	var keys: Array = (idx as Dictionary).keys() if idx is Dictionary else []
	keys.sort()
	var base := spots[1]
	var gal: Array[Chest] = []
	for i in keys.size():
		var k := String(keys[i])
		var c := Chest.new()
		c.world = _w
		if k.begins_with("challenge_"):
			c.grade = k.substr(10)
		else:
			var cut := k.rfind("_")
			c.land = k.substr(0, cut)
			c.grade = k.substr(cut + 1)
		c.position = base + Vector2((float(i % 6) - 2.5) * 118.0, -float(i / 6) * 120.0)
		_w.add_child(c)
		gal.append(c)
	await _frames(2)
	for i in gal.size():
		_check(gal[i].frames_key() == String(keys[i]) and Chest.frames_of(gal[i].frames_key()).size() == 5,
			"%s chest finds its 5 frames" % keys[i])
	_w.cam.position = base + Vector2(0, -float((keys.size() - 1) / 6) * 60.0 - 40.0)
	await _secs(0.5)
	await _shot("loot-land-all.png")
	for c in gal:
		c.queue_free()
	await _frames(2)

## Owner 2026-11-30 («затычки»): the reward shrine, the spring and the
## Перо Жар-птицы curio drawn as props, not boxes (loot-props.png).
func _props(spots: Array[Vector2]) -> void:
	for wd in _w.get_children():
		if wd is WeaponDrop:
			wd.queue_free()
	var sh := LevelFlow.Shrine.new()
	sh.info = { "type": "embers", "god": "" }
	sh.position = spots[0]
	_w.add_child(sh)
	var sp := LevelFlow.Shrine.new()
	sp.spring = true
	sp.position = spots[1]
	_w.add_child(sp)
	var cu := CurioProp.new()
	cu.world = _w
	cu.row = RoomMutators.curio_row(Tune.table(RoomMutators.TABLE), "zhar_pero")
	cu.position = spots[2]
	_w.add_child(cu)
	_tp(_between(spots, [0, 1, 2]))
	await _secs(0.8)
	_check(cu._tex != null, "the Перо Жар-птицы curio has its painted art")
	await _shot("loot-props.png")
	for n: Node in [sh, sp, cu]:
		n.queue_free()
	await _frames(2)
	# Every other curio (PC art cut by navart/props_cut.py; the oak reuses the Велес idol).
	var cs: Array[CurioProp] = []
	var ids := ["kamennaya_baba", "chudo_kost", "veschiy_cherep", "idol_dub"]
	for i in ids.size():
		var c := CurioProp.new()
		c.world = _w
		c.row = RoomMutators.curio_row(Tune.table(RoomMutators.TABLE), ids[i])
		c.position = spots[i]
		_w.add_child(c)
		cs.append(c)
	await _frames(2)
	for c in cs:
		_check(c._tex != null, "curio %s has painted art" % String(c.row.get("id", "")))
	_tp(_between(spots, range(cs.size())))
	await _secs(0.6)
	await _shot("loot-curios.png")
	for c in cs:
		c.queue_free()
	await _frames(2)
	# The berry bush, the gnezdo of the nest encounter and a lore letter.
	var bb := BerryBush.new()
	bb.world = _w
	bb.rng = RandomNumberGenerator.new()
	bb.position = spots[0]
	_w.add_child(bb)
	var ns := EncounterNest.new()
	ns.world = _w
	ns.position = spots[1] + Vector2(30, 0)
	_w.add_child(ns)
	var lp := LoreProp.new()
	lp.world = _w
	lp.line = { "id": "check", "ru": "—" }
	lp.position = spots[3]
	_w.add_child(lp)
	await _frames(2)
	_check(bb._full != null and ns._back != null and lp._art != null, "bush, nest and lore letter have painted art")
	_tp(_between(spots, [0, 1, 3]))
	await _secs(0.5)
	await _shot("loot-props-2.png")
	for n: Node in [bb, ns, lp]:
		n.queue_free()
	await _frames(2)
	# The haven campfire plays the painted 8-frame flame behind its logs
	# (loot-campfire-a/b.png: two moments of the loop).
	var cf := CampFire.new()
	cf.fire_h = 110.0
	cf.position = spots[1]
	_w.add_child(cf)
	_tp(_between(spots, [0, 1, 2]))
	await _secs(0.5)
	_check(cf._frames.size() == CampFire.FRAMES, "the campfire has its %d painted flame frames" % CampFire.FRAMES)
	await _shot("loot-campfire-a.png")
	var fa := cf._flame.texture
	await _secs(0.18)
	_check(cf._flame.texture != fa, "the campfire flame moves on to another frame")
	await _shot("loot-campfire-b.png")
	cf.queue_free()
	await _frames(2)
	# The rooster hut before the lair door: the location's izba, a weathervane.
	var hut := get_tree().get_first_node_in_group(RoosterHut.GROUP) as RoosterHut
	_check(hut != null and hut._facade != null, "the rooster hut wears the location's izba facade")
	if hut:
		_tp(hut.position + Vector2(-240, 0))
		await _frames(1)
		_w.cam.position = hut.position + Vector2(0, -110)
		await _secs(0.8)
		await _shot("loot-rooster-hut.png")

## Loot-and-chests §3.6: a guard chest (an elite stands up, the chest opens when
## it dies), a Ларец Мары (N kills give the loot; then a second one: a hit kills).
func _challenges(spots: Array[Vector2], mid: Vector2) -> void:
	var p := _w.player
	for wd in _w.get_children():
		if wd is WeaponDrop:
			wd.queue_free()
	_kill_all()
	await _secs(0.5)
	var gc := ChallengeChest.new()
	gc.world = _w
	gc.kind = ChallengeChest.GUARD
	gc.position = spots[1]
	_w.add_child(gc)
	var tc := ChallengeChest.new()
	tc.world = _w
	tc.kind = ChallengeChest.TRIAL
	tc.position = spots[2]
	_w.add_child(tc)
	_tp(Vector2(spots[1].x - 60.0, spots[1].y))
	await _frames(1)
	_w.cam.position = mid
	await _secs(0.8)
	_check(gc.title() == "Сторожевой ларь" and tc.title() == "Ларец Мары", "challenge chest names: %s, %s" % [gc.title(), tc.title()])
	await _shot("loot-challenge-chests.png")
	gc.open()
	await _frames(2)
	_check(gc.state == "guarded" and gc.guard != null and gc.guard.mark != "" and not gc.looted, "the guard chest raises an elite (%s, %s)" % [gc.guard.kind_id if gc.guard else "-", gc.guard.mark if gc.guard else "-"])
	await _secs(0.6)
	await _shot("loot-challenge-guard.png")
	var kid := gc.guard.kind_id
	var e0 := _d.run.embers
	gc.guard.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, gc.guard.position.x, 0.0))
	var got := await _wait(func() -> bool: return gc.looted, 200)
	_check(got and _d.run.embers > e0, "the guard chest opens when its guard dies (+%d embers)" % (_d.run.embers - e0))
	_tp(Vector2(spots[2].x - 60.0, spots[2].y))
	await _frames(2)
	tc.open()
	await _frames(2)
	_check(tc.state == "running" and tc.need >= 10 and not tc.looted, "the Мара trial runs (%d kills to make)" % tc.need)
	await _shot("loot-challenge-trial.png")
	e0 = _d.run.embers
	for i in tc.need:
		var en := _w.spawn_enemy(EnemyRoster.make(kid), spots[0] + Vector2(-80.0 * (i % 3), -10.0), 9300 + i, false, 77 + i)
		await _frames(1)
		en.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, en.position.x, 0.0))
		await _frames(1)
	got = await _wait(func() -> bool: return tc.looted, 200)
	_check(got and tc.state == "won" and _d.run.embers > e0, "N kills with no hp lost open the casket (+%d embers)" % (_d.run.embers - e0))
	await _secs(0.4)
	await _shot("loot-challenge-won.png")
	# §3.7: an arena reward chest opens only once its room is cleared.
	_kill_all()
	await _secs(0.3)
	var ac := Chest.new()
	ac.world = _w
	ac.grade_min = ChestLoot.STURDY
	ac.clear_room = _w.level_room.room_at(spots[0])
	ac.position = spots[0]
	_w.add_child(ac)
	var foe := _w.spawn_enemy(EnemyRoster.make(kid), spots[0] + Vector2(320.0, -10.0), 9400, true, 91)
	_tp(Vector2(spots[0].x - 40.0, spots[0].y))
	await _frames(3)
	_check(ac.grade != ChestLoot.PLAIN, "an arena chest is sturdy or better (%s)" % ac.grade)
	_check(ac.locked() and _w.level_room.room_at(foe.position) == ac.clear_room, "the arena chest is locked while its room holds an enemy")
	await _secs(0.4)
	await _shot("loot-arena-locked.png")
	foe.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, foe.position.x, 0.0))
	await _frames(3)
	_check(not ac.locked(), "the arena chest unlocks when the room is cleared")
	ac.open()
	got = await _wait(func() -> bool: return ac.looted, 120)
	_check(got, "the cleared arena chest gives its loot")
	# A second casket: a hit during the trial kills the hero.
	var t2 := ChallengeChest.new()
	t2.world = _w
	t2.kind = ChallengeChest.TRIAL
	t2.position = spots[3]
	_w.add_child(t2)
	await _frames(2)
	t2.open()
	await _frames(2)
	p.revives = 0
	p.inv = 0.0
	p.hurt(Hit.make(Hit.Kind.STRIKE, 3.0, p.position.x + 40.0, 0.0))
	var dead := await _wait(func() -> bool: return p.dead, 30)
	_check(dead and t2.state == "failed", "a hit during the trial kills the hero (state %s)" % t2.state)

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("loot-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
