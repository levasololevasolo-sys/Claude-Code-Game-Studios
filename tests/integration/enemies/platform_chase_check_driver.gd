## Scripted check of the platform chase (design/gdd/enemy-platform-chase.md,
## PlatformHop) in a real generated level: the Swamp graph level, seed 7007.
## Finds in the level (1) a ledge over a lower floor, (2) a floor under a
## reachable higher one, puts a Болванчик (full mode) on the first floor and the
## hero on the second, and watches it crouch (the tell), fly and land on the
## hero's floor. (3) An Упырь-щитник (heavy, drop only) under the hero stays on
## its floor. (4) Mini-bosses (§3.7): Водяной jumps up to the hero's ledge and
## drops back down to him, Вий jumps up and his grave slabs rise again on the
## new floor. Saves <out_dir>/chase-drop-tell.png, chase-drop-air.png,
## chase-drop-landed.png, chase-jump-air.png, chase-jump-landed.png,
## mb-<id>-<kind>-tell/air/landed.png and chase-log.txt. Started by world.gd with `-- --chase-check=<dir>`; run it
## with `--fresh --save=user://chase.json`.
extends Node

const SEED: int = 7007

var out_dir: String = "user://chase"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	RunDirector.level_seed_override = SEED
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[chase] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	_w.cam.drag_vertical_enabled = false
	_w.cam.force_update_scroll()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()

## Clears every living enemy of the level, so the staged ones act alone.
func _clear_enemies() -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not e.boss:
			e.queue_free()
	await _frames(2)

## Finds a staged pair {from, hero, pick} in the level: a walker of size
## bw x bh standing at `from`, the hero at `hero`, and the hop PlatformHop.pick
## gives of `want` kind ("drop" / "jump") in `mode`. {} when the level has none.
func _find(want: String, mode: String, bw: float, bh: float, c: Dictionary = {}) -> Dictionary:
	var lr := _w.level_room
	if c.is_empty():
		c = PlatformHop.cfg()
	for fy in range(2, lr.rows):
		for cx in range(2, lr.cols - 2, 2):
			if not PlatformHop.standable(lr, cx, fy, bh):
				continue
			var from := Vector2((cx + 0.5) * lr.cell, fy * lr.cell)
			var sp := lr.span_at(from)
			if float(sp.x1) - float(sp.x0) < bw * 2.0:
				continue
			for dx in [-320.0, -240.0, 240.0, 320.0]:
				var hx: float = from.x + dx
				for dy in [-120.0, -80.0, 120.0, 200.0, 280.0]:
					var hy := lr.floor_below(Vector2(hx, from.y + dy - 1.0))
					var hsp := lr.span_at(Vector2(hx, hy))
					if absf(hy - (from.y + dy)) > 1.0 or float(hsp.x1) - float(hsp.x0) < 120.0:
						continue
					if not PlatformHop.standable(lr, lr.cell_of(Vector2(hx, hy - 4)).x, roundi(hy / lr.cell), 80.0):
						continue
					var hero := Vector2(hx, hy)
					var r := PlatformHop.pick(lr, from, sp, bw * 0.5, bh, hero, mode, c)
					if not r.is_empty() and String(r.kind) == want:
						return {"from": from, "hero": hero, "pick": r}
	return {}

func _run() -> void:
	_d = _w.director
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok, "the Swamp is one graph level")
	if not ok:
		_finish()
		return
	var p := _w.player
	p.scripted = true
	p.inv = 1.0e6
	await _frames(4)
	await _clear_enemies()
	_check(bool(PlatformHop.cfg().get("enabled", false)), "the chase table is on")
	await _case("drop", "balvan", "chase-drop", true)
	await _clear_enemies()
	await _case("jump", "balvan", "chase-jump", false)
	await _clear_enemies()
	await _heavy()
	await _clear_enemies()
	await _boss_case("vodyanoy", "jump", true)
	await _clear_enemies()
	await _boss_case("vodyanoy", "drop", false)
	await _clear_enemies()
	await _boss_case("viy", "jump", false)
	_finish()

## Stages one hop of `want` kind with a `kind` walker and checks it lands on
## the hero's floor within 6 s, shooting the tell, the flight and the landing.
func _case(want: String, kind: String, shot: String, tell_shot: bool) -> void:
	var probe: Enemy = EnemyRoster.make(kind)
	probe.setup()
	var bw := probe.w
	var bh := probe.h
	probe.free()
	var s := await _find_async(want, "full", bw, bh)
	_check(not s.is_empty(), "the level has a %s spot for a %.0fx%.0f walker" % [want, bw, bh])
	if s.is_empty():
		return
	_tp(s.hero)
	_w.player.face = -1 if (s.from as Vector2).x < (s.hero as Vector2).x else 1
	await _frames(6)
	var e: Enemy = _w.spawn_enemy(EnemyRoster.make(kind), s.from, -1, false, 41)
	var start_floor := e.floor_y
	_note("%s at %s, hero at %s, pick %s" % [kind, (s.from as Vector2).round(), (s.hero as Vector2).round(), s.pick])
	var told := await _wait(func() -> bool: return e.hop != null and e.hop.phase == "tell", 360)
	_check(told, "%s crouches before the hop (the tell)" % kind)
	if told:
		await _frames(int(PlatformHop.tell_time(PlatformHop.cfg(), false) * 60.0 * 0.6))
		if tell_shot:
			await _shot(shot + "-tell.png")
	var flew := await _wait(func() -> bool: return e.hop != null and e.hop.phase == "air", 120)
	_check(flew, "%s takes off after the tell" % kind)
	if flew:
		await _frames(int(e.hop.air_s * 60.0 * 0.5))
		await _shot(shot + "-air.png")
	var hero_floor := _w.player.position.y
	var landed := await _wait(func() -> bool: return absf(e.floor_y - hero_floor) < 2.0 and (e.hop == null or not e.hop.busy()), 360)
	_check(landed and absf(start_floor - hero_floor) > 30.0, "%s now stands on the hero's floor (%.0f -> %.0f, hero %.0f)" % [kind, start_floor, e.floor_y, hero_floor])
	_check(absf(e.position.y - e.floor_y) < 2.0, "%s stands on its new floor, not in the air (y %.0f, floor %.0f)" % [kind, e.position.y, e.floor_y])
	await _frames(10)
	await _shot(shot + "-landed.png")

func _find_async(want: String, mode: String, bw: float, bh: float) -> Dictionary:
	await get_tree().process_frame
	return _find(want, mode, bw, bh)

## A heavy walker (drop only) never jumps up to the hero.
func _heavy() -> void:
	var probe: Enemy = EnemyRoster.make("sentry")
	probe.setup()
	var bw := probe.w
	var bh := probe.h
	probe.free()
	var s := _find("jump", "full", bw, bh)
	_check(not s.is_empty(), "the level has a jump-up spot for the heavy walker")
	if s.is_empty():
		return
	_tp(s.hero)
	await _frames(6)
	var e: Enemy = _w.spawn_enemy(EnemyRoster.make("sentry"), s.from, -1, false, 43)
	var start_floor := e.floor_y
	await _frames(240)
	_check(e.hop_mode() == "drop", "the shield-bearer is heavy: mode %s" % e.hop_mode())
	_check(absf(e.floor_y - start_floor) < 1.0 or e.floor_y > start_floor, "the heavy walker never jumps up (floor %.0f -> %.0f)" % [start_floor, e.floor_y])

## Clears the staged mini-boss (and its minions) between cases.
func _clear_boss(mb: MiniBoss) -> void:
	if is_instance_valid(mb):
		for m in mb.minions:
			if is_instance_valid(m):
				(m as Node).queue_free()
		mb.queue_free()
	await _frames(2)

## A mini-boss `id` on one floor and the hero on another it can reach: within
## 20 s (its moves run in between) it crouches, flies and lands on the hero's
## floor, its whole body on that floor.
func _boss_case(id: String, want: String, tell_shot: bool) -> void:
	var r := MiniBossRules.row(Tune.table(MiniBossRules.TABLE), id)
	var bw := float(r.w)
	var bh := float(r.h)
	var bc := PlatformHop.boss_cfg()
	var s := await _find_boss(want, bw, bh, bc)
	_check(not s.is_empty(), "the level has a %s spot for %s (%.0fx%.0f)" % [want, id, bw, bh])
	if s.is_empty():
		return
	_tp(s.hero)
	_w.player.face = -1 if (s.from as Vector2).x < (s.hero as Vector2).x else 1
	await _frames(6)
	var mb := MiniBoss.make_mb(id)
	mb.poster_on = false
	mb.introduced = true  # the intro box is the boss-intro check's; this one watches the chase
	_w.spawn_enemy(mb, s.from, 900, false, 77)
	var start_floor := mb.floor_y
	_note("%s at %s, hero at %s, pick %s" % [id, (s.from as Vector2).round(), (s.hero as Vector2).round(), s.pick])
	var told := await _wait(func() -> bool: return mb.hop != null and mb.hop.phase == "tell", 1200)
	_check(told, "%s crouches before the hop (mode %s)" % [id, mb.hop_mode()])
	if told:
		await _frames(int(PlatformHop.tell_time(bc, false) * 60.0 * 0.6))
		if tell_shot:
			await _shot("mb-%s-%s-tell.png" % [id, want])
	var flew := await _wait(func() -> bool: return mb.hop != null and mb.hop.phase == "air", 240)
	_check(flew, "%s takes off after the tell" % id)
	if flew:
		await _frames(int(mb.hop.air_s * 60.0 * 0.5))
		await _shot("mb-%s-%s-air.png" % [id, want])
	var hero_floor := _w.player.position.y
	var landed := await _wait(func() -> bool: return absf(mb.floor_y - hero_floor) < 2.0 and (mb.hop == null or not mb.hop.busy()), 600)
	_check(landed and absf(start_floor - hero_floor) > 30.0, "%s now stands on the hero's floor (%.0f -> %.0f, hero %.0f)" % [id, start_floor, mb.floor_y, hero_floor])
	_check(absf(mb.position.y - mb.floor_y) < 2.0, "%s stands on its new floor, not in the air (y %.0f, floor %.0f)" % [id, mb.position.y, mb.floor_y])
	_check(mb.span.y - mb.span.x >= bw, "%s's new floor holds its whole body (%.0f px for %.0f)" % [id, mb.span.y - mb.span.x, bw])
	await _frames(20)
	if id == "viy":
		var on_floor := not mb.covers.is_empty() and mb.covers.all(func(cv: Vector3) -> bool: return cv.x >= mb.span.x and cv.x <= mb.span.y)
		_check(on_floor, "Вий's grave slabs rose again on his new floor (%d slabs)" % mb.covers.size())
	await _shot("mb-%s-%s-landed.png" % [id, want])
	await _clear_boss(mb)

func _find_boss(want: String, bw: float, bh: float, bc: Dictionary) -> Dictionary:
	await get_tree().process_frame
	return _find(want, "full", bw, bh, bc)

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("chase-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
