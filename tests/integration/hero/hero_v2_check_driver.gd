## Live check of the redrawn hero (design/art/hero-v2-order.md): for every
## weapon body (the starting club, blade, spear, sickles, hammer, staff) shows
## every frame of every sheet of the shown look with the game's own weapon in
## the fists, and saves one grid per weapon: hero-v2-<weapon>.png (rows =
## animations, columns = frames). The hero is posed through Player.pose_anim
## (physics off), so each frame is the sheet's own frame with the weapon drawn
## where the game draws it in play. Also logs, per frame, the weapon grip
## against the sheet's near fist (they must be the same point). Started by
## world.gd with `-- --hero-v2-check=<dir>`.
extends Node

var out_dir: String = "user://hero_v2"
const WEAPONS: Array[String] = ["stick", "blade", "spear", "sickles", "hammer", "staff"]
## One cell of the grid, screen px (the camera is zoomed x ZOOM_K).
const CELL: Vector2i = Vector2i(300, 430)
const ZOOM_K: float = 1.6
const MAX_COLS: int = 10
var _main: World
var _lines: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1920, 1080)
	_run.call_deferred()

func _crop() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p: Player = _main.player
	var sp: Vector2 = get_viewport().get_canvas_transform() * p.global_position
	var sz := img.get_size()
	var x := clampi(int(sp.x) - CELL.x / 2, 0, sz.x - CELL.x)
	var y := clampi(int(sp.y) - CELL.y + 50, 0, sz.y - CELL.y)
	var c := img.get_region(Rect2i(x, y, CELL.x, CELL.y))
	c.convert(Image.FORMAT_RGBA8)
	return c

func _sheet(wname: String, anims: Dictionary) -> void:
	var p: Player = _main.player
	p.equip(Weapon.make(wname))
	var names: Array = anims.keys()
	var grid := Image.create(CELL.x * MAX_COLS, CELL.y * names.size(), false, Image.FORMAT_RGBA8)
	grid.fill(Color(0.08, 0.08, 0.1))
	var worst := 0.0
	for r in names.size():
		var a := String(names[r])
		var n := int((anims[a] as Dictionary).frames)
		for i in mini(n, MAX_COLS):
			p.pose_anim = a
			p.pose_k = (float(i) + 0.5) / float(n)
			p.queue_redraw()
			await get_tree().process_frame
			p.queue_redraw()
			var c: Image = await _crop()
			grid.blit_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i(CELL.x * i, CELL.y * r))
			var spr := p.visual.get_node("Sprite") as Sprite2D
			if String(p.visual.get("_cur")) != a and not (a == "parry" and String(p.visual.get("_cur")).begins_with("parry")):
				_fails += 1
				_lines.append("FAIL %s %s frame %d: shows %s" % [wname, a, i, p.visual.get("_cur")])
			elif spr.frame != i:
				_fails += 1
				_lines.append("FAIL %s %s frame %d: sprite frame %d" % [wname, a, i, spr.frame])
			var hand: Vector2 = p.weapon_hand()
			var row: Dictionary = anims[a]
			var hp: Array = HeroSprite.frame_value(row, "hand", i, [0, 0])
			var want: Vector2 = p.visual.transform * ((Vector2(float(hp[0]), float(hp[1])) - Vector2(float(p.visual.get("_origin").x), float(p.visual.get("_origin").y))) * float(p.visual.get("_scale")))
			worst = maxf(worst, hand.distance_to(want))
	p.pose_anim = ""
	var path := out_dir.path_join("hero-v2-%s.png" % wname)
	var err := grid.save_png(path)
	var ok := err == OK and worst < 0.5
	if not ok:
		_fails += 1
	_lines.append(("OK   " if ok else "FAIL ") + "%s: %d anims, grid %s (err %d), grip off the fist by %.2f px at worst" % [wname, names.size(), path.get_file(), err, worst])
	print("[hero-v2] %s saved" % wname)

func _run() -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()
	if _main.darkness:
		_main.darkness.visible = false
	_main.cam.zoom = Vector2.ONE * Tune.f("camera_zoom") * ZOOM_K
	_main.cam.position_smoothing_enabled = false
	var p: Player = _main.player
	for i in 30:
		await get_tree().physics_frame
	p.set_physics_process(false)
	p.velocity = Vector2.ZERO
	p.face = 1
	var v2 := bool(p.visual.get("look_v2"))
	_lines.append(("OK   " if v2 else "FAIL ") + "the redrawn look is shown (look_v2 = %s)" % v2)
	if not v2:
		_fails += 1
	var anims: Dictionary = (p.visual.get("_meta") as Dictionary).get("anims", {})
	for w in WEAPONS:
		await _sheet(w, anims)
	var f := FileAccess.open(out_dir.path_join("hero-v2-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\nDONE: %d failed checks\n" % _fails)
	f.close()
	get_tree().quit(1 if _fails > 0 else 0)
