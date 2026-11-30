## Scripted encounter check (redesign plan У-2, У-3; ТЗ GD-08, LD-6, GD-09):
## builds a level of one seed with encounters per location, turns its first
## заслон into each case in turn (the four first kinds, lamp, hunt, guard and
## the six location encounters, each in its own location), walks the hero in
## and saves <out_dir>/encounter-<name>.png a few seconds after it starts
## (the lamp again once it is out: encounter-lamp-out.png), then the «Нить
## дня» results screen (daily-screen.png), plus encounter-check-log.txt.
## Started by world.gd with `-- --encounter-check=<dir>` (a legacy flag: no run).
extends Node

## name -> [encounter id, location tier].
const KINDS: Dictionary = { "ambush": ["ambush_kapishche", 1], "defend": ["chur_defend", 1], "bombard": ["bombard_ledge", 1], "nest": ["nest_brood", 1],
	"lamp": ["chur_lamp", 1], "hunt": ["hunt_runner", 3], "guard": ["kladovaya", 5],
	"frost_blizzard_ambush": ["frost_blizzard_ambush", 3], "forest_bat_nest": ["forest_bat_nest", 2],
	"bridge_hold": ["bridge_hold", 4], "drake_nest": ["drake_nest", 4], "statue_vigil": ["statue_vigil", 5],
	"leshy_circle": ["leshy_circle", 2], "frost_bombard": ["frost_bombard", 3] }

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

## The level of `tier` (its location's library) and its first заслон encounter.
func _base(tier: int) -> Array:
	var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier), Tune.table(EncounterRunner.TABLE))
	var lib := String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "swamp"))
	var base := LevelGen.build(LevelGen.level_seed(4242, tier), tier, LevelGen.library(lib), t, { "elites_ok": true })
	var first: Dictionary = {}
	for en: Dictionary in base.encounters:
		if String(en.stage) == "zaslon" and first.is_empty():
			first = en
	return [base, first]

func _run() -> void:
	await _frames(3)
	var bases := {}
	for kind: String in KINDS:
		var tier: int = KINDS[kind][1]
		if not bases.has(tier):
			bases[tier] = _base(tier)
		var base: Dictionary = bases[tier][0]
		var first: Dictionary = bases[tier][1]
		_check(not first.is_empty(), "level of tier %d has a first заслон: %s" % [tier, first])
		if first.is_empty():
			continue
		_w.tier = tier
		var lv := base.duplicate()
		var en := first.duplicate()
		en.id = KINDS[kind][0]
		en.kind = String(EncounterRunner.row(Tune.table(EncounterRunner.TABLE), String(en.id)).kind)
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
		if kind == "lamp" and site:
			site.runner.chur_hp = 0.0  # the lamp goes out: the room holds out_dark
			await _frames(60)
			_check(site.runner.lamp_out and _w.darkness != null and is_equal_approx(_w.darkness.hold, float(site.runner.kind_row.out_dark)),
				"lamp out: darkness held at %.2f, state %s" % [_w.darkness.hold if _w.darkness else -1.0, site.runner.state])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("encounter-lamp-out.png"))
			_note("screenshot encounter-lamp-out.png")
		if kind == "guard" and site:
			_check(site.items.size() == int(site.runner.kind_row.items), "guard: %d клады stand" % site.items.size())
		if kind == "hunt" and site:
			_check(site.quarry != null, "hunt: the quarry is marked")
	# GD-09: the «Нить дня» results screen.
	var ds := DailyScreen.new()
	ds.day = 20261129
	ds.res = { "tier": 3, "time": 1234.5, "kills": 187 }
	ds.best = ds.res
	ds.new_best = true
	_w.show_screen(ds, 40)
	await _frames(10)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("daily-screen.png"))
	_note("screenshot daily-screen.png: %s" % " | ".join(ds.lines()))
	ds.close()
	# GD-05: the rest stop's «Тёмная тропа» door beside the ordinary one.
	var doors: Array[Door] = []
	for info: Dictionary in [{ "type": "next_loc", "god": "", "arg": "Царство Морены" }, { "type": "next_dark", "god": "", "path": RoutePaths.DARK, "arg": "Царство Морены" }]:
		var d := Door.new()
		d.info = info
		d.position = _w.player.position + Vector2(220.0 + 260.0 * doors.size(), 0.0)
		_w.add_child(d)
		doors.append(d)
	await _frames(10)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("door-next-dark.png"))
	_note("screenshot door-next-dark.png: %s / %s" % [doors[0].label(), doors[1].label()])
	_finish()

func _finish() -> void:
	_note("done, %d failures" % _fail)
	var f := FileAccess.open(out_dir.path_join("encounter-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log))
	get_tree().quit(1 if _fail > 0 else 0)
