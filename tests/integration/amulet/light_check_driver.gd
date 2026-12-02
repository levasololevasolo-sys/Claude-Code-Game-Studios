## Scripted check of «Оберег богов» (owner 2026-11-30: the darkness mechanic is
## gone; it was the «Свет — это правило» check, CD-1/2/3/7) in the location of
## `--tier=N`. Run with `-- --light-check=<dir> --tier=N`; saves into <dir>:
## - ward-L<N>-<0|50|100|150>.png (hero centred): the ward radius per charge
##   and no dimming anywhere (luma past R against inside it, an observation;
##   the gate is past R ≥ 0.75 of the inside, the old darkness kept ≤ 0.33);
## - veil-L<N>.png: an ordinary enemy and a Навий at 1.2 R: the ordinary one is
##   in full, the Навий a ghost with the rune ring up; the same Навий at 0.5 R
##   is «явлен»;
## - flare-L<N>-<t>.png at t = 0.1 / 0.5 / 1.5 s of one Flare with the Навий
##   outside the ward: it is revealed for reveal_time, and the same with
##   «Яркие вспышки» off (flare-L<N>-noflash-<t>.png);
## - L1 only: the first-run Навий (CD-4) and the boss glyphs (CD-5).
## Writes light-check-log.txt; exits 1 when a gate fails.
extends Node

const HERO_X: float = 1300.0

var out_dir: String = "user://light_check"
var _main: World
var _lines: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[light-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _frames(n: int, keys: Dictionary = {}) -> void:
	var p: Player = _main.player
	p.scripted = true
	for i in n:
		p.fake = keys
		p.hp = 1000.0
		await p.stepped
	p.fake = {}

func _secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await _frames(1)

func _image() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func _shot(file: String) -> Image:
	var img: Image = await _image()
	img.save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)
	return img

func _clear() -> void:
	for n in _main.get_children():
		if n is Enemy or n is EnemyShot or n is Flare:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()

func _place_hero() -> void:
	var p: Player = _main.player
	p.position = Vector2(HERO_X, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	p.inv = 0.0
	_main.cam.reset_smoothing()

func _spawn(kind: String, dx: float) -> Enemy:
	var e := EnemyRoster.make(kind)
	_main.spawn_enemy(e, Vector2(HERO_X + dx, Tune.f("ground_y")), -1, true, 5)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	return e

## `n` frames with enemies `es` frozen where they stand (their own AI is off:
## the Аука teleports behind the hero), only their veil look ticking.
func _hold(es: Array, n: int) -> void:
	for i in n:
		for e: Enemy in es:
			if e.nav_k > 0.0 or e.veiled_kind():
				e._nav_look(1.0 / 60.0)
		await _frames(1)

## Screen position of world point `w` and the screen scale (px per world px).
func _to_screen(img: Image, w: Vector2) -> Array:
	var ct := get_viewport().get_canvas_transform()
	var k := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	return [(ct * w) * k, ct.get_scale().x * k.x]

## Mean luma of `img` between r0 and r1 px from `c` (every 4th px, the HUD
## band at the top left out).
func _luma(img: Image, c: Vector2, r0: float, r1: float) -> float:
	var sum := 0.0
	var n := 0
	for y in range(int(img.get_height() * 0.2), img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var dd := Vector2(x, y).distance_to(c)
			if dd < r0 or dd > r1:
				continue
			sum += img.get_pixel(x, y).get_luminance()
			n += 1
	return sum / maxf(n, 1.0) if n > 0 else -1.0

## Luma inside the ward (0.4-0.9 R, past the hero himself) against past R
## (no darkness: both alike).
func _probe(tag: String, gate: bool) -> void:
	var p: Player = _main.player
	var w := _main.ward
	var img: Image = await _image()
	var sp: Array = _to_screen(img, p.position - Vector2(0, Player.H / 2.0))
	var c: Vector2 = sp[0]
	var r := w.light_r * float(sp[1])
	var inside := _luma(img, c, r * 0.4, r * 0.9)
	var past := _luma(img, c, r * 1.05, r * 1.6)
	var ratio := past / inside if past >= 0.0 and inside > 0.001 else -1.0
	_note("%s: ward R %.0f px (screen %.0f); luma inside 0.4-0.9R %.3f, past R %.3f, past/inside %.2f" % [tag, w.light_r, r, inside, past, ratio])
	if gate and ratio >= 0.0:
		_ok(ratio >= 0.75, "%s: nothing dims past the ward (%.2f ≥ 0.75)" % [tag, ratio])

## CD-4: the first-run Навий holds at 1 hp until a Flare lights it.
func _first_nav() -> void:
	var p: Player = _main.player
	_clear()
	_main.first_run = true
	_main.nav_light.reveal_t = 0.0  # the earlier Flares' reveal is over
	_main.nav_light.sparks.clear()
	_place_hero()
	p.amulet.charge = 100.0
	var e := EnemyRoster.make("crawler")
	e.set_meta(&"first_nav", true)
	_main.spawn_enemy(e, Vector2(HERO_X + 600.0, Tune.f("ground_y")), -1, false, 9)
	e.stun = 60.0
	await _frames(30)
	var big := Hit.make(Hit.Kind.STRIKE, 999.0, p.position.x, 0.0)
	big.source = p
	var hp0 := e.hp
	var took := e.hurt(big)
	_note("first-run Навий: hp %.1f -> %.1f, took %.1f, dead %s, first_lit %s" % [hp0, e.hp, took, e.dead, e.first_lit])
	_ok(not e.dead and e.hp <= 1.0 and e.is_nav(), "first-run Навий holds at 1 hp before it is lit (hp %.1f, nav %s, revealed %s)" % [e.hp, e.is_nav(), e.revealed()])
	await _shot("first-nav-before.png")
	await _frames(1, { "flare": true })
	var g := 0
	while _main.nav_light.reveal_t <= 0.0 and g < 400:
		await _frames(1)
		g += 1
	await _frames(30)
	await _shot("first-nav-after.png")
	var gone := not is_instance_valid(e) or e.dead
	_ok(gone or e.first_lit, "the Flare lit the first-run Навий (first_lit %s)" % (true if gone else e.first_lit))
	if not gone:
		var big2 := Hit.make(Hit.Kind.STRIKE, 999.0, p.position.x, 0.0)
		big2.source = p
		e.hurt(big2)
	_ok(not is_instance_valid(e) or e.dead, "after the Flare it falls")
	_main.first_run = false
	_main.nav_light.reveal_t = 0.0

## CD-5 / SD-02: Кикимора is not veiled, so with no darkness her glyphs show
## and a remedy opens the window near the hero and far from him alike.
func _boss_light() -> void:
	var p: Player = _main.player
	_clear()
	var b := LairBoss.make("kikimora")
	_main.spawn_enemy(b, Vector2(HERO_X + 260.0, Tune.f("ground_y")), -1, false, 11)
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b.asleep = false
	b.weak_from = 1
	_main.nav_light.reveal_t = 0.0  # the first-nav Flare's reveal is over
	_main.nav_light.sparks.clear()
	var bl := BossLore.attach_boss(b, "kikimora", 3)
	if bl:
		bl.process_mode = Node.PROCESS_MODE_ALWAYS  # the boss holds still, its glyphs live
	_ok(bl != null and is_equal_approx(bl.t_win, 4.5), "Кикимора with 3 weak parts: window %.1f s" % (bl.t_win if bl else -1.0))
	p.amulet.charge = 50.0
	_place_hero()
	await _frames(30)
	_note("boss lit %s, sign_a %.2f" % [b.in_light(), bl.sign_a])
	_ok(b.in_light() and bl.sign_a > 0.5, "glyphs over Кикимора in light (a %.2f)" % bl.sign_a)
	await _shot("boss-sign-light.png")
	p.amulet.charge = 0.0
	p.position.x = HERO_X - 900.0
	_main.cam.reset_smoothing()
	await _frames(30)
	var weak := Hit.make(Hit.Kind.STRIKE, 10.0, p.position.x, 0.0)
	weak.shock = 1
	weak.source = p
	_ok(b.in_light() and bl.sign_a > 0.5, "far from the hero at 0%%: the glyphs still show (a %.2f)" % bl.sign_a)
	await _shot("boss-sign-far.png")
	_place_hero()
	p.amulet.charge = 50.0
	await _frames(10)
	var m_lit := bl.on_hit(weak)
	_ok(m_lit > 1.0 and bl.window_t > 0.0, "in light: Перун opens the window x%.2f for %.1f s" % [m_lit, bl.window_t])
	await _frames(10)
	await _shot("boss-window.png")
	_note("haven: " + BossWeakRules.haven_line("kikimora", "Кикимору", BossWeakRules.table(), Tune.table("gods"), (Tune.data.lore as Dictionary).remedies))
	_clear()

func _run() -> void:
	await _frames(3)
	_clear()
	await _frames(2)
	var p: Player = _main.player
	var L := _main.tier
	p.amulet.cap = 150.0
	_place_hero()
	var w := _main.ward
	w.navi = 0.0
	_note("location %d (%s): ward navi %.2f, edge %s" % [L, _main.time_of_day, w.navi, w.edge.to_html(false)])
	# 1. The ward per charge, hero centred; nothing dims past it.
	for pct: float in [0.0, 50.0, 100.0, 150.0]:
		p.amulet.charge = pct
		_place_hero()
		await _frames(30)
		await _shot("ward-L%d-%d.png" % [L, int(pct)])
		await _probe("L%d %d%%" % [L, int(pct)], true)
		var want := AmuletRules.light_radius(pct, Tune.data)
		_ok(absf(w.light_r - want) < 1.0, "L%d %d%%: ward R %.0f (want %.0f)" % [L, int(pct), w.light_r, want])
	# 2. Veils: an ordinary enemy and a Навий at 1.2 R.
	p.amulet.charge = 0.0
	_main.nav_light.reveal_t = 0.0
	_main.nav_light.sparks.clear()
	await _frames(30)  # the ward eases down from the 150% step
	var R := AmuletRules.light_radius(0.0, Tune.data)
	var calm := _spawn("thrower", -1.2 * R)
	var nav := _spawn("ringer", 1.2 * R)
	nav.asleep = false
	calm.position.x = p.position.x - 1.2 * R  # spawn_enemy keeps a spawn gap from the hero
	nav.position.x = p.position.x + 1.2 * R
	await _hold([calm, nav], 40)
	_note("L%d veil: thrower revealed %s a %.2f; Навий nav %s asleep %s at %+.0f revealed %s a %.2f; ward %.0f ring %.2f" % [L, calm.revealed(), calm.modulate.a, nav.is_nav(), nav.asleep, nav.position.x - p.position.x, nav.revealed(), nav.modulate.a, w.light_r, w.ring_k])
	_ok(calm.revealed() and calm.modulate.a > 0.99, "L%d: an ordinary enemy past the ward is in full" % L)
	_ok(not nav.revealed() and nav.modulate.a < 0.9, "L%d: the Навий past the ward is a ghost (a %.2f)" % [L, nav.modulate.a])
	_ok(w.ring_k > 0.5, "L%d: the rune ring shows with a Навий near (%.2f)" % [L, w.ring_k])
	await _shot("veil-L%d.png" % L)
	nav.position.x = p.position.x + 0.5 * R
	await _hold([calm, nav], 40)
	_note("L%d veil in: Навий at %+.0f revealed %s a %.2f" % [L, nav.position.x - p.position.x, nav.revealed(), nav.modulate.a])
	_ok(nav.revealed() and nav.modulate.a > 0.95, "L%d: the Навий inside the ward is «явлен» (a %.2f)" % [L, nav.modulate.a])
	await _shot("veil-L%d-in.png" % L)
	_clear()
	await _frames(3)
	# 3. One Flare with the Навий outside the ward, flashes on and off.
	for flash_on: bool in [true, false]:
		GameSettings.flash_on = flash_on
		_clear()
		_main.nav_light.reveal_t = 0.0
		await _frames(2)
		_place_hero()
		var far := 1.3 * AmuletRules.light_radius(100.0, Tune.data)
		var nv := _spawn("ringer", far)
		nv.asleep = false
		nv.position.x = p.position.x + far
		var tag := "flare-L%d%s" % [L, "" if flash_on else "-noflash"]
		p.amulet.charge = 100.0
		await _frames(20)
		_ok(not nv.revealed(), "%s: before, the Навий is veiled" % tag)
		await _frames(1, { "flare": true })
		var wait := 0
		while _main.nav_light.reveal_t <= 0.0 and wait < 120:
			await _frames(1)
			wait += 1
		var t0 := Time.get_ticks_msec()
		for at: float in [0.1, 0.5, 1.5]:
			while Time.get_ticks_msec() - t0 < int(at * 1000.0):
				await _frames(1)
			await _shot("%s-%.1f.png" % [tag, at])
			_note("%s t=%.1f: reveal %.2f, nav revealed %s, world flash %.2f, fps %.0f" % [tag, at, _main.nav_light.reveal_t, nv.revealed() if is_instance_valid(nv) else true, _main.flash, Engine.get_frames_per_second()])
		_ok(not is_instance_valid(nv) or nv.dead or nv.revealed(), "%s: the Flare reveals the Навий" % tag)
	GameSettings.flash_on = true
	_clear()
	_main.nav_light.reveal_t = 0.0
	if L == 1:
		await _first_nav()
		await _boss_light()
	_lines.append("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("light-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
