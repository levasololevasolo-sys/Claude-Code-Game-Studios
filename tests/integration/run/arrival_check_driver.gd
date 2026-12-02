## Arrival and chest placement check (owner bugs 2026-12-02): a real run on the
## graph-mode Swamp (seed 7007, the save's second run).
## - Through the dangerous door (a real DoorPassage, the interact path) the
##   hero comes out with the Водяной at least level.arrive_clear_boss px away,
##   and no other enemy closer than arrive_clear;
## - every chest of the level stands on a floor (no chest in the air);
## - a chest inside an izba shows and opens only while the hero is inside;
## - the «До третьих петухов» hut draws behind the hero, its chest stands on
##   its doorstep in front of it;
## - a breakable wall beside an izba is drawn as its log wall, not stone;
## - the lair door's sign is not under the corner minimap.
## Saves <out_dir>/arrival-gate.png, arrival-izba-out.png, arrival-izba-in.png,
## arrival-hut.png, arrival-lair-sign.png and arrival-check-log.txt. Started by world.gd with
## `-- --arrival-check=<dir>`; run it with `--fresh --save=user://arr_save.json`.
extends Node

const SEED: int = 7007

var out_dir: String = "user://arrival_check"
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
	print("[arrival-check] ", s)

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
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame
	return cond.call()

func _frames(n: int) -> void:
	for i in n:
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	if _w.cam_follow:
		_w.cam_follow.reset()
	_w.cam.reset_smoothing()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("arrival-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)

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
	await _frames(5)
	_check_chests_on_floor()
	await _check_izba_chest()
	await _check_gate()
	await _check_hut()
	await _check_lair_sign()
	_finish()

## Breakable walls of the level standing right beside the izba `h`.
func _beside_walls(h: IzbaHouse) -> int:
	var n := 0
	for wl: Dictionary in _d.level.walls:
		if BreakableWall.beside_house(wl.c0, wl.c1, h.house):
			n += 1
	return n

## The lair door's sign is never under the corner minimap.
func _check_lair_sign() -> void:
	var d := _d.flow.lair_door
	_tp(d.position + Vector2(-380, 0))
	await _frames(30)
	var hs: Array[float] = []
	var r := d._screen_plate(WorldText.font(), d._plate_y, d.plate_lines(1.0), hs)
	var mm := Minimap.covered(get_tree())
	_check(mm.size != Vector2.ZERO and not r.intersects(mm), "the lair sign %s clears the minimap %s" % [r, mm])
	await _shot("arrival-lair-sign.png")

## Every chest of the level stands on a floor cell.
func _check_chests_on_floor() -> void:
	var lr := _w.level_room
	var n := 0
	var bad: Array[String] = []
	for c in _w.get_children():
		if c is Chest:
			n += 1
			var ch := c as Chest
			var under := lr.cell_of(ch.position + Vector2(0, 4))
			if not lr.floor_cell(under) or lr.floor_cell(under + Vector2i(0, -1)):
				bad.append("%s" % ch.position)
	_check(n > 0 and bad.is_empty(), "all %d chests stand on a floor (in the air: %s)" % [n, ", ".join(bad)])

## A chest inside an izba is hidden from outside and shows once the hero is in.
func _check_izba_chest() -> void:
	var ch: Chest = null
	for c in _w.get_children():
		if c is Chest and (c as Chest).house != null:
			ch = c
			break
	if ch == null:
		_note("no chest stands in an izba on this level (nothing to check)")
		return
	var h := ch.house
	var logs := 0
	for c in _w.get_children():
		if c is BreakableWall and (c as BreakableWall).log_wall:
			logs += 1
	_check(_beside_walls(h) == logs, "a breakable wall beside the izba is drawn as its log wall (%d of %d)" % [logs, _beside_walls(h)])
	_tp(Vector2(h.door_x(), ch.position.y))
	await _frames(10)
	_check(not ch.visible and not ch.near, "outside, the chest in the izba is not drawn over its facade nor opened")
	await _shot("arrival-izba-out.png")
	h.enter(true)
	await _wait(func() -> bool: return h.inside and h._phase == 0, 120)
	_tp(ch.position + Vector2(-60, 0))
	await _frames(10)
	_check(ch.visible and ch.near, "inside, the chest shows and can be opened")
	await _shot("arrival-izba-in.png")
	h.enter(false)
	await _wait(func() -> bool: return not h.inside and h._phase == 0, 120)

## The dangerous door: the real passage, then the distances.
func _check_gate() -> void:
	var fl := _d.flow
	var slot := _d.mb_slot
	_check(slot.x >= 0, "a dangerous door is planned: fork %d gate %d" % [slot.x + 1, slot.y + 1])
	if slot.x < 0:
		return
	var fork: Dictionary = _d.level.forks[slot.x]
	_tp(_w.level_room.room_rect(int(fork.room)).get_center())
	await _wait(func() -> bool: return fl.gates_set(slot.x), 200)
	var gate: Dictionary = fl.forks[slot.x].gates[slot.y]
	_tp((gate.door as Door).position)
	await _frames(5)
	var dp := fl.enter_gate(slot.x, slot.y)
	_check(dp != null, "the hero goes through the dangerous door")
	await _wait(func() -> bool: return not DoorPassage.busy(fl), 300)
	var mb := _d.miniboss
	_check(mb != null and is_instance_valid(mb), "the Хозяин waits behind the door")
	if mb == null:
		return
	var lv: Dictionary = Tune.data.get("level", {})
	var p := _w.player.position
	var d := p.distance_to(mb.position)
	var ri := _w.level_room.room_at(mb.position)
	# the farthest stand cell from the hero in the arena (a room smaller than the gap)
	var far := _w.level_room.cell_floor(_w.level_room.stand_away(p, ri, INF, p)).distance_to(p)
	var need := minf(World.arrival_gap(true, lv), far)
	_check(d >= need - 1.0, "the %s stands %.0f px from the hero at the arrival (need %.0f)" % [mb.mb_id, d, need])
	var near: Array[String] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en.dead or en.boss or en.prop:
			continue
		if en.position.distance_to(p) < World.arrival_gap(false, lv) - 1.0:
			near.append("%s %.0f" % [en.kind_id, en.position.distance_to(p)])
	_check(near.is_empty(), "no enemy on top of the hero at the arrival (%s)" % ", ".join(near))
	await _frames(15)
	await _shot("arrival-gate.png")
	# the Хозяин leaves (the next checks look at the hut)
	mb.remove_from_group("enemies")
	mb.queue_free()

## The rooster hut draws under the hero; its chest is on the doorstep, in front.
func _check_hut() -> void:
	var hut := _d.flow.hut
	if hut == null:
		_note("no rooster hut on this run (from_run)")
		return
	_check(hut.z_index < Chest.Z, "the hut draws behind the chests and the hero (z %d)" % hut.z_index)
	_tp(hut.position + Vector2(-40, 0))
	await _wait(func() -> bool: return hut.was_reached and hut.chest != null, 120)
	_check(hut.chest != null, "the hut lays its chest")
	if hut.chest:
		var dx := hut.chest.position.x - hut.position.x
		_check(absf(dx - hut.door_dx()) < 1.0, "the chest stands on the hut's doorstep (dx %.0f, door %.0f)" % [dx, hut.door_dx()])
	_tp(hut.position + Vector2(hut.door_dx() + 70.0, 0))
	await _frames(15)
	await _shot("arrival-hut.png")
