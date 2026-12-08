## The live side of a graph-mode level (GDD level-structure §3.1, §3.5-3.6):
## fork gates (Door signs on the G markers), roots that close the other gates
## once the hero is gate_seal_cells past one, reward shrines on the H markers of
## the shrine rooms, the lair door on L, the map state (LevelMap) with the
## minimap and the full map, the open-sky flag by room and the shaft camera.
## Owns no reward rules: it reports to the RunDirector through signals, and the
## director sets the gates' infos (DoorRules) and gives the rewards.
class_name LevelFlow
extends Node2D

## The hero reached shrine `s` (index in level.shrines) and its rooms are clear.
signal shrine_reached(s: int)
## The hero went gate_seal_cells past gate `trail` of fork `fork` (0-based).
signal gate_entered(fork: int, trail: int)
## The hero stepped into fork room `fork` (0-based).
signal fork_entered(fork: int)
## The hero pressed interact at the lair door.
signal lair_used
## The hero touched the spring before the lair (level-structure §3.1 «родник»).
signal spring_used

var world: World
var lr: LevelRoom
var level: Dictionary = {}
var map: LevelMap
## Per fork: {room, gates: [{door, sock, trail, rooms, cells, seal}], chosen (-1)}.
## A gate's opening stays sealed (GateSeal) until the hero picks it with the
## interact button at its door (owner request 2026-12-01: no wandering into a
## trail by accident); the pick goes through the door with a fade (DoorPassage).
var forks: Array = []
## Per shrine: {room, pos, node, rooms (that must be clear)}.
var shrines: Array = []
var lair_door: Door
## The spring (родник) on the lairgate's H, null when the room has none.
var spring_node: Shrine
var lair_pos: Vector2 = Vector2.ZERO
## The rooster hut before the lair (У-9).
var hut: RoosterHut
var minimap: Minimap
var cur_room: int = -1
var _map_hold: float = 0.0
var _full: Minimap

func _lv(key: String, def: Variant) -> Variant:
	return (Tune.data.get("level", {}) as Dictionary).get(key, def)

## Builds gates, shrines, the lair door and the minimap for `world`'s LevelRoom.
func setup(p_world: World) -> void:
	world = p_world
	lr = world.level_room
	level = lr.level
	map = LevelMap.new(level, _lv("passage_kinds", LevelMap.PASSAGE_KINDS))
	var rooms: Array = level.rooms
	var marks_by_room := {}
	for m: Dictionary in level.marks:
		var ri := int(m.room)
		if not marks_by_room.has(ri):
			marks_by_room[ri] = []
		(marks_by_room[ri] as Array).append(m)
	for f: Dictionary in level.forks:
		var fr := int(f.room)
		var gs: Array = []
		var free_g: Array = []
		for m: Dictionary in marks_by_room.get(fr, []):
			if String(m.ch) == "G":
				free_g.append(m.c)
		for ti in (f.trails as Array).size():
			var tr: Dictionary = f.trails[ti]
			var cells := _sock_cells(rooms[fr], String(tr.sock))
			var mid := Vector2.ZERO
			for c: Vector2i in cells:
				mid += Vector2(c)
			mid /= maxf(1.0, cells.size())
			var best := -1
			for gi in free_g.size():
				if best < 0 or Vector2(free_g[gi]).distance_to(mid) < Vector2(free_g[best]).distance_to(mid):
					best = gi
			var at := lr.cell_floor(Vector2i(mid.round()))
			if best >= 0:
				at = lr.cell_floor(free_g[best])
				free_g.remove_at(best)
			var d := Door.new()
			d.active = false
			d.position = at
			d.scale = Vector2.ONE * 0.8
			add_child(d)
			var seal := GateSeal.new()
			seal.cells = cells
			seal.cell = lr.cell
			add_child(seal)
			gs.append({ "door": d, "sock": String(tr.sock), "trail": ti, "rooms": tr.rooms, "cells": cells, "info": {}, "seal": seal })
		forks.append({ "room": fr, "gates": gs, "chosen": -1 })
	var sh: Array = level.shrines
	for si in sh.size():
		var ri := int(sh[si])
		var pos := lr.cell_floor(Vector2i(int(rooms[ri].x) * lr.mw + 8, int(rooms[ri].y) * lr.mh + 7))
		for m: Dictionary in marks_by_room.get(ri, []):
			if String(m.ch) == "H":
				pos = lr.cell_floor(m.c)
		var must: Array = []
		if si == 0:
			for r: Dictionary in rooms:
				if int(r.sec) == 0 and String(r.path) == "main":
					must.append(int(r.i))
		else:
			for f: Dictionary in level.forks:
				for tr: Dictionary in f.trails:
					if int(tr.shrine) == ri:
						must = (tr.rooms as Array).duplicate()
		var node := Shrine.new()
		node.position = pos
		add_child(node)
		shrines.append({ "room": ri, "pos": pos, "node": node, "rooms": must, "taken": false })
	var lg := int(level.lairgate)
	for m: Dictionary in marks_by_room.get(lg, []):
		if String(m.ch) == "L":
			lair_pos = lr.cell_floor(m.c)
		elif String(m.ch) == "H":
			var spring := Shrine.new()
			spring.spring = true
			spring.position = lr.cell_floor(m.c)
			add_child(spring)
			spring_node = spring
	lair_door = Door.new()
	lair_door.info = { "type": "lair", "god": "", "arg": String((world.director.loc_row() if world.director else RunRoute.row(world.tier)).get("boss_name", "")) }
	lair_door.position = lair_pos
	add_child(lair_door)
	# «До третьих петухов» (redesign-plan У-9): the hut with the clock before the
	# lair, not in the first run (rooster.from_run). Without a director (checks) it stands.
	var rc := Tune.data.get("rooster", {}) as Dictionary
	var dir := world.director
	var runs: int = dir.game.meta.runs if dir and dir.game and dir.game.meta else int(rc.get("from_run", 1))
	if RoosterHut.stands(runs, rc):
		hut = RoosterHut.new()
		hut.world = world
		hut.position = lair_pos + Vector2(float(rc.get("hut_dx", -260.0)), 0.0)
		add_child(hut)
	var layer := CanvasLayer.new()
	layer.layer = PostFx.LAYER + 2
	layer.add_to_group("hud_extra")  # hides with the HUD under modal screens
	minimap = Minimap.new()
	minimap.map = map
	minimap.flow = self
	layer.add_child(minimap)
	add_child(layer)
	_update_room()

## Level cells of socket `s` of a LevelGen room dictionary.
func _sock_cells(r: Dictionary, s: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var k := int(s.substr(1))
	var rx := int(r.x) * lr.mw
	var ry := int(r.y) * lr.mh
	match s[0]:
		"L":
			for y in range(k * lr.mh + 4, k * lr.mh + 8):
				out.append(Vector2i(rx, ry + y))
		"R":
			for y in range(k * lr.mh + 4, k * lr.mh + 8):
				out.append(Vector2i(rx + int(r.w) * lr.mw - 1, ry + y))
		"T":
			for x in range(k * lr.mw + 6, k * lr.mw + 10):
				out.append(Vector2i(rx + x, ry))
		"B":
			for x in range(k * lr.mw + 6, k * lr.mw + 10):
				out.append(Vector2i(rx + x, ry + int(r.h) * lr.mh - 1))
	return out

## Shows `infos` (DoorRules) over the gates of fork `fi`; the gates open.
func set_gates(fi: int, infos: Array) -> void:
	if fi < 0 or fi >= forks.size():
		return
	var gs: Array = forks[fi].gates
	for i in gs.size():
		var g: Dictionary = gs[i]
		g.info = infos[i] if i < infos.size() else {}
		(g.door as Door).info = g.info
		(g.door as Door).active = forks[fi].chosen < 0
		(g.door as Door).queue_redraw()
	map.set_doors(int(forks[fi].room), infos)  # LD-7: meeting / forge icons on the map

## True when fork `fi` has its gate signs.
func gates_set(fi: int) -> bool:
	return fi >= 0 and fi < forks.size() and not (forks[fi].gates[0].info as Dictionary).is_empty()

## Chooses gate `ti` of fork `fi`: roots close the others (physically and on the map).
func choose(fi: int, ti: int) -> void:
	var f: Dictionary = forks[fi]
	if f.chosen >= 0:
		return
	f.chosen = ti
	var closed: Array = []
	for g: Dictionary in f.gates:
		var d := g.door as Door
		d.near = false
		var seal := g.get("seal") as GateSeal
		if seal and is_instance_valid(seal):
			seal.queue_free()  # the chosen opening opens; the others get roots below
		g.erase("seal")
		if int(g.trail) == ti:
			d.note = "выбрано"
			continue
		d.active = false
		d.note = "заросло корнями"
		d.queue_redraw()
		closed.append_array(g.rooms)
		var roots := Roots.new()
		roots.cells = g.cells
		roots.cell = lr.cell
		roots.grow_time = float(_lv("roots_time", 0.6))
		add_child(roots)
	map.choose(int(f.room), f.gates[ti].info, closed)
	var au := get_node_or_null("/root/Audio")
	if au:
		au.call("play", &"roots_close")
	gate_entered.emit(fi, ti)

## Marks shrine `s` taken (grey on the map, the light goes out).
func take_shrine(s: int) -> void:
	shrines[s].taken = true
	map.taken[int(shrines[s].room)] = true
	(shrines[s].node as Shrine).taken = true
	(shrines[s].node as Shrine).queue_redraw()

## Sets the reward sign of shrine `s` (what its trail promised).
func set_shrine_info(s: int, info: Dictionary) -> void:
	if s >= 0 and s < shrines.size():
		(shrines[s].node as Shrine).info = info
		(shrines[s].node as Shrine).queue_redraw()

func _alive_in(rooms: Array) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en.dead or en.prop:
			continue
		if lr.room_at(en.position) in rooms:
			n += 1
	return n

func _update_room() -> void:
	var p := world.player
	if p == null or not is_instance_valid(p):
		return
	var ri := lr.room_at(p.position - Vector2(0, 20))
	if ri == cur_room or ri < 0:
		return
	var first := cur_room < 0
	cur_room = ri
	map.visit(ri)
	var r: Dictionary = level.rooms[ri]
	world.set_surface(open_sky(r))  # open-sky look on the surface, cave look below (TimeOfDay)
	if world.cam_follow:
		# Shafts read better with half the dead zone (§3.5). The view keeps to
		# the room (review r2 D2), but CameraFollow's frame guard beats it.
		# A passage (link / corridor rooms glued into one strip) keeps one frame
		# all the way through (owner 2026-12-02: no jump between its rooms).
		var mem := map.members(ri)
		var shaft := false
		var up := 0.0
		for mi: int in mem:
			var mr: Dictionary = level.rooms[mi]
			shaft = shaft or String(mr.kind) == "shaft"
			# LR-5: over a room under the open sky the camera may rise
			# sky_margin_modules above its frame, so the moon sky is not cut off.
			up = maxf(up, sky_margin(mr, float(_lv("sky_margin_modules", 1)), int(level.get("module_h", 9)), lr.cell))
		world.cam_follow.dead_k = 0.5 if shaft else 1.0
		var edge := float(_lv("cam_room_margin", 120))
		world.cam_follow.bounds = passage_rect(map.group_rect(ri), lr.cell * lr.mw, lr.cell * lr.mh).grow_individual(edge, up, edge, 0.0)
		if first:  # the level's first room: its frame at once, no ease from the whole level
			world.cam_follow.live = world.cam_follow.bounds
	for fi in forks.size():
		if int(forks[fi].room) == ri:
			fork_entered.emit(fi)

## World rect of a module rect `m` (modules of `mod_w` x `mod_h` px). Pure.
static func passage_rect(m: Rect2, mod_w: float, mod_h: float) -> Rect2:
	return Rect2(m.position * Vector2(mod_w, mod_h), m.size * Vector2(mod_w, mod_h))

## LR-5: px the camera may rise above room `r` (a level room dictionary):
## `modules` module rows for a room under the open sky, else 0. Pure.
static func sky_margin(r: Dictionary, modules: float, module_h: int, cell: float) -> float:
	return modules * module_h * cell if bool(r.get("sky", false)) else 0.0

## True when room `r` lies under the open sky and takes the location's sky look: its
## `sky` flag when the level generator sets one (level review LR-3 / LR-40),
## else depth band 0. Pure.
static func open_sky(r: Dictionary) -> bool:
	if r.has("sky"):
		return bool(r.sky)
	return int(r.get("band", 0)) == 0

func _physics_process(dt: float) -> void:
	# The lair or the haven replaces the level within one frame (World._clear_room
	# frees this node at the frame's end): a last tick here would clamp the new
	# room's camera to a level room (Лихо, Морена: the «Привал» door off screen).
	if is_queued_for_deletion():
		return
	var p := world.player if world else null
	if p == null or not is_instance_valid(p) or p.dead:
		return
	_update_room()
	# The lair is found when its door is on screen (or its room was entered).
	if not map.lair_seen and world.cam:
		var half := get_viewport_rect().size / world.cam.zoom / 2.0
		if Rect2(world.cam.get_screen_center_position() - half, half * 2.0).has_point(lair_pos - Vector2(0, 60)):
			map.see_lair()
	if DoorPassage.busy(self):
		return  # going through a door: no other use, no second press
	# Gates (owner request 2026-12-01): the nearest open gate door of a fork not
	# yet chosen shows «E — войти»; the interact button goes through it.
	var gate := _near_gate(p.position)
	for fi in forks.size():
		for gi in (forks[fi].gates as Array).size():
			var d := forks[fi].gates[gi].door as Door
			var n := gate == Vector2i(fi, gi)
			if n != d.near:
				d.near = n
				d.queue_redraw()
	if gate.x >= 0 and not p.scripted and Input.is_action_just_pressed(&"interact"):
		enter_gate(gate.x, gate.y)
		return
	# Shrines give their reward when their rooms hold no living enemy.
	for si in shrines.size():
		var s: Dictionary = shrines[si]
		if bool(s.taken):
			continue
		if absf(p.position.x - (s.pos as Vector2).x) < Tune.f("door_reach") and absf(p.position.y - (s.pos as Vector2).y) < 120.0:
			var alive := _alive_in(s.rooms)
			(s.node as Shrine).blocked = alive > 0
			if alive == 0:
				shrine_reached.emit(si)
	# The spring before the lair heals once (it used to be scenery: bot review 2026-11-28).
	if spring_node and not spring_node.taken and spring_near(p.position, spring_node.position, Tune.f("door_reach")):
		spring_node.taken = true
		spring_node.queue_redraw()
		spring_used.emit()
	# Lair door.
	var near := absf(p.position.x - lair_pos.x) < Tune.f("door_reach") and absf(p.position.y - lair_pos.y) < 120.0
	if near != lair_door.near:
		lair_door.near = near
		lair_door.queue_redraw()
	if near and not p.scripted and Input.is_action_just_pressed(&"interact"):
		# through the door like onto a new level: the lair is built at full black
		DoorPassage.start(world, p, lair_pos.x, func() -> void: lair_used.emit())
	# Map button: M / hold View (map_hold_time) opens the full map.
	if InputMap.has_action(&"map_pad") and Input.is_action_pressed(&"map_pad"):
		_map_hold += dt
		if _map_hold >= float(_lv("map_hold_time", 0.4)) and _full == null:
			open_full_map()
	else:
		_map_hold = 0.0

## [fork, gate] of the gate door the feet at `p` stand at, (-1, -1) for none:
## an open door (signs shown) of a fork not chosen yet, within door_reach in x
## and 120 px in y; the nearest in x wins.
func _near_gate(p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	var reach := Tune.f("door_reach")
	for fi in forks.size():
		var f: Dictionary = forks[fi]
		if int(f.chosen) >= 0 or not gates_set(fi):
			continue
		for gi in (f.gates as Array).size():
			var d := f.gates[gi].door as Door
			if not d.active:
				continue
			var dx := absf(p.x - d.position.x)
			if dx < reach and absf(p.y - d.position.y) < 120.0 and dx < best_d:
				best_d = dx
				best = Vector2i(fi, gi)
	return best

## Goes through gate `gi` of fork `fi` (the interact button at its door, or a
## check): the hero steps into the door, the view goes black, the gate is chosen
## (roots close the others, the trail's reward is set) and the hero stands in the
## first room of the trail past the opening; then the view comes back.
func enter_gate(fi: int, gi: int) -> DoorPassage:
	if fi < 0 or fi >= forks.size() or int(forks[fi].chosen) >= 0 or DoorPassage.busy(self):
		return null
	var p := world.player
	var d := forks[fi].gates[gi].door as Door
	return DoorPassage.start(world, p, d.position.x, func() -> void: _pass_gate(fi, gi))

## At full black: chooses the gate and puts the hero past its opening.
func _pass_gate(fi: int, gi: int) -> void:
	if is_queued_for_deletion() or fi >= forks.size() or int(forks[fi].chosen) >= 0:
		return
	var g: Dictionary = forks[fi].gates[gi]
	choose(fi, int(g.trail))
	var p := world.player
	if p == null or not is_instance_valid(p):
		return
	var cells: Array[Vector2i] = []
	cells.assign(g.cells)
	var ri := int((g.rooms as Array)[0])
	var past := past_socket(String(g.sock), cells, int(_lv("gate_seal_cells", 3)))
	p.global_position = lr.cell_floor(lr.stand_near(past, ri))
	p.velocity = Vector2.ZERO
	world.clear_arrival(p.global_position)  # the Хозяин of a dangerous door waits away from the opening
	match String(g.sock)[0]:
		"L":
			p.face = -1
		"R":
			p.face = 1
	_update_room()
	if world.cam_follow:
		world.cam_follow.reset()  # the view snaps to the hero behind the black
	if world.cam:
		world.cam.reset_smoothing()

## The cell `depth` cells past the middle of a socket's `cells`, on the far side
## of the opening (L = left, R = right, T = up, B = down). Pure (tested).
static func past_socket(sock: String, cells: Array[Vector2i], depth: int) -> Vector2i:
	if cells.is_empty():
		return Vector2i.ZERO
	var mid := Vector2.ZERO
	for c in cells:
		mid += Vector2(c)
	mid /= float(cells.size())
	var m := Vector2i(roundi(mid.x), roundi(mid.y))
	match sock.substr(0, 1):
		"L":
			return m + Vector2i(-depth, 0)
		"R":
			return m + Vector2i(depth, 0)
		"T":
			return m + Vector2i(0, -depth)
		"B":
			return m + Vector2i(0, depth)
	return m

func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed(&"map") and _full == null and not get_tree().paused:
		get_viewport().set_input_as_handled()
		open_full_map()

## The full map (pauses the game; closes with the same button, Esc or B).
func open_full_map() -> Minimap:
	_full = Minimap.new()
	_full.map = map
	_full.flow = self
	_full.full = true
	world.show_screen(_full, 45)
	_full.tree_exited.connect(func() -> void: _full = null)
	return _full

## True when feet at `p` touch a spring / shrine standing at `at` (pure, tested).
static func spring_near(p: Vector2, at: Vector2, reach: float) -> bool:
	return absf(p.x - at.x) < reach and absf(p.y - at.y) < 120.0

## A reward shrine / spring marker: an idol with a glow and the promised sign.
class Shrine:
	extends Node2D
	var info: Dictionary = {}
	var taken: bool = false
	var blocked: bool = false
	var spring: bool = false
	var _t: float = 0.0
	## The painted голубец (PC art, navart/props_cut.py), POST_H px tall; its
	## niche flame sits at FLAME (fractions of the picture). null = drawn post.
	var _art: Texture2D
	const POST_ART: String = "res://assets/art/props/shrine.webp"
	const POST_H: float = 184.0
	const FLAME: Vector2 = Vector2(0.527, 0.313)

	func _enter_tree() -> void:
		_art = load(POST_ART) as Texture2D if ResourceLoader.exists(POST_ART) else null

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var col := Color("#9fe0ff") if spring else Color("#f0c060")
		if taken:
			col = Color("#606060")
		var a := 0.5 + 0.2 * sin(_t * 2.5)
		if not taken:
			for i in 6:
				draw_circle(Vector2(0, -92), 96.0 - i * 15.0, Color(col, 0.035 * a * (i + 1)))
		_draw_post(col, a)
		if not info.is_empty() and not taken:
			var t := String(info.get("type", ""))
			var g := String(info.get("god", ""))
			var ic := Enemy.god_colour(g) if t == "god" and g != "" else col
			GodGlyph.door_icon(self, t, g, Vector2(0, -214), 24.0, ic)
		if blocked and not taken:
			WorldText.glow(self, Vector2(-90, -250), Loc.t("сперва очисти тропу"), HORIZONTAL_ALIGNMENT_CENTER, 180, UiFont.px(15), Color(1, 0.8, 0.7))

	## The shrine itself: a голубец, a carved oak post under a little gabled
	## roof, its niche holding the light (gold: a reward, blue: a spring), on
	## a stone footing. Ink outline #0e0a08 like the other props.
	func _draw_post(col: Color, a: float) -> void:
		var ink := Color("#0e0a08")
		if _art:
			var sz := _art.get_size() * (POST_H / _art.get_height())
			var r := Rect2(Vector2(-sz.x * 0.5, -sz.y), sz)
			draw_texture_rect(_art, r, false)
			var fc := r.position + sz * FLAME
			# the painted lampada is gold: a spring's light and a spent shrine are
			# drawn over it (blue / out), a reward's flickers on top
			draw_circle(fc, 7.0, Color("#1a120c"))
			if not taken:
				var f := 5.5 + 1.2 * sin(_t * 7.0)
				draw_circle(fc, 11.0, Color(col, 0.3 * a + 0.15))
				draw_circle(fc + Vector2(0, 1), f, Color(col, 0.95))
				draw_circle(fc + Vector2(0, 2), f * 0.45, Color(1, 1, 0.95, 0.95))
			return
		var wood := Color("#5a4028")
		var wood_hi := Color("#7a5a38")
		# stone footing
		var base := PackedVector2Array([Vector2(-34, 0), Vector2(-30, -14), Vector2(30, -14), Vector2(34, 0)])
		draw_colored_polygon(base, Color("#4a4a52"))
		draw_polyline(base + PackedVector2Array([base[0]]), ink, 3.0, true)
		draw_line(Vector2(-8, -14), Vector2(-10, 0), Color(ink, 0.6), 2.0)
		draw_line(Vector2(12, -14), Vector2(14, 0), Color(ink, 0.6), 2.0)
		# the post: a slight taper, grain, notches
		var post := PackedVector2Array([Vector2(-13, -14), Vector2(-11, -118), Vector2(11, -118), Vector2(13, -14)])
		draw_colored_polygon(post, wood)
		draw_rect(Rect2(-11, -118, 7, 104), Color(wood_hi, 0.5))
		for y in [-40.0, -62.0]:
			draw_line(Vector2(-12, y), Vector2(12, y + 4.0), Color(ink, 0.7), 2.5)
			draw_line(Vector2(-12, y + 6.0), Vector2(12, y + 10.0), Color(wood_hi, 0.6), 1.5)
		draw_polyline(post + PackedVector2Array([post[0]]), ink, 3.0, true)
		# the niche box with the light
		var box := Rect2(-20, -150, 40, 36)
		draw_rect(box, wood)
		var niche := Rect2(-12, -144, 24, 26)
		draw_rect(niche, Color("#1a120c"))
		if not taken:
			var f := 7.0 + 1.5 * sin(_t * 7.0)
			draw_circle(niche.get_center(), 13.0, Color(col, 0.35 * a + 0.2))
			draw_circle(niche.get_center() + Vector2(0, 2), f, Color(col, 0.95))
			draw_circle(niche.get_center() + Vector2(0, 3), f * 0.45, Color(1, 1, 0.95, 0.95))
		draw_rect(niche, ink, false, 2.5)
		draw_rect(box, ink, false, 3.0)
		# the gabled roof with a carved ridge
		var roof := PackedVector2Array([Vector2(-30, -146), Vector2(0, -172), Vector2(30, -146), Vector2(24, -144), Vector2(0, -164), Vector2(-24, -144)])
		draw_colored_polygon(roof, Color("#3e2a1a"))
		draw_polyline(roof + PackedVector2Array([roof[0]]), ink, 3.0, true)
		draw_line(Vector2(0, -172), Vector2(0, -180), ink, 3.0)
		draw_circle(Vector2(0, -182), 3.5, ink)

## A gate's opening before the choice (owner request 2026-12-01): a solid body
## over the socket cells under a dark Navi haze, so the trail is entered only
## through the door with the interact button. Freed when the fork is chosen.
class GateSeal:
	extends Node2D
	var cells: Array[Vector2i] = []
	var cell: float = 40.0
	var _t: float = 0.0

	func _ready() -> void:
		z_index = 5
		var body := StaticBody2D.new()
		body.collision_layer = 1
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = _rect().size
		shape.shape = rect
		shape.position = _rect().get_center()
		body.add_child(shape)
		add_child(body)

	## The opening's rect, world px.
	func _rect() -> Rect2:
		var r := Rect2()
		for i in cells.size():
			var cr := Rect2(Vector2(cells[i]) * cell, Vector2.ONE * cell)
			r = cr if i == 0 else r.merge(cr)
		return r

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		if cells.is_empty():
			return
		var r := _rect()
		draw_rect(r, Color(0.03, 0.03, 0.06, 0.88))
		var tall := r.size.y >= r.size.x
		# drifting haze strands along the opening
		for k in 7:
			var f := (float(k) + 0.5) / 7.0
			var w := 0.5 + 0.5 * sin(_t * 1.3 + k * 1.9)
			var col := Color(0.42, 0.55, 0.72, 0.10 + 0.10 * w)
			if tall:
				var x := r.position.x + r.size.x * (0.2 + 0.6 * f) + sin(_t * 0.9 + k) * 4.0
				draw_line(Vector2(x, r.position.y + 4.0), Vector2(x + sin(_t + k) * 6.0, r.end.y - 4.0), col, 3.0)
			else:
				var y := r.position.y + r.size.y * (0.2 + 0.6 * f) + sin(_t * 0.9 + k) * 4.0
				draw_line(Vector2(r.position.x + 4.0, y), Vector2(r.end.x - 4.0, y + sin(_t + k) * 6.0), col, 3.0)
		draw_rect(r, Color(0.55, 0.68, 0.85, 0.22 + 0.08 * sin(_t * 2.0)), false, 2.0)

## Roots growing over a closed gate's opening: a solid body and the vines.
class Roots:
	extends Node2D
	var cells: Array[Vector2i] = []
	var cell: float = 40.0
	var grow_time: float = 0.6
	var _t: float = 0.0

	func _ready() -> void:
		z_index = 5
		var body := StaticBody2D.new()
		body.collision_layer = 1
		var r := Rect2()
		for i in cells.size():
			var cr := Rect2(Vector2(cells[i]) * cell, Vector2.ONE * cell)
			r = cr if i == 0 else r.merge(cr)
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		shape.position = r.get_center()
		body.add_child(shape)
		add_child(body)

	func _process(dt: float) -> void:
		if _t < grow_time:
			_t += dt
			queue_redraw()

	## Owner 2026-11-30: the closed trail read as a flat box of brown stripes.
	## Now a tangle of ink-outlined roots grows over the gap: thick roots from
	## the floor and the ceiling that meet and cross, thorns, a dark gap
	## behind them and moss at the foot. `k` = growth 0..1.
	func _draw() -> void:
		var k := clampf(_t / maxf(grow_time, 0.01), 0.0, 1.0)
		if cells.is_empty():
			return
		var r := Rect2(Vector2(cells[0]) * cell, Vector2.ONE * cell)
		for c: Vector2i in cells:
			r = r.merge(Rect2(Vector2(c) * cell, Vector2.ONE * cell))
		var ink := Color("#0e0a08")
		var wood := Color("#5a3b22")
		var lit := Color("#9a7448")
		# the dark gap behind, ragged at its sides
		var back := PackedVector2Array()
		var n := maxi(int(r.size.y / 20.0), 2)
		for i in n + 1:
			var y := r.position.y + r.size.y * i / n
			back.append(Vector2(r.position.x + 4.0 + 6.0 * _h(i, 1), y))
		for i in range(n, -1, -1):
			var y := r.position.y + r.size.y * i / n
			back.append(Vector2(r.end.x - 4.0 - 6.0 * _h(i, 2), y))
		draw_colored_polygon(back, Color("#140d09", 0.9 * k))
		# roots: from the floor up and from the ceiling down, each reaching `k`
		var count := maxi(int(r.size.x / 16.0), 2) + 1
		for j in count * 2:
			var up := j % 2 == 0
			var x0 := r.position.x + r.size.x * (float(j / 2) + 0.5 + (_h(j, 3) - 0.5) * 0.6) / count
			var reach := r.size.y * (0.75 + 0.35 * _h(j, 4)) * k
			var w := 9.0 + 6.0 * _h(j, 5)
			var sway := (12.0 + 10.0 * _h(j, 6)) * (1.0 if _h(j, 7) < 0.5 else -1.0)
			var pts := PackedVector2Array()
			for s in 9:
				var f := float(s) / 8.0
				var y := r.end.y - reach * f if up else r.position.y + reach * f
				pts.append(Vector2(x0 + sin(f * PI * 1.4 + j) * sway * f, y))
			if reach < 2.0:
				continue
			draw_polyline(pts, ink, w + 5.0)
			draw_polyline(pts, wood, w)
			var hl := PackedVector2Array()
			for p: Vector2 in pts:
				hl.append(p + Vector2(-w * 0.22, 0))
			draw_polyline(hl, Color(lit, 0.7), maxf(w * 0.25, 2.0))
			# a thorn or a side shoot every few segments
			for s in range(2, 8, 2):
				var p := pts[s]
				var side := 1.0 if _h(j * 9 + s, 8) < 0.5 else -1.0
				var tip := p + Vector2(side * (w * 0.5 + 10.0), (-8.0 if up else 8.0))
				var base_a := p + Vector2(side * w * 0.3, -4.0)
				var base_b := p + Vector2(side * w * 0.3, 4.0)
				draw_colored_polygon(PackedVector2Array([base_a - Vector2(side * 2.0, 1.0), tip + Vector2(side * 2.0, 0), base_b + Vector2(-side * 2.0, 1.0)]), ink)
				draw_colored_polygon(PackedVector2Array([base_a, tip, base_b]), wood)
		# moss at the foot
		for i in maxi(int(r.size.x / 10.0), 3):
			var x := r.position.x + 4.0 + (r.size.x - 8.0) * (float(i) + _h(i, 9)) / maxf(int(r.size.x / 10.0), 3)
			var mh := (6.0 + 8.0 * _h(i, 10)) * k
			if mh < 1.0:
				continue
			draw_colored_polygon(PackedVector2Array([Vector2(x - 6.0, r.end.y), Vector2(x, r.end.y - mh - 2.0), Vector2(x + 6.0, r.end.y)]), ink)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 4.0, r.end.y), Vector2(x, r.end.y - mh), Vector2(x + 4.0, r.end.y)]), Color("#4a6a2c"))

	static func _h(a: int, b: int) -> float:
		var v := (a * 73856093) ^ (b * 19349663)
		v = (v ^ (v >> 13)) * 1274126177
		return float(v & 0xffff) / 65535.0
