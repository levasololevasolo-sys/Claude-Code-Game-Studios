## Level rework (level review 2026-11-30, LR-6, LR-21, LR-22): screenshots of
## the surface strip of tiers 1-3 (every room of module row 0 and the first
## rooms under it), one frame with the hero in the room and one of the whole
## room, plus a log of the rooms shot. Evidence for the open rooms under the sky.
## Run: godot --path . -- --surface-shots=<dir> --save=user://shots.json --fresh
extends Node

var out_dir: String = "user://surface_shots"
var tiers: Array = [1, 2, 3]
var seeds: Array = [9001]
var _w: World
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img.get_width() > 1600:
		img.resize(1600, 900, Image.INTERPOLATE_BILINEAR)
	img.save_png(out_dir.path_join(file))

func _freeze() -> void:
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(30)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	for tier: int in tiers:
		for sd: int in seeds:
			await _do(tier, sd)
	FileAccess.open(out_dir.path_join("log.txt"), FileAccess.WRITE).store_string("\n".join(_log) + "\n")
	CheckExit.quit(self)

func _do(tier: int, sd: int) -> void:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, {})
	_w.tier = tier
	for n: Node in _w.get_children():
		if n is Prologue:
			n.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(3)
	_freeze()
	for r: Dictionary in lv.rooms:
		if String(r.kind) == "link" or int(r.y) > 3:
			continue
		var ri := int(r.i)
		var lr := _w.level_room
		var c := lr.stand_near(lr.cell_of(lr.room_rect(ri).get_center()), ri)
		if String(r.kind) == "entry":
			for m: Dictionary in lv.marks:
				if String(m.ch) == "P":
					c = m.c
		_w.player.position = lr.cell_floor(c)
		_w.player.velocity = Vector2.ZERO
		_w.player.scripted = true
		_w.player.fake = {}
		get_tree().paused = false
		_w.cam.position_smoothing_enabled = false
		_w.cam.reset_smoothing()
		await _frames(25)
		_freeze()
		var f := "t%d-%02d-%s-%s.png" % [tier, ri, String(r.kind), String(r.id)]
		await _shot(f)
		_log.append("%s sky %s band %s name %s" % [f, str(r.get("sky", false)), str(r.get("band", "")), String(r.name)])
