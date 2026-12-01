## Background check (the developer: the backdrop must change as the hero walks
## on, and underground needs its own look in every location). For locations 1-3
## builds the graph level, puts the hero in surface rooms from the start to the
## far end and in underground rooms of both depth bands, and saves one strip per
## location: bg-<tier>-surface.png (4 spots left to right) and
## bg-<tier>-under.png (4 underground spots), bg-<tier>-skylight.png (underground
## rooms right under an open-sky room, LR-36/37). Started by world.gd with
## `-- --bg-check=<dir>` (`--bg-tiers=4,5` picks other locations); run with `--fresh --save=user://bg_save.json`.
extends Node

var out_dir: String = "user://bg_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[bg-check] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(640, 360)
	return img

## A standing spot in room `ri` (floor under, 2 free cells above), its centre-most.
func _spot(ri: int, near := Vector2(-1, -1)) -> Vector2:
	var lr := _w.level_room
	var r: Dictionary = lr.level.rooms[ri]
	var x0 := int(r.x) * lr.mw
	var y0 := int(r.y) * lr.mh
	var c0 := Vector2(x0 + int(r.w) * lr.mw * 0.5, y0 + int(r.h) * lr.mh * 0.5)
	if near.x >= 0.0:
		c0 = near
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(y0 + 1, y0 + int(r.h) * lr.mh - 1):
		for x in range(x0 + 1, x0 + int(r.w) * lr.mw - 1):
			var c := Vector2i(x, y)
			if lr.at(c) != "." or lr.at(c + Vector2i(0, -1)) != "." or lr.at(c + Vector2i(0, -2)) == "#":
				continue
			var below := lr.at(c + Vector2i(0, 1))
			if not (below == "#" or below == "="):
				continue
			var d := Vector2(c).distance_to(c0)
			if d < best_d:
				best_d = d
				best = c
	return lr.cell_floor(best) if best.x >= 0 else lr.room_rect(ri).get_center()

func _strip(rooms: Array, file: String, near: Array = []) -> void:
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for i in mini(rooms.size(), 4):
		var p := _w.player
		p.position = _spot(rooms[i], near[i] if i < near.size() else Vector2(-1, -1)) - Vector2(0, 2)
		p.velocity = Vector2.ZERO
		p.hp = 1.0e6
		_w.cam.reset_smoothing()
		await _frames(25)
		var img := await _grab()
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((i % 2) * 640, (i / 2) * 360))
	sheet.save_png(out_dir.path_join(file))
	_note("screenshot " + file)

func _run() -> void:
	_d = _w.director
	for i in 600:
		if _d.screen is RuneOfferScreen:
			break
		await get_tree().process_frame
	if _d.screen is RuneOfferScreen:
		(_d.screen as RuneOfferScreen).take(0)
	await _frames(20)
	var tiers: Array = [1, 2, 3]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bg-tiers="):  # e.g. --bg-tiers=4,5
			tiers = Array(a.trim_prefix("--bg-tiers=").split(",")).map(func(t: String) -> int: return int(t))
	for tier: int in tiers:
		if tier > 1:
			_d.run.tier = tier
			_d.run.room_k = 1
			_d.enter_room()
			await _frames(20)
			if _d.screen is RuneOfferScreen:
				(_d.screen as RuneOfferScreen).take(0)
		await _frames(10)
		for e in get_tree().get_nodes_in_group("enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		var lr := _w.level_room
		if lr == null:
			_note("tier %d: not a graph level" % tier)
			continue
		var surf: Array = []
		var under: Array = []
		for r: Dictionary in lr.level.rooms:
			if int(r.get("band", 0)) <= 0:
				surf.append(r)
			else:
				under.append(r)
		surf.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.x) < int(b.x))
		under.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.band) * 1000 + int(a.x) < int(b.band) * 1000 + int(b.x))
		var pick := func(arr: Array) -> Array:
			var out: Array = []
			for k in 4:
				if arr.is_empty():
					break
				out.append(int((arr[int(round(k * (arr.size() - 1) / 3.0))] as Dictionary).i))
			return out
		_note("tier %d: %d surface rooms, %d underground, level %d x %d px" % [tier, surf.size(), under.size(), int(lr.layout.w), int(lr.layout.h)])
		for tag: String in ["surface", "under"]:
			for i: int in pick.call(surf if tag == "surface" else under):
				var rr: Dictionary = lr.level.rooms[i]
				_note("  %s room %d: %s" % [tag, i, str({ "id": rr.get("id", "?"), "kind": rr.get("kind", ""), "band": rr.get("band", 0), "sky": LevelFlow.open_sky(rr), "x": rr.get("x", 0), "y": rr.get("y", 0) })])
		await _strip(pick.call(surf), "bg-%d-surface.png" % tier)
		# A flock of night birds over the first sky room (NightBirds art).
		var birds: Array = []
		for n: Node in lr.get_children():
			if n is NightBirds:
				birds.append(n)
		if not birds.is_empty() and not surf.is_empty():
			var p := _w.player
			p.position = _spot(int((surf[0] as Dictionary).i)) - Vector2(0, 2)
			p.velocity = Vector2.ZERO
			_w.cam.reset_smoothing()
			await _frames(20)
			var nb := birds[0] as NightBirds
			nb.launch()
			# fly the flock in to the middle of the view for the shot
			for b: Dictionary in nb.birds:
				b.pos = (b.pos as Vector2) + Vector2(signf((b.vel as Vector2).x) * 700.0, 0.0)
			await _frames(20)
			var bimg := await _grab()
			bimg.save_png(out_dir.path_join("bg-%d-birds.png" % tier))
			_note("screenshot bg-%d-birds.png (%d birds)" % [tier, (birds[0] as NightBirds).birds.size()])
		await _strip(pick.call(under), "bg-%d-under.png" % tier)
		# LR-36 / LR-37: underground rooms right under an open-sky room (a
		# moonlight shaft and a soft seam where the cave meets the surface).
		var lit: Array = []
		for r: Dictionary in under:
			for q: Dictionary in surf:
				if int(q.y) + int(q.h) == int(r.y) and int(q.x) < int(r.x) + int(r.w) and int(r.x) < int(q.x) + int(q.w):
					lit.append(r)
					break
		_note("tier %d: %d rooms under open sky" % [tier, lit.size()])
		if not lit.is_empty():
			await _strip(pick.call(lit), "bg-%d-skylight.png" % tier)
		# Free-standing columns and raised rock (ElevationDress), tallest first.
		var shapes := ElevationDress.find(lr.cols, lr.rows, lr.solid)
		shapes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a.rect as Rect2i).size.y * 10 + (a.rect as Rect2i).size.x > (b.rect as Rect2i).size.y * 10 + (b.rect as Rect2i).size.x)
		var e_rooms: Array = []
		var e_near: Array = []
		for s: Dictionary in shapes:
			var rc: Rect2i = s.rect
			for r: Dictionary in lr.level.rooms:
				var rr := Rect2i(int(r.x) * lr.mw, int(r.y) * lr.mh, int(r.w) * lr.mw, int(r.h) * lr.mh)
				if rr.has_point(rc.position) and not e_rooms.has(int(r.i)):
					e_rooms.append(int(r.i))
					e_near.append(Vector2(rc.position.x + rc.size.x + 2, rc.end.y))
					break
			if e_rooms.size() >= 4:
				break
		_note("tier %d: %d free-standing shapes, %d rooms shown" % [tier, shapes.size(), e_rooms.size()])
		if not e_rooms.is_empty():
			await _strip(e_rooms, "bg-%d-elev.png" % tier, e_near)
		# Rock hanging in the air (LevelArt.floating): the ragged underside.
		var f_rooms: Array = []
		var f_near: Array = []
		var fl := LevelArt.floating(lr)
		fl.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.rect as Rect2i).size.x > (b.rect as Rect2i).size.x)
		for s: Dictionary in fl:
			var rc: Rect2i = s.rect
			for r: Dictionary in lr.level.rooms:
				var rr := Rect2i(int(r.x) * lr.mw, int(r.y) * lr.mh, int(r.w) * lr.mw, int(r.h) * lr.mh)
				if rr.has_point(rc.position) and not f_rooms.has(int(r.i)):
					f_rooms.append(int(r.i))
					f_near.append(Vector2(rc.position.x + rc.size.x * 0.5, rc.position.y + 4))
					break
			if f_rooms.size() >= 4:
				break
		_note("tier %d: %d floating shapes, %d rooms shown" % [tier, fl.size(), f_rooms.size()])
		if not f_rooms.is_empty():
			await _strip(f_rooms, "bg-%d-float.png" % tier, f_near)
		# One-way platforms and bog hummocks (`=` / `B` runs): the painted plat.webp look.
		var p_rooms: Array = []
		var p_near: Array = []
		for r: Dictionary in lr.level.rooms:
			var rr := Rect2i(int(r.x) * lr.mw, int(r.y) * lr.mh, int(r.w) * lr.mw, int(r.h) * lr.mh)
			var best := Vector2i(-1, -1)
			var best_n := 0
			for y in range(rr.position.y, rr.end.y):
				var n := 0
				for x in range(rr.position.x, rr.end.x):
					n = n + 1 if lr.at(Vector2i(x, y)) in ["=", "B"] else 0
					if n > best_n:
						best_n = n
						best = Vector2i(x, y)
			if best_n >= 2:
				p_rooms.append(int(r.i))
				p_near.append(Vector2(best.x - best_n * 0.5, best.y))
			if p_rooms.size() >= 4:
				break
		_note("tier %d: %d rooms with platforms shown" % [tier, p_rooms.size()])
		if not p_rooms.is_empty():
			await _strip(p_rooms, "bg-%d-plat.png" % tier, p_near)
	var f := FileAccess.open(out_dir.path_join("bg-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	_note("DONE")
	CheckExit.quit(self)
