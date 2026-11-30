## Evidence shots of the LD-9 level art (wave 2, ORDER.md B1, B3-B9, B11): builds
## a Калинов мост level and a Кощеево царство level like the late-levels
## driver and frames each painted piece next to the hero, at full resolution,
## cropped around it. Freezes the pieces in the states worth seeing (span whole
## / cracking / breaking, vent idle / telegraph / burning, svetets dark and lit,
## grate shut and raised, pendulum, oak shut and open with the hare, duck and
## egg). Saves <out_dir>/ld9-*.png and ld9-shots-log.txt; a piece missing its
## art is a FAIL line. Started by world.gd with `-- --ld9-shots=<dir>`.
extends "res://tests/integration/world/late_levels_shot_driver.gd"

## Crop size (screen px) around a framed spot.
const CROP: Vector2i = Vector2i(1120, 640)

func _fail(s: String) -> void:
	_note("FAIL " + s)

## Full-resolution crop of the screen around world point `at` (shape and scale
## by eye; there is no darkness layer to hide any more, owner 2026-11-30).
func _crop(file: String, at: Vector2) -> void:
	await _grab(file, at)

func _grab(file: String, at: Vector2) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var k := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	var sp := (_w.player.get_global_transform_with_canvas() * _w.player.to_local(at)) * k
	var r := Rect2i(Vector2i(sp) - CROP / 2, CROP)
	r.position.x = clampi(r.position.x, 0, img.get_width() - CROP.x)
	r.position.y = clampi(r.position.y, 0, img.get_height() - CROP.y)
	img.get_region(r).save_png(out_dir.path_join(file))
	_note("screenshot %s around %s (screen %s)" % [file, at, sp])

## Puts the hero at `at` (floor point) and the camera on him.
func _hero_at(at: Vector2) -> void:
	_w.player.position = at
	_w.player.velocity = Vector2.ZERO
	_w.player.scripted = true
	_w.player.fake = {}
	get_tree().paused = false
	_w.cam.position = Vector2.ZERO
	_w.cam.position_smoothing_enabled = false
	_w.cam.reset_smoothing()

func _props(cls: Variant) -> Array:
	return get_tree().get_nodes_in_group(LateHazards.GROUP).filter(func(n: Node) -> bool: return is_instance_of(n, cls))

## The prop of `list` nearest to `at`.
func _nearest(list: Array, at: Vector2) -> Node2D:
	var best: Node2D = null
	for n: Node2D in list:
		if best == null or n.position.distance_to(at) < best.position.distance_to(at):
			best = n
	return best

## A standing floor point near `at`.
func _stand(at: Vector2) -> Vector2:
	var lr := _w.level_room
	var c := lr.stand_near(lr.cell_of(at), lr.room_at(at))
	return lr.cell_floor(c)

## Калинов мост: the «Щит героя» hall is a unique room the generator may skip.
func _wants(lv: Dictionary, tier: int) -> bool:
	if tier != 4:
		return true
	for r: Dictionary in lv.rooms:
		if String(r.id).begins_with("br_hall_hero"):
			return true
	return false

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(30)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	await _enter(4)
	await _bridge()
	var kl := await _enter(5)
	await _koschei_art(kl)
	FileAccess.open(out_dir.path_join("ld9-shots-log.txt"), FileAccess.WRITE).store_string("\n".join(_log) + "\n")
	CheckExit.quit(self)

func _bridge() -> void:
	# B4 «Щит героя»
	var shields := _props(HeroShield)
	if shields.is_empty():
		_fail("no HeroShield in the bridge level")
	else:
		var hs := shields[0] as HeroShield
		if hs.tex == null:
			_fail("hero shield has no art")
		_hero_at(_stand(hs.position + Vector2(-110, 0)))
		await _frames(40)
		_note("hero shield at %s hero %s" % [hs.position, _w.player.position])
		await _crop("ld9-bridge-shield.png", hs.position + Vector2(-50, -60))
	# B2 the fire river
	var fires := _props(SmorodinaFire)
	if fires.is_empty():
		_fail("no SmorodinaFire")
	else:
		var fr := fires[0] as SmorodinaFire
		if fr.current_tex() == null:
			_fail("fire river has no art")
		var r0: Rect2 = fr.rects[0]
		for r: Rect2 in fr.rects:
			if r.size.x > r0.size.x:
				r0 = r
		_hero_at(_stand(r0.position + Vector2(-60, 0)))
		await _frames(40)
		_note("fire run %s of %d" % [r0, fr.rects.size()])
		await _crop("ld9-bridge-fire.png", r0.position + Vector2(r0.size.x * 0.3, -60))
	# B1 crumbling spans: three neighbours frozen whole / cracking / breaking
	var spans := _props(CrumbleSpan)
	if spans.is_empty():
		_fail("no CrumbleSpan")
	else:
		var sp := spans[spans.size() / 2] as CrumbleSpan
		if sp.phase_tex() == null:
			_fail("span has no art")
		var row := spans.filter(func(n: Node) -> bool: return absf((n as Node2D).position.y - sp.position.y) < 1.0 and absf((n as Node2D).position.x - sp.position.x) < 400.0)
		row.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.position.x < b.position.x)
		var phases := ["whole", "crack", "fall"]
		for i in row.size():
			var s := row[i] as CrumbleSpan
			s.process_mode = Node.PROCESS_MODE_DISABLED
			s.phase = phases[mini(i, 2)]
			s.t = 0.15
			s.queue_redraw()
		_hero_at(_stand(sp.position + Vector2(-140, 0)))
		await _frames(30)
		for s: CrumbleSpan in row:
			s.queue_redraw()
		_note("spans %s" % [row.map(func(n: CrumbleSpan) -> String: return "%s@%s w%d" % [n.phase, n.position, n.width])])
		await _crop("ld9-bridge-span.png", sp.position + Vector2(0, -60))
	# B3 fire vents: idle, telegraph, burning
	var vents := _props(FireVent)
	if vents.is_empty():
		_fail("no FireVent")
	else:
		var v0 := vents[0] as FireVent
		if not v0.has_art():
			_fail("vent has no art")
		var lv: Dictionary = Tune.data.get("level", {})
		var cycle := float(lv.get("vent_cycle", 3.0))
		var near := vents.filter(func(n: Node) -> bool: return (n as Node2D).position.distance_to(v0.position) < 500.0)
		var times := {"idle": 0.2, "warn": cycle - float(lv.get("vent_burn", 0.8)) - 0.3, "burn": cycle - float(lv.get("vent_burn", 0.8)) * 0.6}
		for v: FireVent in near:
			v.offset = 0.0
			v.process_mode = Node.PROCESS_MODE_DISABLED
		_hero_at(_stand(v0.position + Vector2(-110, 0)))
		await _frames(30)
		for ph: String in ["idle", "warn", "burn"]:
			for v: FireVent in near:
				v.t = float(times[ph])
				v.queue_redraw()
				v._glow.queue_redraw()
			await _frames(2)
			_note("vents %s" % [near.map(func(n: FireVent) -> String: return "%s@%s" % [n.phase(), n.position])])
			await _crop("ld9-bridge-vent-%s.png" % ph, v0.position + Vector2(-40, -100))

func _koschei_art(lv: Dictionary) -> void:
	# B5 svetets + B6 grate: a room with both, dark then lit
	var grates := _props(LightGrate)
	var lamps := get_tree().get_nodes_in_group(Brazier.GROUP).filter(func(n: Node) -> bool: return n is Svetets)
	if grates.is_empty() or lamps.is_empty():
		_fail("no grate (%d) or svetets (%d)" % [grates.size(), lamps.size()])
		return
	var g := grates[0] as LightGrate
	for gg: LightGrate in grates:
		var l := _nearest(lamps, gg.rect.get_center()) as Svetets
		if l.position.distance_to(gg.rect.get_center()) < l.light_r:
			g = gg
			break
	var lamp := _nearest(lamps, g.rect.get_center()) as Svetets
	if not lamp.has_art():
		_fail("svetets has no art")
	if not g.has_art():
		_fail("grate has no art")
	var mid := (lamp.position + g.rect.get_center()) * 0.5
	_hero_at(_stand(lamp.position + Vector2(-80 if lamp.position.x < g.rect.position.x else 80, 0)))
	await _frames(60)
	_note("svetets %s grate %s open %s" % [lamp.position, g.rect, g.open])
	await _crop("ld9-koschei-dark.png", mid + Vector2(0, -80))
	lamp.light()
	await _frames(60)
	_note("lit: grate open %s, frame %s" % [g.open, lamp.current_tex().resource_path if lamp.current_tex() else "-"])
	if not g.open:
		_fail("grate did not open in the svetets light")
	await _crop("ld9-koschei-lit.png", mid + Vector2(0, -80))
	# B7 pendulum
	var pends := _props(ChainPendulum)
	if pends.is_empty():
		_fail("no ChainPendulum")
	else:
		var pd := pends[0] as ChainPendulum
		if not pd.has_art():
			_fail("pendulum has no art")
		_hero_at(_stand(pd.position + Vector2(-160, 200)))
		await _frames(50)
		_note("pendulum at %s" % pd.position)
		await _crop("ld9-koschei-pendulum.png", pd.position + Vector2(0, 120))
	await _oak_art(lv)

## B8 / B9 on the oak trail: the oak shut, then open with the hare, duck and egg.
func _oak_art(lv: Dictionary) -> void:
	var fi := LevelGen.oak_fork(lv)
	if fi < 0:
		_fail("no oak fork")
		return
	var chests := get_tree().get_nodes_in_group(LateHazards.GROUP).filter(func(n: Node) -> bool: return n is OakPiece and (n as OakPiece).mode == "chest")
	if chests.is_empty():
		_fail("no oak chest")
		return
	var oak := chests[0] as OakPiece
	if oak.tex.is_empty():
		_fail("oak has no art")
	_hero_at(_stand(oak.position + Vector2(-200, 0)))
	await _frames(40)
	_note("oak at %s scale %s gt %s kids %s vis %s mod %s z %d state %s tex %d hero %s" % [oak.position, oak.scale, oak.get_global_transform_with_canvas(), oak.get_children().map(func(c: Node) -> String: return c.name), oak.is_visible_in_tree(), oak.modulate, oak.z_index, oak.state, oak.tex.size(), _w.player.position])
	await _crop("ld9-oak-shut.png", oak.position + Vector2(-40, -170))
	oak.state = "done"
	var at := oak.position
	var extra: Array = []
	for m: String in ["hare", "duck", "egg"]:
		var p := OakPiece.new()
		p.mode = m
		p.world = _w
		p.room_rect = oak.room_rect
		p.floor_y = oak.floor_y
		p.position = at + {"hare": Vector2(170, 0), "duck": Vector2(250, -150), "egg": Vector2(-140, 0)}[m]
		p.state = {"hare": "run", "duck": "fly", "egg": "fall"}[m]
		LateHazards._add(_w, p)
		extra.append(p)
	await _frames(2)
	# frozen where they read best: the hare running on the floor, the duck in
	# the air over it, the egg on the ground by the hero
	var spots := {"hare": _stand(_w.player.position + Vector2(520, 0)), "duck": _stand(_w.player.position + Vector2(380, 0)) + Vector2(0, -170), "egg": _stand(_w.player.position + Vector2(70, 0))}
	for p: OakPiece in extra:
		p.process_mode = Node.PROCESS_MODE_DISABLED
		p.position = spots[p.mode]
		_note("%s at %s" % [p.mode, p.position])
		if p.tex.is_empty():
			_fail("%s has no art" % p.mode)
		p.queue_redraw()
	await _frames(10)
	await _crop("ld9-oak-open.png", oak.position + Vector2(60, -120))
	# the minimap's oak icon and the oak gate's door icon
	var ic := PieceArt.tex(Minimap.OAK_ICON)
	var door := GodGlyph.icon("door", "oak")
	_note("oak icon %s door icon %s" % [ic.resource_path if ic else "MISSING", door.resource_path if door else "MISSING"])
	if ic == null or door == null or not door.resource_path.ends_with(".webp"):
		_fail("oak icons")
