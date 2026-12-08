## Scripted look at the painted replacements of the code-drawn stand-ins
## (owner report 2026-12-02): the fate cards with their illustrations (all 12,
## three per shot), and one sheet with the danger door in its three states,
## the brazier cold and lit, the three location lamps, the сорока frames and
## the «Заросло» / flood / dark-room / gnilushka props at game size.
## Run: godot --path . --resolution 1920x1080
##   res://tests/integration/visual/stand_in_gallery.tscn -- --out=<dir>
extends Node

var out_dir: String = "user://stand_in_gallery"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	print("[stand-in-gallery] ", file)

func _run() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#1b1a2e")
	bg.size = Vector2(1920, 1080)
	bg.z_index = -10  # the brazier and the lamps draw at z -1
	add_child(bg)
	var tbl := FateRules.table()
	var ids: Array = (tbl.get("cards", {}) as Dictionary).keys()
	for k in ceili(ids.size() / 3.0):
		var fs := FateScreen.new()
		fs.tbl = tbl
		var part: Array[String] = []
		for i in range(k * 3, mini(k * 3 + 3, ids.size())):
			part.append(String(ids[i]))
		fs.ids = part
		add_child(fs)
		await _frames(6)
		await _shot("fates-%d.png" % k)
		get_tree().paused = false
		fs.queue_free()
		await _frames(2)
	await _props()
	get_tree().quit()

func _props() -> void:
	var stage := Node2D.new()
	stage.scale = Vector2(1.5, 1.5)
	add_child(stage)
	var floor_y := 400.0
	var x := 90.0
	# the danger door: shut (inactive), idle, hero near
	for st in 3:
		var d := Door.new()
		d.info = { "type": MiniBossRules.TYPE }
		d.active = st > 0
		d.near = st == 2
		d.position = Vector2(x, floor_y)
		stage.add_child(d)
		x += 150.0
	# the brazier cold and lit
	for lit in [false, true]:
		var b := Brazier.new()
		b.position = Vector2(x, floor_y)
		stage.add_child(b)
		if lit:
			b.lit = true
		x += 90.0
	# the location lamps (vfx.json world styles)
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/vfx.json"))
	var worlds: Dictionary = (j as Dictionary).get("world", {})
	for wname: String in ["ruins", "forest", "frost"]:
		var lm := VfxLamps.new()
		lm.spec = (worlds.get(wname, {}) as Dictionary).get("lamps", {})
		lm.at.append(Vector2(x, floor_y))
		stage.add_child(lm)
		x += 80.0
	var props := PropStrip.new()
	props.floor_y = floor_y
	stage.add_child(props)
	await _frames(30)
	await _shot("props.png")

## Draws the сорока frames, vines, tufts, water, cobweb and gnilushka at game size.
class PropStrip:
	extends Node2D
	var floor_y: float = 400.0
	var _t: float = 0.0

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var dir := "res://assets/art/props/"
		var sheet := LevelFeatures.soroka_tex()
		var y2 := floor_y + 210.0
		draw_rect(Rect2(0, floor_y, 1280, 6), Color("#3a3a2a"))
		draw_rect(Rect2(0, y2, 1280, 6), Color("#3a3a2a"))
		if sheet:
			var fw := sheet.get_width() / float(LevelFeatures.SOROKA_N)
			for i in LevelFeatures.SOROKA_N:
				var sz := Vector2(LevelFeatures.SOROKA_W, LevelFeatures.SOROKA_W * sheet.get_height() / fw)
				draw_texture_rect_region(sheet, Rect2(Vector2(40 + i * 90, y2 - sz.y), sz), Rect2(i * fw, 0, fw, sheet.get_height()))
		var x := 600.0
		for n in ["grass_tuft_0", "grass_tuft_1", "grass_tuft_2", "grass_tuft_3", "gnilushka"]:
			var t := PieceArt.tex(n, dir)
			if t:
				PieceArt.draw_foot(self, t, Vector2(x, y2))
				x += 50.0
		for i in 3:
			var v := PieceArt.tex("vine_%d" % i, dir)
			if v:
				draw_texture_rect(v, Rect2(Vector2(900 + i * 40, floor_y - 200), PieceArt.size_of(v)), false)
		var w := PieceArt.tex("water_surface", dir)
		if w:
			draw_texture_rect(w, Rect2(Vector2(40, y2 + 12), PieceArt.size_of(w) * Vector2(2.0, 1.0)), false)
		var c := PieceArt.tex("cobweb_corner", dir)
		if c:
			draw_texture_rect(c, Rect2(Vector2(1080, floor_y - 200), PieceArt.size_of(c)), false)
