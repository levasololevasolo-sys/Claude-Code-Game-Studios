## Scripted check of the late laws of the витки (design/gdd/navi-turns.md laws
## 13, 16, 18, 20 and §3.7; NaviLateLaws, NaviHazards, Enemy late states,
## MiniBoss виток moves). Plays the Swamp graph level (seed 7007) on the виток of
## `--navi=N` (meant for 20): the wanderers of law 18 in the level, the cursed
## patches (the hero slowed inside, a Flare burns one out), an ambush (eye
## glints, rises when the hero comes near), a fallen body lying and rising,
## and the new moves of two mini-bosses (Водяной «Омут», Вий «Поднимите веки»).
## Saves <out_dir>/late-patches.png, late-ambush.png, late-rise.png,
## late-miniboss-omut.png, late-miniboss-veki.png and navi-late-<N>-log.txt.
## Started by world.gd with `-- --navi-late-check=<dir> --navi=N`; run it with
## `--fresh --save=user://navi_late.json`.
extends Node

const SEED: int = 7007

var out_dir: String = "user://navi_late"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0
var _n: int = 0
## Where the rise is staged (beside the first patch, an open floor in view).
var _rise_at: Vector2 = Vector2.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	RunDirector.level_seed_override = SEED
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[navi-late] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	_w.cam.drag_vertical_enabled = false  # a teleport leaves the hero outside the vertical dead zone
	_w.cam.reset_smoothing()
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

## The floor under x, searched from `up` px above y down. 120 px finds the floor
## of a spot higher than y; the ambush passes a small `up`, so the hero stands at
## the enemy's own level and not on a ledge above it (a ledge 120 px up put the
## hero exactly 200 px away, on the trigger boundary, QA-03).
func _floor_at(x: float, y: float, up: float = 120.0) -> Vector2:
	return Vector2(x, _w.level_room.floor_below(Vector2(x, y - up)))

func _living() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not e.prop:
			out.append(e)
	return out

func _run() -> void:
	_d = _w.director
	_n = Navi.level
	_note("виток %d" % _n)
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
	var nt := Navi.table()
	await _frames(4)
	var nr := _w.navi_run
	_check(nr != null, "NaviRun is in the level")
	if nr == null:
		_finish()
		return
	# ---- law 18 ----
	var pool := NaviLateLaws.wander_pool(_w.tier, Tune.table("locations"), Tune.table("enemies"))
	_note("wander pool %s, placed %s" % [pool, _w.wanderers])
	if NaviLateLaws.wander_on(_n, nt):
		_check(not _w.wanderers.is_empty() and _w.wanderers.all(func(id: String) -> bool: return id in pool), "wanderers from the next land: %s" % [_w.wanderers])
	await _patches(nt)
	await _ambush(nt)
	await _rise(nt)
	await _mini("vodyanoy", "vod_n_omut", "late-miniboss-omut.png", 1.0)
	await _mini("viy", "viy_n_veki", "late-miniboss-veki.png", 0.75)
	_finish()

## Law 16: stand in a patch, watch the slow, then a Flare burns it out.
func _patches(nt: Dictionary) -> void:
	if not NaviLateLaws.hazards_on(_n, nt):
		return
	var hz := _w.navi_run.hazards
	_check(hz != null and not hz.patches.is_empty(), "cursed patches lie: %d" % (hz.patches.size() if hz else 0))
	if hz == null or hz.patches.is_empty():
		return
	var cfg := NaviLateLaws.hazards_cfg(nt)
	var pt: Dictionary = hz.patches[0]
	var at: Vector2 = pt.at
	var ent := _w.navi_run.entry_of(int(pt.room))
	_check(at.distance_to(ent) - float(cfg.w) * 0.5 >= float(cfg.min_dist_entry), "patch %.0f px from the entry of room %d" % [at.distance_to(ent), int(pt.room)])
	_tp(at + Vector2(float(cfg.w) * 0.25, 0))
	_rise_at = at - Vector2(float(cfg.w) * 0.25, 0)
	_w.player.face = 1
	await _frames(20)
	_check(is_equal_approx(_w.player.navi_slow, float(cfg.slow)) and is_equal_approx(_w.player.navi_jump, float(cfg.jump_mult)), "hero in the patch: run ×%.2f, jump ×%.2f" % [_w.player.navi_slow, _w.player.navi_jump])
	await _shot("late-patches.png")
	Events.flare_fired.emit("ring", 100.0)
	await _frames(3)
	_check(float(pt.burn) > 0.0 and is_equal_approx(_w.player.navi_slow, 1.0), "a Flare burns the patch out (%.1f s)" % float(pt.burn))
	_tp(at + Vector2(float(cfg.w) * 2.0, 0))
	await _frames(2)

## Law 20: eye glints over a hidden one; it rises when the hero comes near.
func _ambush(nt: Dictionary) -> void:
	if not NaviLateLaws.ambush_on(_n, nt):
		return
	var nr := _w.navi_run
	var hid: Array = nr.ambushed.filter(func(e: Enemy) -> bool: return is_instance_valid(e) and e.navi_hidden)
	_check(not hid.is_empty(), "enemies lie in ambush: %s" % [hid.map(func(e: Enemy) -> String: return e.kind_id)])
	if hid.is_empty():
		return
	var e: Enemy = hid[0]
	var tr := float(Navi.behaviour("ambush").trigger_r)
	var side := -1.0 if _w.level_room.span_at(e.position).x0 < e.position.x - tr - 80.0 else 1.0
	_tp(_floor_at(e.position.x + side * (tr + 70.0), e.position.y, 24.0))
	_w.player.face = -int(side)
	await _frames(30)
	_check(e.navi_hidden, "still hidden at %.0f px" % _w.player.position.distance_to(e.position))
	await _shot("late-ambush.png")
	_tp(_floor_at(e.position.x + side * (tr - 40.0), e.position.y, 24.0))
	_note("ambush: hero at %.0f px from the hidden %s (dy %.0f)" % [_w.player.position.distance_to(e.position), e.kind_id, _w.player.position.y - e.position.y])
	var ok := await _wait(func() -> bool: return not e.navi_hidden, 30)
	_check(ok, "rises when the hero comes within %.0f px" % tr)
	await _frames(int(float(Navi.behaviour("ambush").rise_warn) * 60.0 * 0.5))
	await _shot("late-ambush-rise.png")

## Law 13: a fallen body lies glowing, then rises with 40% hp.
func _rise(nt: Dictionary) -> void:
	if not Navi.behaviour_on_at("rise_again", _n, nt):
		return
	# A Болванчик of the Swamp stood up beside the hero where the patches shot was taken.
	_tp(_rise_at)
	_w.player.face = 1
	await _frames(10)
	var cand: Enemy = _w.spawn_enemy(EnemyRoster.make("balvan"), _floor_at(_rise_at.x + 200.0, _rise_at.y), -1, false, 31)
	await _frames(10)
	_check(cand.navi_on("rise_again"), "%s has the rise habit" % cand.kind_id)
	cand.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, cand.position.x - cand.face * 10.0, 0.0))  # from behind: no shield
	_check(not cand.dead and cand.navi_down > 0.0, "%s lies glowing (%.1f s)" % [cand.kind_id, cand.navi_down])
	await _frames(45)
	_note("lying %s at screen %s rot %.2f, hero screen %s, cam %s" % [cand.kind_id, cand.get_global_transform_with_canvas().origin.round(), cand.rotation,
		_w.player.get_global_transform_with_canvas().origin.round(), _w.cam.get_screen_center_position().round()])
	await _shot("late-rise.png")
	var ok := await _wait(func() -> bool: return cand.navi_down < 0.0 and cand.navi_rise <= 0.0, 300)
	_note("after: down %.2f rise %.2f asleep %s dormant %s at %s hero %s" % [cand.navi_down, cand.navi_rise, cand.asleep, cand.dormant, cand.position.round(), _w.player.position.round()])
	_check(ok and not cand.dead and absf(cand.hp - cand.max_hp * float(Navi.behaviour("rise_again").rise_hp)) < 1.0, "it rose with %.0f / %.0f hp" % [cand.hp, cand.max_hp])

## A mini-boss's виток move, shot at `at_k` of its wind-up (1.0 = once active).
func _mini(id: String, move: String, file: String, at_k: float) -> void:
	var row := NaviLateLaws.mini_row(id, Navi.table())
	if _n < int(row.get("move_from", 99)):
		return
	var p := _w.player
	var at := p.position + Vector2(360.0, 0)
	var mb := MiniBoss.make_mb(id)
	_w.spawn_enemy(mb, _floor_at(at.x, p.position.y), 990, false, 77)
	await _frames(2)
	mb.introduced = true
	mb.poster_t = 0.0
	var m := Navi.mini_mult_at(id, _n, Navi.table())
	_check(mb.stats.moves.has(move), "%s knows «%s» on виток %d (hp ×%.2f, dmg ×%.2f)" % [id, String(row.move.name), _n, float(m.hp), float(m.dmg)])
	mb.start_move(move, p.position)
	if at_k >= 1.0:
		await _wait(func() -> bool: return mb.st == "navi_act", 240)
		await _frames(30)
	else:
		await _wait(func() -> bool: return mb.wind_k01() >= at_k, 240)
	await _shot(file)
	mb.remove_from_group("enemies")
	mb.queue_free()
	await _frames(5)

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("navi-late-%d-log.txt" % _n), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
