## LR-9 evidence: for each tier, the first seed whose level has a house (h / d
## cells), one frame with the hero outside it (facade, windows lit) and one
## with him inside (facade faded, stove, polati, whoever waits there).
## Run: godot --path . -- --izba-shots=<dir> --save=user://shots.json --fresh
extends Node

var out_dir: String = "user://izba_shots"
var tiers: Array = [1, 2, 3, 4, 5]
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
		await _do(tier)
	await _same_room_two_seeds(1)
	await _fork_idols(1)
	FileAccess.open(out_dir.path_join("log.txt"), FileAccess.WRITE).store_string("\n".join(_log) + "\n")
	CheckExit.quit(self)

func _do(tier: int) -> void:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	for sd in range(9001, 9041):
		var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, {})
		if IzbaHouse.regions(lv.grid).is_empty():
			continue
		_w.tier = tier
		for n: Node in _w.get_children():
			if n is Prologue:
				n.queue_free()
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		_w.start_level(lv, rng)
		await _frames(3)
		_freeze()
		var lr := _w.level_room
		var house: IzbaHouse
		for c: Node in lr.get_children():
			if c is IzbaHouse and (house == null or (c as IzbaHouse).house.size.y > house.house.size.y):
				house = c
		var b := house.house
		# outside, at the drawn door: the facade and the "E — войти" prompt
		await _place(Vector2(house.door_x(), lr.cell_floor(Vector2i(b.position.x + b.size.x / 2, b.end.y - 1)).y), 40)
		var f1 := "t%d-s%d-%s-outside.png" % [tier, sd, house.room_id]
		await _shot(f1)
		if tier == 2:  # LR-26: a flock over the surface
			for c: Node in lr.get_children():
				if c is NightBirds:
					(c as NightBirds).launch()
					await _frames(35)  # xvfb runs slow: a flock crosses the view in ~80 frames
			for c: Node in lr.get_children():
				if c is NightBirds:
					_log.append("birds in flight: %d at %s, view %s" % [(c as NightBirds).birds.size(), str((c as NightBirds).birds.map(func(b: Dictionary) -> Vector2: return b.pos).slice(0, 2)), str(c.call("_view"))])
			await _shot("t%d-s%d-birds.png" % [tier, sd])
		# in by the door (as the interact button does): fade, then the room
		get_tree().paused = false
		_w.player.scripted = false
		house.enter(true)
		if tier == 2:  # the fade on its way to black
			await _frames(2)
			await _shot("t%d-s%d-fade.png" % [tier, sd])
		await _frames(30)
		_freeze()
		_w.player.scripted = true
		await _frames(10)
		var f2 := "t%d-s%d-%s-inside.png" % [tier, sd, house.room_id]
		await _shot(f2)
		_log.append("%s / %s house %s roof %s" % [f1, f2, str(b), str(house.roof)])
		return
	_log.append("t%d: no house in seeds 9001..9040" % tier)

## LR-24: the idol of each fork of one level.
func _fork_idols(tier: int) -> void:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	var lv := LevelGen.build(LevelGen.level_seed(9001, tier), tier, lib, t, {})
	_w.tier = tier
	for n: Node in _w.get_children():
		if n is Prologue:
			n.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(3)
	_freeze()
	var lr := _w.level_room
	for c: Node in lr.get_children():
		if c is ForkIdols:
			for i in (c as ForkIdols).idols.size():
				var it: Dictionary = (c as ForkIdols).idols[i]
				await _place((it.pos as Vector2) + Vector2(120, 0), 30)
				await _shot("fork-idol-t%d-%d-%s.png" % [tier, i, String(it.kind).get_slice("/", 1)])
				_log.append("fork %d idol %s at %s" % [i, String(it.kind), str(it.pos)])

## LR-25: the same template on two seeds, dressed differently.
func _same_room_two_seeds(tier: int) -> void:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	var seen := {}
	for sd in range(9001, 9031):
		var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, {})
		for r: Dictionary in lv.rooms:
			if not bool(r.get("sky", false)) or String(r.kind) in ["link", "entry", "exit"]:
				continue
			var id := String(r.id)
			if seen.has(id) and int(seen[id]) != sd:
				await _room_shot(tier, int(seen[id]), id, lib, t)
				await _room_shot(tier, sd, id, lib, t)
				_log.append("dress: %s on seeds %d and %d" % [id, int(seen[id]), sd])
				return
			seen[id] = sd

func _room_shot(tier: int, sd: int, id: String, lib: Dictionary, t: Dictionary) -> void:
	var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, {})
	_w.tier = tier
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_w.start_level(lv, rng)
	await _frames(3)
	_freeze()
	var lr := _w.level_room
	for r: Dictionary in lv.rooms:
		if String(r.id) == id:
			var ri := int(r.i)
			await _place(lr.cell_floor(lr.stand_near(lr.cell_of(lr.room_rect(ri).get_center()), ri)), 30)
			await _shot("dress-t%d-s%d-%s.png" % [tier, sd, id])
			return

func _place(p: Vector2, n: int) -> void:
	_w.player.position = p
	_w.player.velocity = Vector2.ZERO
	_w.player.scripted = true
	_w.player.fake = {}
	get_tree().paused = false
	_w.cam.position_smoothing_enabled = false
	_w.cam.reset_smoothing()
	await _frames(n)
	_freeze()
