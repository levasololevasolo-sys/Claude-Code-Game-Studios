## Surface sky check (thread «Дорисовать фоны локаций до уровня эталона», ТЗ
## level-review-2026-11-30 LR-30…LR-33): what the surface backdrop of each
## location looks like over an open-topped room. For each tier it builds the
## level, stands the hero on the entry room's floor and saves
## sky-<tier>-open.png: the room art, decor and earth fill of every room are
## hidden and a plain floor strip is drawn at the hero's feet, so the frame is
## the backdrop (sky, moon, far and mid layers, landmarks, foreground band) as an
## open room will show it. sky-<tier>-walk.png is a 2x2 sheet of the same at
## four points along the level. Full frames are 1920x1080. Started by world.gd
## with `-- --sky-check=<dir>` (`--sky-tiers=1,3` picks locations); run with
## `--fresh --save=user://sky_save.json`; `--sky-nodark` hides the darkness overlay.
extends Node

var out_dir: String = "user://sky_check"
## Share of the view height shown under the floor line (a room's floor row
## sits at about screen y 935 of 1080).
const FLOOR_BELOW: float = 0.134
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
	print("[sky-check] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _grab(w: int) -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(w, w * 9 / 16)
	return img

## Hides everything a LevelRoom draws except its LevelBackdrop and the
## foreground band, and lays a plain floor strip at `ground`.
func _bare(lr: LevelRoom, ground: float) -> Array:
	for c in lr.get_children():
		if c is LevelArt or c is LevelDecor or c is Critters:
			(c as CanvasItem).visible = false
	if lr.backdrop.cave != null:
		lr.backdrop.cave.visible = false
	var floor_r := ColorRect.new()
	floor_r.color = Color("#141a14")
	floor_r.position = Vector2(-2000.0, ground)
	floor_r.size = Vector2(lr.cols * lr.cell + 4000.0, 2000.0)
	floor_r.z_index = 5
	lr.add_child(floor_r)
	var lip := ColorRect.new()
	lip.color = Color("#3d5a2a")
	lip.position = Vector2(-2000.0, ground)
	lip.size = Vector2(lr.cols * lr.cell + 4000.0, 10.0)
	lip.z_index = 6
	lr.add_child(lip)
	return [floor_r, lip]

## --sky-layers: sky-<tier>-layers.png, one cell per backdrop layer drawn
## alone (back to front, z order), to see what each layer adds.
func _solo_sheet(lr: LevelRoom, tier: int) -> void:
	var pars: Array = []
	for li: Dictionary in lr.backdrop.backdrop.layer_info:
		pars.append(li.par)
	pars.sort_custom(func(a: Parallax2D, b: Parallax2D) -> bool: return a.z_index < b.z_index)
	var n := pars.size()
	var cols := 3
	var sheet := Image.create(640 * cols, 360 * ceili((n + 1) / float(cols)), false, Image.FORMAT_RGBA8)
	for i in n:
		for j in n:
			(pars[j] as Parallax2D).visible = i == j
		await _frames(3)
		var img := await _grab(640)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((i % cols) * 640, (i / cols) * 360))
		_note("layer %d: z %d scroll %.2f" % [i, (pars[i] as Parallax2D).z_index, (pars[i] as Parallax2D).scroll_scale.x])
	# The back layer alone again without the screen post and the ambient
	# CanvasModulate, to tell the layer's own grade from the frame's.
	for j in n:
		(pars[j] as Parallax2D).visible = j == 0
	var hidden: Array = []
	for c in _w.get_tree().root.find_children("*", "CanvasModulate", true, false) + _w.get_tree().root.find_children("*", "CanvasLayer", true, false):
		if c is CanvasModulate:
			(c as CanvasModulate).visible = false
			hidden.append(c)
		elif c is CanvasLayer:
			(c as CanvasLayer).visible = false
			hidden.append(c)
	await _frames(3)
	var raw := await _grab(640)
	if OS.get_cmdline_user_args().has("--sky-probe"):
		var mean := func(im: Image) -> Color:
			var acc := Color(0, 0, 0, 0)
			for y in range(40, 140, 4):
				for x in range(200, 500, 4):
					acc += im.get_pixel(x, y)
			return acc / float(25 * 75)
		_note("raw far mean %s" % mean.call(raw).to_html(false))
		var h0b: Node2D = (pars[0] as Parallax2D).get_child(0)
		for c in h0b.get_children():
			if c is Sprite2D and (c as Sprite2D).material is ShaderMaterial:
				((c as Sprite2D).material as ShaderMaterial).set_shader_parameter("bright", 3.0)
		await _frames(3)
		_note("raw far mean bright 3: %s" % mean.call(await _grab(640)).to_html(false))
		for c in h0b.get_children():
			if c is Sprite2D:
				(c as Sprite2D).visible = false
		await _frames(3)
		_note("raw far mean sprites hidden: %s" % mean.call(await _grab(640)).to_html(false))
		for c in h0b.get_children():
			if c is Sprite2D:
				(c as Sprite2D).visible = true
	if OS.get_cmdline_user_args().has("--sky-probe"):
		await _probe(lr, "far alone, no post/ambient")
		if _w.atmosphere != null:
			_w.atmosphere.visible = false
		await _frames(3)
		await _probe(lr, "far alone, no post/ambient/atmosphere")
		for c in lr.backdrop.backdrop.get_children():
			for h in c.get_children():
				for sp in h.get_children():
					if sp is Sprite2D and (sp as Sprite2D).material is CanvasItemMaterial:
						(sp as Sprite2D).visible = false
		await _frames(3)
		await _probe(lr, "far alone, no post/ambient/atmosphere/halo")
		if _w.atmosphere != null:
			_w.atmosphere.visible = true
		var h0: Node2D = (pars[0] as Parallax2D).get_child(0)
		var xf := get_viewport().get_canvas_transform()
		for c in h0.get_children():
			if c is Sprite2D:
				var sp2 := c as Sprite2D
				var kind := "halo" if sp2.material is CanvasItemMaterial else ("cap" if sp2.region_enabled else "tile")
				if kind == "cap":
					continue
				_note("%s %s screen %s scale %.3f size %s" % [kind, sp2.texture.resource_path.get_file() if sp2.texture.resource_path != "" else "-", xf * sp2.global_position, sp2.global_scale.x, sp2.texture.get_size()])
		for c in h0.get_children():
			if c is Sprite2D and (c as Sprite2D).material is ShaderMaterial:
				var sm := (c as Sprite2D).material as ShaderMaterial
				_note("far sprite %s mod %s mat %s bright %s haze %s sat %s" % [(c as Sprite2D).texture.resource_path, (c as Sprite2D).modulate.to_html(), sm.shader.resource_path, sm.get_shader_parameter("bright"), sm.get_shader_parameter("haze"), sm.get_shader_parameter("sat")])
				break
		_note("par modulate %s self %s lb %s" % [(pars[0] as Parallax2D).modulate.to_html(), lr.backdrop.modulate.to_html(), lr.modulate.to_html()])
		for c: Variant in hidden:
			c.visible = true
		await _frames(3)
		await _probe(lr, "far alone, post+ambient")
		for c: Variant in hidden:
			c.visible = false
	sheet.blit_rect(raw, Rect2i(0, 0, 640, 360), Vector2i((n % cols) * 640, (n / cols) * 360))
	for c: Variant in hidden:
		c.visible = true
	for p: Parallax2D in pars:
		p.visible = true
	sheet.save_png(out_dir.path_join("sky-%d-layers.png" % tier))
	_note("screenshot sky-%d-layers.png" % tier)

## Logs the screen colour at each painted moon (debug, --sky-probe).
func _probe(lr: LevelRoom, what: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_canvas_transform()
	for m: Dictionary in lr.backdrop.backdrop.moons_at:
		var sp: Vector2 = xf * (m.node as Node2D).global_position
		var vs := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var px := Vector2i(sp * vs)
		if Rect2i(Vector2i.ZERO, img.get_size()).has_point(px):
			_note("%s: moon at %s colour %s" % [what, px, img.get_pixelv(px).to_html(false)])

## The open room the frame previews has air above it (level-review §5.1), so
## the camera follows the hero freely instead of the closed room's limits
## (LevelFlow sets them again on entering a room, so this runs per spot).
## The vertical limits pin the floor where a room's floor row sits on screen.
func _free_cam(ground: float) -> void:
	_w.cam.limit_smoothed = false
	var vh := get_viewport().get_visible_rect().size.y / _w.cam.zoom.y
	_w.cam.limit_bottom = int(ground + vh * FLOOR_BELOW)
	_w.cam.limit_top = _w.cam.limit_bottom - int(ceilf(vh))
	_note("cam view h %.0f, limits %d..%d" % [vh, _w.cam.limit_top, _w.cam.limit_bottom])
	_w.cam.limit_left = -10000000
	_w.cam.limit_right = 10000000
	_w.cam.reset_smoothing()
	await _frames(4)

## Walk spot whose layers --sky-layers[=N] shoots (spot 0 bare flag), -1 = none.
func _layers_spot() -> int:
	for a in OS.get_cmdline_user_args():
		if a == "--sky-layers":
			return 0
		if a.begins_with("--sky-layers="):
			return int(a.trim_prefix("--sky-layers="))
	return -1

func _run() -> void:
	_d = _w.director
	for i in 600:
		if _d.screen is RuneOfferScreen:
			break
		await get_tree().process_frame
	if _d.screen is RuneOfferScreen:
		(_d.screen as RuneOfferScreen).take(0)
	await _frames(20)
	var tiers: Array = [1, 2, 3, 4, 5]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sky-tiers="):
			tiers = Array(a.trim_prefix("--sky-tiers=").split(",")).map(func(t: String) -> int: return int(t))
	var first := true
	for tier: int in tiers:
		if not first or tier != 1:
			_d.run.tier = tier
			_d.run.room_k = 1
			_d.enter_room()
			await _frames(20)
			if _d.screen is RuneOfferScreen:
				(_d.screen as RuneOfferScreen).take(0)
		first = false
		await _frames(10)
		for e in get_tree().get_nodes_in_group("enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
			(e as CanvasItem).visible = false
		var lr := _w.level_room
		if lr == null:
			_note("tier %d: not a graph level" % tier)
			continue
		var entry: Dictionary = lr.level.rooms[int(lr.level.entry)]
		var g0 := (float(entry.y) * lr.mh + lr.mh - 1) * lr.cell
		var surf := LevelBackdrop.surface_grounds(lr.level, lr.layout.get("surfaces", []), lr.mw, lr.mh, lr.cell)
		var ground := LevelBackdrop.ground_at(surf, (float(entry.x) + 0.5) * lr.mw * lr.cell, g0, g0)
		var strips := _bare(lr, ground)
		_note("tier %d: entry room y %.0f..%.0f, ground %.0f" % [tier, float(entry.y) * lr.mh * lr.cell, (float(entry.y) + float(entry.h)) * lr.mh * lr.cell, ground])
		# --sky-nodark: the frame without the darkness overlay (what the surface
		# looks like once the light thread lifts the darkness off open rooms).
		if OS.get_cmdline_user_args().has("--sky-nodark") and _w.darkness != null:
			_w.darkness.visible = false
		var p := _w.player
		p.hp = 1.0e6
		var xs: Array = [(float(entry.x) + 0.5) * lr.mw * lr.cell]
		var lw := lr.cols * lr.cell
		for k in 3:
			xs.append(lw * (0.25 + 0.25 * k))
		var sheet := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
		for i in xs.size():
			# Each spot stands on its own surface room's floor, where the backdrop
			# lays its horizon (LevelBackdrop.ground_at).
			var gi := LevelBackdrop.ground_at(surf, float(xs[i]), ground, ground)
			for r: ColorRect in strips:
				r.position.y = gi
			p.position = Vector2(float(xs[i]), gi - 2.0)
			p.velocity = Vector2.ZERO
			p.set_physics_process(false)
			_w.cam.reset_smoothing()
			await _frames(30)
			await _free_cam(gi)
			if _w.darkness != null:
				_note("tier %d spot %d: darkness dk %.2f surf_k %.2f surface %s" % [tier, i, _w.darkness.dk, _w.darkness.surf_k, _w.darkness.is_surface()])
			if i == 0:
				var full := await _grab(1920)
				full.save_png(out_dir.path_join("sky-%d-open.png" % tier))
				_note("screenshot sky-%d-open.png" % tier)
			if i == _layers_spot():
				await _solo_sheet(lr, tier)
			var img := await _grab(960)
			sheet.blit_rect(img, Rect2i(0, 0, 960, 540), Vector2i((i % 2) * 960, (i / 2) * 540))
		p.set_physics_process(true)
		sheet.save_png(out_dir.path_join("sky-%d-walk.png" % tier))
		_note("screenshot sky-%d-walk.png" % tier)
	var f := FileAccess.open(out_dir.path_join("sky-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	_note("DONE")
	get_tree().quit()
