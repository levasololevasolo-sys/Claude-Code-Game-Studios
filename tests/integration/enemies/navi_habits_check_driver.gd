## Visual check of the Витки Нави habits of the existing kinds
## (design/gdd/navi-turns.md §3.3, acceptance 8: each habit shows its sign).
## Sets Navi.level directly (no command-line flag), lays real enemies (real
## rows, drawn skins when the kind has one) on a plain floor next to a stand-in
## hero, freezes each in the moment of its telegraph and saves:
##   navi-habits-1.png  feint flash, dodge head-up, chain crouch in turn, flank pair
##   navi-habits-2.png  last rage roar (red eyes), death glow, bog puddle, pair charge
## Run (from the repo root, under xvfb):
##   godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility \
##     res://tests/integration/enemies/navi_habits_check.tscn -- --out=<dir>
extends Node2D

const FLOOR_Y: float = 560.0

var out_dir: String = "res://production/qa/evidence/navi"
var _fails: int = 0
## The hero Players the enemies target; never in the tree, so freed by hand at
## the end (they leaked at exit: 2 CharacterBody2D, QA-03).
var _heroes: Array[Player] = []
var _lines: PackedStringArray = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	_run.call_deferred()

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_lines.append(("OK   " if cond else "FAIL ") + what)
	print("[navi-habits] ", "OK   " if cond else "FAIL ", what)

func _shot(file: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(out_dir.path_join(file))
	get_viewport().get_texture().get_image().save_png(path)
	print("[navi-habits] screenshot ", path)

func _clear() -> void:
	for n in get_children():
		if n is Enemy or n is NaviBog or n is Label or n is HeroStandIn:
			n.queue_free()
	await get_tree().process_frame

func _label(text: String, at: Vector2) -> void:
	var l := Label.new()
	l.text = text
	l.position = at
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color("#f3e9d2"))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)

## A real enemy of `kind` at `x`, facing `face`, with its drawn skin.
func _enemy(kind: String, x: float, face: int, hero: Player) -> Enemy:
	var e := EnemyRoster.make(kind)
	e.position = Vector2(x, FLOOR_Y)
	e.face = face
	e.target = hero
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = 7
	add_child(e)
	if DrawnEnemyVisual.has_kind(e.kind_id):
		var dv := DrawnEnemyVisual.new()
		dv.name = "ArtSkin"
		dv.enemy = e
		dv.kind = e.kind_id
		e.add_child(dv)
	return e

## Stops the enemy's clock (the telegraph stays as set) and redraws it.
func _freeze(e: Enemy) -> void:
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var sign := e.get_node_or_null("NaviSign") as CanvasItem
	if sign:
		sign.queue_redraw()
	var skin := e.get_node_or_null("ArtSkin")
	if skin:
		skin.process_mode = Node.PROCESS_MODE_ALWAYS
	e.queue_redraw()

func _hero(x: float) -> Player:
	var p: Player = Player.new()
	_heroes.append(p)
	p.position = Vector2(x, FLOOR_Y)
	p.face = 1
	var s := HeroStandIn.new()
	s.position = p.position
	add_child(s)
	return p

func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, 6000, 6000), Color("#141a22"))
	draw_rect(Rect2(-2000, FLOOR_Y, 6000, 2000), Color("#2a2620"))
	draw_line(Vector2(-2000, FLOOR_Y), Vector2(4000, FLOOR_Y), Color("#0a0806"), 4.0)

func _run() -> void:
	queue_redraw()
	# ---- shot 1: витки 1, 2, 10 ----
	Navi.level = 10
	var hero := _hero(640.0)
	var b := _enemy("balvan", 170.0, 1, hero)
	b.st = "wind"
	var plan := NaviHabits.feint_plan(b.stat("wind"), Navi.behaviour("feint"))
	b.t = float((plan.flash_at as Array)[0])
	b.navi_flash = float(Navi.behaviour("feint").flash_time) * 0.8
	_ok(b.navi_on("feint"), "feint on for balvan at виток %d" % Navi.level)
	_label("feint: вспышка 1 из 2", Vector2(80, 380))
	var s := _enemy("sentry", 400.0, 1, hero)
	s.st = "walk"
	s.dodge_react = float(Navi.behaviour("dodge").react)
	_ok(s.navi_on("dodge"), "dodge on for sentry")
	_label("dodge: вскинул голову", Vector2(320, 380))
	var imps: Array[Enemy] = []
	for i in 3:
		var im := _enemy("shishiga", 820.0 + i * 80.0, -1, hero)
		im.st = "crouch" if i == 0 else "walk"
		im.t = im.stat("crouch")
		if i > 0:
			im.navi_wait = float(Navi.behaviour("chain_leap").gap) * i
		imps.append(im)
	_ok(imps[0].navi_on("chain_leap"), "chain_leap on for shishiga")
	_label("chain_leap: приседают по очереди", Vector2(760, 380))
	var w1 := _enemy("wolf", 1080.0, -1, hero)
	var w2 := _enemy("wolf", 1200.0, -1, hero)
	w1.st = "crouch"
	w2.st = "flank"
	_ok(w1.navi_on("flank"), "flank on for wolf")
	_label("flank: пара обходит", Vector2(1060, 380))
	await get_tree().process_frame
	for e in [b, s, w1, w2] + imps:
		_freeze(e)
	# Set after the freeze: a live tick would already have faded the flash.
	b.navi_flash = float(Navi.behaviour("feint").flash_time) * 0.8
	b.get_node("NaviSign").queue_redraw()
	await _shot("navi-habits-1.png")
	await _clear()
	# ---- shot 2: витки 2, 8, 13 ----
	Navi.level = 13
	hero = _hero(640.0)
	var r := _enemy("balvan", 220.0, 1, hero)
	r.st = "walk"
	r.start_rage()
	r.rage_roar = float(Navi.behaviour("last_rage").roar) * 0.4
	_ok(r.raging_last and String(r.stats.eye) == String(Navi.behaviour("last_rage").eye), "last_rage: red eyes on")
	_label("last_rage: рык, глаза красные", Vector2(110, 360))
	var c := _enemy("crawler", 900.0, -1, hero)
	c.dead = true
	c.echo_t = float(Navi.behaviour("death_echo").warn) * 0.5
	_ok(c.navi_on("death_echo"), "death_echo on for crawler")
	_label("death_echo: тело светится", Vector2(830, 360))
	var bog_src := _enemy("crawler", 460.0, -1, hero)
	bog_src.visible = false
	var bog := bog_src.navi_bog()
	add_child(bog)
	bog.position.y = FLOOR_Y  # the stand-in floor (no World, no ground_y)
	bog.target = hero
	_label("death_echo: топь", Vector2(410, 470))
	var p1 := _enemy("crawler", 1100.0, -1, hero)
	var p2 := _enemy("crawler", 1200.0, -1, hero)
	p1.st = "wind"
	p1.t = p1.stat("wind")
	p2.navi_wait = float(Navi.behaviour("pair_charge").follow_gap)
	_ok(p1.navi_on("pair_charge"), "pair_charge on for crawler")
	_label("pair_charge: второй позже", Vector2(1060, 360))
	await get_tree().process_frame
	for e in [r, c, p1, p2, bog_src]:
		_freeze(e)
	bog.process_mode = Node.PROCESS_MODE_DISABLED
	bog.queue_redraw()
	await _shot("navi-habits-2.png")
	Navi.level = 0
	print("[navi-habits] done, %d fails" % _fails)
	var f := FileAccess.open(out_dir.path_join("navi-habits-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines) + "\n%d FAIL\n" % _fails)
		f.close()
	# the enemies hold the heroes as target: free the enemies first, then them
	await _clear()
	for h in _heroes:
		h.free()
	_heroes.clear()
	await get_tree().process_frame
	CheckExit.quit(self, 1 if _fails > 0 else 0)


## A plain ink-outlined stand-in of the hero (the check needs no Player node).
class HeroStandIn extends Node2D:
	func _draw() -> void:
		draw_rect(Rect2(-17, -78, 34, 78), Color(0.05, 0.03, 0.02))
		draw_rect(Rect2(-14, -75, 28, 75), Color("#c9b28a"))
		draw_circle(Vector2(0, -88), 13.0, Color(0.05, 0.03, 0.02))
		draw_circle(Vector2(0, -88), 10.5, Color("#e8d6b0"))
