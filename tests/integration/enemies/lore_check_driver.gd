## Scripted check of «Закон нечисти» (redesign-plan СВ-2, У-7) and «До третьих
## петухов» (У-9). Real hero, real elites in a dark room:
## a Заслон elite's signs show inside the amulet light and hide in the dark;
## a Зов elite's sign shows in light like every other (CD-5: one light mode);
## a poppy in the dark opens nothing (CD-5 «Чем светить»); a poppy hit in light opens the
## window (ward down), a Flare finishes the elite «по закону»; the rooster crow
## stuns an awake Навья creature; reaching the hut in time lays a rich cache.
## Saves lore-sign-light.png, lore-overcharge.png, lore-window.png,
## lore-finish.png, rooster-crow.png, rooster-hut.png and lore-check-log.txt.
## Started by world.gd with `-- --lore-check=<dir>`.
extends Node

const HERO_X: float = 700.0

var out_dir: String = "user://lore_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[lore-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _tick() -> void:
	var p := _w.player
	p.scripted = true
	p.fake = {}
	p.hp = 1000.0
	await p.stepped

func _ticks(n: int) -> void:
	for i in n:
		await _tick()

func _g() -> float:
	return Tune.f("ground_y")

func _clear() -> void:
	for n in _w.get_children():
		if n is Enemy or n is EnemyShot or n is RoosterHut or n is Chest:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()

func _hero_at(x: float) -> void:
	var p := _w.player
	p.position = Vector2(x, _g())
	p.velocity = Vector2.ZERO
	p.face = 1
	_w.cam.reset_smoothing()

func _elite(kind: String, mark: String, x: float, seed_v: int) -> Enemy:
	var e := EnemyRoster.make(kind)
	e.mark = mark
	_w.spawn_enemy(e, Vector2(x, _g()), 0, false, seed_v)
	return e

func _ids(e: Enemy) -> Array:
	return e.lore.shown_rules().map(func(r: Dictionary) -> String: return String(r.id)) if e.lore else []

func _remedy(tag: String) -> Hit:
	var h := Hit.make(Hit.Kind.PROJECTILE, 1.0, _w.player.position.x, 0.0)
	h.mods["lore_tag"] = tag
	h.source = _w.player
	return h

func _run() -> void:
	await _tick()
	_clear()
	Game.meta.lore_level["upyr"] = 1
	Game.meta.lore_level["mark_ward"] = 1
	Game.meta.lore_level["mark_call"] = 1
	var p := _w.player
	p.amulet.charge = 50.0
	_hero_at(HERO_X)
	await _ticks(2)
	# 1. Signs inside the light.
	var e := _elite("thrower", "ward", HERO_X + 170.0, 11)
	await _ticks(40)
	var ids := _ids(e)
	_ok("mark_ward" in ids and "upyr" in ids, "ward elite in light shows its signs %s" % str(ids))
	await _shot("lore-sign-light.png")
	# 2. Out of the light: hidden.
	e.position.x = HERO_X + 1100.0
	e.stun = 10.0
	await _ticks(10)
	_ok(_ids(e).is_empty(), "elite in the dark shows no sign %s (light r %.0f)" % [str(_ids(e)), _w.darkness.light_r])
	# CD-5 «Чем светить»: the remedy in the dark opens no window.
	e.hurt(_remedy("poppy"))
	_ok(e.lore.window_t <= 0.0, "poppy in the dark opened nothing: t %.1f" % e.lore.window_t)
	# 3. The Зов elite's sign shows in light too (light_over is gone); overcharge shows every sign.
	var c := _elite("thrower", "call", HERO_X + 260.0, 12)
	c.stun = 10.0
	await _ticks(5)
	_ok("mark_call" in _ids(c), "call elite in light shows its sign %s" % str(_ids(c)))
	p.amulet.charge = 140.0
	await _ticks(20)
	_ok("mark_call" in _ids(c) and "mark_ward" in _ids(e), "overcharge shows every sign: call %s, far ward %s" % [str(_ids(c)), str(_ids(e))])
	await _shot("lore-overcharge.png")
	c.remove_from_group("enemies")
	c.queue_free()
	p.amulet.charge = 50.0
	# 4. Poppy opens the window, a Flare finishes.
	e.position.x = HERO_X + 170.0
	e.stun = 0.0
	await _ticks(5)
	e.hurt(_remedy("poppy"))
	_ok(e.lore.window_t > 0.0 and e.ward <= 0.0 and e.stun > 0.0, "poppy opened the window: t %.1f, ward %.0f, stun %.1f" % [e.lore.window_t, e.ward, e.stun])
	await _ticks(12)
	await _shot("lore-window.png")
	var f := Hit.make(Hit.Kind.FLARE, 1.0, p.position.x, 0.0)
	f.source = p
	e.hurt(f)
	_ok(e.dead and bool(f.mods.get("lore_finish", false)), "Flare in the window finished the elite по закону")
	await _ticks(8)
	await _shot("lore-finish.png")
	_ok(LoreRule.level_of(Game.meta, "mark_ward") == 3, "finish opened the full tale of mark_ward (step %d)" % LoreRule.level_of(Game.meta, "mark_ward"))
	await _ticks(40)
	_clear()
	await _ticks(2)
	# 5. The rooster hut: a crow stuns an awake Навья creature, reaching in time gives a rich cache.
	var hut := RoosterHut.new()
	hut.world = _w
	hut.position = Vector2(HERO_X + 420.0, _g())
	_w.add_child(hut)
	await _ticks(1)
	var nav := EnemyRoster.make("mara")
	_w.spawn_enemy(nav, Vector2(HERO_X + 200.0, _g()), 0, false, 13)
	await _ticks(10)
	_ok(nav.is_nav(), "Мара is a Навья creature here")
	hut.t = hut.deadline / 3.0 - 0.05
	await _ticks(6)
	_ok(hut.crows == 1 and nav.stun > 1.0, "first crow: crows %d, Мара stun %.2f" % [hut.crows, nav.stun])
	await _ticks(10)
	await _shot("rooster-crow.png")
	nav.remove_from_group("enemies")
	nav.queue_free()
	_hero_at(HERO_X + 400.0)
	await _ticks(30)
	_ok(hut.was_reached and hut.in_time and hut.chest != null and hut.chest.rich, "reached the hut in time: rich cache")
	await _shot("rooster-hut.png")
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var fl := FileAccess.open(out_dir.path_join("lore-check-log.txt"), FileAccess.WRITE)
	fl.store_string("\n".join(_lines) + "\n")
	fl.close()
	get_tree().quit(1 if _fails > 0 else 0)
