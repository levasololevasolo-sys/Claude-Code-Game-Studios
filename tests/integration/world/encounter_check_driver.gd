## Scripted encounter check (redesign plan У-2, У-3): builds the Swamp level of
## one seed with encounters, turns its first заслон into each kind in turn
## (ambush, defend, bombard, nest), walks the hero in and saves
## <out_dir>/encounter-<kind>.png a few seconds after it starts, plus
## encounter-check-log.txt. Started by world.gd with
## `-- --encounter-check=<dir>` (a legacy flag: no run).
extends Node

const KINDS: Dictionary = { "ambush": "ambush_kapishche", "defend": "chur_defend", "bombard": "bombard_ledge", "nest": "nest_brood" }

var out_dir: String = "user://encounter_check"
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
	print("[encounter-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _run() -> void:
	await _frames(3)
	var tier := 1
	_w.tier = tier
	var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier), Tune.table(EncounterRunner.TABLE))
	var base := LevelGen.build(LevelGen.level_seed(4242, tier), tier, LevelGen.library("swamp"), t, { "elites_ok": true })
	var first: Dictionary = {}
	for en: Dictionary in base.encounters:
		if String(en.stage) == "zaslon" and first.is_empty():
			first = en
	_check(not first.is_empty(), "level has a first заслон: %s" % [first])
	if first.is_empty():
		_finish()
		return
	for kind: String in KINDS:
		var lv := base.duplicate()
		var en := first.duplicate()
		en.id = KINDS[kind]
		en.kind = kind
		lv.encounters = [en]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		_w.start_level(lv, rng)
		await _frames(2)
		var p := _w.player
		p.scripted = true
		p.inv = 1.0e6
		var lr := _w.level_room
		var rc := lr.room_rect(int(en.room))
		p.position = lr.cell_floor(lr.stand_near(Vector2i(int(rc.get_center().x / lr.cell) - 4, int(rc.get_center().y / lr.cell)), int(en.room)))
		p.velocity = Vector2.ZERO
		_w.cam.reset_smoothing()
		var site: EncounterSite = null
		for c in lr.get_children():
			if c is EncounterSite:
				site = c
		await _frames(150)
		_check(site != null and site.runner.state == "active", "%s started (state %s, %d enemies)" % [kind, site.runner.state if site else "-", site.mine.size() if site else 0])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("encounter-%s.png" % kind))
		_note("screenshot encounter-%s.png" % kind)
	_finish()

func _finish() -> void:
	_note("done, %d failures" % _fail)
	var f := FileAccess.open(out_dir.path_join("encounter-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log))
	get_tree().quit(1 if _fail > 0 else 0)
