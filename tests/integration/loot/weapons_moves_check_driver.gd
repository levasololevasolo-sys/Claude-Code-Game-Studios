## Scripted look check of the six own movesets (ТЗ GD-04, Visual/Feel gate). For
## each weapon: clears the room, equips it, puts straw dummies / stunned enemies
## in place, drives the move through the hero's real input (Player.fake) and
## saves <out_dir>/<weapon>-<move>.png at the move's most readable moment. Every
## check line goes to the console and to <out_dir>/weapons-check-log.txt as PASS or
## FAIL with the measured numbers (dash px, hits, bounce...).
## Started by world.gd with `-- --room=1 --weapons-check=<dir>`.
extends Node

const X0: float = 900.0

var out_dir: String = "user://weapons_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[weapons-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("PASS " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _clear() -> void:
	for n in _w.get_children():
		if n is Enemy or n is EnemyShot or n is Flare or n is HeroShot or n is WeaponDrop:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()

## n hero ticks with `keys` held (Player.fake), the hitstop freeze included.
func _frames(n: int, keys: Dictionary = {}) -> void:
	var p: Player = _w.player
	for i in n:
		p.fake = keys
		await p.stepped
	p.fake = {}

## Clears the room and puts the hero with weapon `id` at x, facing right.
func _setup(id: String, x: float = X0, build: String = "") -> Player:
	_clear()
	_w.build = RunBuild.from_arg(build) if build != "" else RunBuild.make()
	var p: Player = _w.player
	p.build = _w.build
	await _frames(2)
	p.equip(Weapon.make(id))
	p.scripted = true
	p.position = Vector2(x, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	p.hp = 1000.0
	p.inv = 0.0
	p.combo = 0
	p.combo_t = 0.0
	p.atk_t = 0.0
	p.since_dash = 99.0
	_w.cam.reset_smoothing()
	await _frames(4)
	return p

func _dummy(x: float, hp: float = 100000.0) -> Enemy:
	var d := _w.spawn_enemy(StrawDummy.new(), Vector2(x, Tune.f("ground_y")), -1, false, 1)
	d.max_hp = hp
	d.hp = hp
	return d

## A held (stunned) enemy of `kind` at x, `up` px above the floor.
func _held_enemy(kind: String, x: float, up: float = 0.0) -> Enemy:
	var e := _w.spawn_enemy(EnemyRoster.make(kind), Vector2(x, Tune.f("ground_y") - up), -1, false, 3)
	e.max_hp = 100000.0
	e.hp = 100000.0
	e.stun = 99.0
	return e

## Counts the hits each enemy in `list` takes: returns [hits per enemy (Array),
## order of first hits (Array of indices)]; `kinds` = the Hit kinds counted.
func _watch(list: Array, kinds: Array) -> Array:
	var per: Array = []
	per.resize(list.size())
	per.fill(0)
	var order: Array = []
	var out := [per, order]
	for i in list.size():
		var idx := i
		(list[i] as Enemy).damaged.connect(func(_e: Enemy, _a: float, h: Hit) -> void:
			if h.kind in kinds:
				if int(per[idx]) == 0:
					order.append(idx)
				per[idx] = int(per[idx]) + 1)
	return out

## One side swing: tap strike, then the swing's own time (+ gap) with nothing held.
func _swing(p: Player, gap: int = 3) -> void:
	await _frames(1, { "strike": true })
	await _frames(int(ceil(float(p._times()[maxi(p.combo - 1, 0)]) * 60.0)) + gap)

func _run() -> void:
	await _frames(3)
	await _perunsword()
	await _thunderpike()
	await _marascythe()
	await _whirlsickles()
	await _jumphammer()
	await _oslop()
	_note("%d FAIL" % _fails)
	var f := FileAccess.open(out_dir.path_join("weapons-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

## Меч Перуна: the third swing dashes 220 px through a row of dummies.
func _perunsword() -> void:
	var p := await _setup("perunsword")
	await _swing(p)
	await _swing(p)
	var ds: Array = [_dummy(p.position.x + 70.0), _dummy(p.position.x + 130.0), _dummy(p.position.x + 190.0)]
	for d: Enemy in ds:
		d.kb_scale = 0.0  # pinned, so the shot shows the hero on the far side of the row
	var w := _watch(ds, [Hit.Kind.STRIKE])
	var x0 := p.position.x
	await _frames(1, { "strike": true })
	var inv0 := p.inv
	var fin := p.combo
	for i in 30:
		if p.position.x > (ds[2] as Enemy).position.x + 20.0:
			break
		await _frames(1)
	await _shot("perunsword-dash_slash.png")
	await _frames(10)
	var dx := p.position.x - x0
	var px := float((p.weapon.moves().fin as Dictionary).px)
	_note("perunsword dash_slash: hero %.0f -> %.0f (dx %.0f px, fin px %.0f), i-frames %.2f s, hits %s" % [x0, p.position.x, dx, px, inv0, w[0]])
	_ok(fin == 3 and dx >= px * 0.9, "perunsword: the finisher (swing %d) moved the hero %.0f px forward (>= 0.9 × %.0f)" % [fin, dx, px])
	_ok(inv0 > 0.0, "perunsword: the dash gave i-frames (%.2f s)" % inv0)
	_ok((w[0] as Array).all(func(n: int) -> bool: return n > 0), "perunsword: every dummy on the dash path was cut %s" % [w[0]])
	_ok(p.position.x > (ds[2] as Enemy).position.x, "perunsword: the hero ended past the whole row (%.0f > %.0f)" % [p.position.x, (ds[2] as Enemy).position.x])

## Рогатина Громовника: hold after a swing 0.45 s, release: a 200 px piercing line.
func _thunderpike() -> void:
	var p := await _setup("thunderpike", X0 - 150.0, "kupala_s,perun_d")
	var cg := p.charged_row()
	await _frames(1, { "strike": true })
	await _frames(int(ceil(float(p._times()[0]) * 60.0)) + 2, { "strike": true })
	var charging := p.charging
	var xs := [70.0, 140.0, 205.0]
	var ds: Array = []
	for dx: float in xs:
		ds.append(_dummy(p.position.x + dx))
	var w := _watch(ds, [Hit.Kind.STRIKE])
	await _frames(int(ceil(float(cg.hold) * 60.0)) + 4, { "strike": true })
	var x_rel := p.position.x
	await _frames(1)
	var charged := p.charged_now
	var reach := p.strike_reach()
	await _frames(6)
	await _shot("thunderpike-hold_pierce.png")
	await _frames(20)
	var burn: float = (ds[2] as Enemy).status.burn
	_note("thunderpike hold: charging %s, charged %s, reach %.0f px, dummies at +%s from %.0f, hits %s, far dummy burn %.2f s" % [charging, charged, reach, xs, x_rel, w[0], burn])
	_ok(charging and charged, "thunderpike: holding the strike charged and the release fired the charged strike")
	_ok((w[0] as Array).all(func(n: int) -> bool: return n > 0), "thunderpike: the charged line pierced all three dummies %s (the last at +%.0f px)" % [w[0], xs[2]])
	_ok(reach >= 200.0, "thunderpike: the charged reach is %.0f px (>= 200)" % reach)

## Коса Мары: the third swing cuts behind first, then in front; the hero steps back.
func _marascythe() -> void:
	var p := await _setup("marascythe")
	await _swing(p)
	await _swing(p)
	var back := _dummy(p.position.x - 70.0)
	var front := _dummy(p.position.x + 40.0)
	var w := _watch([back, front], [Hit.Kind.STRIKE])
	var x0 := p.position.x
	await _frames(1, { "strike": true })
	var fin := p.combo
	var shot := false
	var min_x := x0
	for i in 30:
		await _frames(1)
		min_x = minf(min_x, p.position.x)
		if not shot and (w[1] as Array).size() == 2:
			shot = true
			await _shot("marascythe-reap.png")
	if not shot:
		await _shot("marascythe-reap.png")
	var order: Array = w[1]
	_note("marascythe reap: swing %d, hits back/front %s, first hit order %s, hero %.0f -> min %.0f" % [fin, w[0], order, x0, min_x])
	_ok(fin == 3 and order == [0, 1], "marascythe: the finisher hit the dummy behind first, then the one in front (%s)" % [order])
	_ok(x0 - min_x >= 40.0, "marascythe: the reap stepped the hero back %.0f px (fin back 60)" % (x0 - min_x))

## Вихрь-серпы: hold after a swing, release: a 1.2 s spin ticking every 0.15 s,
## enemies around pulled in at its end.
func _whirlsickles() -> void:
	var p := await _setup("whirlsickles")
	var cg := p.charged_row()
	await _frames(1, { "strike": true })
	await _frames(int(ceil(float(p._times()[0]) * 60.0)) + 2, { "strike": true })
	var near := _held_enemy("crawler", p.position.x + 50.0)
	var behind := _held_enemy("crawler", p.position.x - 50.0)
	var far_l := _held_enemy("crawler", p.position.x - 190.0)
	var far_r := _held_enemy("crawler", p.position.x + 200.0)
	var w := _watch([near, behind], [Hit.Kind.STRIKE])
	var dmg := [0.0]
	near.damaged.connect(func(_e: Enemy, amount: float, h: Hit) -> void:
		if h.kind == Hit.Kind.STRIKE: dmg[0] += amount)
	await _frames(int(ceil(float(cg.hold) * 60.0)) + 4, { "strike": true })
	await _frames(1)
	var spin0 := p.spin_t
	var d0 := [absf(far_l.position.x - p.position.x), absf(far_r.position.x - p.position.x)]
	await _frames(30)
	await _shot("whirlsickles-hold_spin.png")
	await _frames(int(ceil(float(cg.dur) * 60.0)) - 30 + 30)
	var d1 := [absf(far_l.position.x - p.position.x), absf(far_r.position.x - p.position.x)]
	var ticks := int(floorf(float(cg.dur) / float(cg.tick) + 0.001))
	_note("whirlsickles spin: spin_t at release %.2f s, hits front/back %s of %d ticks (front damage %.1f in all), far crawlers %.0f/%.0f -> %.0f/%.0f px from the hero" % [spin0, w[0], ticks, dmg[0], d0[0], d0[1], d1[0], d1[1]])
	_ok(spin0 > float(cg.dur) * 0.8, "whirlsickles: the release started a %.2f s spin" % spin0)
	_ok(int(w[0][0]) >= ticks - 2 and int(w[0][1]) >= ticks - 2, "whirlsickles: the spin hit both sides on its ticks %s (of %d)" % [w[0], ticks])
	_ok(d1[0] < d0[0] - 40.0 and d1[1] < d0[1] - 40.0, "whirlsickles: the spin's end pulled the far crawlers in up to the near ones (%.0f/%.0f -> %.0f/%.0f px)" % [d0[0], d0[1], d1[0], d1[1]])

## Молот-прыгун: a down strike from a jump falls into a slam with a 240 px quake
## and bounces the hero up (pogo 1.3).
func _jumphammer() -> void:
	var p := await _setup("jumphammer")
	var r := float((p.weapon.moves().quake as Dictionary).r)
	var xs := [-200.0, -110.0, 110.0, 200.0, 320.0]
	var es: Array = []
	for dx: float in xs:
		es.append(_held_enemy("crawler", X0 + dx))
	var w := _watch(es, [Hit.Kind.SLAM, Hit.Kind.STRIKE])
	await _frames(1, { "jump": true })
	await _frames(16, { "jump": true })
	await _frames(1, { "strike": true, "move_down": true })
	var dir := p.atk_dir
	var slam_at := -1
	var vy_after := 0.0
	for i in 90:
		await _frames(1, { "move_down": true })
		if p.slammed and slam_at < 0:
			slam_at = i
			vy_after = p.velocity.y
			await _frames(3)
			await _shot("jumphammer-down_slam.png")
			break
	if slam_at < 0:
		await _shot("jumphammer-down_slam.png")
	var y_floor := Tune.f("ground_y")
	var top := y_floor
	for i in 40:
		await _frames(1)
		top = minf(top, p.position.y)
	var inside: Array = []
	for i in xs.size():
		if absf(float(xs[i])) < r:
			inside.append(int(w[0][i]) > 0)
	var outside_hit := int(w[0][4]) > 0
	_note("jumphammer slam: dir %s, slammed at fall tick %d, vy after %.0f, bounce height %.0f px, hits at %s = %s (quake r %.0f)" % [dir, slam_at, vy_after, y_floor - top, xs, w[0], r])
	_ok(dir == "down" and slam_at >= 0, "jumphammer: the down strike fell into a ground slam")
	_ok(inside.all(func(b: bool) -> bool: return b) and not outside_hit, "jumphammer: the quake hit every crawler within %.0f px and not the one at +320 %s" % [r, w[0]])
	_ok(vy_after < 0.0 and y_floor - top > 40.0, "jumphammer: the slam bounced the hero up %.0f px (vy %.0f)" % [y_floor - top, vy_after])

## Ослоп: a slow two-swing combo with a high box (hits a flyer above the head)
## and a ×3.0 finisher knockback.
func _oslop() -> void:
	var kbs := {}
	for id: String in ["staff", "oslop"]:
		var p := await _setup(id)
		var bat := _held_enemy("bat", X0 + 75.0, 85.0)
		var cr := _held_enemy("crawler", X0 + 60.0)
		var w := _watch([bat, cr], [Hit.Kind.STRIKE])
		var n := (p._times() as Array).size()
		var x_cr := 0.0
		for i in n:
			cr.position.x = p.position.x + 60.0
			cr.kb = 0.0
			bat.position = Vector2(p.position.x + 75.0, Tune.f("ground_y") - 85.0)
			x_cr = cr.position.x
			await _frames(1, { "strike": true })
			var ticks := int(ceil(float(p._times()[i]) * 60.0))
			for k in ticks:
				await _frames(1)
				if id == "oslop" and i == n - 1 and k == int(ticks * 0.55):
					await _shot("oslop-high_combo.png")
			await _frames(3)
		await _frames(30)
		var pushed := cr.position.x - x_cr
		kbs[id] = pushed
		_note("%s combo: %d swings, %.2f s, hits bat/crawler %s, finisher pushed the crawler %.0f px" % [id, n, (p._times() as Array).reduce(func(a: float, b: float) -> float: return a + b, 0.0), w[0], pushed])
		if id == "oslop":
			_ok(n == 2, "oslop: the combo is 2 swings (%d)" % n)
			_ok(int(w[0][0]) == n, "oslop: the high box hit the bat 85 px above the floor on every swing %s" % [w[0]])
	_ok(float(kbs.oslop) > float(kbs.staff) * 1.15, "oslop: the finisher threw the crawler %.0f px vs the staff's %.0f px" % [kbs.oslop, kbs.staff])
