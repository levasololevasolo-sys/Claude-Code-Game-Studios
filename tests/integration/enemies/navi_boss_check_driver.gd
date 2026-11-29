## Навья стадия check (design/gdd/navi-turns.md §3.6, AC 9): sets Navi.level to
## the boss's stage виток (3 for kikimora / likho / yaga), builds the lair, wakes
## the boss, takes it past its stage mark, and checks the stage entry (phase =
## last phase, the stage line, the Навь tint) and each of the 3 stage moves with
## its telegraph. Saves <out_dir>/boss-<id>-stage.png, boss-<id>-<move>.png and
## boss-navi-<id>-log.txt. Started by boss_check_driver.gd when the user args
## hold `--navi-stage`: `-- --boss-check=<dir> --boss=<id> --navi-stage`.
extends Node

var out_dir: String = "user://navi_boss_check"
var boss_id: String = "kikimora"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []
var _boss: LairBoss

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[navi-boss] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

## Keeps the hero alive where he stands until `cond` holds (true) or max_frames.
func _wait(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if not is_instance_valid(_boss):
			return false
		if cond.call():
			return true
		_w.player.hp = maxf(_w.player.hp, 500.0)
		_w.player.fake = {}
		await get_tree().physics_frame
	return cond.call()

## Moment of a move worth a screenshot (its telegraph or its blow).
func _moment(id: String) -> Callable:
	var b := _boss
	match id:
		"kik_n_whirl":
			return func() -> bool: return b.st == "nv_whirl" and b.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "clod")
		"kik_n_reeds":
			return func() -> bool: return b.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "pend" and float(hz.t) > float(hz.warn) * 0.9)
		"kik_n_drown":
			return func() -> bool: return b.st == "nv_w" and b.t < 0.3
		"likho_n_eclipse":
			return func() -> bool: return b.st == "nv_sig" and b.t < 0.35
		"likho_n_twin_gaze":
			return func() -> bool: return b.st == "nv_gaze" and b.t < float(b.stage_move.time) - 0.5
		"likho_n_woe_rain":
			return func() -> bool: return b.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "woe" and float(hz.t) > float(hz.warn) * 0.8)
		"yaga_n_hut_call":
			return func() -> bool: return b.st == "nv_lock" and b.t < 0.25
		"yaga_n_broom_ring":
			return func() -> bool: return b.st == "nv_sweep" and b.hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "fire").size() > 6
		"yaga_n_cauldron":
			return func() -> bool: return b.st == "nv_w" and b.t < 0.3
	return func() -> bool: return b.st.begins_with("nv_") and b.st != "nv_w"

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			boss_id = a.trim_prefix("--boss=")
	var tbl := Navi.table()
	var rows: Array = (tbl.get("boss_stages", {}) as Dictionary).get(boss_id, [])
	if rows.is_empty():
		_ok(false, "no stages for %s" % boss_id)
		_finish()
		return
	Navi.level = int((rows[0] as Dictionary).from)
	_w.tier = { "kikimora": 1, "likho": 2, "yaga": 2, "morena": 3, "gorynych": 4, "koschei": 5 }.get(boss_id, 1)
	var lw := LairBoss.arena_w(boss_id)
	var layout := { "w": lw, "plats": LairBoss.arena_plats(boss_id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_w.start_room(layout, rng)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	_boss = LairBoss.make(boss_id)
	_boss.title = String(Tune.row("bosses", boss_id).get("name", Tune.row("locations", str(_w.tier)).get("boss_name", boss_id)))
	_w.spawn_enemy(_boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 777)
	await get_tree().physics_frame
	var base := float(Tune.row("bosses", boss_id).hp)
	_ok(_boss.stage_rows.size() == 1 and _boss.last_phase() == 4 and _boss.max_hp >= base * NaviStage.hp_mult(rows) - 0.5,
		"виток %d: %s has %d stage, hp %d (base %d), marks %s" % [Navi.level, boss_id, _boss.stage_rows.size(), _boss.max_hp, base, _boss.stats.phase_marks])
	p.position = Vector2(_boss.position.x - 380.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _wait(func() -> bool: return _boss.introduced and not _boss.asleep, 120)
	await _wait(func() -> bool: return false, 30)
	# down to just under the stage mark in one blow (the bosses' own gates off)
	_boss.gate_off = true
	var h := Hit.make(Hit.Kind.STRIKE, _boss.hp - _boss.stage_mark(1) * _boss.max_hp + 2.0, p.position.x, 0.0)
	h.source = p
	_boss.hurt(h)
	_boss.summon_queue.clear()
	var row: Dictionary = rows[0]
	var ok := await _wait(func() -> bool: return _boss.in_stage() and _boss.st == "roar" and _boss.stage_ring_t < float(_boss.stat("roar_time")) * 0.6, 200)
	_ok(ok and _boss.phase == _boss.last_phase() and _boss.line == String(row.line), "stage «%s» entered: phase %d/%d, line «%s»" % [row.name, _boss.phase, _boss.last_phase(), _boss.line])
	_ok(_boss.modulate.b > _boss.modulate.r or _boss.modulate != Color.WHITE, "Навь tint: %s" % _boss.modulate)
	await _shot("boss-%s-stage.png" % boss_id)
	await _wait(func() -> bool: return _boss.st == "idle", 400)
	for m: Dictionary in row.moves:
		var id := String(m.id)
		await _wait(func() -> bool: return _boss.st == "idle", 900)
		p.position.x = clampf(_boss.position.x - 330.0, 200.0, lw - 200.0)
		_w.cam.reset_smoothing()
		var started := _boss.start_stage_move(id, p.position)
		var wind := _boss.t
		ok = started and await _wait(_moment(id), 900)
		_ok(ok and wind >= float(_boss.stat("min_windup")) - 0.001, "%s «%s»: wind-up %.2f s, seen %s" % [id, m.name, wind, _boss.st])
		await _shot("boss-%s-%s.png" % [boss_id, id.trim_prefix(id.get_slice("_n_", 0) + "_n_")])
	await _wait(func() -> bool: return _boss.st == "idle", 900)
	_ok(_boss.on_break() and _boss.dead, "the break finishes her in the last stage")
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("boss-navi-%s-log.txt" % boss_id), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	Navi.level = 0
	get_tree().quit(1 if _fails > 0 else 0)
