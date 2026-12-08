## Scripted check of the run-level laws of the витки (design/gdd/navi-turns.md
## §3.2 laws 6, 12, 14 and the boss-law omen; NaviRun, NaviRunLaws). Plays the
## Swamp graph level (seed 7007) on the виток of `--navi=N`: checks the HUD tag,
## the guaranteed elite of the first combat room (from 6), the omen post on a
## boss-law виток (3/7/11/15), and the reinforcements (from 12): kills a room
## down to its last enemy and watches the dust stripe and the two newcomers.
## Saves <out_dir>/run-<N>-first-room.png, run-<N>-omen.png (boss laws),
## run-<N>-dust.png and run-<N>-reinforce.png (from 12), navi-check-<N>-log.txt.
## Started by world.gd with `-- --navi-check=<dir> --navi=N`; run it with
## `--fresh --save=user://navi_check.json`.
extends Node

const SEED: int = 7007

var out_dir: String = "user://navi_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0
var _n: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	RunDirector.level_seed_override = SEED
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[navi-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()

func _in_room(ri: int) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not e.prop and _w.level_room.room_at(e.position - Vector2(0, 20)) == ri:
			out.append(e)
	return out

func _run() -> void:
	_d = _w.director
	_n = Navi.level
	_note("виток %d (Navi.level), save pick %d" % [_n, Navi.picked(get_node("/root/Game").meta)])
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
	_check(_w.navi_run != null, "the NaviRun node is in the level")
	var packs: Array = _d.level.packs
	var fp := LevelGen.first_combat_pack(packs)
	var fr := int(packs[fp].room)
	var rr := _w.level_room.room_rect(fr)
	var boss := NaviRunLaws.omen_boss(_n, nt, "kikimora")
	await _frames(3)
	if boss != "":
		_note("omen state: t %.2f %s" % [_w.navi_run.omen_t, _w.navi_run.omen])
		_check(not _w.navi_run.omen.is_empty(), "omen post of %s stands in room %d: «%s»" % [boss, fr, _w.navi_run.omen.get("line", "")])
		if _w.navi_run.omen.is_empty():
			_finish()
			return
		var oa: Vector2 = _w.navi_run.omen.at
		var ox := clampf(oa.x - 220.0, rr.position.x + 60.0, rr.end.x - 60.0)
		_tp(Vector2(ox, _w.level_room.floor_below(Vector2(ox, oa.y - 120.0))))
		p.face = 1
		var nr := _w.navi_run
		await _wait(func() -> bool: return nr.omen_t >= 1.2 or nr.omen.is_empty(), 600)
		_note("omen t %.2f at %s, hero %s, cam %s, z %d vis %s" % [_w.navi_run.omen_t, oa, p.position, _w.cam.get_screen_center_position(), _w.navi_run.z_index, _w.navi_run.is_visible_in_tree()])
		await _shot("run-%d-omen.png" % _n)
	else:
		_check(_w.navi_run.omen.is_empty(), "no omen on a виток without a boss law")
	await _frames(4)
	var elites := _in_room(fr).filter(func(e: Enemy) -> bool: return e.mark != "")
	if NaviRunLaws.first_room_elite(_n, nt):
		_check(not elites.is_empty(), "first combat room %d holds an elite: %s" % [fr, elites.map(func(e: Enemy) -> String: return "%s %s+%s" % [e.kind_id, e.mark, e.mark2])])
	# Stand at the room's left side, the first room in view.
	var target: Vector2 = (elites[0] as Enemy).position if not elites.is_empty() else rr.get_center()
	var hx := clampf(target.x + 260.0, rr.position.x + 120.0, rr.end.x - 80.0)
	_tp(Vector2(hx, _w.level_room.floor_below(Vector2(hx, target.y - 120.0))))
	p.face = -1
	await _frames(60)
	_check(_w.run_hud.navi_tag == NaviRunLaws.hud_tag(_n), "HUD tag «%s»" % _w.run_hud.navi_tag)
	if not elites.is_empty():
		_note("elite at %s, hero at %s, room %d rect %s, cam %s" % [(elites[0] as Enemy).position.round(), p.position.round(), fr, rr, _w.cam.get_screen_center_position().round()])
	await _shot("run-%d-first-room.png" % _n)
	if NaviRunLaws.reinforce_on(_n, nt):
		await _reinforce()
	_finish()

## Law 12: a room of ≥ min_room is killed down to one; the dust shows, two come in.
func _reinforce() -> void:
	var nr := _w.navi_run
	var c := NaviRunLaws.reinforce_cfg(Navi.table())
	var room := -1
	for k: int in nr.rooms:
		var r: Dictionary = nr.rooms[k]
		if int(r.spawned) >= int(c.min_room) and not NaviRunLaws.reinforce_blocked(r.tags, Navi.table()) and _in_room(k).size() >= int(c.min_room):
			room = k
			break
	_check(room >= 0, "a room with ≥ %d enemies: %d" % [int(c.min_room), room])
	if room < 0:
		return
	var es := _in_room(room)
	var last := es[0]
	for e in es:
		if not e.flies and e.mark == "":
			last = e
			break
	var rr := _w.level_room.room_rect(room)
	_tp(Vector2(clampf(last.position.x - 260.0, rr.position.x + 80.0, rr.end.x - 80.0), _w.level_room.floor_below(Vector2(last.position.x - 260.0, last.position.y - 60.0))))
	await _frames(10)
	for e in es:
		if e != last:
			e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, e.position.x, 0.0))
	var ok := await _wait(func() -> bool: return not nr.pending.is_empty(), 240)
	_check(ok, "reinforcements called when one is left in room %d" % room)
	await _wait(func() -> bool: return nr.pending.is_empty() or float(nr.pending[0].t) <= float(c.warn) * 0.35, 600)
	if not nr.pending.is_empty():
		_note("dust at %s y %.0f t %.2f, cam %s" % [nr.pending[0].xs, float(nr.pending[0].y), float(nr.pending[0].t), _w.cam.get_screen_center_position()])
	await _shot("run-%d-dust.png" % _n)
	ok = await _wait(func() -> bool: return nr.brought.size() >= int(c.n), 240)
	_check(ok, "%d reinforcements walked in: %s" % [nr.brought.size(), nr.brought.map(func(e: Enemy) -> String: return e.kind_id)])
	await _frames(20)
	await _shot("run-%d-reinforce.png" % _n)
	# Once per room: killing down to one again brings nobody.
	for e in _in_room(room):
		if e != last:
			e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, e.position.x, 0.0))
	await _frames(90)
	_check(nr.pending.is_empty() and nr.brought.size() == int(c.n), "only once per room")

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("navi-check-%d-log.txt" % _n), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
