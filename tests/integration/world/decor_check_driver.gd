## Placement check of everything laid loose in a level (location bugs
## 2026-12-08: a helmet, a wheel and a heap hanging over pits and slopes, a frog
## half in the water, a totem in the air, a weapon drop inside the rock).
## For every location (1..5) and three seeds it builds the level, enters it and
## checks:
## - every dress piece on the floor stands on solid rock under its whole width,
##   with open air over that floor and no ramp under it; a hanging piece hangs
##   under rock along its whole width; no piece tagged "none" is laid;
## - every crossroads idol stands on a floor cell with room to stand;
## - every curio stands on flat floor with no rock over its width;
## - a weapon dropped anywhere in a room (in the rock, in the air) comes to
##   rest on a floor with open air over it (LevelRoom.rest_point);
## - a centred world label next to a wall is kept inside the open air.
## Saves <out_dir>/decor-<loc>.png (the most dressed surface room of each
## location) and decor-check-log.txt. Started by world.gd with
## `-- --decor-check=<dir>`; run it with `--fresh --save=user://decor_save.json`.
extends Node

const SEEDS: Array[int] = [9001, 9002, 9003]
## World children that live across levels by design.
const KEEP: Array[String] = []

var out_dir: String = "user://decor_check"
var _w: World
var _log: PackedStringArray = []
var _fail: int = 0
var _checked: int = 0
## Kind -> count of world children of a previous level still there after start_level.
var _survivors: Dictionary = {}

func _kind(n: Node) -> String:
	var sc: Script = n.get_script()
	return sc.get_global_name() if sc and sc.get_global_name() != "" else n.get_class()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 3
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[decor-check] ", s)

## Counts a check; only failures are logged one by one.
func _check(ok: bool, what: String) -> void:
	_checked += 1
	if not ok:
		_fail += 1
		_note("FAIL " + what)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	img.save_png(out_dir.path_join(file))
	_note("screenshot " + file)

func _enter(tier: int, sd: int) -> Dictionary:
	RunRoute.active = []
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, {})
	_w.tier = tier
	for n: Node in _w.get_children():
		if n is Prologue:
			n.queue_free()
	var before := {}
	for n: Node in _w.get_children():
		before[n.get_instance_id()] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(4)
	# nothing laid in the last level may stay in this one
	for n: Node in _w.get_children():
		if before.has(n.get_instance_id()) and n is Node2D and n != self and not n.is_queued_for_deletion():
			_survivors[_kind(n)] = int(_survivors.get(_kind(n), 0)) + 1
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and not (e as Enemy).prop:
			(e as Enemy).process_mode = Node.PROCESS_MODE_DISABLED
			(e as Enemy).visible = false
	return lv

## Dress pieces of the level: each LevelDecor's placements.
func _decor_checks(lr: LevelRoom, tag: String) -> Dictionary:
	var best := { "n": 0, "room": -1 }
	var c := lr.cell
	for n: Node in lr.get_children():
		var dec := n as LevelDecor
		if dec == null:
			continue
		var list := dec.placements()
		if int(dec.room.get("band", 0)) == 0 and list.size() > int(best.n):
			best = { "n": list.size(), "room": int(dec.room.i) }
		var none := {}
		for row: Dictionary in LevelDecor.pieces(String(dec.spec.get("dress", "")), "cave" if int(dec.room.get("band", 0)) > 0 else "surface"):
			if LevelDecor.place_of(row) == "none":
				none[String(row.file)] = true
		for pl: Dictionary in list:
			var r: Rect2 = pl.rect
			var what := "%s room %d %s at %s" % [tag, int(dec.room.i), String(pl.file).get_file(), str(r)]
			_check(not none.has(String(pl.file)), what + ": a piece tagged none is laid")
			var cx0 := floori((r.position.x + 1.0) / c)
			var cx1 := floori((r.end.x - 1.0) / c)
			if String(pl.place) == "ceiling":
				var cy := roundi((r.position.y + 6.0) / c) - 1
				for x in range(cx0, cx1 + 1):
					_check(lr.solid(Vector2i(x, cy)), what + ": hangs from air at column %d" % x)
				continue
			var fy := roundi((r.end.y - 6.0) / c)
			for x in range(cx0, cx1 + 1):
				var cell := Vector2i(x, fy)
				_check(lr.solid(cell), what + ": no floor under column %d (pit, water or slope edge)" % x)
				_check(not lr.solid(cell - Vector2i(0, 1)), what + ": rock over the floor at column %d" % x)
				_check(not lr.ramp_cells.has(cell - Vector2i(0, 1)), what + ": stands in a ramp at column %d" % x)
	return best

func _idol_checks(lr: LevelRoom, tag: String) -> void:
	for n: Node in lr.get_children():
		var fi := n as ForkIdols
		if fi == null:
			continue
		for idol: Dictionary in fi.idols:
			var p: Vector2 = idol.pos
			var cell := lr.cell_of(p - Vector2(0, 1))
			_check(lr.standable(cell), "%s idol %s at %s floats or stands in rock" % [tag, String(idol.kind), str(p)])

func _curio_checks(lr: LevelRoom, tag: String) -> void:
	for n: Node in _w.get_children():
		var cp := n as CurioProp
		if cp == null:
			continue
		var cell := lr.cell_of(cp.position - Vector2(0, 1))
		for dx in range(-2, 3):
			var cc := cell + Vector2i(dx, 0)
			_check(not lr.solid(cc) and lr.solid(cc + Vector2i(0, 1)), "%s curio %s at %s: no flat floor at %+d" % [tag, String(cp.row.get("id", "?")), str(cp.position), dx])

## Drops at a grid of points over every room (in the rock, in the air) rest
## on a floor with open air over it.
func _drop_checks(lr: LevelRoom, tag: String) -> void:
	var lv: Dictionary = lr.level
	for ri in (lv.rooms as Array).size():
		var rc := lr.room_rect(ri)
		for fx in [0.2, 0.5, 0.8]:
			for fy in [0.15, 0.5, 0.85]:
				var p := rc.position + rc.size * Vector2(fx, fy)
				var q := lr.rest_point(p)
				if q == p:
					continue  # nothing open near: left where it is
				var cell := lr.cell_of(q - Vector2(0, 1))
				_check(not lr.solid(cell) and lr.floor_cell(cell + Vector2i(0, 1)), "%s drop from %s rests at %s, not on a floor" % [tag, str(p), str(q)])

## A centred label box near a wall slides into the open air of its row.
func _label_checks(lr: LevelRoom, tag: String) -> void:
	var lv: Dictionary = lr.level
	var done := 0
	for ri in (lv.rooms as Array).size():
		if done >= 6:
			break
		var rc := lr.room_rect(ri)
		var p := lr.cell_floor(lr.stand_near(lr.cell_of(rc.position + Vector2(lr.cell * 1.5, rc.size.y * 0.6)), ri)) - Vector2(0, 90)
		var span := lr.open_span(p)
		if span == Vector2.ZERO or span.y - span.x < 300.0:
			continue
		var box := WorldText.fit_box(p.x, 440.0, 300.0, span, WorldText.ROOM_MARGIN, WorldText.ROOM_MIN_W)
		var half := minf(300.0, box.y) * 0.5
		_check(box.x - half >= span.x + WorldText.ROOM_MARGIN - 0.5 and box.x + half <= span.y - WorldText.ROOM_MARGIN + 0.5,
			"%s label at %s runs into the rock (span %s, box %s)" % [tag, str(p), str(span), str(box)])
		done += 1

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(20)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	for tier in range(1, 6):
		var loc := String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "?"))
		for sd: int in SEEDS:
			var before := _fail
			var lv := await _enter(tier, sd)
			var lr := _w.level_room
			var tag := "%s/%d" % [loc, sd]
			var best := _decor_checks(lr, tag)
			_idol_checks(lr, tag)
			_curio_checks(lr, tag)
			_drop_checks(lr, tag)
			_label_checks(lr, tag)
			_note("%s: %d rooms, %d failed so far (+%d)" % [tag, (lv.rooms as Array).size(), _fail, _fail - before])
			if sd == SEEDS[0] and int(best.room) >= 0:
				var rc := lr.room_rect(int(best.room))
				var c := lr.stand_near(lr.cell_of(rc.get_center()), int(best.room))
				_w.player.position = lr.cell_floor(c)
				_w.player.velocity = Vector2.ZERO
				_w.player.scripted = true
				get_tree().paused = false
				if _w.cam_follow:
					_w.cam_follow.reset()
				_w.cam.reset_smoothing()
				await _frames(12)
				await _shot("decor-%s.png" % loc)
	_note("world children kept from an earlier level: %s" % str(_survivors))
	for k: String in _survivors:
		_check(k in KEEP, "a %s of an earlier level stayed in the next one (x%d)" % [k, int(_survivors[k])])
	_note("DONE: %d checks, %d failed" % [_checked, _fail])
	var f := FileAccess.open(out_dir.path_join("decor-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
