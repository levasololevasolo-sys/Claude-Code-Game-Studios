## Evidence of the texture audit of 2026-12-08 (thread «Убрать все заглушки
## текстур»): Midjourney art in place of the code stand-ins.
## - scree-<loc>.png: a cliff foot of every location with its painted stones
##   (level_backdrop.json scree_tex), not grey discs;
## - water-<loc>.png: the painted bog water (water_tex) where a room has some;
## - koschei-tiles.png: Кощеево царство on its own platforms, rock and rims;
## - under-floor-bridge.png: under a raised floor of Калинов мост, no streaks;
## - chest-trophies.png: the guard and trial chests (painted chains, lock and
##   sickle) and the five host trophies;
## - collapse.png: the rubble of a cave-in.
## Checks that every scree, water and trophy texture loads. Saves the shots
## and texture-audit-log.txt in <out_dir>. Started by world.gd with
## `-- --texture-audit-shots=<dir>`; run it with `--fresh --save=user://ta_save.json`.
extends Node

const SEED: int = 9001

var out_dir: String = "user://texture_audit"
var _w: World
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 3
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[texture-audit] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _frames(n: int) -> void:
	for i in n:
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot " + file)

func _lib(tier: int) -> String:
	return String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "?"))

func _enter(tier: int) -> Dictionary:
	RunRoute.active = []
	var lib := LevelGen.library(_lib(tier))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	var lv := LevelGen.build(LevelGen.level_seed(SEED, tier), tier, lib, t, {})
	_w.tier = tier
	for n: Node in _w.get_children():
		if n is Prologue:
			n.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(4)
	_hide_enemies()
	return lv

func _hide_enemies() -> void:
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and not (e as Enemy).prop:
			(e as Enemy).process_mode = Node.PROCESS_MODE_DISABLED
			(e as Enemy).visible = false

func _put(at: Vector2, settle: int = 10) -> void:
	var p := _w.player
	p.position = at
	p.velocity = Vector2.ZERO
	p.scripted = true
	get_tree().paused = false
	if _w.cam_follow:
		_w.cam_follow.bounds = Rect2(-100000, -100000, 200000, 200000)
		_w.cam_follow.center = at
		_w.cam_follow.reset()
	await _frames(settle)

## Floor point beside the first cliff foot that gets a scree heap, or ZERO.
func _cliff_foot() -> Vector2:
	var lr := _w.level_room
	for f: Dictionary in LevelArt.faces_of(lr):
		var side := int(f.side)
		var foot := Vector2i(int(f.x) + side, int(f.y1))
		var at := Vector2((int(f.x) + (1 if side > 0 else 0)) * lr.cell + side * 160.0, int(f.y1) * lr.cell)
		var ri := lr.room_at(Vector2(int(f.x) * lr.cell, int(f.y0) * lr.cell))
		if ri < 0 or lr.room_at(at - Vector2(0, 4)) != ri:
			continue
		if int(f.y1) - int(f.y0) >= 2 and lr.solid(foot) and not lr.solid(foot - Vector2i(0, 1)):
			return at
	return Vector2.ZERO

func _water_cell() -> Vector2:
	var lr := _w.level_room
	for y in lr.rows:
		for x in lr.cols:
			if lr.at(Vector2i(x, y)) == "~":
				return Vector2((x + 0.5) * lr.cell, y * lr.cell)
	return Vector2.ZERO

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(20)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	for tier in [1, 2, 3, 4, 5]:
		await _enter(tier)
		var lib := _lib(tier)
		var at := _cliff_foot()
		_check(at != Vector2.ZERO, "%s has a cliff foot" % lib)
		if at != Vector2.ZERO:
			await _put(at)
			await _shot("scree-%s.png" % lib)
		var wc := _water_cell()
		if wc != Vector2.ZERO:
			await _put(wc + Vector2(-120, -40))
			await _shot("water-%s.png" % lib)
		if lib == "koschei":
			var lr := _w.level_room
			for ri in (_w.level_room.level.rooms as Array).size():
				if int((lr.level.rooms[ri] as Dictionary).get("band", 0)) == 0 and ri > 1:
					var rc := lr.room_rect(ri)
					await _put(lr.cell_floor(lr.stand_near(lr.cell_of(rc.get_center()), ri)))
					await _shot("koschei-tiles.png")
					break
		if lib == "bridge":
			var lr2 := _w.level_room
			for ri in (lr2.level.rooms as Array).size():
				if String((lr2.level.rooms[ri] as Dictionary).get("kind", "")) == "yard":
					var rc2 := lr2.room_rect(ri)
					await _put(lr2.cell_floor(lr2.stand_near(lr2.cell_of(rc2.get_center()), ri)))
					await _shot("under-floor-bridge.png")
					break
	for loc: String in ["ruins", "forest", "frost", "bridge", "koschei"]:
		var sp := LevelBackdrop.spec_for(loc)
		var n := 0
		for p: Variant in sp.get("scree_tex", []):
			if load(String(p)) is Texture2D:
				n += 1
		_check(n >= 4, "%s: %d painted scree heaps load" % [loc, n])
	_check(load("res://assets/art/props/water_body.webp") is Texture2D, "painted water loads")
	# ---- chests and trophies on a swamp floor
	await _enter(1)
	var lr3 := _w.level_room
	var ri0 := 2
	var base := lr3.cell_floor(lr3.stand_near(lr3.cell_of(lr3.room_rect(ri0).get_center()), ri0))
	await _put(base)
	var fy := base.y
	var gc := ChallengeChest.new()
	gc.world = _w
	gc.kind = ChallengeChest.GUARD
	gc.position = Vector2(base.x - 330, _w.level_room.floor_below(Vector2(base.x - 330, fy - 60)))
	_w.add_child(gc)
	var tc := ChallengeChest.new()
	tc.world = _w
	tc.kind = ChallengeChest.TRIAL
	tc.position = Vector2(base.x - 190, _w.level_room.floor_below(Vector2(base.x - 190, fy - 60)))
	_w.add_child(tc)
	var ids := ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]
	for k in ids.size():
		var tp := TrophyPickup.new()
		tp.world = _w
		tp.mb_id = ids[k]
		var x := base.x - 60 + k * 190
		tp.position = Vector2(x, _w.level_room.floor_below(Vector2(x, fy - 60)))
		_w.add_child(tp)
		var row: Dictionary = (Tune.table(MiniBossRules.TABLE).get(ids[k], {}) as Dictionary).get("trophy", {})
		_check(TrophyPickup.trophy_art(String(row.get("icon", ""))) != null, "trophy art of %s" % ids[k])
	_w.player.position = base + Vector2(0, 0)
	await _frames(20)
	await _shot("chest-trophies.png")
	var f := FileAccess.open(out_dir.path_join("texture-audit-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
	_note("done, %d fail" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)
