## Live look check «every skin x every weapon body» (developer report
## 2026-11-28: clothes sat behind and above the hero, the sword in front of the
## hand). For each look (armour tiers 1..5 and the wardrobe skins 6..8 when their
## sheets exist) and each weapon body (the starting club, blade, spear, sickles,
## hammer, staff) plays idle, run, jump, a mid swing and a parry in a calm room,
## the camera zoomed in, and saves one grid per look: outfit-t<N>.png (rows =
## weapons, columns = poses). Started by world.gd with `-- --outfit-check=<dir>`.
extends Node

var out_dir: String = "user://outfit"
const WEAPONS: Array[String] = ["stick", "blade", "spear", "sickles", "hammer", "staff"]
const POSES: Array[String] = ["idle", "run", "jump", "swing", "parry"]
## One cell of the grid, screen px (the camera is zoomed x ZOOM_K).
const CELL: Vector2i = Vector2i(360, 400)
const ZOOM_K: float = 2.0
const LABEL_W: int = 0
var _main: World
var _x0: float = 0.0
## QA-03: outfit-check-log.txt lines (run_checks.sh needs a log, FAIL = red).
var _lines: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1920, 1080)
	_run.call_deferred()

func _frames(n: int, keys: Dictionary = {}) -> void:
	var p: Player = _main.player
	p.scripted = true
	for i in n:
		p.fake = keys
		await p.stepped
	p.fake = {}

func _crop() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p: Player = _main.player
	var sp: Vector2 = get_viewport().get_canvas_transform() * p.global_position
	var sz := img.get_size()
	var x := clampi(int(sp.x) - CELL.x / 2, 0, sz.x - CELL.x)
	var y := clampi(int(sp.y) - CELL.y + 40, 0, sz.y - CELL.y)
	var c := img.get_region(Rect2i(x, y, CELL.x, CELL.y))
	c.convert(Image.FORMAT_RGBA8)
	return c

func _reset() -> void:
	var p: Player = _main.player
	p.position = Vector2(_x0, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	await _frames(30)

func _pose(pose: String) -> Image:
	var p: Player = _main.player
	await _reset()
	match pose:
		"run":
			await _frames(14, { "move_right": true })
		"jump":
			await _frames(1, { "jump": true })
			await _frames(7, { "jump": true })
		"swing":
			await _frames(1, { "strike": true })
			while p.atk_t > 0.0 and p.atk_t > p.atk_dur * 0.5:
				await _frames(1)
			if OS.get_cmdline_user_args().has("--outfit-debug"):
				print("[outfit] swing k=%.2f anim=%s frame=%d hand=%s" % [1.0 - p.atk_t / p.atk_dur, p.visual.get("_cur"), (p.visual.get_node("Sprite") as Sprite2D).frame, str(p.weapon_hand())])
		"parry":
			p.start_parry()
			await _frames(4)
	return await _crop()

func _look(t: int) -> void:
	var p: Player = _main.player
	p.visual.call("set_all_tiers", t)
	var grid := Image.create(CELL.x * POSES.size(), CELL.y * WEAPONS.size(), false, Image.FORMAT_RGBA8)
	for wi in WEAPONS.size():
		p.equip(Weapon.make(WEAPONS[wi] if WEAPONS[wi] != "stick" else "stick"))
		for pi in POSES.size():
			var c: Image = await _pose(POSES[pi])
			grid.blit_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i(CELL.x * pi, CELL.y * wi))
	var err := grid.save_png(out_dir.path_join("outfit-t%d.png" % t))
	var ok := err == OK and not grid.is_invisible()
	if not ok:
		_fails += 1
	_lines.append(("OK   " if ok else "FAIL ") + "t%d sheet outfit-t%d.png saved (%d poses x %d weapons, err %d)" % [t, t, POSES.size(), WEAPONS.size(), err])
	print("[outfit] t%d saved" % t)

func _run() -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()
	if _main.darkness:
		_main.darkness.visible = false
	_main.cam.zoom = Vector2.ONE * Tune.f("camera_zoom") * ZOOM_K
	_main.cam.position_smoothing_enabled = false
	_x0 = _main.player.position.x + 240.0
	await _frames(20)
	var tiers := [1, 2, 3, 4, 5]
	for t in [6, 7, 8]:
		if DirAccess.dir_exists_absolute("res://assets/art/sprites/hero_drawn/t%d" % t):
			tiers.append(t)
	if OS.get_cmdline_user_args().has("--outfit-debug"):
		tiers = [1]
	for t: int in tiers:
		await _look(t)
	var f := FileAccess.open(out_dir.path_join("outfit-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\nDONE: %d failed checks\n" % _fails)
	f.close()
	await _frames(5)  # QA-03: settle before the exit
	get_tree().quit(1 if _fails > 0 else 0)
