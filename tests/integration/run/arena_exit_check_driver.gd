## Arena exit check (thread «Починить бой с Водяным и тупик после него",
## 2026-11-30). The owner killed Водяной, finished him, and could not go on:
## the way out of the arena runs down into the lower half of a two-screen
## hall, and the camera never showed the bottom 120 px of a room as tall as
## the view (CAM_OFFSET was added after the room limits), so the hero dropped
## out of the frame and the exit looked like a dead end.
##
## For every location (tiers 1..5, or `--arena-tiers=1,3`), on a real run:
##   Хозяин места: the dangerous door is chosen, the mini-boss wakes and falls,
##     the hero walks up and presses the real interact, the finisher plays;
##     then: control is back (not scripted, no scene, no busy finisher), the
##     trophy is taken with interact, every floor spot of the trail's rooms
##     shows the hero inside the frame, the trail's shrine and the room after
##     it are reachable on foot from where the boss fell (ReachModel on the
##     level grid), and the shrine pays and lets the level go on.
##   Хозяин логова: the lair boss falls, the finisher plays on interact,
##     control is back, the lair clears, the reward is taken, the doors open,
##     the hero is in the frame at each door and goes through one with interact.
## Saves <out_dir>/arena-<tier>-*.png and arena-exit-check-log.txt.
## Started by world.gd with `-- --arena-exit-check=<dir>`; run it with
## `--fresh --save=user://arena_save.json` (tools/ci/run_checks.sh arena-exit).
extends Node

## Pixels of the hero that may stick out of the frame before it counts as hidden.
const EDGE_SLACK: float = 8.0
## Level seed of every location: the owner's Swamp level of 2026-11-30.
const LEVEL_SEED: int = 304389271
## Floor spots probed per trail room (spread over the room's floor cells).
const SPOTS_PER_ROOM: int = 10

var out_dir: String = "user://arena_exit_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	# The owner's level (Swamp, run of 2026-11-30): Водяной in a two-screen hall.
	RunDirector.level_seed_override = LEVEL_SEED
	_run.call_deferred()

# ---------------- helpers ----------------

func _note(s: String) -> void:
	_log.append(s)
	print("[arena-exit-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _keep_alive() -> void:
	if _w.player and is_instance_valid(_w.player):
		_w.player.hp = maxf(_w.player.hp, 1.0e5)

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

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO

## Presses interact for real (the path a player takes, not a scripted hero).
func _press(action: StringName) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(2)

func _take_screens(n: int = 8) -> void:
	for i in n:
		var s := _d.screen
		if s is RuneOfferScreen:
			(s as RuneOfferScreen).take(0)
		elif s is GodChoiceScreen:
			(s as GodChoiceScreen).take(0)
		elif s != null and s.has_method("take"):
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

## True when the whole hero lies inside the frame (EDGE_SLACK allowed).
func _hero_in_frame() -> bool:
	var vp := get_viewport().get_visible_rect().grow(EDGE_SLACK)
	var r := _hero_screen_rect()
	return vp.has_point(r.position) and vp.has_point(r.end)

## Settles the camera on the hero at `at` the way play does (room limits
## follow cur_room) and says whether the hero is in the frame.
func _seen_at(at: Vector2) -> bool:
	_tp(at)
	await _frames(4)
	_w.cam.reset_smoothing()
	await _frames(20)
	_w.cam.reset_smoothing()
	await _frames(2)
	return _hero_in_frame()

## Camera state for a failure line: limits, screen centre, offset, the room the flow follows.
func _cam_note() -> String:
	var c := _w.cam
	return "(cam limits %d..%d x %d..%d, centre %s, offset %s, room %d)" % [c.limit_left, c.limit_right, c.limit_top, c.limit_bottom,
		c.get_screen_center_position(), c.offset, _d.flow.cur_room if _d.flow else -1]

## Floor cells of room `ri` the hero can stand on (empty, two free cells
## above, solid or one-way below), as world feet points.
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
	# Always keep the lowest floor (where the bug hid the hero), then spread.
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y if a.y != b.y else a.x < b.x)
	var pick: Array[Vector2] = [out[0]]
	var step := float(out.size()) / float(SPOTS_PER_ROOM - 1)
	for i in range(1, SPOTS_PER_ROOM):
		pick.append(out[mini(out.size() - 1, int(i * step))])
	return pick

## Reach over the whole level grid (ReachModel rules: walk, jump up to rise,
## gaps, falls, one-ways). Cells are Vector2i(row, col) as ReachModel keeps them.
func _reach_model() -> ReachModel:
	var lr := _w.level_room
	return ReachModel.new(lr.grid, maxi(1, lr.cols / lr.mw), maxi(1, lr.rows / lr.mh), true)

## The ReachModel stand cell under world feet point `p` (searches a few rows
## down from the point), or (-1, -1).
func _stand_cell(rm: ReachModel, p: Vector2) -> Vector2i:
	var c := _w.level_room.cell_of(p - Vector2(0, 4))
	for dy in 4:
		for dx in [0, -1, 1, -2, 2]:
			var rc := Vector2i(c.y + dy, c.x + int(dx))
			if rm.standable(rc.x, rc.y):
				return rc
	return Vector2i(-1, -1)

## True when some stand cell of room `ri` lies in `reg`.
func _room_in(reg: Dictionary, ri: int) -> bool:
	var lr := _w.level_room
	for k: Vector2i in reg:
		if lr.room_at(lr.cell_floor(Vector2i(k.y, k.x))) == ri:
			return true
	return false

# ---------------- the run ----------------

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok, "the run starts on a graph level")
	if not ok:
		return _finish()
	var tiers: Array = [1, 2, 3, 4, 5]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--arena-tiers="):
			tiers = Array(a.trim_prefix("--arena-tiers=").split(",")).map(func(t: String) -> int: return int(t))
	for tier: int in tiers:
		await _enter_tier(tier)
		if _d.phase != "level" or _d.flow == null:
			_check(false, "tier %d: the level is up (phase %s)" % [tier, _d.phase])
			continue
		await _mini_boss(tier)
		await _lair(tier)
	_finish()

func _enter_tier(tier: int) -> void:
	if _d.run.tier == tier and _d.phase == "level" and _d.run.stage == "room" and _d.run.room_k == 1:
		return
	_d.run.tier = tier
	_d.run.stage = "room"
	_d.run.room_k = 1
	_d.run.reward = {}
	_d.run.hp = _d.run.max_hp
	# The Перекрёсток door takes the dangerous door's fork when it rolls on the
	# last fork (RunDirector._place_mb_door): mark it seen, so every tier keeps its Хозяин.
	if not tier in _d.run.cross_tiers:
		_d.run.cross_tiers.append(tier)
	_d.enter_room()
	await _wait(func() -> bool: return _d.screen != null or (_d.phase == "level" and _d.flow != null), 600)
	await _take_screens()
	await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null, 600)
	await _frames(10)

# ---------------- Хозяин места ----------------

func _mini_boss(tier: int) -> void:
	var fl := _d.flow
	var slot := _d.mb_slot
	if slot.x < 0:
		_note("tier %d: no dangerous door in this level (MiniBossRules.door_ok), skipped" % tier)
		return
	var fork: Dictionary = _d.level.forks[slot.x]
	_tp(_w.level_room.room_rect(int(fork.room)).get_center())
	await _wait(func() -> bool: return fl.gates_set(slot.x), 300)
	fl.choose(slot.x, slot.y)
	await _frames(5)
	var mb := _d.miniboss
	if mb == null or not is_instance_valid(mb):
		_check(false, "tier %d: the Хозяин waits behind the dangerous door" % tier)
		return
	var id := mb.mb_id
	var lr := _w.level_room
	var arena := lr.room_at(mb.position - Vector2(0, 20))
	_note("tier %d: %s in room %d" % [tier, id, arena])
	_tp(mb.position + Vector2(-260, 0))
	await _wait(func() -> bool: return not mb.asleep and mb.introduced, 400)
	await _wait(func() -> bool: return mb.poster_t <= 0.0, 500)
	var fell_at := Vector2(mb.position.x, mb.ground())
	mb.hurt(Hit.make(Hit.Kind.STRIKE, mb.hp + 10.0, mb.position.x - 10.0, 0.0))
	ok_dead(mb, tier, id)
	await _frames(20)
	var fin := _finisher()
	_check(fin != null, "tier %d %s: kneels and waits for the finisher" % [tier, id])
	if fin:
		if not fin.has_item() and mb.cache and is_instance_valid(mb.cache):
			mb.cache.take()
		_tp(Vector2(mb.position.x - 120.0, mb.ground()))
		await _frames(10)
		await _press(&"interact")
		var played := await _wait(func() -> bool: return not BossFinisher.busy(get_tree()), 1200)
		_check(played, "tier %d %s: the finisher plays to its end on interact" % [tier, id])
	await _frames(20)
	_control_back(tier, id)
	await _shot("arena-%d-%s-after.png" % [tier, id])
	# The trophy, taken the way a player does.
	# the loop awaits, and a taken pickup (or a drop) can be freed meanwhile
	for c in _w.get_children():
		if not is_instance_valid(c):
			continue
		if c is TrophyPickup and not (c as TrophyPickup).taken:
			_tp(Vector2(c.position.x - 30.0, c.position.y))
			await _frames(5)
			await _press(&"interact")
			await _frames(10)
	_check(not TrophyRules.held_entry(_d.run.trophies, id).is_empty(), "tier %d %s: the trophy is taken with interact" % [tier, id])
	var tr: Dictionary = _d.level.forks[slot.x].trails[slot.y]
	var rooms: Array = tr.get("rooms", [])
	# Reach on foot: from where the boss fell to the shrine and on to the room after it.
	var si := -1
	for i in fl.shrines.size():
		if int(fl.shrines[i].room) == int(tr.get("shrine", -1)):
			si = i
	var rm := _reach_model()
	var start := _stand_cell(rm, fell_at)
	var reg := rm.region({ start: true }) if start.x >= 0 else {}
	if si >= 0:
		var sc := _stand_cell(rm, fl.shrines[si].pos)
		_check(start.x >= 0 and sc.x >= 0 and reg.has(sc), "tier %d %s: the trail's shrine (room %d) is reachable on foot from where he fell" % [tier, id, int(tr.get("shrine", -1))])
	var jn := int(_d.level.forks[slot.x].get("junction", -1))
	var on := _room_in(reg, jn)
	var got := {}
	for k: Vector2i in reg:
		got[_w.level_room.room_at(_w.level_room.cell_floor(Vector2i(k.y, k.x)))] = true
	_note("reach from %s: %d stands, rooms %s" % [start, reg.size(), got.keys()])
	_check(on, "tier %d %s: the fork's junction (room %d) below the trail is reachable on foot" % [tier, id, jn])
	# The shrine pays and the level goes on.
	if si >= 0:
		# The shrine opens once its rooms are clear (LevelFlow); a trail may hold
		# a pack or the knight besides the host: clear them as a player would.
		var left := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			var en := e as Enemy
			if en and not en.dead and not en.prop and _w.level_room.room_at(en.position) in fl.shrines[si].rooms:
				en.hurt(Hit.make(Hit.Kind.STRIKE, en.hp + 10.0, en.position.x - 10.0, 0.0))
				left += 1
		if left > 0:
			_note("tier %d: %d enemies besides the host cleared from the shrine's rooms %s" % [tier, left, fl.shrines[si].rooms])
			await _frames(30)
		var gold0 := _d.run.embers
		_tp(fl.shrines[si].pos + Vector2(-40, 0))
		var paid := await _wait(func() -> bool: return bool(fl.shrines[si].taken), 300)
		if not paid:
			_note("shrine %d not taken: blocked %s, alive in %s: %d, hero %s, shrine at %s" % [si, fl.shrines[si].node.get("blocked"), fl.shrines[si].rooms, fl._alive_in(fl.shrines[si].rooms), _w.player.position, fl.shrines[si].pos])
		await _frames(10)
		await _take_screens()
		_check(paid and _d.run.embers > gold0, "tier %d %s: the shrine pays «Хозяйская доля» (+%d)" % [tier, id, _d.run.embers - gold0])
		var on_level := await _wait(func() -> bool: return _d.phase == "level" and _d.screen == null, 300)
		_check(on_level, "tier %d %s: the level goes on after the shrine (phase %s)" % [tier, id, _d.phase])
	# Every floor spot of the trail: the hero stays in the frame.
	var hidden: Array[String] = []
	var probed := 0
	for ri: int in rooms:
		for at: Vector2 in _floor_spots(ri):
			probed += 1
			if not await _seen_at(at):
				hidden.append("room %d %s screen %s %s" % [ri, at, _hero_screen_rect(), _cam_note()])
	_check(hidden.is_empty(), "tier %d %s: the hero is in the frame on all %d floor spots of the trail rooms %s%s" % [tier, id, probed, rooms, "" if hidden.is_empty() else (" — hidden at: " + "; ".join(PackedStringArray(hidden.slice(0, 4))))])
	if not hidden.is_empty():
		var at0 := String(hidden[0])
		_note("first hidden spot: %s" % at0)
	# Lowest floor of the arena: a shot for the eye (the spot the bug hid).
	var low := _floor_spots(arena)
	if not low.is_empty():
		await _seen_at(low[0])
		await _shot("arena-%d-%s-lowest-floor.png" % [tier, id])

func ok_dead(mb: MiniBoss, tier: int, id: String) -> void:
	_check(mb.dead, "tier %d %s: falls at 0 hp" % [tier, id])

func _finisher() -> BossFinisher:
	for n in get_tree().get_nodes_in_group(BossFinisher.GROUP):
		if is_instance_valid(n) and (n as BossFinisher).state != "done":
			return n
	return null

func _control_back(tier: int, id: String) -> void:
	var p := _w.player
	_check(not p.scripted and p.fake.is_empty() and not is_instance_valid(_w.scene_node) and not BossFinisher.busy(get_tree()) and not get_tree().paused,
		"tier %d %s: control is back after the finisher (scripted %s, scene %s, paused %s)" % [tier, id, p.scripted, _w.scene_node, get_tree().paused])

# ---------------- Хозяин логова ----------------

func _lair(tier: int) -> void:
	if tier >= 5:
		# Кощей's lair is the win (finale scenes, own checks: needle_real_check).
		_note("tier 5: the lair is the finale, covered by needle_real_check")
		return
	_d.phase = "level"
	_d._on_lair_door()
	var ok := await _wait(func() -> bool: return _lair_boss() != null, 400)
	_check(ok, "tier %d: the lair holds its boss" % tier)
	if not ok:
		return
	var b := _lair_boss()
	var id := b.boss_id
	# A lair scene may hold the boss asleep: step through it.
	for i in 1500:
		if (_d.scene == null or not is_instance_valid(_d.scene)) and not b.asleep:
			break
		if _d.scene and is_instance_valid(_d.scene):
			await _press(&"interact")
		else:
			_tp(b.position + Vector2(-380, 0))
		await _frames(2)
	await _wait(func() -> bool: return b.introduced and b.poster_t <= 0.0, 600)
	# Staged bosses (Кощей) have several bodies; beat them all. gate_off lets the
	# scripted blows past the fight's own gates (Горыныч takes hits only on a
	# lying head, Яга only out of the hut), as in boss_check and finisher_check:
	# this check is about the exit after the fight, not the fight.
	b.gate_off = true
	for k in 6:
		if not is_instance_valid(b) or b.dead:
			break
		b.hurt(Hit.make(Hit.Kind.STRIKE, b.hp + 10.0, b.position.x - 10.0, 0.0))
		await _frames(30)
	await _frames(20)
	var fin := _finisher()
	if fin:
		if not fin.has_item() and b.cache and is_instance_valid(b.cache):
			b.cache.take()
		_tp(Vector2(b.position.x - 120.0, b.ground()))
		await _frames(10)
		await _press(&"interact")
		var played := await _wait(func() -> bool: return not BossFinisher.busy(get_tree()), 1500)
		_check(played, "tier %d %s: the finisher plays to its end on interact" % [tier, id])
	await _frames(20)
	_control_back(tier, id)
	var cleared := await _wait(func() -> bool: return _d.phase != "fight", 900)
	_check(cleared, "tier %d %s: the lair clears after the finisher (phase %s)" % [tier, id, _d.phase])
	await _shot("arena-%d-%s-after.png" % [tier, id])
	if _d.phase == "reward" and _d.orb:
		_tp(_d.orb.position)
	await _wait(func() -> bool: return _d.screen != null or _d.phase == "doors", 600)
	for i in 6:
		await _take_screens()
		if _d.phase == "doors":
			break
		await _frames(30)
	var doors_ok := await _wait(func() -> bool: return _d.phase == "doors" and not _d.doors.is_empty(), 900)
	_check(doors_ok, "tier %d %s: the doors open after the reward (phase %s, %d doors)" % [tier, id, _d.phase, _d.doors.size()])
	if not doors_ok:
		return
	var unseen: Array[String] = []
	for d: Door in _d.doors:
		if not await _seen_at(d.position + Vector2(-30, 0)):
			unseen.append("%s at %s, hero %s screen %s %s" % [d.label(), d.position, _w.player.position, _hero_screen_rect(), _cam_note()])
	_check(unseen.is_empty(), "tier %d %s: the hero is in the frame at every door %s" % [tier, id, unseen])
	await _shot("arena-%d-%s-doors.png" % [tier, id])
	# Go through the haven door with interact: the run goes on.
	var hi := -1
	for i in _d.doors.size():
		if String(_d.doors[i].info.get("type", "")) == "haven":
			hi = i
	if hi < 0:
		hi = 0
	await _seen_at(_d.doors[hi].position)
	await _frames(5)
	var stage0 := _d.run.stage
	await _press(&"interact")
	var moved := await _wait(func() -> bool: return _d.run.stage != stage0 or _d.phase != "doors", 300)
	_check(moved, "tier %d %s: interact at a door leads on (stage %s -> %s)" % [tier, id, stage0, _d.run.stage])
	await _take_screens()

func _lair_boss() -> LairBoss:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is LairBoss and not e is MiniBoss:
			return e
	return null

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("arena-exit-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
