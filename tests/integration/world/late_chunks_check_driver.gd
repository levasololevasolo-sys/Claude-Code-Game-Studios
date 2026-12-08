## Scripted check of the legacy `rooms` mode on tiers 4 and 5 (GD-06): a real
## chunk room of Калинов мост and of Кощеево царство is built the way the run
## asks (RoomGen with locations.json lib), every chunk comes from the
## location's own library (chunks_bridge / chunks_koschei, not the Forest's),
## and the late-location letters are live: on the bridge a crumbling span gives
## way under the hero and the fire of Смородина burns him and puts him back on
## a safe floor; in the koschei a light grate is shut in the dark and opens
## when its svetets is lit.
## Saves <out_dir>/late-chunks-bridge.png, late-chunks-koschei.png,
## late-chunks-koschei-lit.png and late-chunks-check-log.txt.
## Started by world.gd with `-- --late-chunks-check=<dir>`.
extends Node

var out_dir: String = "user://late_chunks_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[late-chunks-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _tick(fake: Dictionary = {}) -> void:
	var p := _w.player
	p.scripted = true
	p.fake = fake
	await p.stepped

func _ticks(n: int, fake: Dictionary = {}) -> void:
	for i in n:
		await _tick(fake)

func _hero_at(at: Vector2) -> void:
	var p := _w.player
	p.position = at
	p.velocity = Vector2.ZERO
	p.hp = 1000.0
	p.inv = 0.0
	_w.cam.reset_smoothing()

## Live late props of the room by class.
func _props(cls: Variant) -> Array:
	return get_tree().get_nodes_in_group(LateHazards.GROUP).filter(func(n: Node) -> bool: return is_instance_of(n, cls))

## Builds a rooms-mode room of `tier` (room 3) on the first seed from `seed0`
## whose layout holds every letter of `want`; returns the layout.
func _room(tier: int, seed0: int, want: Array) -> Dictionary:
	var lib := String(RunRoute.row(tier).get("lib", "swamp"))
	for s in range(seed0, seed0 + 200):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var layout := RoomGen.generate(rng, 3, tier, Tune.data, true, { "loc": lib, "knight": false, "elites_ok": false, "secret_ok": false })
		var chs := (layout.hazards as Array).map(func(h: Dictionary) -> String: return String(h.ch))
		if want.all(func(c: String) -> bool: return c in chs):
			_w.tier = tier
			_w.room_k = 3
			_w.start_room(layout, rng)
			_note("tier %d lib %s seed %d chunks %s" % [tier, lib, s, str((layout.chunks as Array).map(func(c: Dictionary) -> String: return String(c.id)))])
			return layout
	_ok(false, "tier %d: no room with %s in 200 seeds" % [tier, str(want)])
	return {}

func _quiet() -> void:
	for n in _w.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()

func _run() -> void:
	await _tick()
	await _bridge()
	await _koschei()
	_finish()

func _bridge() -> void:
	var layout := _room(4, 4400, ["R", "f"])
	if layout.is_empty():
		return
	await _ticks(3)
	_quiet()
	_ok((layout.chunks as Array).all(func(c: Dictionary) -> bool: return String(c.id).begins_with("bridge_")), "tier 4 room is built from chunks_bridge")
	var spans := _props(CrumbleSpan)
	var fires := _props(SmorodinaFire)
	_ok(spans.size() > 0, "crumbling spans live: %d" % spans.size())
	_ok(fires.size() == 1, "one fire of Смородина holds every floor strip")
	# The crumbling span gives way under the hero.
	var sp: CrumbleSpan = spans[0]
	_hero_at(sp.position + Vector2(sp.width / 2.0, -2.0))
	await _ticks(3)
	await _shot("late-chunks-bridge.png")
	var gone := false
	for i in 120:
		await _tick()
		if sp.phase == "gone":
			gone = true
			break
	_ok(gone, "span under the hero cracks and falls (phase %s)" % sp.phase)
	# The fire burns the hero and puts him back on a safe floor.
	var fire: SmorodinaFire = fires[0]
	var r: Rect2 = fire.rects[0]
	var safe_x := r.position.x - 120.0
	_hero_at(Vector2(safe_x, Tune.f("ground_y")))
	await _ticks(20)
	var hp0 := _w.player.hp
	_hero_at(Vector2(r.get_center().x, Tune.f("ground_y")))
	_w.player.hp = hp0
	await _ticks(4)
	_ok(_w.player.hp < hp0, "fire hurts: %.1f -> %.1f" % [hp0, _w.player.hp])
	_ok(SmorodinaFire.safe_spot(_w.player.position, fire.rects, 40.0), "hero is back on a floor away from the fire at x %.0f" % _w.player.position.x)

func _koschei() -> void:
	var layout := _room(5, 5500, ["Q", "Y"])
	if layout.is_empty():
		return
	await _ticks(3)
	_quiet()
	_ok((layout.chunks as Array).all(func(c: Dictionary) -> bool: return String(c.id).begins_with("koschei_")), "tier 5 room is built from chunks_koschei")
	var grates := _props(LightGrate)
	var lamps := _props(Svetets)
	_ok(grates.size() > 0 and lamps.size() > 0, "grates %d and svetets %d live" % [grates.size(), lamps.size()])
	_ok(_props(KoscheiLights).size() == 1, "one light keeper for the room")
	var g: LightGrate = grates[0]
	_hero_at(Vector2(g.rect.position.x - 200.0, Tune.f("ground_y")))
	await _ticks(10)
	_ok(not g.open, "grate is shut in the dark")
	await _shot("late-chunks-koschei.png")
	# Light the svetets nearest the grate.
	var near: Svetets = lamps[0]
	for s: Svetets in lamps:
		if s.position.distance_to(g.rect.get_center()) < near.position.distance_to(g.rect.get_center()):
			near = s
	near.light()
	await _ticks(10)
	_ok(near.lit and g.open, "lit svetets opens the grate (lit %s open %s)" % [near.lit, g.open])
	await _shot("late-chunks-koschei-lit.png")

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("late-chunks-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
