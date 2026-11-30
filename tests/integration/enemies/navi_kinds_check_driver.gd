## Visual check of the six Витки Нави kinds (design/gdd/navi-turns.md §3.4):
## sets Navi.level = 12 directly (no command-line виток here), stands the six
## new kinds side by side next to the hero, each beside its base kind, and saves
## <out_dir>/kinds-lineup.png; then forces each kind's own telegraph (mud ring,
## high crouch, open fan skirt, echo mark, swoop, banner wall) and saves
## <out_dir>/kinds-telegraphs.png; then plays each behaviour for a few seconds
## against the hero and checks its state was reached (kinds-check-log.txt).
## Started by bestiary_check_driver.gd with `-- --bestiary-check=<dir> --navi-kinds`.
extends Node

const HERO_X: float = 700.0
const KINDS: Array[String] = ["bagnik", "yrka", "vyuzhnitsa", "blud", "veshtitsa", "znamenosets"]
const BASES: Array[String] = ["crawler", "wolf", "snezhnitsa", "ringer", "bat", "sentry"]
## Viток forced for the check: every one of the six behaviours is on.
const LEVEL: int = 12
## Spacing of the lineup (world px) and the scale of its cropped screenshot.
const GAP: float = 112.0
const HERO_GAP: float = 90.0
const CROP_SCALE: float = 2.0

var out_dir: String = "user://navi_kinds_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []
var _labels: Array[Node] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[navi-kinds] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

## Saves the screen part showing world rect `r`, scaled up CROP_SCALE.
func _shot_crop(file: String, r: Rect2) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var xf := _w.get_viewport().get_canvas_transform()
	# Canvas px -> image px (the window may be stretched over the viewport).
	var k := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	var sr := Rect2i(Rect2((xf * r.position) * k, r.size * xf.get_scale() * k)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var part := img.get_region(sr)
	part.resize(int(sr.size.x * CROP_SCALE), int(sr.size.y * CROP_SCALE), Image.INTERPOLATE_LANCZOS)
	part.save_png(out_dir.path_join(file))
	_note("screenshot %s (%s)" % [file, sr])

func _tick(fake: Dictionary = {}) -> void:
	var p := _w.player
	p.scripted = true
	p.fake = fake
	await p.stepped

func _ticks(n: int) -> void:
	for i in n:
		await _tick()

func _g() -> float:
	return Tune.f("ground_y")

func _clear() -> void:
	for n in _w.get_children():
		if n is Enemy or n is EnemyShot or n is LimbPart:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()
	for l in _labels:
		l.queue_free()
	_labels.clear()

func _hero_at(at: Vector2) -> void:
	var p := _w.player
	p.position = at
	p.velocity = Vector2.ZERO
	p.hp = 5000.0
	p.inv = 0.0
	p.face = 1
	_w.cam.reset_smoothing()

func _spawn(kind: String, at: Vector2, seed_v: int) -> Enemy:
	return _w.spawn_enemy(EnemyRoster.make(kind), at, 0, false, seed_v)

func _label(text: String, at: Vector2, size: int = 18) -> void:
	var l := Label.new()
	l.text = text
	l.position = at
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("#ede6f2"))
	l.add_theme_color_override("font_outline_color", Color("#120d12"))
	l.add_theme_constant_override("outline_size", 6)
	l.z_index = 50
	_w.add_child(l)
	_labels.append(l)

func _run() -> void:
	Navi.level = LEVEL
	_note("Navi.level = %d" % Navi.level)
	await _tick()
	_clear()
	await _ticks(2)
	await _lineup(false, "kinds-lineup.png")
	_clear()
	await _ticks(2)
	await _lineup(true, "kinds-telegraphs.png")
	_clear()
	await _ticks(2)
	await _play()
	_finish()

## The six frozen in a row (cropped, scaled shot); `tele` forces each kind's own
## telegraph state, else each stands beside its base kind (faded).
func _lineup(tele: bool, file: String) -> void:
	_hero_at(Vector2(HERO_X, _g()))
	await _ticks(30)
	# The row starts just right of the hero (his amulet light reaches the first ones).
	var cx := _w.player.position.x + HERO_GAP + 2.5 * GAP
	var table := Tune.table("enemies")
	for i in KINDS.size():
		var x := cx + (float(i) - 2.5) * GAP
		var e := _spawn(KINDS[i], Vector2(x, _g() - (120.0 if KINDS[i] == "veshtitsa" else 0.0)), 20 + i)
		e.set_physics_process(false)
		e.face = -1
		e.st = "walk" if KINDS[i] != "veshtitsa" else "hover"
		if tele:
			_force_tele(e)
		_label(String((table[KINDS[i]] as Dictionary).get("name", KINDS[i])), Vector2(x - 40.0, _g() + 8.0), 14)
		if not tele:
			var b := _spawn(BASES[i], Vector2(x + GAP * 0.42, _g() - (120.0 if BASES[i] == "bat" else 0.0)), 40 + i)
			b.set_physics_process(false)
			b.face = -1
			b.st = e.st
			b.modulate = Color(1, 1, 1, 0.5)
	if tele:
		# A shield-bearer in the banner's wall.
		var s := _spawn("sentry", Vector2(cx + 2.5 * GAP + GAP * 0.45, _g()), 60)
		s.set_physics_process(false)
		s.face = -1
	await _ticks(4)
	for n in _w.get_children():
		if n is Enemy:
			n.queue_redraw()
	await _shot_crop(file, Rect2(cx - 3.3 * GAP, _g() - 230.0, 6.6 * GAP, 270.0))

func _force_tele(e: Enemy) -> void:
	match e.kind_id:
		"bagnik":
			e.st = "crouch"
			e.t = 0.12
			(e as Crawler).mud_leap = true
		"yrka":
			e.st = "crouch"
			e.t = 0.2
			(e as Wolf).over = true
		"vyuzhnitsa":
			e.st = "cast"
			e.t = 0.1
		"blud":
			e.st = "gone"
			e.t = 0.15
			(e as Ringer).second = true
			(e as Ringer).dest_x = e.position.x - GAP * 0.45
		"veshtitsa":
			e.st = "swoop"
			e.t = 0.3
		"znamenosets":
			e.st = "walk"

## Each kind alone vs the hero for a few seconds: its own behaviour shows up.
func _play() -> void:
	var want := { "bagnik": func(e: Enemy) -> bool: return (e as Crawler).mud_leap,
		"yrka": func(e: Enemy) -> bool: return e.st == "over",
		"vyuzhnitsa": func(e: Enemy) -> bool: return _w.get_children().filter(func(n: Node) -> bool: return n is FrostNeedle).size() >= 5,
		"blud": func(e: Enemy) -> bool: return (e as Ringer).second,
		"veshtitsa": func(e: Enemy) -> bool: return (e as Bat).swoop_spat,
		"znamenosets": func(e: Enemy) -> bool: return (e as Sentry).wall_t > 0.0 }
	for i in KINDS.size():
		var kind := KINDS[i]
		_hero_at(Vector2(HERO_X, _g()))
		await _ticks(10)
		var hx := _w.player.position.x
		var e := _spawn(kind, Vector2(hx + 260.0, _g() - (220.0 if kind == "veshtitsa" else 0.0)), 70 + i)
		e.cd = 0.0
		if kind == "znamenosets":
			var s := _spawn("sentry", Vector2(hx + 330.0, _g()), 90)
			s.cd = 0.0
		var seen := false
		for k in 900:
			_w.player.hp = 5000.0
			if (want[kind] as Callable).call(e):
				seen = true
				break
			await _tick()
		_ok(seen, "%s shows %s at виток %d" % [kind, String((Navi.table().kinds[kind] as Dictionary).behaviour), Navi.level])
		_clear()
		await _ticks(4)

func _finish() -> void:
	Navi.level = 0
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("kinds-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
