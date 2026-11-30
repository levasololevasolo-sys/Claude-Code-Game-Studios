## Frame-cost probe (BUG: 15 FPS on the developer's PC; QA-07 of the qa-lead
## ТЗ 29.11). Starts the normal run flow, waits for the first room, wakes its
## enemies, then for each subsystem hides it and measures how much the frame
## gets cheaper. Writes perf-check-log.txt line by line (a stopped run still
## leaves its log). Started by world.gd with `-- --perf-check=<dir>`.
##
## Flags (after `--`):
##   --perf-off=X       hide X (vfx, atmosphere, darkness, room, enemies, layers,
##                      a class name) and measure twice, then quit
##   --perf-quick       only the "everything on" line, the stats and `system vfx`
##   --perf-short       the CI gate: the groups and the last 8 VFX parts
##   --perf-full        also the world's and the room's children, grouped by
##                      script class and sampled by draw-call cost (QA-07: the
##                      old one-by-one walk over a 70-room level took 9+ min)
##   --perf-frames=N    frames per measure (default FRAMES)
##   --perf-budget-s=S  stop the timed per-part measures after S seconds of run
##   --perf-shots       swing strips (perf-attack-*.png)
##   --perf-cpu         process + physics ms per script class (each class's
##                      nodes stopped in turn, drawing left on), then quit
##
## Lines read by tools/perf/check_budgets.py:
##   "everything on  frame … | draw calls N | nodes N | …"  (scene budget)
##   "system <name> <ms>"  frame ms the subsystem costs (budgets.json systems_ms)
extends Node

const FRAMES: int = 120
## Timed per-part measures of --perf-full: the groups with the most draw calls.
const FULL_TOP: int = 10

var out_dir: String = "user://perf_check"
var _w: World
var _lines: PackedStringArray = []
var _frames_n: int = FRAMES
var _budget_s: float = 0.0
var _t0_ms: int = 0
var _keep_alive: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	_t0_ms = Time.get_ticks_msec()
	# Windows paths from the .bat (%CD%\...) come with backslashes: the log and
	# shots landed in the project root, and the second run overwrote the first
	out_dir = out_dir.replace("\\", "/")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.remove_absolute(out_dir.path_join("perf-check-log.txt"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perf-frames="):
			_frames_n = maxi(10, int(a.trim_prefix("--perf-frames=")))
		elif a.begins_with("--perf-budget-s="):
			_budget_s = float(a.trim_prefix("--perf-budget-s="))
	# GPU time of the main viewport (0 where the driver has no timer queries)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	# no frame cap: VSync held the developer's runs at 144, and at 60 later on
	_uncap()
	_banner()
	_note("perf-check %s | %s | %s | frames %d" % [Engine.get_version_info().string, RenderingServer.get_video_adapter_name(),
		ProjectSettings.get_setting("rendering/renderer/rendering_method", "?"), _frames_n])
	_run.call_deferred()

func _has(flag: String) -> bool:
	return OS.get_cmdline_user_args().has(flag)

func _uncap() -> void:
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func _process(_dt: float) -> void:
	if _keep_alive and _w.player and is_instance_valid(_w.player):
		_w.player.hp = Tune.f("player_hp")

## A plain notice over the game: this window is a measurement, it hides parts of
## the scene on purpose and closes by itself (the developer took it for the game).
func _banner() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	var l := Label.new()
	l.text = "ЗАМЕР FPS — это не игра. Части сцены нарочно прячутся. Окно закроется само."
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color("#ffd27a"))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.position = Vector2(40, 1010)
	layer.add_child(l)
	add_child(layer)

## Prints a line and appends it to perf-check-log.txt at once, so a run that is
## stopped or crashes still leaves its log (the developer's runs left none).
func _note(s: String) -> void:
	print("[perf-check] ", s)
	_lines.append(s)
	var path := out_dir.path_join("perf-check-log.txt")
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(s)
		f.close()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _elapsed_s() -> float:
	return (Time.get_ticks_msec() - _t0_ms) / 1000.0

## Average wall frame, process and physics time (ms), GPU time and draw calls
## over the measure's frames; one log line.
func _measure(label: String) -> Dictionary:
	_uncap()
	await _frames(10)
	var vp := get_viewport().get_viewport_rid()
	var t0 := Time.get_ticks_usec()
	var proc := 0.0
	var phys := 0.0
	var calls := 0.0
	var prims := 0.0
	var gpu := 0.0
	var times: Array[float] = []
	var last := t0
	for i in _frames_n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var n := float(_frames_n)
	var wall := float(Time.get_ticks_usec() - t0) / 1000.0 / n
	var r := { "wall": wall, "proc": proc * 1000.0 / n, "phys": phys * 1000.0 / n, "calls": calls / n, "prims": prims / n,
		"gpu": gpu / n, "p50": pct(times, 0.5), "p95": pct(times, 0.95), "p99": pct(times, 0.99) }
	_note("%-28s frame %6.1f ms (p50 %.1f, p95 %.1f, p99 %.1f, ~%d FPS) | process %5.1f ms | physics %5.1f ms | draw calls %5.0f | nodes %d | mem %d MB | gpu %.2f ms | prims %d" % [label, r.wall, r.p50, r.p95, r.p99,
		roundi(1000.0 / maxf(r.wall, 0.01)), r.proc, r.phys, r.calls, get_tree().get_node_count(), int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		r.gpu, roundi(r.prims)])
	return r

## The `q` quantile (0..1) of frame times `t` in ms (nearest rank).
static func pct(t: Array[float], q: float) -> float:
	if t.is_empty():
		return 0.0
	var s := t.duplicate()
	s.sort()
	return s[clampi(int(ceil(q * s.size())) - 1, 0, s.size() - 1)]

## The `system <name> <ms>` line check_budgets.py reads: the frame ms a
## subsystem costs = frame with it on minus frame with it off (never < 0).
static func system_line(name: String, on_ms: float, off_ms: float) -> String:
	return "system %s %.2f" % [name, maxf(0.0, on_ms - off_ms)]

## Groups `nodes` by script class (else engine class) for the --perf-full
## sample: {key: [nodes]}. Pure on the nodes given.
static func group_by_class(nodes: Array) -> Dictionary:
	var out := {}
	for n: Node in nodes:
		var sc: Script = n.get_script()
		var key: String = sc.get_global_name() if sc and sc.get_global_name() != "" else n.get_class()
		if not out.has(key):
			out[key] = []
		(out[key] as Array).append(n)
	return out

func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot " + file)

## Turns one category off for the --perf-off= runs.
func _disable(what: String) -> void:
	var nodes: Array = []
	match what:
		"vfx": nodes = [_w.atmosphere.vfx]
		"atmosphere": nodes = [_w.atmosphere]
		"darkness": nodes = [_w.darkness]
		"room": nodes = [_w.room]
		"enemies", "enemy_draw": nodes = get_tree().get_nodes_in_group("enemies")
		"player_draw": nodes = [_w.player]
		"lights":  # every 2D light off (each one re-draws the items it touches)
			for l in _w.find_children("*", "Light2D", true, false):
				(l as Light2D).enabled = false
				nodes.append(l)
			_note("lights off: %d" % nodes.size())
			return
		"layers":
			for c in _w.get_children():
				if c is CanvasLayer:
					nodes.append(c)
		_:
			# a script class or engine class anywhere under the world
			for c in _w.find_children("*", "", true, false):
				if (c.get_script() and c.get_script().get_global_name() == what) or c.get_class() == what:
					nodes.append(c)
	_note("disabling %d nodes for %s" % [nodes.size(), what])
	for n in nodes:
		if n is CanvasItem or n is CanvasLayer:
			n.visible = false
		if what != "enemy_draw" and what != "player_draw":
			n.process_mode = Node.PROCESS_MODE_DISABLED

## Counts of what the VFX draws now (the grass blades sent to the GPU, lamps,
## live particles): the deterministic side of the VFX cost.
func _vfx_stats() -> void:
	var fx: Vfx = _w.atmosphere.vfx if _w.atmosphere else null
	if fx == null:
		_note("vfx stats: no vfx")
		return
	var g := fx.grass
	# (the older VfxGrass without a window: every blade is drawn)
	var blades := 0
	var drawn := 0
	if g and g.has_method("blade_count"):
		blades = g.call("blade_count")
		drawn = g.call("drawn_blades")
	elif g:
		blades = (g.get("_mm_back") as MultiMesh).instance_count + (g.get("_mm_front") as MultiMesh).instance_count
		drawn = blades
	_note("vfx stats | grass tufts %d | blades %d | blades drawn %d | lamps %d | particles %d+%d | painted %d" % [
		g.x.size() if g else 0, blades, drawn, fx.lamps.at.size() if fx.lamps else 0,
		fx.norm.alive(), fx.addp.alive(), fx.paint.items.size() if fx.paint else 0])

func _calls_now() -> float:
	await _frames(3)
	var c := 0.0
	for i in 2:
		await get_tree().process_frame
		c += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	return c / 2.0

## Draw calls each group of nodes costs (hide the group, read, show again):
## a few frames per group instead of 2 x FRAMES, so a 70-room level is sampled
## in seconds. Returns [[key, nodes, calls], ...] by calls, most first.
func _call_costs(groups: Dictionary) -> Array:
	var base := await _calls_now()
	var out: Array = []
	for key: String in groups:
		var nodes: Array = groups[key]
		var shown: Array = []
		for n in nodes:
			if is_instance_valid(n) and n is CanvasItem and n.visible:
				n.visible = false
				shown.append(n)
		if shown.is_empty():
			continue
		var off := await _calls_now()
		for n in shown:
			if is_instance_valid(n):
				n.visible = true
		out.append([key, shown, base - off])
	out.sort_custom(func(p: Array, q: Array) -> bool: return float(p[2]) > float(q[2]))
	for o: Array in out:
		_note("  calls %-24s x%-3d %5.0f draw calls" % [o[0], (o[1] as Array).size(), o[2]])
	return out

## Draw calls of each child of `n` (by name), `depth` levels down for the
## children that hold 30+ (QA-07: which part of the backdrop is costly).
func _drill(n: Node, depth: int) -> void:
	var kids := {}
	for c in n.get_children():
		if c is CanvasItem:
			kids["%s/%s" % [n.name, c.name]] = [c]
	if kids.is_empty():
		return
	_note("draw calls inside %s (%d children)" % [n.name, kids.size()])
	var costs := await _call_costs(kids)
	if depth > 1:
		for o: Array in costs.slice(0, 3):
			if float(o[2]) >= 30.0:
				await _drill(o[1][0] as Node, depth - 1)

func _run() -> void:
	# wait for the run's first room
	for i in 600:
		if _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(30)
	# close the run's start rune offer, as a player would
	for i in 300:
		var sc: Variant = _w.director.screen if _w.director else null
		if sc is RuneOfferScreen:
			(sc as RuneOfferScreen).take(0)
			break
		if sc is GodChoiceScreen:
			(sc as GodChoiceScreen).take(0)
			break
		await get_tree().process_frame
	await _frames(30)
	var p := _w.player
	_keep_alive = true  # hp topped up to the real 100 each frame (no 1000000/100 bar)
	p.scripted = true
	p.fake = { "move_right": true }
	await _frames(60)
	p.fake = {}
	await _frames(90)  # warm-up: shader compiles inflate the first measure
	await _shot("perf-start.png")
	var off := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perf-off="):
			off = a.trim_prefix("--perf-off=")
	if off != "":
		_vfx_stats()
		_disable(off)
		await _frames(20)
		await _measure("OFF " + off)
		await _measure("OFF " + off)
		await _shot("perf-off-%s.png" % off)
		_quit()
		return
	var base := await _measure("everything on")
	_vfx_stats()
	if _has("--perf-cpu"):
		await _cpu_costs()
		_quit()
		return
	if _has("--perf-shots"):
		await _swing_strips(p)
		_quit()
		return
	# subsystem toggles: hide one, measure, show again
	var groups := {
		"vfx": [_w.atmosphere.vfx] if _w.atmosphere and _w.atmosphere.vfx else [],
		"atmosphere": [_w.atmosphere],
		"darkness": [_w.darkness],
		"room": [_w.room],
		"enemies": get_tree().get_nodes_in_group("enemies"),
	}
	var labels := { "vfx": "vfx (grass, lamps, hits)", "atmosphere": "atmosphere (air, glow)", "darkness": "darkness",
		"room": "room (terrain, backdrop)", "enemies": "enemies" }
	for name: String in groups:
		if _has("--perf-quick") and name != "vfx":
			continue
		var nodes: Array = groups[name]
		var saved := []
		for n in nodes:
			if is_instance_valid(n) and n is CanvasItem:
				saved.append([n, n.visible, n.process_mode])
				n.visible = false
				n.process_mode = Node.PROCESS_MODE_DISABLED
		var r := await _measure("without " + String(labels[name]))
		_note("    -> saves %.1f ms of frame, %.1f ms of process, %.0f draw calls" % [base.wall - r.wall, base.proc - r.proc, base.calls - r.calls])
		_note(system_line(name, base.wall, r.wall))
		for s in saved:
			if is_instance_valid(s[0]):
				s[0].visible = s[1]
				s[0].process_mode = s[2]
	if _has("--perf-quick"):
		_quit()
		return
	# the VFX parts one by one; with --perf-full also the world's and the room's
	# children, grouped by class and sampled by their draw calls (fast), the
	# costliest FULL_TOP of them timed
	var each: Array = []
	if _w.atmosphere and _w.atmosphere.vfx:
		for c in _w.atmosphere.vfx.get_children():
			if c is CanvasItem:
				each.append([c.get_script().get_global_name() if c.get_script() else String(c.name), [c]])
	if _has("--perf-short"):
		each = each.slice(-8)
	if _has("--perf-full"):
		var cand: Array = []
		for c in _w.get_children():
			if c is CanvasItem and c != _w.room and c != _w.player and c != self:
				cand.append(c)
		if _w.room:
			for c in _w.room.get_children():
				if c is CanvasItem:
					cand.append(c)
		_note("draw calls per class (%d nodes)" % cand.size())
		var costs := await _call_costs(group_by_class(cand))
		# drill into a single node that holds many draw calls: its children, two levels
		for o: Array in costs.slice(0, 3):
			if float(o[2]) >= 50.0 and (o[1] as Array).size() == 1:
				await _drill(o[1][0] as Node, 2)
		for o: Array in costs.slice(0, FULL_TOP):
			if float(o[2]) > 0.0:
				each.append([String(o[0]), o[1]])
	var skipped := 0
	for e: Array in each:
		if _budget_s > 0.0 and _elapsed_s() > _budget_s:
			skipped += 1
			continue
		var name: String = e[0]
		var nodes: Array = (e[1] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as CanvasItem).visible)
		if nodes.is_empty():
			continue
		var on := await _measure("  +" + name)
		var saved := []
		for n: CanvasItem in nodes:
			saved.append([n, n.process_mode])
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
		var r := await _measure("  -" + name)
		_note("    => %s costs %.1f ms frame, %.1f ms process, %.0f draw calls" % [name, on.wall - r.wall, on.proc - r.proc, on.calls - r.calls])
		for s in saved:
			if is_instance_valid(s[0]):
				s[0].visible = true
				s[0].process_mode = s[1]
	if skipped > 0:
		_note("time budget %.0f s reached: %d part measures skipped" % [_budget_s, skipped])
	# post fx layers
	for c in _w.get_children():
		if c is CanvasLayer:
			_note("canvas layer %s (layer %d) children %d" % [c.name, c.layer, c.get_child_count()])
	await _shot("perf-end.png")
	_quit()

## --perf-cpu: the physics server counts, then A/B pairs (on, off, on, off …,
## 10 frames each, so drift cancels) for wide groups: enemies, the world's
## other scripted nodes (their _process / _physics_process only, the nodes stay
## in the physics server and keep drawing), the HUD layers, and every node's
## redraw. Then the same per script class, sorted. Observations only.
func _cpu_costs() -> void:
	_note("physics2d | active objects %d | collision pairs %d | islands %d" % [
		int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)),
		int(Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS)),
		int(Performance.get_monitor(Performance.PHYSICS_2D_ISLAND_COUNT))])
	var enemies: Array = get_tree().get_nodes_in_group("enemies")
	var props: Array = []
	var hud: Array = []
	var by_class := {}
	for c in _w.find_children("*", "", true, false):
		if c == _w.player or c == self or c.get_script() == null:
			continue
		var in_layer := false
		var up: Node = c.get_parent()
		while up and up != _w:
			if up is CanvasLayer:
				in_layer = true
				break
			up = up.get_parent()
		if in_layer:
			hud.append(c)
		elif not (c in enemies):
			props.append(c)
		var sc: Script = c.get_script()
		var key: String = sc.get_global_name() if sc.get_global_name() != &"" else sc.resource_path.get_file()
		if not by_class.has(key):
			by_class[key] = []
		by_class[key].append(c)
	_note("cpu groups: enemies %d, world scripts %d, hud scripts %d" % [enemies.size(), props.size(), hud.size()])
	for g: Array in [["enemies (all off)", enemies, true], ["world scripts (callbacks off)", props, false], ["hud scripts (callbacks off)", hud, false]]:
		var d := await _ab(g[1], g[2], 8)
		_note("cpu-group %-32s %6.2f ms frame  (process %5.2f, physics %5.2f)" % [g[0], d.x, d.y, d.z])
	var rows: Array = []
	for key: String in by_class:
		var d := await _ab(by_class[key], false, 3)
		rows.append([d.x, key, (by_class[key] as Array).size(), d.y, d.z])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for r: Array in rows:
		_note("cpu %-32s %6.2f ms frame  (process %5.2f, physics %5.2f; %d nodes)" % [r[1], r[0], r[3], r[4], r[2]])

## Mean [frame wall, process, physics] ms over `n` frames.
func _cpu_now(n: int) -> Vector3:
	var t := Vector3.ZERO
	var last := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		t += Vector3(float(now - last) / 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		last = now
	return t / float(n)

## Cost of `nodes` as on-minus-off, averaged over `pairs` interleaved pairs of
## 10-frame windows. `full` stops the nodes (process_mode, also out of physics);
## else only their _process / _physics_process callbacks stop.
func _ab(nodes: Array, full: bool, pairs: int) -> Vector3:
	var on := Vector3.ZERO
	var off := Vector3.ZERO
	for i in pairs:
		on += await _cpu_now(10)
		var saved := []
		for n: Node in nodes:
			if not is_instance_valid(n):
				continue
			saved.append([n, n.process_mode, n.is_processing(), n.is_physics_processing()])
			if full:
				n.process_mode = Node.PROCESS_MODE_DISABLED
			else:
				n.set_process(false)
				n.set_physics_process(false)
		await get_tree().process_frame
		off += await _cpu_now(10)
		for sv in saved:
			var n: Node = sv[0]
			if is_instance_valid(n):
				n.process_mode = sv[1]
				n.set_process(sv[2])
				n.set_physics_process(sv[3])
		await get_tree().process_frame
	return (on - off) / float(pairs)

func _quit() -> void:
	_note("DONE in %.0f s" % _elapsed_s())
	get_tree().quit()

## A 3-hit combo per weapon kind, every 2nd frame cropped around the hero,
## enemies removed and no blink, so the swing itself is what is seen.
func _swing_strips(p: Player) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()
	for wid in ["blade", "spear", "blade-up"]:
		p.equip(Weapon.from_dict({ "id": wid.trim_suffix("-left").trim_suffix("-up") }))
		p.fake = { "move_left": wid.ends_with("-left"), "move_right": not wid.ends_with("-left") }
		await _frames(4)
		p.fake = {}
		await _frames(30)
		var strip: Array[Image] = []
		Engine.time_scale = 0.06
		for f in 40:
			p.inv = 0.0
			p.fake = { "strike": f == 0 or f == 13 or f == 26, "move_up": wid.ends_with("-up") }
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var vs := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
			var at := p.get_global_transform_with_canvas().origin * vs
			var r := Rect2i(Vector2i(at) - Vector2i(110, 170), Vector2i(220, 200)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			var reg := img.get_region(r)
			reg.convert(Image.FORMAT_RGBA8)
			strip.append(reg)
		var cols := 10
		var sheet := Image.create(220 * cols, 200 * ceili(strip.size() / float(cols)), false, Image.FORMAT_RGBA8)
		for i in strip.size():
			sheet.blit_rect(strip[i], Rect2i(Vector2i.ZERO, strip[i].get_size()), Vector2i((i % cols) * 220, (i / cols) * 200))
		Engine.time_scale = 1.0
		sheet.save_png(out_dir.path_join("perf-attack-%s.png" % wid))
		_note("screenshot perf-attack-%s.png" % wid)
