## Scripted check of the location 4-5 kinds' own moves (design/gdd/bestiary.md
## §3.5, package 17 of the 2026-11-30 plan). Real world, real hero (scripted
## input), one kind at a time vs the hero: each must show its own mechanic
## (fire puddle, straight-down ember, rear kick, heal thread, hook, unstoppable
## bash, ricochet arrow, ember theft, debt, the unseen statue, the bone pile).
## Saves <out_dir>/bk-lineup-1.png and bk-lineup-2.png (all 12, labelled), bk-<kind>.png at the moment
## each mechanic shows, and bk-check-log.txt.
## Started by bestiary_check_driver.gd with `-- --bestiary-check=<dir> --loc=45`.
extends Node

const HERO_X: float = 700.0
const KINDS: Array[String] = ["zmeyonysh", "letavets", "polkan", "ognevitsa", "anchutka", "shulikun",
	"bone_warrior", "bone_archer", "vran", "kladovik", "statue", "kostnik"]
const FLYERS: Array[String] = ["letavets", "vran"]
## Lineup spacing (world px), the crop scale and the frames each kind gets to show its move.
const GAP: float = 96.0
const CROP_SCALE: float = 2.0
const PLAY_TICKS: int = 900
## Embers in the bank while the Вран plays (it must have something to steal).
const BANK: int = 200

var out_dir: String = "user://bridge_koschei_check"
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
	print("[bridge-koschei] ", s)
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
		if n is Enemy or n is EnemyShot or n is LimbPart or n is FireTrail:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()
	for l in _labels:
		l.queue_free()
	_labels.clear()
	if DebtMark.owes(_w.player):
		_w.player.remove_meta(DebtMark.META)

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

func _label(text: String, at: Vector2, size: int = 14) -> void:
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

func _count(cls: Variant) -> int:
	return _w.get_children().filter(func(n: Node) -> bool: return is_instance_of(n, cls) and not n.is_queued_for_deletion()).size()

func _run() -> void:
	await _tick()
	_clear()
	await _ticks(2)
	await _lineup()
	_clear()
	await _ticks(2)
	await _play()
	_finish()

## The twelve frozen in two rows of six (two shots), labelled with their
## bestiary names, close to the hero so his light shows them.
func _lineup() -> void:
	var table := Tune.table("enemies")
	for row in 2:
		_hero_at(Vector2(HERO_X, _g()))
		await _ticks(30)
		var x0 := _w.player.position.x + 80.0
		for j in 6:
			var kind := KINDS[row * 6 + j]
			var x := x0 + float(j) * GAP
			var e := _spawn(kind, Vector2(x, _g() - (110.0 if FLYERS.has(kind) else 0.0)), 20 + row * 6 + j)
			e.set_physics_process(false)
			e.face = -1
			_label(String((table[kind] as Dictionary).get("name", kind)), Vector2(x - 40.0, _g() + (8.0 if j % 2 == 0 else 28.0)))
		await _ticks(4)
		for n in _w.get_children():
			if n is Enemy:
				n.queue_redraw()
		await _shot_crop("bk-lineup-%d.png" % (row + 1), Rect2(x0 - GAP * 1.4, _g() - 250.0, GAP * 7.0, 310.0))
		_clear()
		await _ticks(2)

## What proves each kind's own move (bestiary §3.5).
func _want(kind: String, e: Enemy) -> bool:
	match kind:
		"zmeyonysh":
			return _count(FirePuddle) > 0
		"letavets":
			return e.st == "drop_w" or e.st == "downed"
		"polkan":
			return e.st == "kick_w" or e.st == "kick"
		"ognevitsa":
			return _count(HomingEmber) > 0
		"anchutka":
			return (e as Anchutka).link_to != null
		"shulikun":
			return (e as Shulikun).caught
		"bone_warrior":
			return e.st == "bash"
		"bone_archer":
			return _w.get_children().any(func(n: Node) -> bool: return n is RicochetShot and (n as RicochetShot).bounced > 0)
		"vran":
			return (e as Vran).carried > 0
		"kladovik":
			return DebtMark.owes(_w.player)
		"statue":
			return (e as Statue).st == "walk" or (e as Statue).st == "poke_wind"
		"kostnik":
			return e.st == "pile"
	return false

## Each kind alone vs the hero until its move shows; a screenshot at that moment.
func _play() -> void:
	for i in KINDS.size():
		var kind := KINDS[i]
		_hero_at(Vector2(HERO_X, _g()))
		await _ticks(10)
		var hx := _w.player.position.x
		var at := Vector2(hx + 220.0, _g() - (200.0 if FLYERS.has(kind) else 0.0))
		if kind == "polkan":
			at.x = hx - 40.0  # the hero stands behind it: the rear kick
		var e := _spawn(kind, at, 70 + i)
		e.cd = 0.0
		if kind == "polkan":
			e.face = -1
		if kind == "anchutka":
			var hurt := _spawn("polkan", Vector2(hx + 360.0, _g()), 90)
			hurt.hp = hurt.max_hp * 0.4
		if kind == "shulikun":
			_spawn("shulikun", Vector2(hx + 330.0, _g()), 91)
		var bank := RunState.new()
		bank.embers = BANK
		if kind == "vran":
			# This check starts from a save, outside a run: the Вран gets a bank of its own.
			(e as Vran).run_override = bank
		var seen := false
		var frozen_ok := true
		var dodged := false
		var states: Array[String] = []
		for k in PLAY_TICKS:
			_w.player.hp = 5000.0
			if not states.has(e.st):
				states.append(e.st)
			# The spit and the arrow are aimed at the hero: he steps away once so they
			# land on the floor / fly on to the wall instead of hitting him.
			if not dodged and (kind == "zmeyonysh" or kind == "bone_archer") and _w.get_children().any(func(n: Node) -> bool: return n is PuddleShot or n is RicochetShot):
				dodged = true
				_hero_at(Vector2(hx - 260.0, _g()))
			if kind == "statue":
				if k >= 30 and k < 120:
					frozen_ok = frozen_ok and e.st == "frozen"
				elif k == 120:
					(e as Statue).look_face = -1
			if kind == "kostnik" and k == 30:
				e.hurt(Hit.make(Hit.Kind.STRIKE, 999.0, 900.0, hx))
			if _want(kind, e):
				seen = true
				break
			await _tick()
		if kind == "vran":
			_ok(bank.embers == BANK - (e as Vran).carried, "vran took %d of %d embers from the bank" % [(e as Vran).carried, BANK])
		if kind == "statue":
			_ok(frozen_ok, "statue stays frozen while the hero looks at it")
		await _ticks(2)
		if kind == "anchutka":
			_note("anchutka at shot: link %s, healed %.1f, x %.0f (hero %.0f)" % [(e as Anchutka).link_to != null, (e as Anchutka).healed, e.position.x, _w.player.position.x])
		await _shot_crop("bk-%s.png" % kind, Rect2(hx - 300.0, _g() - 300.0, 760.0, 340.0))
		_ok(seen, "%s shows its own move (states %s)" % [kind, ", ".join(states)])
		_clear()
		await _ticks(4)

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("bk-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
