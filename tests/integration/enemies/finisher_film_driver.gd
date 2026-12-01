## Finisher film (src/enemies/finisher_cine.gd, boss_finisher.gd; user request
## 2026-12-01). For every boss with a finisher (or `--boss=<id>`): builds its
## arena on its tier, takes it straight to its knees (the fight itself has
## boss_check / miniboss_check), gives the hero the folk weapon, presses the
## real interact and films the whole scene: every 2nd frame at 960x540 into
## <out_dir>/<id>/f####.jpg (tools turn them into <id>.mp4 and a contact
## sheet). Checks the film direction on the way: the wind-up runs slow, the
## camera pushes in past the scene's zoom and leans toward the blow, the
## boss flashes and recoils on the blow, wears the dissolve and comes apart
## (progress reaches 1, the body goes), and control comes back. Run with
## --fixed-fps 60 so the film is frame-exact. Writes finisher-film-log.txt.
## Started by world.gd with `-- --finisher-film=<dir>`.
extends Node

const LAIR: Dictionary = { "kikimora": 1, "likho": 2, "yaga": 2, "morena": 3, "gorynych": 4, "koschei": 5 }
const MINI: Array[String] = ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]
## Film every n-th frame.
const EVERY: int = 2

var out_dir: String = "user://finisher_film"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	_run.call_deferred()

func _note(s: String) -> void:
	print("[finisher-film] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

func _run() -> void:
	var ids: Array = LAIR.keys() + MINI
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			ids = Array(a.trim_prefix("--boss=").split(","))
	for id: String in ids:
		await _one(id)
	_note("DONE: %d failed checks" % _fails)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var f := FileAccess.open(out_dir.path_join("finisher-film-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _one(id: String) -> void:
	_note("--- %s" % id)
	var dir := out_dir.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var mini := id in MINI
	var lw := Tune.f("lair_room_w")
	_w.tier = int((Tune.table("mini_bosses").get(id, {}) as Dictionary).get("tier", 1)) if mini else int(LAIR[id])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room({ "w": lw, "plats": [] if mini else LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = false
	p.hp = 500.0
	p.inv = 999.0
	var boss: LairBoss = MiniBoss.make_mb(id) if mini else LairBoss.make(id)
	if not mini:
		boss.title = "Баба Яга" if id == "yaga" else String(Tune.row("locations", str(_w.tier)).get("boss_name", id))
	_w.spawn_enemy(boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, false, 777)
	p.position = Vector2(boss.position.x - 520.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _frames(40)
	boss.gate_off = true
	# Straight down to her knees: through the phases, out of any veil or ward.
	for i in 12:
		if boss.dead:
			break
		for k in 200:
			if boss.dead or (boss.revealed() and not boss.damage_immune()):
				break
			await _frames(1)
		if id == "likho" and boss.phase >= 3:
			for j in 40:
				if boss.dead:
					break
				boss.add_break(0.35)
		else:
			boss.hurt(Hit.make(Hit.Kind.STRIKE, maxf(boss.hp * 0.5, 0.0) + (boss.hp + 10.0 if i >= 3 else 0.0), boss.position.x, 0.0))
		await _frames(20)
	await _frames(30)
	var fin := boss.finisher
	_ok(fin != null and boss.dead, "%s: kneels" % id)
	if fin == null:
		return
	if boss.cache and is_instance_valid(boss.cache):
		boss.cache.take()
	var lw2 := Tune.f("lair_room_w")
	p.position = Vector2(boss.position.x - 150.0 if boss.position.x > lw2 * 0.3 else boss.position.x + 150.0, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()
	await _frames(60)
	var zoom0 := _w.cam.zoom.x
	Input.action_press(&"interact")
	await _frames(1)
	Input.action_release(&"interact")
	await _frames(1)
	_ok(fin.state == "play", "%s: the scene starts" % id)
	var fw: WeakRef = weakref(fin)
	var bw: WeakRef = weakref(boss)
	var n := 0
	var slowed := false
	var max_zoom := 0.0
	var leaned := false
	var flashed := false
	var dissolved := 0.0
	var lean := 0.0
	var zrow := float(fin.row.get("zoom", 1.45))
	while fw.get_ref() != null and (fw.get_ref() as BossFinisher).state == "play" and n < 2400:
		var f := fw.get_ref() as BossFinisher
		slowed = slowed or f._warp < 0.99
		max_zoom = maxf(max_zoom, _w.cam.zoom.x / maxf(zoom0, 0.01))
		var hp := p.get_global_transform_with_canvas().origin
		leaned = leaned or absf(get_viewport().get_visible_rect().size.x * 0.5 - hp.x) > 60.0
		if bw.get_ref() != null:
			lean = maxf(lean, absf((bw.get_ref() as LairBoss).rotation))
		if f._cine_mat:
			flashed = flashed or float(f._cine_mat.get_shader_parameter("flash")) > 0.3
			dissolved = maxf(dissolved, float(f._cine_mat.get_shader_parameter("progress")))
		if n % EVERY == 0:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			img.save_jpg(dir.path_join("f%04d.jpg" % (n / EVERY)), 0.85)
		n += 1
		await get_tree().physics_frame
	_note("%s: %d frames (%.2f s at 60 fps)" % [id, n, n / 60.0])
	_ok(slowed, "%s: the wind-up runs slow" % id)
	_ok(max_zoom >= zrow * 1.15, "%s: the camera pushes in past the scene zoom (×%.2f, scene ×%.2f)" % [id, max_zoom, zrow])
	_ok(leaned, "%s: the camera leans from the hero toward the blow" % id)
	_ok(flashed and lean > 0.05, "%s: the boss flashes and recoils on the blow (lean %.2f rad)" % [id, lean])
	_ok(dissolved >= 0.99, "%s: the boss dissolves to the end (%.2f)" % [id, dissolved])
	_ok(n / 60.0 >= 2.0 and n / 60.0 <= 9.0, "%s: scene length %.1f s" % [id, n / 60.0])
	await _frames(20)
	_ok(not p.scripted, "%s: control back" % id)
	_ok(bw.get_ref() == null, "%s: the body is gone" % id)
	if bw.get_ref() != null:
		(bw.get_ref() as Node).queue_free()
	await _frames(5)
