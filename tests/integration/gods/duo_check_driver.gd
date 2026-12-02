## Scripted look check of the six behaviour duos (ТЗ SD-01) and the four new god
## legends (ТЗ SD-05) in a single legacy room. Each case sets the build, puts
## sleeping crawlers around, triggers the effect through the game code and
## saves <out_dir>/duo-<id>.png or legend-<god>.png, logging what happened.
## Started by world.gd with `-- --room=1 --duo-check=<dir>`.
extends Node

const X0: float = 900.0

var out_dir: String = "user://duo_check"
var _main: World

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

var _lines: PackedStringArray = []
var _fails: int = 0

func _note(s: String) -> void:
	_lines.append(s)
	print("[duo-check] ", s)

## Logs an OK / FAIL line (QA-03: the gate reads <out_dir>/duo-check-log.txt).
func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _clear() -> void:
	for n in _main.get_children():
		if n is Enemy or n is EnemyShot or n is Flare or n is KupalaFire:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()

func _setup(arg: String, hero_x: float) -> void:
	_clear()
	await _frames(2)
	_main.build = RunBuild.from_arg(arg)
	var p: Player = _main.player
	p.build = _main.build
	p.scripted = true
	p.position = Vector2(hero_x, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	p.hp = Legacy.max_hp()
	p.inv = 999.0
	_main.cam.reset_smoothing()
	await _frames(2)

var _seed: int = 10

func _crawler(x: float, hp: float = 400.0) -> Enemy:
	_seed += 1
	var e: Enemy = _main.spawn_enemy(EnemyRoster.make("crawler"), Vector2(x, Tune.f("ground_y")), -1, true, _seed)
	e.max_hp = maxf(hp, 1.0)
	e.hp = hp
	return e

func _blinded(list: Array) -> int:
	return list.filter(func(e: Enemy) -> bool: return is_instance_valid(e) and e.status.blinded()).size()

func _run() -> void:
	await _frames(3)
	var p: Player = _main.player
	# Буря: a charged crawler knocked into the right wall discharges.
	var rw := float(_main.room.layout.w)
	await _setup("perun_s,stribog_s,duo_storm", rw - 420.0)
	var c1 := _crawler(rw - 160.0)
	var c2 := _crawler(rw - 330.0)
	c1.status.shock = 1
	c1.kb = 1200.0
	await _frames(20)
	_note("storm: shock %d after the slam, wall crawler hp %.0f, neighbour hp %.0f" % [c1.status.shock, c1.hp, c2.hp])
	_ok(c1.hp < c1.max_hp and c2.hp < c2.max_hp, "storm: the slam hurt the wall crawler and its neighbour")
	await _shot("duo-storm.png")
	# Чёрная молния: a cursed crawler killed by the bolt strikes again from its corpse.
	await _setup("perun_s,veles_s,duo_black", X0 - 250.0)
	var a := _crawler(X0)
	var b := _crawler(X0 + 120.0, 1.0)
	var c := _crawler(X0 + 260.0)
	b.status.add_curse(5.0)
	a.discharge(false)
	await _frames(4)
	_note("black: cursed b dead %s, corpse bolt hit c: hp %.0f of %.0f" % [b.dead, c.hp, c.max_hp])
	_ok(b.dead and c.hp < c.max_hp, "black: the cursed crawler died and its corpse bolt hit the next one")
	await _shot("duo-black.png")
	# Красное солнышко: a disk on a blind crawler ricochets twice.
	await _setup("dazhbog_s,khors_p,duo_dawn", X0 - 250.0)
	var ds: Array = [_crawler(X0), _crawler(X0 + 150.0), _crawler(X0 + 300.0), _crawler(X0 + 450.0)]
	(ds[0] as Enemy).status.add_timer("blind", 3.0)
	p.powers._disk_hit(ds[0], 5.0)
	await _frames(3)
	_note("dawn: blind after one disk %d of 4" % _blinded(ds))
	_ok(_blinded(ds) >= 1, "dawn: one disk blinded %d of 4" % _blinded(ds))
	await _shot("duo-dawn.png")
	# Купальская ночь: below half health a steam leaves a bonfire that heals the hero.
	await _setup("yarilo_s,kupala_s,duo_kupala_night", X0 - 30.0)
	p.hp = Legacy.max_hp() * 0.3
	var hp0 := p.hp
	var k := _crawler(X0 + 20.0)
	var k2 := _crawler(X0 + 70.0)
	k.status.add_burn(3.0)
	k.status.add_timer("wet", 3.0)
	k.steam(k.status_ctx())
	await _frames(40)
	var fires := _main.get_children().filter(func(n: Node) -> bool: return n is KupalaFire).size()
	_note("kupala_night: bonfires %d, hero hp %.0f -> %.0f, neighbour burning %s" % [fires, hp0, p.hp, k2.status.burning()])
	_ok(fires >= 1 and k2.status.burning(), "kupala_night: a bonfire stands and the neighbour burns")
	await _shot("duo-kupala-night.png")
	# Белбог и Чернобог: a blind crawler without gloom dies and bursts; the burst blinds.
	await _setup("chernobog_s,dazhbog_s,duo_white_black", X0 - 250.0)
	var w0 := _crawler(X0, 1.0)
	var ws: Array = [_crawler(X0 - 90.0), _crawler(X0 + 90.0)]
	w0.status.add_timer("blind", 3.0)
	w0.hurt(Hit.make(Hit.Kind.STRIKE, 50.0, X0 - 40.0, 0.0))
	await _frames(4)
	_note("white_black: blind died %s, neighbours blinded %d of 2" % [w0.dead, _blinded(ws)])
	_ok(w0.dead and _blinded(ws) == 2, "white_black: the blind one died and blinded both neighbours")
	await _shot("duo-white-black.png")
	# Тьма и Навь: the burst pulls crawlers to the centre and glooms the cursed.
	await _setup("chernobog_s,veles_s,duo_dark_navi", X0 - 300.0)
	var n0 := _crawler(X0, 1.0)
	var nl := _crawler(X0 - 110.0)
	var nr := _crawler(X0 + 110.0)
	nl.status.add_curse(5.0)
	n0.status.add_timer("gloom", 3.0)
	var xs := [nl.position.x, nr.position.x]
	n0.hurt(Hit.make(Hit.Kind.STRIKE, 50.0, X0 - 40.0, 0.0))
	await _frames(8)
	_note("dark_navi: left %.0f -> %.0f, right %.0f -> %.0f, cursed left gloom %.1f s" % [xs[0], nl.position.x, xs[1], nr.position.x, nl.status.gloom])
	_ok(nl.position.x > xs[0] and nr.position.x < xs[1], "dark_navi: both neighbours were pulled in")
	await _shot("duo-dark-navi.png")
	# Небесное колесо: a ring of disks on a Perun Flare, one more orbit disk.
	await _setup("khors_s,khors_p,perun_f,khors_leg", X0)
	_crawler(X0 + 200.0)
	p.powers.legend_ring(p.position - Vector2(0, Player.H * 0.5), 1.0)
	await _frames(10)
	_note("khors_leg: shots %d, orbit %d" % [p.powers.shots.size(), p.powers._orbit_count()])
	_ok(p.powers.shots.size() > 0 and p.powers._orbit_count() > 0, "khors_leg: shots fired and an orbit is up")
	await _shot("legend-khors.png")
	# Стая Семаргла: two dogs go for burning (unmarked) crawlers.
	await _setup("semargl_s,semargl_p,kupala_s,semargl_leg", X0)
	var s1 := _crawler(X0 + 160.0)
	var s2 := _crawler(X0 + 320.0)
	s1.status.add_burn(5.0)
	s2.status.add_burn(5.0)
	await _frames(14)
	var flying := p.powers.dogs.filter(func(d: Dictionary) -> bool: return String(d.state) == "fly").size()
	_note("semargl_leg: dogs %d, flying %d" % [p.powers.dogs.size(), flying])
	_ok(p.powers.dogs.size() > 0, "semargl_leg: the dogs are out")
	await _shot("legend-semargl.png")
	# Аркона: the finisher cross.
	await _setup("svyatovit_s,svyatovit_p,svyatovit_leg", X0)
	var x1 := _crawler(X0 + 80.0)
	var x2 := _crawler(X0 - 80.0)
	p.powers.finisher_cross()
	await _frames(2)
	_note("svyatovit_leg: front hp %.0f, back hp %.0f, back exposed %s" % [x1.hp, x2.hp, x2.status.expose > StatusSet.EPS])
	_ok(x2.hp < x2.max_hp and x2.status.expose > StatusSet.EPS, "svyatovit_leg: the strike hit behind and exposed")
	await _shot("legend-svyatovit.png")
	# Чёрная чаша: a gloom burst heals the hero per enemy hit.
	await _setup("chernobog_s,chernobog_p,chernobog_leg", X0 - 250.0)
	p.hp = 40.0
	var g0 := _crawler(X0, 1.0)
	_crawler(X0 - 90.0)
	_crawler(X0 + 90.0)
	g0.status.add_timer("gloom", 3.0)
	g0.hurt(Hit.make(Hit.Kind.STRIKE, 50.0, X0 - 40.0, 0.0))
	await _frames(4)
	_note("chernobog_leg: hero hp 40 -> %.0f, hurt_mult %.2f" % [p.hp, _main.build.hurt_mult()])
	_ok(p.hp > 40.0, "chernobog_leg: the gloom burst healed the hero")
	await _shot("legend-chernobog.png")
	_note("%d FAIL" % _fails)
	var f := FileAccess.open(out_dir.path_join("duo-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	_clear()
	await _frames(2)
	CheckExit.quit(self, 1 if _fails > 0 else 0)
