## Stub tour (placeholder audit 2026-12-01): builds the graph level of every
## tier (1..5) and shoots every room with the hero at its centre, enemies
## frozen but visible, so a person can scan the whole game for stand-in art.
## Saves <out_dir>/t<tier>-<NN>-<kind>-<id>.png and tour-log.txt.
## Started by world.gd with `-- --stub-tour=<dir>` (optional `--tour-tiers=1,2`).
extends Node

const SEED: int = 4242

var out_dir: String = "user://stub_tour"
var tiers: Array = [1, 2, 3, 4, 5]
## Only rooms whose id contains one of these ("" = every room); --tour-only=a,b.
var only: PackedStringArray = []
## Crack stage shown on breakable walls (0..2); --tour-wall-hits=N.
var wall_hits: int = 0
var _w: World
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tour-tiers="):
			tiers = Array(a.trim_prefix("--tour-tiers=").split(",")).map(func(x: String) -> int: return int(x))
		elif a.begins_with("--tour-wall-hits="):
			wall_hits = int(a.trim_prefix("--tour-wall-hits="))
		elif a.begins_with("--tour-only="):
			only = a.trim_prefix("--tour-only=").split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 6
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[stub-tour] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(file))

func _enter(tier: int) -> Dictionary:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier), Tune.table("encounters"))
	var lv := LevelGen.build(LevelGen.level_seed(SEED, tier), tier, lib, t, {})
	_w.tier = tier
	for n: Node in _w.get_children():
		if n is Prologue:
			n.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(8)
	_freeze()
	_note("tier %d lib %s rooms %d" % [tier, String(loc.get("lib", "")), (lv.rooms as Array).size()])
	return lv

func _freeze() -> void:
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and not (e as Enemy).prop:
			(e as Enemy).process_mode = Node.PROCESS_MODE_DISABLED
		if e is BreakableWall and wall_hits > 0:
			(e as BreakableWall).hits = wall_hits
			e.queue_redraw()

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(30)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
		_w.director.screen = null
	for tier: int in tiers:
		var lv := await _enter(tier)
		var lr := _w.level_room
		var n := 0
		for r: Dictionary in lv.rooms:
			var ri := int(r.i)
			if not only.is_empty() and not Array(only).any(func(o: String) -> bool: return String(r.id).contains(o)):
				n += 1
				continue
			var rc := lr.room_rect(ri)
			var c := lr.stand_near(lr.cell_of(rc.get_center()), ri)
			_w.player.position = lr.cell_floor(c)
			_w.player.velocity = Vector2.ZERO
			_w.player.scripted = true
			_w.player.fake = {}
			get_tree().paused = false
			if _w.director and _w.director.screen:
				_w.director.screen.queue_free()
				_w.director.screen = null
			_w.cam.position_smoothing_enabled = false
			_w.cam.reset_smoothing()
			_freeze()
			await _frames(12)
			var f := "t%d-%02d-%s-%s.png" % [tier, n, String(r.kind), String(r.id).replace("~", "_")]
			await _shot(f)
			_note("%s at %s" % [f, _w.player.position])
			n += 1
	FileAccess.open(out_dir.path_join("tour-log.txt"), FileAccess.WRITE).store_string("\n".join(_log) + "\n")
	CheckExit.quit(self)
