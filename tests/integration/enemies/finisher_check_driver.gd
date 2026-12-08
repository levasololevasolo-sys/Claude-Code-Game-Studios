## Boss finisher check (src/enemies/boss_finisher.gd, assets/data/finishers.json).
## For each lair boss (or `--boss=<id>`): builds its lair on its tier, a real
## (not scripted) hero beats the boss down through its last phase (the weakness
## hint shows), the boss kneels instead of vanishing, the hero walks up, the
## «[E] Добить» prompt shows, the driver presses the real interact action, and
## the scene plays: title, prop, strike, burst, defeat line. Checks the hero is
## held during the scene and gets control back after, the boss is gone, and no
## finisher is left busy. Лихо is knelt by a full Надлом (plan Б-1) instead of
## a last blow. Saves <out_dir>/fin-<id>-hint.png, -kneel.png,
## -prop.png, -strike.png, -burst.png, -end.png and finisher-check-log.txt.
## Started by world.gd with `-- --finisher-check=<dir>`.
extends Node

const TIERS: Dictionary = { "kikimora": 1, "likho": 2, "yaga": 2, "morena": 3, "gorynych": 4, "koschei": 5 }

var out_dir: String = "user://finisher_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[finisher-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

## One press of the real interact action.
func _press() -> void:
	Input.action_press(&"interact")
	await _frames(1)
	Input.action_release(&"interact")
	await _frames(1)

func _run() -> void:
	var ids: Array = TIERS.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			ids = [a.trim_prefix("--boss=")]
	for id: String in ids:
		await _one(id)
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("finisher-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

## Waits, as a player would, until the boss can be hurt in full: the phase
## change ward is over (LairBoss._begin_shift, roar_time + phase_immune_extra)
## and no veil hides it outside the hero's ward (hurt × dark_mult).
func _open(boss: Enemy, id: String) -> void:
	for i in 600:
		if boss.dead or (boss.revealed() and not boss.damage_immune()):
			return
		await _frames(1)
	_ok(false, "%s: the phase ward and the veil end by themselves" % id)

func _one(id: String) -> void:
	_note("--- %s" % id)
	_w.tier = int(TIERS.get(id, 1))
	var lw := Tune.f("lair_room_w")
	var layout := { "w": lw, "plats": LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room(layout, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = false
	p.hp = 500.0
	var boss := LairBoss.make(id)
	boss.title = String(Tune.row("locations", str(_w.tier)).get("boss_name", id))
	if id == "yaga":
		boss.title = "Баба Яга"
	_w.spawn_enemy(boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, false, 777)
	p.position = Vector2(boss.position.x - 520.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _frames(30)
	# Down through the phases to the last one (the weakness hint shows). The
	# bosses' own gates (boss-fights.md §3: Горыныч's heads, Кощей's needle) are
	# skipped: this checks the finisher, the fights have boss_fight_check_driver.
	boss.gate_off = true
	for frac: float in [0.45, 0.15]:
		p.hp = 500.0
		p.inv = 99.0
		await _open(boss, id)
		boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.hp - boss.max_hp * frac, boss.position.x, 0.0))
		await _frames(20)
	_ok(boss.phase >= 3, "%s: last phase %d (hp %d/%d)" % [id, boss.phase, boss.hp, boss.max_hp])
	var hint := _w.get_children().any(func(c: Node) -> bool: return c is BossFinisher.FinisherHint)
	_ok(hint, "%s: weakness hint over the hero" % id)
	await _shot("fin-%s-hint.png" % id)
	await _frames(90)
	await _open(boss, id)
	if id == "likho":
		# Plan Б-1/БС-4: a full Надлом in the last phase kneels her (no final blow).
		var filled := false
		for i in 40:
			if boss.dead:
				break
			filled = boss.add_break(0.35) or filled
		_ok(filled and boss.dead, "%s: full Надлом in the last phase kneels her (hp %d)" % [id, boss.hp])
	else:
		# Яга in her stupa takes a share of a blow in the air (stupa_dmg): hit
		# until she falls, as the fight would.
		for i in 12:
			if boss.dead:
				break
			await _open(boss, id)
			boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.hp + 10.0, boss.position.x, 0.0))
			await _frames(3)
	await _frames(40)
	var fin := boss.finisher
	_ok(fin != null and is_instance_valid(boss) and boss.dead, "%s: kneels (not gone) at 0 hp" % id)
	if fin == null:
		return
	_ok(BossFinisher.busy(get_tree()), "%s: lair not cleared while kneeling" % id)
	# the hero stands well away from where the boss kneels (Кощей's dash can end anywhere)
	var lw2 := Tune.f("lair_room_w")
	p.position = Vector2(boss.position.x - 520.0 if boss.position.x > lw2 * 0.5 else boss.position.x + 520.0, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	await _frames(5)
	_ok(not fin.near and fin.state == "wait", "%s: far hero, no prompt, waits" % id)
	await _frames(200)
	_ok(fin.state == "wait" and is_instance_valid(boss), "%s: still kneels after 3 s with a real hero away" % id)
	# Plan Б-1: without the folk weapon from the arena's cache she cannot be finished.
	var cache := boss.cache
	_ok(cache != null and is_instance_valid(cache) and not cache.taken, "%s: the weapon waits in its cache at x %d" % [id, cache.position.x if cache else -1])
	if cache:
		# playtest 2026-12-01: the cache points an edge arrow while she kneels
		_ok(cache.threat_point() is Vector2 and cache.is_in_group(OffscreenWarn.GROUP), "%s: the cache points an edge arrow while she kneels" % id)
		await _shot("fin-%s-arrow.png" % id)
	p.position = Vector2(boss.position.x - 150.0, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	await _frames(10)
	await _press()
	_ok(fin.near and fin.state == "wait" and not fin.has_item(), "%s: no weapon, no finisher («%s»)" % [id, (fin.row.get("cache", {}) as Dictionary).get("need", "")])
	await _shot("fin-%s-need.png" % id)
	if cache:
		p.position = Vector2(cache.position.x + 50.0, Tune.f("ground_y"))
		p.velocity = Vector2.ZERO
		_w.cam.reset_smoothing()
		await _frames(20)
		_ok(cache.near, "%s: prompt «%s» at the cache" % [id, cache.cfg.get("prompt", "")])
		# playtest 2026-12-01: the prompt was drawn at twice the cache's x, off screen
		var pp := cache.get_global_transform_with_canvas() * cache.prompt_point()
		_ok(get_viewport().get_visible_rect().has_point(pp), "%s: the cache's prompt is on screen at %s" % [id, pp])
		await _shot("fin-%s-cache.png" % id)
		await _press()
		_ok(cache.taken and fin.has_item(), "%s: the hero takes the weapon" % id)
		_ok(cache.threat_point() == null, "%s: no arrow once the weapon is taken" % id)
		await _frames(12)
		await _shot("fin-%s-take.png" % id)
		await _frames(40)
	p.position = Vector2(boss.position.x - 150.0, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()
	await _frames(10)
	_ok(fin.near, "%s: prompt «%s» near her" % [id, fin.row.get("prompt", "")])
	await _shot("fin-%s-kneel.png" % id)
	Input.action_press(&"interact")
	await _frames(1)
	Input.action_release(&"interact")
	await _frames(1)
	_ok(fin.state == "play" and p.scripted, "%s: interact starts the scene, hero held" % id)
	var beats: Dictionary = fin.row.get("beats", {})
	var shots := [["prop", float(beats.get("prop", 0.5)) + 0.45], ["strike", float(beats.get("strike", 2.0)) + 0.08],
		["burst", float(beats.get("burst", 2.2)) + 0.5], ["end", float(beats.get("end", 5.0)) - 0.4]]
	var fw: WeakRef = weakref(fin)
	for s: Array in shots:
		var at := float(s[1])
		await _wait(func() -> bool: return fw.get_ref() == null or (fw.get_ref() as BossFinisher).t >= at, 900)
		if fw.get_ref() != null:
			await _shot("fin-%s-%s.png" % [id, s[0]])
		if s[0] == "prop" and fw.get_ref() != null:
			# З-8: every bus but Master is silent before the blow.
			var sfx := AudioServer.get_bus_index(&"SFX")
			var mus := AudioServer.get_bus_index(&"Music")
			_ok((sfx < 0 or AudioServer.get_bus_volume_db(sfx) <= -50.0) and (mus < 0 or AudioServer.get_bus_volume_db(mus) <= -50.0), "%s: silence before the blow (SFX %.0f dB, Music %.0f dB)" % [id, AudioServer.get_bus_volume_db(sfx), AudioServer.get_bus_volume_db(mus)])
			# БС-3: the lubok freeze-frame on the blow; the hit sounds, the music stays out.
			var froze := await _wait(func() -> bool: return fw.get_ref() == null or (fw.get_ref() as BossFinisher)._freeze_t > 0.0, 900)
			if fw.get_ref() != null:
				await _frames(3)
				await _shot("fin-%s-freeze.png" % id)
				_ok(froze and (sfx < 0 or AudioServer.get_bus_volume_db(sfx) > -50.0) and (mus < 0 or AudioServer.get_bus_volume_db(mus) <= -50.0), "%s: freeze-frame on the blow, SFX back, music silent" % id)
	var gone := await _wait(func() -> bool: return fw.get_ref() == null, 900)
	_ok(gone, "%s: the scene ends" % id)
	await _frames(3)
	_ok(not p.scripted and p.fake.is_empty(), "%s: control back to the player" % id)
	_ok(p.held_prop.is_empty(), "%s: the hero lets go of the prop, sword back" % id)
	_ok(p.inv > 0.0, "%s: the finisher's Добивание reward (i-frames %.2f s)" % [id, p.inv])
	_ok(not is_instance_valid(boss), "%s: boss body gone" % id)
	_ok(not BossFinisher.busy(get_tree()), "%s: no finisher left busy" % id)
