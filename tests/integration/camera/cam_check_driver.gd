## Camera follow check (owner 2026-11-30: «камера должна следовать за героем»;
## the hero stayed at the bottom edge while the camera stayed up in the room).
## In the graph level of the first location: the hero falls down the tallest
## room, runs across the widest room, rises up the tallest room; every frame
## logs where the hero's feet sit in the view (0..1 of the view height / width)
## and saves cam-<phase>-<n>.png. Also forces the swamp fog wave (biome event)
## on and saves fog-wave.png: no grey discs may be drawn over the frame.
## Started by world.gd with `-- --cam-check=<dir>`; run with
## `--fresh --save=user://cam_save.json`. Exits 1 when the hero leaves the
## safe band of the frame (gate: y in [0.12, 0.9], x in [0.1, 0.9]).
extends Node

const Y_BAND: Vector2 = Vector2(0.12, 0.9)
const X_BAND: Vector2 = Vector2(0.1, 0.9)
## Largest one-frame move of the view beyond the hero's own (px).
const SEAM_JUMP: float = 30.0

var out_dir: String = "user://cam_check"
var _w: World
var _log: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[cam-check] ", s)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(file))
	_note("screenshot " + file)

## Where the hero's feet sit in the current view, 0..1 on each axis.
func _frac() -> Vector2:
	var cam := _w.cam
	var view := get_viewport().get_visible_rect().size / cam.zoom
	var c := cam.get_screen_center_position()
	return (_w.player.global_position - (c - view / 2.0)) / view

func _step(keys: Dictionary, vy: float = NAN) -> Vector2:
	var p := _w.player
	p.scripted = true
	p.fake = keys
	p.hp = 1.0e6
	if not is_nan(vy):
		p.velocity.y = vy
	await p.stepped
	await get_tree().process_frame
	return _frac()

## Runs `n` hero steps, logs the worst frame spot after `settle` steps.
func _phase(name: String, n: int, keys: Dictionary, vy: float, shots: Array) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in n:
		var f := await _step(keys, vy)
		if i >= 12:
			lo = Vector2(minf(lo.x, f.x), minf(lo.y, f.y))
			hi = Vector2(maxf(hi.x, f.x), maxf(hi.y, f.y))
		if i % 20 == 0:
			_note("%s step %d hero %s vel %s frame %.2f, %.2f" % [name, i, str(_w.player.global_position.round()), str(_w.player.velocity.round()), f.x, f.y])
		if shots.has(i):
			await _shot("cam-%s-%d.png" % [name, i])
	var ok := lo.y >= Y_BAND.x and hi.y <= Y_BAND.y and lo.x >= X_BAND.x and hi.x <= X_BAND.y
	if not ok:
		_fails += 1
	_note("%s %s frame x %.2f..%.2f y %.2f..%.2f" % ["OK  " if ok else "FAIL", name, lo.x, hi.x, lo.y, hi.y])

## The free column of room `ri` with the longest open drop, as [x cell, top cell, bottom cell].
func _column(ri: int) -> Array:
	var lr := _w.level_room
	var rc := lr.room_rect(ri)
	var best := [-1, 0, 0]
	for x in range(int(rc.position.x / lr.cell) + 2, int(rc.end.x / lr.cell) - 2):
		var y := int(rc.position.y / lr.cell) + 1
		while y < int(rc.end.y / lr.cell):
			while y < int(rc.end.y / lr.cell) and lr.at(Vector2i(x, y)) != ".":
				y += 1
			var y0 := y
			while y < int(rc.end.y / lr.cell) + 40 and lr.at(Vector2i(x, y)) == "." and lr.at(Vector2i(x - 1, y)) == "." and lr.at(Vector2i(x + 1, y)) == ".":
				y += 1
			if y - y0 > int(best[2]) - int(best[1]):
				best = [x, y0, y]
			y += 1
	return best

func _run() -> void:
	Engine.max_physics_steps_per_frame = 1  # one hero step per drawn frame: every frame is sampled
	var d := _w.director
	for i in 600:
		if d.screen is RuneOfferScreen:
			break
		await get_tree().process_frame
	if d.screen is RuneOfferScreen:
		(d.screen as RuneOfferScreen).take(0)
	await get_tree().create_timer(0.5).timeout
	for e in get_tree().get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var lr := _w.level_room
	if lr == null:
		_note("FAIL not a graph level")
		CheckExit.quit(self, 1)
		return
	var tall := 0
	var wide := 0
	for r: Dictionary in lr.level.rooms:
		if int(r.h) > int(lr.level.rooms[tall].h):
			tall = int(r.i)
		if int(r.w) > int(lr.level.rooms[wide].w):
			wide = int(r.i)
	_note("level %d x %d px, view %s; tallest room %d %s, widest room %d %s" % [int(lr.layout.w), int(lr.layout.h), str(get_viewport().get_visible_rect().size / _w.cam.zoom), tall, str(lr.room_rect(tall)), wide, str(lr.room_rect(wide))])
	var p := _w.player
	# 1. Fall down the longest open column (of the tallest room, else of any room).
	var col := _column(tall)
	for r: Dictionary in lr.level.rooms:
		var c2 := _column(int(r.i))
		if int(c2[2]) - int(c2[1]) > int(col[2]) - int(col[1]):
			col = c2
	_note("fall column x %d cells %d..%d" % col)
	p.position = Vector2((int(col[0]) + 0.5) * lr.cell, (int(col[1]) + 2) * lr.cell)
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()
	await _phase("fall", 110, {}, NAN, [20, 45, 70, 100])
	# 2. Run right across the widest room from its left part.
	var rw := lr.room_rect(wide)
	var start := Vector2(rw.position.x + 200, rw.end.y - 60)
	for y in range(int(rw.position.y / lr.cell), int(rw.end.y / lr.cell)):
		var c := Vector2i(int((rw.position.x + 200) / lr.cell), y)
		if lr.at(c) == "." and lr.at(c + Vector2i(0, -1)) == "." and (lr.solid(c + Vector2i(0, 1)) or lr.at(c + Vector2i(0, 1)) == "="):
			start = lr.cell_floor(c)
	p.position = start - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	p.face = 1
	_w.cam.reset_smoothing()
	await _phase("run", 200, { &"move_right": true }, NAN, [30, 90, 160])
	# 3. Rise up the same open column at 700 px/s (a lift: the hero is carried,
	# its own physics off so nothing stops it).
	p.position = Vector2((int(col[0]) + 0.5) * lr.cell, (int(col[2]) - 1) * lr.cell)
	p.set_physics_process(false)
	var lo := INF
	var hi := -INF
	var steps := int(float(int(col[2]) - int(col[1]) - 3) * lr.cell / (700.0 / 60.0))
	for i in steps:
		p.velocity = Vector2(0, -700)
		p.position.y -= 700.0 / 60.0
		await get_tree().physics_frame
		await get_tree().process_frame
		var fr := _frac()
		if i >= 12:
			lo = minf(lo, fr.y)
			hi = maxf(hi, fr.y)
		if i % 20 == 0:
			_note("rise step %d hero %s frame %.2f, %.2f" % [i, str(p.global_position.round()), fr.x, fr.y])
		if i == steps / 2 or i == steps - 1:
			await _shot("cam-rise-%d.png" % i)
	p.set_physics_process(true)
	var rok := lo >= Y_BAND.x and hi <= Y_BAND.y
	if not rok:
		_fails += 1
	_note("%s rise frame y %.2f..%.2f" % ["OK  " if rok else "FAIL", lo, hi])
	# 4. Owner 2026-12-02 («впереди по факту не новая комната, а сплошной
	# коридор, но камера там прыгает»): run right through the longest passage
	# of side-by-side rooms (LevelMap.passage_groups) and on into the next
	# room; the view may not move more than the hero's own step + SEAM_JUMP px
	# in any frame, and the minimap shows the passage as one room.
	await _corridor(lr, p)
	# 5. The fog wave biome event at full strength (the owner's grey discs).
	var feats: LevelFeatures = null
	for n in _w.get_children():
		if n is LevelFeatures:
			feats = n
	if feats and String(feats.event.get("id", "")) != "fog_wave":
		for row: Variant in (Tune.table(BiomeEventRules.TABLE).get("events", {}) as Dictionary).values():
			if row is Dictionary and String(row.get("id", "")) == "fog_wave":
				feats.event = row
	if feats and String(feats.event.get("id", "")) == "fog_wave":
		feats.ev_state = { "state": BiomeEventRules.ACTIVE, "t": 1.0, "quiet_t": 30.0, "mult": 1.0 }
		p.position = start - Vector2(0, 2)
		p.velocity = Vector2.ZERO
		for i in 30:
			await _step({})
		await _shot("fog-wave.png")
	else:
		_note("no fog_wave event in this level: %s" % str(feats.event if feats else {}))
	var f := FileAccess.open(out_dir.path_join("cam-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	_note("DONE fails %d" % _fails)
	CheckExit.quit(self, 1 if _fails > 0 else 0)

## Phase 4: the longest side-by-side passage, run through left to right.
func _corridor(lr: LevelRoom, p: Player) -> void:
	var flow: LevelFlow = null
	for n in _w.get_children():
		if n is LevelFlow:
			flow = n
	if flow == null:
		_note("FAIL corridor: no LevelFlow")
		_fails += 1
		return
	var best := -1
	for r: Dictionary in lr.level.rooms:
		var i := int(r.i)
		var mem := flow.map.members(i)
		if flow.map.group_of(i) != i or mem.size() < 2 or flow.map.group_rect(i).size.y > 1.0:
			continue
		if best < 0 or flow.map.group_rect(i).size.x > flow.map.group_rect(best).size.x:
			best = i
	var gr: Rect2
	if best >= 0:
		gr = flow.map.group_rect(best)
	else:
		# No passage in this level: the widest run across one side seam
		# (two rooms joined by a right socket), at the socket's module row.
		for e: Array in lr.level.edges:
			if not String(e[3]).begins_with("R"):
				continue
			var ra: Dictionary = lr.level.rooms[int(e[0])]
			var rb: Dictionary = lr.level.rooms[int(e[1])]
			var row := int(ra.y) + int(String(e[3]).substr(1))
			var cand := Rect2(float(ra.x), float(row), float(int(rb.x) + int(rb.w) - int(ra.x)), 1.0)
			if best < 0 or (int(ra.w) == 1 and cand.size.x >= gr.size.x) or cand.size.x > gr.size.x:
				gr = cand
				best = int(e[0])
		if best < 0:
			_note("corridor: no side seam in this level")
			return
		_note("corridor: no passage in this level, a side seam instead")
	var px := LevelFlow.passage_rect(gr, lr.cell * lr.mw, lr.cell * lr.mh)
	_note("corridor: rooms %s, modules %s, px %s" % [str(flow.map.members(best)), str(gr), str(px)])
	# Floor near the passage's left end.
	var start := Vector2(px.position.x + 120, px.end.y - 60)
	var cx := int((px.position.x + 120) / lr.cell)
	for y in range(int(px.position.y / lr.cell), int(px.end.y / lr.cell)):
		var c := Vector2i(cx, y)
		if lr.at(c) == "." and lr.at(c + Vector2i(0, -1)) == "." and (lr.solid(c + Vector2i(0, 1)) or lr.at(c + Vector2i(0, 1)) == "="):
			start = lr.cell_floor(c)
	p.position = start - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	p.face = 1
	for i in 40:
		await _step({})
	var hud_map: Minimap = null
	for n in _w.find_children("*", "Minimap", true, false):
		if not (n as Minimap).full:
			hud_map = n
	var prev_c := _w.cam.get_screen_center_position()
	var prev_h := p.global_position
	var worst := 0.0
	var stuck := 0
	var seams_shot := {}
	var steps := int((px.end.x + 300.0 - start.x) / (360.0 / 60.0)) + 120
	for i in steps:
		var keys := { &"move_right": true }
		if stuck > 6:
			keys[&"jump"] = true
		await _step(keys)
		var c := _w.cam.get_screen_center_position()
		var h := p.global_position
		stuck = stuck + 1 if absf(h.x - prev_h.x) < 1.0 else 0
		var extra := maxf(0.0, (c - prev_c).length() - (h - prev_h).length())
		worst = maxf(worst, extra)
		if extra > SEAM_JUMP:
			_note("corridor jump %.0f px at hero %s (room %d)" % [extra, str(h.round()), lr.room_at(h - Vector2(0, 20))])
		prev_c = c
		prev_h = h
		# A shot just past every seam inside the passage.
		var mx := floori(h.x / (lr.cell * lr.mw))
		if mx > int(gr.position.x) and float(mx) < gr.end.x and not seams_shot.has(mx) and h.x - mx * lr.cell * lr.mw > 40.0:
			seams_shot[mx] = true
			await _shot("corridor-seam-%d.png" % mx)
		if h.x > px.end.x + 300.0:
			break
	await _shot("corridor-end.png")
	if hud_map:
		var groups := {}
		for ri: int in flow.map.visited:
			groups[flow.map.group_of(ri)] = true
		_note("corridor minimap: %d rooms visited, %d drawn as rooms" % [flow.map.visited.size(), groups.size()])
	var ok := worst <= SEAM_JUMP
	if not ok:
		_fails += 1
	_note("%s corridor worst frame move beyond the hero %.1f px (gate %.0f)" % ["OK  " if ok else "FAIL", worst, SEAM_JUMP])
