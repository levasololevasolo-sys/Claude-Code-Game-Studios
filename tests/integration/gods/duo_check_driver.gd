## Scripted look check of the six behaviour duos (ТЗ SD-01) and the four new god
## legends (ТЗ SD-05) in a single legacy room. Each case sets the build, puts
## sleeping crawlers around, triggers the effect through the game code and
## saves <out_dir>/duo-<id>.png or legend-<god>.png. SD-01 (r4 package 4): the
## start gift is closed and the tree must run before the first case; every case
## ends in OK / FAIL by the thresholds of ТЗ-SD-01; duo-check-log.txt ends with
## «DONE: N failed checks» and the exit code is 1 when N > 0.
## Started by world.gd with `-- --room=1 --duo-check=<dir>`.
extends Node

const X0: float = 900.0

var out_dir: String = "user://duo_check"
var _main: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[duo-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("duo-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	get_tree().quit(1 if _fails > 0 else 0)

## Rule 1: closes the start gift (a modal that pauses the tree) and makes sure
## the game runs. False (and a FAIL) when the tree stays paused.
func _unpause() -> bool:
	for i in 900:
		if _main.director and _main.room != null and _main.player != null and is_instance_valid(_main.player):
			break
		await get_tree().process_frame
	for i in 240:
		var sc: Variant = _main.director.screen if _main.director else null
		if sc is RuneOfferScreen:
			await _frames(5)
			(sc as RuneOfferScreen).take(0)
			await get_tree().process_frame
			continue
		if not get_tree().paused and i > 30:
			break
		await get_tree().process_frame
	return not get_tree().paused

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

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
	var ran: bool = await _unpause()
	_ok(ran, "tree runs after the start gift is closed (paused %s)" % get_tree().paused)
	if not ran:
		_finish()
		return
	var p: Player = _main.player
	# Буря: a charged crawler knocked into the right wall discharges.
	var rw := float(_main.room.layout.w)
	await _setup("perun_s,stribog_s,duo_storm", rw - 420.0)
	var c1 := _crawler(rw - 160.0)
	var c2 := _crawler(rw - 330.0)
	c1.status.shock = 1
	c1.kb = 1200.0
	await _frames(20)
	_ok(c1.status.shock == 0 and c2.hp < 400.0, "storm: shock %d after the slam, wall crawler hp %.0f, neighbour hp %.0f (< 400)" % [c1.status.shock, c1.hp, c2.hp])
	await _shot("duo-storm.png")
	# Чёрная молния: a cursed crawler killed by the bolt strikes again from its corpse.
	await _setup("perun_s,veles_s,duo_black", X0 - 250.0)
	var a := _crawler(X0)
	var b := _crawler(X0 + 120.0, 1.0)
	var c := _crawler(X0 + 260.0)
	b.status.add_curse(5.0)
	a.discharge(false)
	await _frames(4)
	_ok(b.dead and c.hp < c.max_hp, "black: cursed b dead %s, corpse bolt hit c: hp %.0f of %.0f" % [b.dead, c.hp, c.max_hp])
	await _shot("duo-black.png")
	# Красное солнышко: a disk on a blind crawler ricochets twice.
	await _setup("dazhbog_s,khors_p,duo_dawn", X0 - 250.0)
	var ds: Array = [_crawler(X0), _crawler(X0 + 150.0), _crawler(X0 + 300.0), _crawler(X0 + 450.0)]
	(ds[0] as Enemy).status.add_timer("blind", 3.0)
	p.powers._disk_hit(ds[0], 5.0)
	await _frames(3)
	_ok(_blinded(ds) >= 3, "dawn: blind after one disk %d of 4 (two ricochets: >= 3)" % _blinded(ds))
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
	var fires := 0
	for i in 40:
		await _frames(1)
		fires = maxi(fires, get_tree().root.find_children("*", "KupalaFire", true, false).size())
	_ok(fires >= 1 and p.hp > hp0, "kupala_night: bonfires %d, hero hp %.0f -> %.0f (healed), neighbour burning %s" % [fires, hp0, p.hp, k2.status.burning()])
	await _shot("duo-kupala-night.png")
	# Белбог и Чернобог: a blind crawler without gloom dies and bursts; the burst blinds.
	await _setup("chernobog_s,dazhbog_s,duo_white_black", X0 - 250.0)
	var w0 := _crawler(X0, 1.0)
	var ws: Array = [_crawler(X0 - 90.0), _crawler(X0 + 90.0)]
	w0.status.add_timer("blind", 3.0)
	w0.hurt(Hit.make(Hit.Kind.STRIKE, 50.0, X0 - 40.0, 0.0))
	await _frames(4)
	_ok(w0.dead and _blinded(ws) == 2, "white_black: blind died %s, neighbours blinded %d of 2" % [w0.dead, _blinded(ws)])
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
	_ok(absf(nl.position.x - xs[0]) >= 10.0 and absf(nr.position.x - xs[1]) >= 10.0 and nl.status.gloom > 0.0,
		"dark_navi: left %.0f -> %.0f, right %.0f -> %.0f (pulled >= 10 px), cursed left gloom %.1f s" % [xs[0], nl.position.x, xs[1], nr.position.x, nl.status.gloom])
	await _shot("duo-dark-navi.png")
	# Небесное колесо: a ring of disks on a Perun Flare, one more orbit disk.
	await _setup("khors_s,khors_p,perun_f,khors_leg", X0)
	_crawler(X0 + 200.0)
	var before := p.powers.shots.size()
	p.powers.legend_ring(p.position - Vector2(0, Player.H * 0.5), 1.0)
	var ring := p.powers.shots.size() - before
	await _frames(6)
	_ok(ring >= 1 and p.powers._orbit_count() >= 2, "khors_leg: ring disks %d, orbit %d" % [ring, p.powers._orbit_count()])
	await _shot("legend-khors.png")
	# Стая Семаргла: two dogs go for burning (unmarked) crawlers.
	await _setup("semargl_s,semargl_p,kupala_s,semargl_leg", X0)
	var s1 := _crawler(X0 + 160.0)
	var s2 := _crawler(X0 + 320.0)
	s1.status.add_burn(5.0)
	s2.status.add_burn(5.0)
	for i in 60:  # edge case 3: wait up to 60 frames for the second dog
		await _frames(1)
		if p.powers.dogs.size() >= 2:
			break
	var flying := p.powers.dogs.filter(func(d: Dictionary) -> bool: return String(d.state) == "fly").size()
	_ok(p.powers.dogs.size() == 2, "semargl_leg: dogs %d (2), flying %d" % [p.powers.dogs.size(), flying])
	await _shot("legend-semargl.png")
	# Аркона: the finisher cross.
	await _setup("svyatovit_s,svyatovit_p,svyatovit_leg", X0)
	var x1 := _crawler(X0 + 80.0)
	var x2 := _crawler(X0 - 80.0)
	p.powers.finisher_cross()
	await _frames(2)
	_ok(x1.hp < 400.0 and x2.hp < 400.0, "svyatovit_leg: front hp %.0f, back hp %.0f (< 400 both), back exposed %s" % [x1.hp, x2.hp, x2.status.expose > StatusSet.EPS])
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
	_ok(p.hp > 40.0, "chernobog_leg: hero hp 40 -> %.0f, hurt_mult %.2f" % [p.hp, _main.build.hurt_mult()])
	await _shot("legend-chernobog.png")
	_finish()
