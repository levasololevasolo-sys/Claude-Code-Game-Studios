## Mini-boss check (redesign-plan БС-1, src/enemies/mini_boss.gd). For each
## Хозяин места (or `--mb=<id>`): builds an arena on its tier, spawns it awake,
## plays every move of both phases (the hero is kept invulnerable so the fight
## runs through), saves a shot mid-telegraph of every move, then beats it to
## 0 hp: it kneels, the hero walks up, presses the real interact, the generic
## finisher plays, and the body is gone. Saves <out_dir>/mb-<id>-<move>.png,
## mb-<id>-kneel.png and miniboss-check-log.txt. Started by world.gd with
## `-- --miniboss-check=<dir>`.
extends Node

var out_dir: String = "user://miniboss_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[miniboss-check] ", s)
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

func _wait(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await _frames(1)
	return cond.call()

## Waits until no veil hides the boss from a full blow (veiled bosses only).
func _unveiled(boss: MiniBoss, id: String) -> void:
	var ok := await _wait(func() -> bool: return boss.revealed(), 600)
	_ok(ok, "%s: the veil melts by itself (revealed again)" % id)

func _run() -> void:
	var tbl := Tune.table(MiniBossRules.TABLE)
	var ids: Array[String] = []
	for t in range(1, 6):
		ids.append(MiniBossRules.id_for_tier(tbl, t))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mb="):
			ids.assign([a.trim_prefix("--mb=")])
	for id in ids:
		await _one(id)
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("miniboss-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

## The hero's x for a move: in the cone, on the far side for the swap, in reach of the pull.
func _hero_dx(kind: String) -> float:
	match kind:
		"pull":
			return -330.0
		"cone", "beam":
			return -420.0
	return -380.0

func _one(id: String) -> void:
	_note("--- %s" % id)
	var row := MiniBossRules.row(Tune.table(MiniBossRules.TABLE), id)
	_w.tier = int(row.tier)
	var lw := Tune.f("lair_room_w")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room({ "w": lw, "plats": [], "packs": [], "portal": false, "lair": true }, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = false
	var boss := MiniBoss.make_mb(id)
	_w.spawn_enemy(boss, Vector2(lw * 0.55, Tune.f("ground_y")), 0, false, 777)
	p.position = Vector2(boss.position.x - 380.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _frames(20)
	_ok(boss.h >= p.drawn_height() * 1.8, "%s: about 2x the drawn hero (%d px vs %d)" % [id, boss.h, p.drawn_height()])
	_ok(boss.title == String(row.name) and String(boss.stats.poster.nick) != "", "%s: name «%s», nick «%s»" % [id, boss.title, boss.stats.poster.nick])
	for ph in [1, 2]:
		if ph == 2:
			# the snow veil hides the boss outside the ward (dark_mult damage, by
			# design since the darkness went): the phase blow lands once it melts
			await _unveiled(boss, id)
			boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.hp - boss.max_hp * 0.45, boss.position.x, 0.0))
			await _frames(5)
			_ok(boss.phase == 2, "%s: phase 2 below %.2f (line «%s»)" % [id, float(MiniBoss.phase_marks_of(row.phases)[0]), boss.line])
			await _wait(func() -> bool: return boss.st == "idle", 200)
		for m in MiniBoss.move_ids(row.phases, ph):
			var kind := String(row.moves[m].kind)
			boss.position.x = lw * 0.55
			boss.position.y = boss.ground()
			boss.vel = Vector2.ZERO
			boss.face = -1
			p.position = Vector2(boss.position.x + _hero_dx(kind), Tune.f("ground_y"))
			p.velocity = Vector2.ZERO
			await _frames(2)
			boss.hazards.clear()
			boss.start_move(m, p.position)
			var total := boss.t
			var k := 0.6
			await _wait(func() -> bool: return boss.t <= total * (1.0 - k), 300)
			# zone and line moves show their warning after the wind-up: wait into it
			if kind in ["zone", "line"]:
				await _wait(func() -> bool: return not boss.hazards.is_empty(), 200)
				await _frames(int(30.0 * float(row.moves[m].get("warn", row.moves[m].get("pre", 0.5)))))
			elif kind == "dive":
				await _wait(func() -> bool: return boss.st == "dive_hang", 200)
				await _frames(15)
			_ok(boss.is_winding() or not boss.hazards.is_empty() or boss.st in ["dive_hang", "pull", "cone", "beam"], "%s p%d %s (%s): telegraph showing (state %s, hazards %d)" % [id, ph, m, kind, boss.st, boss.hazards.size()])
			await _shot("mb-%s-p%d-%s.png" % [id, ph, m])
			await _wait(func() -> bool: return boss.st == "idle", 400)
			_ok(boss.st == "idle", "%s: %s ends back in idle" % [id, m])
	# the kill: it kneels, the finisher plays (a full blow, out of the veil)
	await _unveiled(boss, id)
	boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.hp + 10.0, boss.position.x, 0.0))
	await _frames(30)
	var fin := boss.finisher
	_ok(fin != null and boss.dead, "%s: kneels at 0 hp (finisher waits)" % id)
	if fin == null:
		return
	p.position = Vector2(boss.position.x - 150.0, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()
	await _frames(10)
	await _shot("mb-%s-kneel.png" % id)
	Input.action_press(&"interact")
	await get_tree().physics_frame
	Input.action_release(&"interact")
	var fw: WeakRef = weakref(fin)
	# Frames of the scene itself: each blow and the burst (finishers.json beats).
	var beats: Dictionary = fin.row.get("beats", {})
	var marks: Array = []
	for b: String in beats:
		if b.begins_with("strike") or b == "burst":
			marks.append([b, float(beats[b]) + 0.08])
	if beats.has("burst"):
		marks.append(["after", float(beats.burst) + 0.9])
	marks.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	for mk: Array in marks:
		var at := float(mk[1])
		await _wait(func() -> bool: return fw.get_ref() == null or (fw.get_ref() as BossFinisher).t >= at, 600)
		if fw.get_ref() != null:
			await _shot("mb-%s-fin-%s.png" % [id, mk[0]])
	var gone := await _wait(func() -> bool: return fw.get_ref() == null or (fw.get_ref() as BossFinisher).is_done(), 900)
	_ok(gone, "%s: the finisher scene ends" % id)
	var bw: WeakRef = weakref(boss)
	var body_gone := await _wait(func() -> bool: return bw.get_ref() == null, 300)
	_ok(body_gone, "%s: body gone" % id)
	_ok(not BossFinisher.busy(get_tree()), "%s: no finisher left busy" % id)
	p.scripted = false
