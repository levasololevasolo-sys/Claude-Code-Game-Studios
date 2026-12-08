## Look check of the level features (redesign plan У-8 приметы, У-13
## мутаторы и диковины, У-10 секреты, А-10 событие биома): builds a Swamp
## level, forces an omen, one room of each mutator, a заклятый клад, the
## secret hints and each biome event in turn, walks the hero there and saves
## <out_dir>/<name>.png plus features-check-log.txt. Started by world.gd with
## `-- --features-check=<dir>` (a legacy flag: no run).
extends Node

var out_dir: String = "user://features_check"
var _w: World
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[features-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	_note("screenshot %s.png" % name)

func _features() -> LevelFeatures:
	for c in _w.get_children():
		if c is LevelFeatures:
			return c
	return null

func _put_hero(at: Vector2) -> void:
	var p := _w.player
	p.scripted = true
	p.inv = 1.0e6
	p.position = at
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()

func _run() -> void:
	await _frames(3)
	var tier := 1
	_w.tier = tier
	var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier), Tune.table(EncounterRunner.TABLE))
	# A seed whose level has a secret pocket wall (for the hint shot) and a
	# room with a hollow to flood (water stands only in hollows, 2026-12-01).
	var lv := {}
	for s in 40:
		lv = LevelGen.build(LevelGen.level_seed(4242 + s, tier), tier, LevelGen.library("swamp"), t, { "elites_ok": true })
		var wet_kinds: Array = ((Tune.table(RoomMutators.TABLE).mutators as Dictionary).flooded as Dictionary).kinds
		var hollow := (lv.rooms as Array).any(func(r: Dictionary) -> bool: return wet_kinds.has(String(r.kind)) and int(r.w) >= 2 and not RoomMutators.flood_cells(lv, int(r.i), 4).is_empty())
		if not (lv.walls as Array).is_empty() and hollow:
			break
	lv.encounters = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_w.start_level(lv, rng)
	await _frames(2)
	var f := _features()
	_check(f != null, "LevelFeatures attached (omen %s, %d mutators, %d curios, %d hints, cursed %d, secrets %d)" % [
		String(f.omen.get("id", "-")) if f else "-", f.muts.size() if f else 0, f.curios.size() if f else 0, f.hints.size() if f else 0, f.cursed if f else -1, f.secrets_total if f else 0])
	if f == null:
		_finish()
		return
	var lr := _w.level_room
	# У-8: the omen banner at the entrance.
	f.omen = (Tune.table(Omens.TABLE).omens as Array)[0]
	f.overlay.show_banner(6.0)
	await _frames(40)
	await _shot("omen-banner")
	f.overlay.show_banner(0.0)
	# У-13: one room of each mutator.
	var mt := Tune.table(RoomMutators.TABLE)
	var forced := {}
	for id in RoomMutators.IDS:
		var kinds: Array = (mt.mutators[id] as Dictionary).kinds
		for room: Dictionary in lv.rooms:
			var ri := int(room.i)
			if forced.has(ri) or not kinds.has(String(room.kind)) or int(room.w) < 2:
				continue
			if id == "flooded" and RoomMutators.flood_cells(lv, ri, 4).is_empty():
				continue
			if id == "overgrown" and RoomMutators.floor_cells(lv, ri).is_empty():
				continue
			forced[ri] = id
			break
	f.force_mutators(forced)
	_check(forced.size() == RoomMutators.IDS.size(), "one room for each mutator: %s" % [forced])
	for ri: int in forced:
		var rc := lr.room_rect(ri)
		var c := lr.stand_near(Vector2i(int(rc.get_center().x / lr.cell), int(rc.end.y / lr.cell) - 2), ri)
		_put_hero(lr.cell_floor(c))
		await _frames(28 if forced[ri] == "collapse" else 50)
		_check(f.hero_mut() == String(forced[ri]), "hero stands in the %s room %d" % [forced[ri], ri])
		await _shot("mutator-" + String(forced[ri]))
		if forced[ri] == "overgrown":  # the painted berry bush, close up
			var bush: BerryBush = null
			for n in get_tree().get_nodes_in_group("enemies"):
				if n is BerryBush and lr.room_at((n as Node2D).position) == ri:
					bush = n
					break
			_check(bush != null and bush.art() != null, "the overgrown room grows a painted berry bush")
			if bush:
				_put_hero(bush.position + Vector2(-110, 0))
				await _frames(30)
				await _shot("mutator-overgrown-bush")
	# Диковина.
	if not f.curios.is_empty():
		var cu: Dictionary = f.curios[0]
		_put_hero(lr.cell_floor(cu.c) + Vector2(-90, 0))
		await _frames(20)
		for ch in _w.get_children():
			if ch is CurioProp:
				(ch as CurioProp).touch()
				break
		await _frames(20)
		await _shot("curio-" + String(cu.id))
	# У-10: a secret hint by a pocket wall and the заклятый клад.
	f.hints = RoomMutators.hints(lv, mt, f.lseed, { "hint_all": true })
	_check(not f.hints.is_empty(), "hints by %d pocket walls" % f.hints.size())
	if not f.hints.is_empty():
		var h: Dictionary = f.hints[0]
		_put_hero(lr.cell_floor(h.c) + Vector2(float(h.side) * 140.0, 0))
		await _frames(40)
		await _shot("secret-hint-" + String(h.kind))
	if f.cursed < 0:
		f.force_cursed(RoomMutators.cursed_chest(lv, mt, f.lseed, { "cursed_force": true }))
	_check(f.cursed >= 0, "a заклятый клад stands (chest %d)" % f.cursed)
	if f.cursed >= 0:
		var at := lr.cell_floor((lv.chests[f.cursed] as Dictionary).c)
		_put_hero(at + Vector2(-60, 0))
		await _frames(30)
		await _shot("secret-cursed-chest-closed")
		for ch in _w.get_children():
			if ch is CursedChest:
				(ch as CursedChest).open()
		await _frames(50)  # loot-and-chests §3.2: the chest shakes, `opened` comes at the lid pop
		await _shot("secret-cursed-chest-vow")
		await _frames(5)
		_check(f.secrets_found >= 1, "secret counter %s" % RoomMutators.counter_text(f.secrets_found, f.secrets_total))
		await _shot("secret-counter")
	# А-10: every location's biome event, active.
	var et := Tune.table(BiomeEventRules.TABLE)
	var rc0 := lr.room_rect(0)
	_put_hero(lr.cell_floor(lr.stand_near(Vector2i(int(rc0.get_center().x / lr.cell), int(rc0.end.y / lr.cell) - 2), 0)))
	for k in range(1, 6):
		f.event = BiomeEventRules.row(et, k)
		f.ev_state = { "state": BiomeEventRules.ACTIVE, "t": 1.5, "quiet_t": 30.0, "mult": 1.0 }
		await _frames(25)
		f.ev_state.t = 2.5
		await _frames(2)
		await _shot("event-" + String(f.event.id))
	_finish()

func _finish() -> void:
	_note("done, %d failures" % _fail)
	var fl := FileAccess.open(out_dir.path_join("features-check-log.txt"), FileAccess.WRITE)
	if fl:
		fl.store_string("\n".join(_log))
	CheckExit.quit(self, 1 if _fail > 0 else 0)
