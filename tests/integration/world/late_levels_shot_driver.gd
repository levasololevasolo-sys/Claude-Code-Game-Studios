## Evidence shots of the late-location libraries (LD-1, LD-2, LD-3): after the
## run's first room loads, builds a Калинов мост level (tier 4) and shoots three
## bridge rooms (a span over the fire, a vent, a crumbling span mid-fall), then
## a Кощеево царство level (tier 5): one svetets room dark and lit, and the
## first fork with the oak gate «Дубовая тропа». Saves <out_dir>/bridge-*.png,
## koschei-*.png, oak-gate.png and late-shots-log.txt.
## Started by world.gd with `-- --late-shots=<dir>`; run it with
## `--fresh --save=user://late_save.json`.
extends Node

const SEED: int = 9001

var out_dir: String = "user://late_shots"
var _w: World
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 3
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[late-shots] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	img.save_png(out_dir.path_join(file))
	_note("screenshot " + file)

## True when level `lv` of `tier` holds every piece this driver frames (all here).
func _wants(_lv: Dictionary, _tier: int) -> bool:
	return true

## Builds and enters the level of `tier` (seed SEED, or the next one that
## _wants) without the run director.
func _enter(tier: int) -> Dictionary:
	var tune: Dictionary = Tune.data
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(tune), Tune.table("artifacts"), tier)
	# The first seed from SEED whose level holds what this driver frames
	# (_wants): the generator is random, a fixed seed loses a piece whenever
	# the room library or the generator changes.
	var lv := LevelGen.build(LevelGen.level_seed(SEED, tier), tier, lib, t, {})
	for k in range(1, 60):
		if _wants(lv, tier):
			break
		lv = LevelGen.build(LevelGen.level_seed(SEED + k, tier), tier, lib, t, {})
	_w.tier = tier
	for n: Node in _w.get_children():
		if n is Prologue:
			n.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(5)
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and not (e as Enemy).prop:
			(e as Enemy).process_mode = Node.PROCESS_MODE_DISABLED
			(e as Enemy).visible = false
	_note("tier %d lib %s rooms %d fallback %s" % [tier, String(loc.get("lib", "")), (lv.rooms as Array).size(), str(lv.get("fallback", false))])
	return lv

## Puts the hero on the standing cell of room `ri` nearest to cell `near`.
func _put_hero(ri: int, near: Vector2i) -> void:
	var lr := _w.level_room
	var c := lr.stand_near(near, ri)
	_w.player.position = lr.cell_floor(c)
	_w.player.velocity = Vector2.ZERO
	_w.player.scripted = true
	_w.player.fake = {}
	get_tree().paused = false
	_w.cam.position = Vector2.ZERO
	_w.cam.position_smoothing_enabled = false
	_w.cam.reset_smoothing()

## First room of kind in `kinds` whose grid holds `ch` ("" = any), -1 if none.
func _room_with(lv: Dictionary, kinds: Array, ch: String) -> int:
	var lr := _w.level_room
	for r: Dictionary in lv.rooms:
		if not String(r.kind) in kinds:
			continue
		if ch == "":
			return int(r.i)
		if LevelGen.MARKS.contains(ch):
			for m: Dictionary in lv.marks:
				if int(m.room) == int(r.i) and String(m.ch) == ch:
					return int(r.i)
			continue
		var rc := lr.room_rect(int(r.i))
		for y in range(int(rc.position.y / lr.cell), int(rc.end.y / lr.cell)):
			if (lv.grid[y] as String).substr(int(rc.position.x / lr.cell), int(rc.size.x / lr.cell)).contains(ch):
				return int(r.i)
	return -1

func _room_center(ri: int) -> Vector2i:
	var lr := _w.level_room
	return lr.cell_of(lr.room_rect(ri).get_center())

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(30)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	_note("director phase %s stage %s" % [_w.director.phase, _w.director.run.stage if _w.director.run else "-"])
	await _shot("debug-start.png")
	# ---- Калинов мост
	var lv := await _enter(4)
	var shots := [["bridge", "R", "bridge-span.png"], ["gauntlet", "j", "bridge-vents.png"], ["arena", "j", "bridge-arena.png"], ["hall", "U", "bridge-hero-shield.png"]]
	for s: Array in shots:
		var ri := _room_with(lv, [s[0]], s[1])
		if ri < 0:
			ri = _room_with(lv, ["bridge", "corr", "arena", "hall"], s[1])
		if ri < 0:
			_note("no room for " + str(s))
			continue
		_put_hero(ri, _room_center(ri))
		await _frames(50)
		_note("room %d %s hero room %d at %s cam %s dead %s" % [ri, String(lv.rooms[ri].id), _w.level_room.room_at(_w.player.position), _w.player.position, _w.cam.get_screen_center_position(), _w.player.dead])
		await _shot(s[2])
	# a crumbling span mid-fall: put the hero on it
	var spans := get_tree().get_nodes_in_group(LateHazards.GROUP).filter(func(n: Node) -> bool: return n is CrumbleSpan)
	if not spans.is_empty():
		var sp := spans[spans.size() / 2] as CrumbleSpan
		_w.player.position = sp.position + Vector2(sp.width / 2.0, -2.0)
		_note("paused %s" % get_tree().paused)
		get_tree().paused = false
		_w.cam.position = Vector2.ZERO
		_w.cam.reset_smoothing()
		for i in 60:
			await get_tree().physics_frame
			if i < 6:
				_note("f%d hero %s floor %s phase %s" % [i, _w.player.position, _w.player.is_on_floor(), sp.phase])
			if sp.phase == "fall":
				break
		_note("span phase %s at %s hero %s floor %s" % [sp.phase, sp.position, _w.player.position, _w.player.is_on_floor()])
		await _shot("bridge-crumble.png")
	if String(Tune.table("locations").get("5", {}).get("lib", "")) == "koschei":
		await _koschei()
	FileAccess.open(out_dir.path_join("late-shots-log.txt"), FileAccess.WRITE).store_string("\n".join(_log) + "\n")
	CheckExit.quit(self)

## Кощеево царство shots (LD-2 / LD-3); filled by those passes.
func _koschei() -> void:
	var lv := await _enter(5)
	var ri := _room_with(lv, ["gauntlet", "arena", "corr", "hall"], "Q")
	if ri < 0:
		ri = _room_with(lv, ["gauntlet", "arena", "corr", "hall", "bridge"], "")
	_put_hero(ri, _room_center(ri))
	await _frames(60)
	_note("koschei room %d %s" % [ri, String(lv.rooms[ri].id)])
	await _shot("koschei-dark.png")
	var lit := 0
	for n: Node in get_tree().get_nodes_in_group(Brazier.GROUP):
		var bz := n as Brazier
		if bz and _w.level_room.room_at(bz.position) == ri:
			bz.light()
			lit += 1
	await _frames(40)
	_note("lit %d svetets" % lit)
	await _shot("koschei-lit.png")
	await _oak(lv)

## The oak gate of LD-3 on the first fork, then the chest on the oak.
func _oak(lv: Dictionary) -> void:
	var fi := LevelGen.oak_fork(lv)
	_note("oak fork %d" % fi)
	if fi < 0:
		return
	var f: Dictionary = lv.forks[fi]
	var flow := LevelFlow.new()
	_w.add_child(flow)
	flow.setup(_w)
	flow.set_gates(fi, OakTrail.gate_infos(lv, fi))
	var gate: Door = flow.forks[fi].gates[int(f.oak)].door
	_w.player.position = gate.position + Vector2(-90, 0)
	_w.player.velocity = Vector2.ZERO
	get_tree().paused = false
	await _frames(50)
	_note("oak gate at %s label %s" % [gate.position, gate.label()])
	await _shot("oak-gate.png")
	var chest_room := int(((f.trails as Array)[int(f.oak)] as Dictionary).rooms[0])
	_put_hero(chest_room, _room_center(chest_room))
	await _frames(40)
	await _shot("oak-chest.png")
