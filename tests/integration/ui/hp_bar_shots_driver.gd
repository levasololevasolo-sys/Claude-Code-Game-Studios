## Painted hp bars check (src/ui/hp_bar_art.gd, user 2026-12-02 «хп босса и
## мобов нужно сделать красивыми»). In a forest room: rank and file and an
## elite are hit, shot with the ghost of the lost part, then after it drained;
## a mini boss (Водяной) and a boss (Кикимора) the same with their screen bar.
## Checks: the ghost holds after the hit and drains to the health, no bar over
## a boss's head. Saves <out_dir>/hpbar-*.png and hpbar-shots-log.txt. Started
## by world.gd with `-- --hpbar-shots=<dir>`.
extends Node

var out_dir: String = "user://hpbar_shots"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[hpbar-shots] ", s)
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
		if _w.player:
			_w.player.inv = 99.0
			_w.player.hp = 500.0
		await get_tree().physics_frame

func _hold(es: Array) -> void:
	for e: Enemy in es:
		if is_instance_valid(e):
			e.vel = Vector2.ZERO
			e.t = maxf(e.t, 0.5)

func _run() -> void:
	await _mobs()
	await _boss_bar(true)
	await _boss_bar(false)
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("hpbar-shots-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _mobs() -> void:
	_w.tier = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_w.start_room({ "w": 1800.0, "plats": [], "packs": [], "portal": false }, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = true
	var gy := Tune.f("ground_y")
	p.position = Vector2(560, gy)
	var es: Array = []
	var kinds := ["crawler", "shishiga", "thrower", "bloat"]
	for i in kinds.size():
		var e := EnemyRoster.make(kinds[i])
		if i == 1:
			e.mark = "fire"
		es.append(_w.spawn_enemy(e, Vector2(820 + i * 210, gy), 0, false, 100 + i))
	_w.cam.reset_smoothing()
	await _frames(30)
	var cuts := [0.35, 0.5, 0.0, 0.7]
	for i in es.size():
		var e: Enemy = es[i]
		if cuts[i] > 0.0:
			e.hurt(Hit.make(Hit.Kind.STRIKE, e.max_hp * cuts[i], p.position.x, 0.0))
	for i in 6:
		_hold(es)
		await _frames(1)
	var e0: Enemy = es[0]
	_ok(e0.bar_ghost > e0.hp_frac() + 0.2, "crawler: the ghost holds after the hit (ghost %.2f, hp %.2f)" % [e0.bar_ghost, e0.hp_frac()])
	await _shot("hpbar-mobs-hit.png")
	for i in 120:
		_hold(es)
		await _frames(1)
	_ok(absf(e0.bar_ghost - e0.hp_frac()) < 0.01, "crawler: the ghost drained to the health (ghost %.2f, hp %.2f)" % [e0.bar_ghost, e0.hp_frac()])
	await _shot("hpbar-mobs-drained.png")

func _boss_bar(mini: bool) -> void:
	var lw := Tune.f("lair_room_w")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.tier = 1 if mini else 2
	var id := "vodyanoy" if mini else "kikimora"
	_w.start_room({ "w": lw, "plats": [] if mini else LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = true
	var boss: LairBoss = MiniBoss.make_mb(id) if mini else LairBoss.make(id)
	if not mini:
		boss.title = "Кикимора Болотная"
	_w.spawn_enemy(boss, Vector2(lw * 0.55, Tune.f("ground_y")), 0, false, 777)
	p.position = Vector2(boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _frames(40)
	boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.max_hp * 0.3, p.position.x, 0.0))
	await _frames(8)
	var bb := boss.bar
	_ok(bb != null and bb._ghost > boss.hp / boss.max_hp + 0.1, "%s: the screen bar's ghost holds (ghost %.2f, hp %.2f)" % [id, bb._ghost if bb else -1.0, boss.hp / boss.max_hp])
	_ok(not boss.shows_world_bar(), "%s: no bar over the head" % id)
	_ok(String(boss.bar_info().get("art", "")) == ("mini" if mini else "boss"), "%s: its painted bar is «%s»" % [id, boss.bar_info().get("art", "")])
	await _shot("hpbar-%s-hit.png" % id)
	await _frames(150)
	_ok(bb != null and absf(bb._ghost - boss.hp / boss.max_hp) < 0.01, "%s: the ghost drained" % id)
	await _shot("hpbar-%s-drained.png" % id)
	boss.queue_free()
	await _frames(2)
