## Evidence shots of the location bug fixes of 2026-12-08 (thread «Баги
## локаций»), one scene per fix:
## - dress-<loc>.png: the most dressed room of the swamp, forest and frost
##   (pieces kept on their floor runs);
## - drops.png: a bow, a bomb, a staff, a hammer and a trap lying on the floor
##   with their own art and the soft light column;
## - label-wall.png: a long seal hint by a rock wall (wrapped, above the rock,
##   kept off the wall);
## - icicles.png: frost ledges with icicles;
## - jump-spare.png: the hero mid-jump with the spare weapon on the back;
## - shaft.png: a vertical shaft of stacked cave rooms (one painting);
## - seam-<n>.png: the swamp surface at three places of the near layer;
## then checks that a dead enemy's bar and bolt line are gone after the
## discharge and that the hero inside an izba is not pushed by the blizzard.
## Saves the shots and location-bugs-log.txt in <out_dir>. Started by
## world.gd with `-- --location-bugs-shots=<dir>`; run it with
## `--fresh --save=user://lb_save.json`.
extends Node

const SEED: int = 9001

var out_dir: String = "user://location_bugs"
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
	print("[location-bugs] ", s)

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

func _enter(tier: int, sd: int = SEED) -> Dictionary:
	RunRoute.active = []
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, {})
	_w.tier = tier
	if _w.director and _w.director.run:
		_w.director.run.tier = tier  # the chests wear the run location's art (Chest.frames_key)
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

## Puts the hero at feet point `at` and the camera on him.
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

func _room_floor(ri: int) -> Vector2:
	var lr := _w.level_room
	return lr.cell_floor(lr.stand_near(lr.cell_of(lr.room_rect(ri).get_center()), ri))

func _most_dressed(surface: bool) -> int:
	var lr := _w.level_room
	var best := -1
	var most := 0
	for n: Node in lr.get_children():
		var dec := n as LevelDecor
		if dec == null or (int(dec.room.get("band", 0)) == 0) != surface or String(dec.room.kind) == "entry":
			continue
		var k := dec.placements().size()
		if k > most:
			most = k
			best = int(dec.room.i)
	return best

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(20)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	# ---- dress
	for tier in [1, 2, 3]:
		await _enter(tier)
		var ri := _most_dressed(true)
		if ri >= 0:
			await _put(_room_floor(ri))
			await _shot("dress-%s.png" % String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "?")))
	# ---- drops
	await _enter(1)
	var lr := _w.level_room
	var ri0 := _most_dressed(true)
	var at := _room_floor(ri0)
	await _put(at)
	var ids := [["bow", Weapon.SUB], ["bomb", Weapon.SUB], ["staff", Weapon.ARM], ["hammer", Weapon.ARM], ["beartrap", Weapon.SUB]]
	var drops: Array[WeaponDrop] = []
	for k in ids.size():
		var d := WeaponDrop.new()
		d.weapon = Weapon.make(String(ids[k][0]), String(ids[k][1]), 2)
		d.world = _w
		d.pop_from = Vector2.ZERO
		d.pop_t = 9.0
		# laid inside the rock below the floor on purpose: it must come to rest on it
		d.position = at + Vector2(-220 + k * 110, 30)
		_w.add_child(d)
		drops.append(d)
	await _frames(8)
	for d in drops:
		var cell := lr.cell_of(d.position - Vector2(0, 1))
		_check(not lr.solid(cell) and lr.floor_cell(cell + Vector2i(0, 1)), "drop %s rests on the floor at %s" % [d.weapon.id, str(d.position)])
	_w.player.position = at + Vector2(0, -300)
	await _frames(2)
	_check(not drops[2].near, "a drop is not in reach from 300 px above it")
	_w.player.position = at
	await _frames(4)
	await _shot("drops.png")
	for d in drops:
		d.queue_free()
	# ---- a long label by a wall
	var wall_at := Vector2.ZERO
	for x in range(lr.cell_of(at).x, lr.cell_of(at).x + 40):
		if lr.solid(Vector2i(x, lr.cell_of(at).y - 2)):
			wall_at = lr.cell_floor(Vector2i(x - 2, lr.cell_of(at).y))
			break
	if wall_at != Vector2.ZERO:
		var probe := LabelProbe.new()
		probe.text = Loc.t(String((Tune.table("artifacts").get("seals", {}) as Dictionary).get("watcher", {}).get("hint", "Око не спит. Мимо не пройти, пока оно не уснёт.")))
		probe.position = wall_at
		probe.z_as_relative = false
		probe.z_index = Chest.TAG_Z
		_w.add_child(probe)
		await _put(wall_at - Vector2(120, 0))
		await _shot("label-wall.png")
		probe.queue_free()
	else:
		_note("no wall near the drops room: label shot skipped")
	# ---- spare weapon in a jump
	await _put(at)
	var p := _w.player
	if p.hands:
		p.hands.spare = Weapon.make("hammer", Weapon.ARM, 2)
	p.scripted = true
	await _frames(6)
	_note("idle: back pose %s, body shift %s" % [str(p.call("_back_pose")), str(p.visual.call("body_shift"))])
	await _shot("idle-spare.png")
	p.fake = { "jump": true }
	await _frames(9)
	_note("jump: back pose %s, body shift %s" % [str(p.call("_back_pose")), str(p.visual.call("body_shift"))])
	await _shot("jump-spare.png")
	p.fake = {}
	await _frames(40)
	# ---- frost icicles and a shaft
	var lv := await _enter(3)
	var cave := _most_dressed(false)
	if cave >= 0:
		await _put(_room_floor(cave))
		await _shot("icicles.png")
	var shaft := _shaft_room(lv)
	if shaft >= 0:
		var rc := _w.level_room.room_rect(shaft)
		await _put(_room_floor(shaft))
		_w.cam_follow.center = Vector2(rc.get_center().x, rc.position.y)
		await _shot("shaft.png")
	else:
		_note("no shaft in this frost level")
	# ---- near-layer seams on the swamp surface
	await _enter(1)
	var k2 := 0
	for r: Dictionary in _w.level_room.level.rooms:
		if int(r.get("band", 0)) == 0 and k2 < 3 and String(r.kind) != "entry":
			await _put(_room_floor(int(r.i)), 6)
			await _shot("seam-%d.png" % k2)
			k2 += 1
	await _discharge_check()
	await _redraw_shots()
	await _roof_checks()
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("location-bugs-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)

## A room of `lv` stacked straight on another underground room (a shaft).
func _shaft_room(lv: Dictionary) -> int:
	var spans := LevelBackdrop.shaft_spans(lv.rooms)
	for r: Dictionary in lv.rooms:
		var sp: Variant = spans.get(int(r.i))
		if sp is Vector2i and (sp as Vector2i).y > int(r.h):
			return int(r.i)
	return -1

## The art redrawn in Midjourney (owner 2026-12-08), shown where the game puts
## it (owner bug 2026-12-08: the first shots stood chests on an izba's porch
## and over a ledge end): per location every chest the level spawned must pass
## Chest.stand_problem; a real outdoor chest of the level (redraw-<lib>.png),
## a real house chest with the hero inside its izba (izba-<lib>.png, from the
## first seed that has one); in the forest the «Чудо-кость» curio and a bomb
## on floor spots that pass the same rule; the cave rooms of the bridge and
## Koschei with their own set dressing (cave-<lib>.png).
func _redraw_shots() -> void:
	for tier in [1, 2, 3, 4, 5]:
		var lib := String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "?"))
		var housed: Chest = null
		var outdoor: Chest = null
		var caved := false
		for sd in range(SEED, SEED + 12):
			await _enter(tier, sd)
			var lr := _w.level_room
			var hs := lr.get_children().filter(func(h: Node) -> bool: return h is IzbaHouse)
			housed = null
			var chests: Array[Chest] = []
			for n: Node in _w.get_children():
				if n is Chest:
					chests.append(n as Chest)
			for ch in chests:
				# this driver runs without a run (director.run): the chest wears the
				# location's art as in a run of this tier (Chest.frames_key)
				ch.land = lib
				ch._fk = ch.frames_key()
				var why := Chest.stand_problem(ch.position, ch.half_w(), lr, hs, ch.house)
				_check(why == "", "%s seed %d: chest at %s stands clear (%s)" % [lib, sd, str(ch.position), why])
				if ch.house != null and ch.house.has_facade() and housed == null:
					housed = ch
				elif ch.house == null and not ch is ChallengeChest and ch.frames_key() != "" and outdoor == null:
					outdoor = ch
			if outdoor != null and sd == SEED:
				await _outdoor_shot(tier, lib, outdoor, hs)
			if not caved:
				caved = await _cave_chest_shot(lib, chests)
			if housed != null and caved:
				break
		if not caved:
			_note("%s: no cave chest in seeds %d..%d" % [lib, SEED, SEED + 11])
		if housed == null:
			_note("%s: no house chest in seeds %d..%d" % [lib, SEED, SEED + 11])
		else:
			var h := housed.house
			await _put(Vector2(h.door_x(), housed.position.y))
			get_tree().paused = false
			_w.player.scripted = false
			h.enter(true)
			await _frames(40)
			_w.player.scripted = true
			_check(h.inside and not housed.in_closed_house(), "%s: the house chest shows with the hero inside" % lib)
			await _shot("izba-%s.png" % lib)
		if tier >= 4:
			await _enter(tier)
			var ci := _most_dressed(false)
			if ci >= 0:
				await _put(_room_floor(ci))
				await _shot("cave-%s.png" % lib)
			else:
				_note("no dressed cave room in %s" % lib)

## Owner bug 2026-12-08 (twice): a cave chest touched the ground with one
## corner. A real chest of an underground room (band != 0), the hero beside it
## (cave-chest-<lib>.png); false when the level has none.
func _cave_chest_shot(lib: String, chests: Array[Chest]) -> bool:
	var lr := _w.level_room
	for ch in chests:
		if ch is ChallengeChest or ch.frames_key() == "" or ch.house != null:
			continue
		var ri := lr.room_at(ch.position - Vector2(0, 8))
		if ri < 0 or int((lr.level.rooms[ri] as Dictionary).get("band", 0)) == 0:
			continue
		var r := Chest.frame_rect(ch.frames_key(), Tune.f("chest_art_h"))
		_check(r.end.y > 0.0, "%s: the cave chest is drawn into the floor (%.1f px)" % [lib, r.end.y])
		ch.queue_redraw()
		await _put(ch.position + Vector2(-150, -4))
		_w.cam_follow.center = ch.position + Vector2(-60, -80) if _w.cam_follow else Vector2.ZERO
		await _frames(6)
		await _shot("cave-chest-%s.png" % lib)
		return true
	return false

## A real outdoor chest of the level, the hero beside it; in the forest also
## the curio and a bomb on spots that pass Chest.stand_problem.
func _outdoor_shot(tier: int, lib: String, ch: Chest, hs: Array) -> void:
	var lr := _w.level_room
	_check(not Chest.frames_of(ch.frames_key()).is_empty(), "chest %s has its frames" % ch.frames_key())
	var made: Array[Node] = []
	if tier == 1:
		var row := RoomMutators.curio_row(Tune.table(RoomMutators.TABLE), "chudo_kost")
		for want: float in [260.0, -260.0, 380.0, -380.0]:
			var p := Vector2(ch.position.x + want, ch.position.y)
			p.y = Chest.floor_y(p - Vector2(0, lr.cell), lr)
			if Chest.stand_problem(p, 90.0, lr, hs) != "":
				continue
			var cp := CurioProp.new()
			cp.world = _w
			cp.row = row
			cp.position = p
			_w.add_child(cp)
			made.append(cp)
			var d := WeaponDrop.new()
			d.weapon = Weapon.make("bomb", Weapon.SUB, 2)
			d.world = _w
			d.pop_from = Vector2.ZERO
			d.pop_t = 9.0
			d.position = ch.position + Vector2(-90.0 if want > 0.0 else 90.0, -10.0)
			_w.add_child(d)
			made.append(d)
			break
		_check(made.size() == 2, "forest: a clear floor spot for the curio and the bomb")
	# the hero on real floor beside the chest, never in the rock
	var stand := ch.position
	for dx: float in [-170.0, 170.0, -120.0, 120.0, -230.0, 230.0]:
		var q := Vector2(ch.position.x + dx, ch.position.y)
		q.y = Chest.floor_y(q - Vector2(0, lr.cell), lr)
		if absf(q.y - ch.position.y) <= lr.cell and Chest.stand_problem(q, 20.0, lr, hs) == "":
			stand = q
			break
	_check(stand != ch.position, "%s: floor for the hero beside the chest" % lib)
	# nothing stands over the chest: no glow lamp, no bush, no hint prop
	var vf: Vfx = _w.atmosphere.vfx if _w.atmosphere else null
	_check(vf != null and vf.lamps != null, "%s: the location's lamps are built" % lib)
	if vf != null and vf.lamps != null:
		for la: Vector2 in vf.lamps.at:
			_check(not (absf(la.y - ch.position.y) <= 20.0 and absf(la.x - ch.position.x) < VfxLamps.KEEP_OFF),
				"%s: no lamp at %s over the chest" % [lib, str(la)])
	await _put(stand)
	await _frames(30)
	await _shot("redraw-%s.png" % lib)
	for n in made:
		n.queue_free()

## Owner bug 2026-12-08: the hero ran on a flat line over an izba's sloped
## roof (on air). Per location with a walk-in izba: dropped over the roof he
## lands on its painted line; walking toward the ridge he climbs it; set on a
## window ledge he stands on it (the way up). Shots: roof-<lib>.png (on the
## slope), ledge-<lib>.png (on the sill).
func _roof_checks() -> void:
	for tier in [1, 2, 3, 4, 5]:
		var lib := String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "?"))
		var h: IzbaHouse = null
		for sd in range(SEED, SEED + 12):
			await _enter(tier, sd)
			for n: Node in _w.level_room.get_children():
				if n is IzbaHouse and (n as IzbaHouse).has_facade() and (n as IzbaHouse).roof_line.size() >= 3:
					h = n
					break
			if h != null:
				break
		if h == null:
			_note("%s: no walk-in izba in seeds %d..%d" % [lib, SEED, SEED + 11])
			continue
		var line := h.roof_line
		var p := _w.player
		# owner bug 2026-12-08: a glowing stump grew on an izba ridge. Nothing
		# that grows (lamps, grass) stands on the house, its roof or its floor.
		var box := h.facade_rect().grow(-6.0)
		var vf: Vfx = _w.atmosphere.vfx if _w.atmosphere else null
		if vf != null and vf.lamps != null:
			for la: Vector2 in vf.lamps.at:
				_check(not box.has_point(la - Vector2(0, 2)), "%s: no lamp at %s grows on the izba" % [lib, str(la)])
		if vf != null and vf.grass != null:
			var on := 0
			for i in vf.grass.x.size():
				if box.has_point(Vector2(vf.grass.x[i], vf.grass.y[i] - 3.0)):
					on += 1
			_check(on == 0, "%s: no grass grows on the izba (%d tufts)" % [lib, on])
		# 1. dropped over the left slope, a third of the way up
		var a := line[0]
		var b := line[1]
		var x := lerpf(a.x, b.x, 0.35)
		await _put(Vector2(x, lerpf(a.y, b.y, 0.35) - 60.0))
		p.scripted = true
		p.fake = {}
		await _frames(45)
		var want := _line_y(line, p.position.x)
		_check(p.is_on_floor() and absf(p.position.y - want) < 14.0,
			"%s: the hero stands on the roof line (feet %.0f, roof %.0f, flat top was %.0f)" % [lib, p.position.y, want, h.roof.position.y * h.cell])
		# 2. walking toward the ridge he goes up the slope
		var y0 := p.position.y
		p.fake = { "move_right": true }
		await _frames(25)
		p.fake = {}
		await _frames(3)
		_check(p.position.y < y0 - 8.0 and absf(p.position.y - _line_y(line, p.position.x)) < 12.0,
			"%s: walking up the roof he follows its slope (%.0f -> %.0f)" % [lib, y0, p.position.y])
		await _shot("roof-%s.png" % lib)
		# 3. a window ledge holds him (the way up)
		var fr := h.facade_rect()
		var rects := IzbaHouse.climb_rects((h.data.get(h._facade_key, {}) as Dictionary).get("windows", []), fr, h.data.get("look", {}))
		if rects.is_empty():
			_check(false, "%s: the izba has window ledges" % lib)
			continue
		var sill: Rect2 = rects[0]
		await _put(Vector2(sill.get_center().x, sill.position.y - 30.0))
		p.fake = {}
		await _frames(30)
		_check(p.is_on_floor() and absf(p.position.y - sill.position.y) < 8.0,
			"%s: the hero stands on a window sill (feet %.0f, sill %.0f)" % [lib, p.position.y, sill.position.y])
		await _shot("ledge-%s.png" % lib)
		# 4. from the ledge nearest under the roof a jump straight up lands on it
		var from := Vector2.ZERO
		var best := INF
		var spots: Array = rects.map(func(r: Rect2) -> Vector2: return Vector2(r.get_center().x, r.position.y))
		for ln: Variant in (h.data.get(h._facade_key, {}) as Dictionary).get("ledges", []):
			var pts := IzbaHouse.roof_points(ln as Array, fr)
			spots.append(pts[1] if pts.size() > 2 else pts[0])
		for sp: Vector2 in spots:
			var gap := sp.y - _line_y(line, sp.x)
			if gap > 20.0 and gap < best:
				best = gap
				from = sp
		await _put(from - Vector2(0, 20.0))
		p.fake = {}
		await _frames(20)
		p.fake = { "jump": true }  # straight up: the roof over the ledge
		await _frames(18)
		p.fake = {}
		await _frames(40)
		_check(p.is_on_floor() and absf(p.position.y - _line_y(line, p.position.x)) < 14.0,
			"%s: a jump from the ledge (%.0f px under the roof) lands on the roof (feet %.0f, roof %.0f)" % [lib, best, p.position.y, _line_y(line, p.position.x)])
		await _shot("climb-%s.png" % lib)

## Roof y of polyline `line` at world x (the nearest end outside it).
func _line_y(line: PackedVector2Array, x: float) -> float:
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		if x >= a.x and x <= b.x and b.x > a.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return line[0].y if x < line[0].x else line[line.size() - 1].y

## Bug 14: enemies killed by a Perun discharge leave no bar and no bolt line.
func _discharge_check() -> void:
	var hurt: Array[Enemy] = []
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en and not en.prop and not en.boss:
			en.process_mode = Node.PROCESS_MODE_INHERIT
			en.visible = true
			hurt.append(en)
		if hurt.size() >= 6:
			break
	if hurt.is_empty():
		_note("no enemies for the discharge check")
		return
	for en in hurt:
		en.position = _w.player.position + Vector2(randf_range(-200, 200), 0)
		en.hp = 1.0
	hurt[0].discharge(false, 6)
	await _frames(int(Engine.physics_ticks_per_second * (Enemy.DEAD_MAX_S + 1.0)))
	var left := 0
	for en in hurt:
		if is_instance_valid(en) and not en.is_queued_for_deletion() and en.dead:
			left += 1
	_check(left == 0, "every enemy killed by the discharge is gone (%d left)" % left)

## A seal-style prompt over the floor at its position (what Seal._draw_tag draws).
class LabelProbe extends Node2D:
	var text: String = ""
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		WorldText.glow(self, Vector2(-220, -90), text, HORIZONTAL_ALIGNMENT_CENTER, 440, UiFont.px(18), Color(1, 0.95, 0.82, 0.95))
