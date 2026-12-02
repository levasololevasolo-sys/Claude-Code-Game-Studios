## Room frame check (audit of 2026-11-30, after the Водяной dead end): in every
## tall room of the level libraries (two modules high or more: 720 px and up)
## the hero stays inside the frame wherever he can stand. The Водяной hall hid
## its exit because the camera never showed the bottom of a room as tall as
## the view; this walks every tall room the generator lays out, not only the
## arenas (--arena-exit-check covers those after each finisher).
##
## For each location (tiers 1..5, or `--room-frame-tiers=1,3`) it builds
## `--room-frame-seeds=N` levels (default 3) and, in each room at least two
## modules high whose template was not seen yet, puts the hero on up to
## SPOTS_PER_ROOM floor cells (always the lowest, the leftmost and the
## rightmost), lets the camera settle the way play does and checks the hero's
## box lies in the frame. The log ends with the library coverage: tall
## templates checked / tall templates in the location's library.
## Saves <out_dir>/room-frame-check-log.txt and one screenshot per failure.
## Started by world.gd with `-- --room-frame-check=<dir>`; run it with
## `--fresh --save=user://room_frame.json` (tools/ci/run_checks.sh room-frame).
extends Node

## Pixels of the hero that may stick out of the frame before it counts as hidden.
const EDGE_SLACK: float = 8.0
## First level seed; seed k of a tier is BASE_SEED + 7919 * k.
const BASE_SEED: int = 304389271
## Floor spots probed per room.
const SPOTS_PER_ROOM: int = 8
## Screenshots of failures kept (the log has every one).
const MAX_SHOTS: int = 24

var out_dir: String = "user://room_frame_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0
var _shots: int = 0
## Frames the camera gets to settle on each spot (`--room-frame-settle=N`).
var _settle: int = 14

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	RunDirector.level_seed_override = BASE_SEED
	_run.call_deferred()

# ---------------- helpers ----------------

func _note(s: String) -> void:
	_log.append(s)
	print("[room-frame-check] ", s)

func _check(ok: bool, what: String) -> void:
	if not ok:
		_note("FAIL " + what)
		_fail += 1

func _keep_alive() -> void:
	if _w.player and is_instance_valid(_w.player):
		_w.player.hp = maxf(_w.player.hp, 1.0e5)
		_w.player.inv = maxf(_w.player.inv, 5.0)

func _frames(n: int) -> void:
	for i in n:
		_keep_alive()
		await get_tree().physics_frame

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		_keep_alive()
		await get_tree().physics_frame
	return cond.call()

func _take_screens(n: int = 8) -> void:
	for i in n:
		var s := _d.screen
		if s != null and s.has_method("take"):
			s.call("take", 0)
		else:
			return
		await _frames(10)

## The hero's box on screen (viewport px): feet at the origin, Player.H tall.
func _hero_screen_rect() -> Rect2:
	var p := _w.player
	var xf := p.get_global_transform_with_canvas()
	var feet := xf.origin
	var head := xf * Vector2(0, -Player.H)
	return Rect2(Vector2(feet.x - 10.0, head.y), Vector2(20.0, feet.y - head.y))

func _hero_in_frame() -> bool:
	var vp := get_viewport().get_visible_rect().grow(EDGE_SLACK)
	var r := _hero_screen_rect()
	return vp.has_point(r.position) and vp.has_point(r.end)

## Puts the hero (standing, facing `face`) on world feet point `at`, lets the
## camera settle and says whether the hero is in the frame.
func _seen_at(at: Vector2, face: int) -> bool:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	p.face = face
	await _frames(3)
	if _w.cam:
		_w.cam.reset_smoothing()
	await _frames(_settle)
	if _w.cam:
		_w.cam.reset_smoothing()
	await _frames(2)
	return _hero_in_frame()

## Camera state for a failure line: centre, limits, the room the flow follows.
func _cam_note() -> String:
	var c := _w.cam
	if c == null:
		return "-"
	return "centre %s limits %d..%d x %d..%d room %d" % [c.get_screen_center_position(), c.limit_left, c.limit_right, c.limit_top, c.limit_bottom, _d.flow.cur_room if _d.flow else -1]

## Floor cells of room `ri` the hero can stand on, as world feet points: the
## lowest, the leftmost and the rightmost first, then spread over the rest.
func _floor_spots(ri: int) -> Array[Vector2]:
	var lr := _w.level_room
	var r: Dictionary = lr.level.rooms[ri]
	var x0 := int(r.x) * lr.mw
	var y0 := int(r.y) * lr.mh
	var out: Array[Vector2] = []
	for y in range(y0, y0 + int(r.h) * lr.mh):
		for x in range(x0, x0 + int(r.w) * lr.mw):
			var c := Vector2i(x, y)
			if lr.at(c) != "." or lr.at(c + Vector2i(0, -1)) != "." or lr.at(c + Vector2i(0, -2)) == "#":
				continue
			var below := lr.at(c + Vector2i(0, 1))
			if below == "#" or below == "=":
				out.append(lr.cell_floor(c))
	if out.size() <= SPOTS_PER_ROOM:
		return out
	var pick: Array[Vector2] = []
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y if a.y != b.y else a.x < b.x)
	pick.append(out[0])
	var lo := out[0]
	var hi := out[0]
	for v in out:
		if v.x < lo.x:
			lo = v
		if v.x > hi.x:
			hi = v
	for v in [lo, hi]:
		if not pick.has(v):
			pick.append(v)
	var step := float(out.size()) / float(SPOTS_PER_ROOM - pick.size() + 1)
	var i := 1
	while pick.size() < SPOTS_PER_ROOM and i * step < out.size():
		var v := out[int(i * step)]
		if not pick.has(v):
			pick.append(v)
		i += 1
	return pick

## Template ids of the location's library at least two modules high.
func _tall_ids(tier: int) -> Array[String]:
	var lib := String(RunRoute.row(tier).get("lib", "swamp"))
	var out: Array[String] = []
	var f := FileAccess.open("res://assets/data/room_templates_%s.json" % lib, FileAccess.READ)
	if f == null:
		return out
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return out
	var tpls: Variant = (d as Dictionary).get("templates", [])
	var rows: Array = tpls.values() if tpls is Dictionary else tpls
	for t: Variant in rows:
		if t is Dictionary and int((t as Dictionary).get("h", 1)) >= 2:
			out.append(String((t as Dictionary).get("id", "")))
	return out

# ---------------- the run ----------------

func _enter(tier: int, seed_value: int) -> bool:
	RunDirector.level_seed_override = seed_value
	_d.run.tier = tier
	_d.run.stage = "room"
	_d.run.room_k = 1
	_d.run.reward = {}
	_d.run.hp = _d.run.max_hp
	_d.enter_room()
	await _wait(func() -> bool: return _d.screen != null or (_d.phase == "level" and _d.flow != null), 600)
	await _take_screens()
	return await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null and _w.level_room != null, 600)

func _run() -> void:
	_d = _w.director
	var ok := await _wait(func() -> bool: return _d.screen != null or (_d.phase == "level" and _d.flow != null))
	await _take_screens()
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	if not ok:
		_check(false, "the run starts on a graph level")
		return _finish()
	var tiers: Array = [1, 2, 3, 4, 5]
	var seeds := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--room-frame-tiers="):
			tiers = Array(a.trim_prefix("--room-frame-tiers=").split(",")).map(func(t: String) -> int: return int(t))
		elif a.begins_with("--room-frame-settle="):
			_settle = maxi(1, int(a.trim_prefix("--room-frame-settle=")))
		elif a.begins_with("--room-frame-seeds="):
			seeds = maxi(1, int(a.trim_prefix("--room-frame-seeds=")))
	var spots_total := 0
	for tier: int in tiers:
		var lib_tall := _tall_ids(tier)
		var seen: Dictionary = {}
		for k in seeds:
			if not await _enter(tier, BASE_SEED + 7919 * k):
				_check(false, "tier %d seed %d: the level is up (phase %s)" % [tier, k, _d.phase])
				continue
			var lr := _w.level_room
			for ri in (lr.level.rooms as Array).size():
				var r: Dictionary = lr.level.rooms[ri]
				if int(r.h) < 2 or seen.has(String(r.id)):
					continue
				seen[String(r.id)] = true
				var hidden: Array[String] = []
				for sp in _floor_spots(ri):
					for face in [1, -1]:
						spots_total += 1
						if not await _seen_at(sp, face):
							hidden.append("%s face %d screen %s cam %s" % [sp, face, _hero_screen_rect(), _cam_note()])
							if _shots < MAX_SHOTS:
								_shots += 1
								await RenderingServer.frame_post_draw
								get_viewport().get_texture().get_image().save_png(out_dir.path_join("room-frame-%d-%s-%d.png" % [tier, String(r.id), _shots]))
				_check(hidden.is_empty(), "tier %d room %s (%dx%d modules, %s): the hero is out of the frame at %s" % [tier, r.id, int(r.w), int(r.h), r.kind, hidden])
		var covered := lib_tall.filter(func(id: String) -> bool: return seen.has(id))
		var missing := lib_tall.filter(func(id: String) -> bool: return not seen.has(id))
		_note("tier %d: %d tall rooms checked, library coverage %d/%d%s" % [tier, seen.size(), covered.size(), lib_tall.size(),
			(", not laid out by these seeds: %s" % [missing]) if not missing.is_empty() else ""])
	_note("%d hero positions probed" % spots_total)
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("room-frame-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
