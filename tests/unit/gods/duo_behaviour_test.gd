## The six behaviour duos of ТЗ SD-01 (Буря, Чёрная молния, Красное солнышко,
## Купальская ночь, Белбог и Чернобог, Тьма и Навь): each one changes the shape
## of an effect, not a number. Rules: DuoRules; node code: Enemy, GodPowers,
## KupalaFire. Duo rows are read from the shipped runes.json.
extends GdUnitTestSuite

func _row(id: String) -> Dictionary:
	return Tune.table("runes")[id]

func _duos(ids: Array) -> Dictionary:
	var d := {}
	for id: String in ids:
		d[id] = _row(id)
	return d

## A status context with only `ids` as duos (Enemy._gloom_burst / _status_death).
func _ctx(ids: Array) -> Dictionary:
	return { "duos": _duos(ids), "mods": {}, "gloom_mult": 1.0, "shock_need": 3, "jumps_bonus": 0, "root_mult": 1.0 }

## A crawler with the fixture row at `x`, outside the tree.
func _enemy(x: float) -> Enemy:
	return auto_free(EnemyFixtures.make(Crawler.new(), EnemyFixtures.crawler(), 1, Vector2(x, 400))) as Enemy

## A shipped crawler at `x` inside the tree (in the "enemies" group, so bursts find it).
func _live(x: float) -> Enemy:
	var e := auto_free(EnemyRoster.make("crawler")) as Enemy
	add_child(e)
	e.position = Vector2(x, 400)
	return e

func test_storm_slam_discharges_charged_enemy() -> void:
	var e := _enemy(1000.0)
	var hp0 := e.hp
	e.status.shock = 1
	assert_bool(e.storm_slam(_ctx(["duo_storm"]))).is_true()
	assert_int(e.status.shock).is_equal(0)
	assert_float(e.hp).is_less(hp0)
	# No charge, or no duo: the slam stays a slam.
	var f := _enemy(1000.0)
	assert_bool(f.storm_slam(_ctx(["duo_storm"]))).is_false()
	f.status.shock = 2
	assert_bool(f.storm_slam(_ctx([]))).is_false()
	assert_int(f.status.shock).is_equal(2)
	assert_int(DuoRules.storm_slam_jumps(_duos(["duo_storm"]), 1)).is_equal(int(_row("duo_storm").jumps))

func test_black_corpse_bolt_depth_1() -> void:
	var d := _duos(["duo_black"])
	# A cursed enemy killed by the first bolt with 2 jumps still to go: 3 jumps from the corpse.
	assert_int(DuoRules.corpse_bolt_jumps(d, true, true, 0, 2)).is_equal(3)
	# corpse_depth 1: a corpse bolt's own kills let out no second corpse bolt.
	assert_int(int(_row("duo_black").corpse_depth)).is_equal(1)
	assert_int(DuoRules.corpse_bolt_jumps(d, true, true, 1, 2)).is_equal(-1)
	assert_int(DuoRules.corpse_bolt_jumps(d, false, true, 0, 2)).is_equal(-1)
	assert_int(DuoRules.corpse_bolt_jumps(d, true, false, 0, 2)).is_equal(-1)
	assert_int(DuoRules.corpse_bolt_jumps({}, true, true, 0, 2)).is_equal(-1)
	assert_float(DuoRules.corpse_k(d)).is_equal_approx(float(_row("duo_black").corpse_k), 0.0001)
	# In the room: the bolt kills cursed B, B's corpse bolt kills cursed C, and
	# C's death lets out nothing, so D is untouched.
	var a := _live(1000.0)
	var b := _live(1100.0)
	var c := _live(1250.0)
	var e := _live(1400.0)
	for x: Enemy in [b, c, e]:
		x.status.add_curse(5.0)
	b.hp = 1.0
	c.hp = 1.0
	a._bolt(a, a.center(), 1, _ctx(["duo_black"]), false, 1.0, 0, [])
	assert_bool(b.dead).is_true()
	assert_bool(c.dead).is_true()
	assert_float(e.hp).is_equal(e.max_hp)
	for x: Enemy in [b, c]:  # severed death parts with no world to fall into
		for part in x.orphan_parts:
			part.free()
		x.orphan_parts.clear()

func test_dawn_disk_bounces_twice_on_blind() -> void:
	var first := _enemy(1000.0)
	var pool: Array[Enemy] = [first, _enemy(1150.0), _enemy(1300.0), _enemy(1450.0)]
	first.status.add_timer("blind", 2.0)
	var hits: Array[Enemy] = []
	var hit_fn := func(e: Enemy) -> void:
		hits.append(e)
		e.status.add_timer("blind", Tune.f("blind_time") * float(_row("duo_dawn").blind))
	hit_fn.call(first)  # the disk's own hit
	GodPowers.disk_bounce(first, true, pool, _duos(["duo_dawn"]), hit_fn)
	assert_int(hits.size()).is_equal(3)
	assert_int(hits.filter(func(e: Enemy) -> bool: return e.status.blinded()).size()).is_equal(3)
	assert_bool(pool[3].status.blinded()).is_false()
	# A disk on a seeing enemy does not ricochet.
	assert_array(GodPowers.disk_bounce(pool[3], false, pool, _duos(["duo_dawn"]), func(_e: Enemy) -> void: pass)).is_empty()

func test_kupala_night_fire_only_below_half() -> void:
	var d := _duos(["duo_kupala_night"])
	assert_bool(DuoRules.night_fire(d, 49.0, 100.0)).is_true()
	assert_bool(DuoRules.night_fire(d, 50.0, 100.0)).is_false()
	assert_bool(DuoRules.night_fire(d, 90.0, 100.0)).is_false()
	assert_bool(DuoRules.night_fire({}, 10.0, 100.0)).is_false()

func test_kupala_night_heal_capped_per_room() -> void:
	var row := _row("duo_kupala_night")
	var fire: KupalaFire = auto_free(KupalaFire.make(null, Vector2.ZERO, row))
	assert_float(fire.heal_cap).is_equal(10.0)
	var room := 0.0
	for i in 30:  # 15 s standing in bonfires: 30 ticks of heal_tick
		room += DuoRules.capped_heal(fire.heal_tick, fire.heal_cap, room)
	assert_float(room).is_equal_approx(10.0, 0.0001)
	# A new room starts from zero again.
	assert_float(DuoRules.capped_heal(fire.heal_tick, fire.heal_cap, 0.0)).is_equal(float(row.heal_tick))

func test_white_black_blind_death_bursts_without_gloom() -> void:
	var d := _duos(["duo_white_black"])
	assert_bool(DuoRules.death_bursts(d, false, true, false, 0, 3)).is_true()
	assert_bool(DuoRules.death_bursts({}, false, true, false, 0, 3)).is_false()
	assert_bool(DuoRules.death_bursts(d, false, true, true, 0, 3)).is_false()
	assert_bool(DuoRules.death_bursts(d, false, true, false, 3, 3)).is_false()
	# In the room: a blind enemy without gloom dies, its neighbour takes the burst and goes blind.
	var a := _live(1000.0)
	var b := _live(1080.0)
	a.status.add_timer("blind", 2.0)
	var hp0 := b.hp
	a._status_death(_ctx(["duo_white_black"]))
	assert_float(b.hp).is_less(hp0)
	assert_bool(b.status.blinded()).is_true()

func test_dark_navi_pull_moves_enemies_toward_centre() -> void:
	var d := _duos(["duo_dark_navi"])
	assert_float(DuoRules.pull_kb(d, 500.0, 300.0)).is_equal(float(_row("duo_dark_navi").pull))
	assert_float(DuoRules.pull_kb(d, 500.0, 700.0)).is_equal(-float(_row("duo_dark_navi").pull))
	assert_float(DuoRules.pull_kb({}, 500.0, 300.0)).is_equal(0.0)
	var c := _live(1000.0)
	var right := _live(1090.0)
	var left := _live(910.0)
	left.status.add_curse(4.0)
	c._gloom_burst(_ctx(["duo_dark_navi"]), 0)
	assert_float(right.kb).is_less(0.0)
	assert_float(left.kb).is_greater(0.0)
	# The cursed one takes gloom: the chain of bursts goes on through it.
	assert_float(left.status.gloom).is_greater(0.0)
	assert_float(right.status.gloom).is_equal(0.0)

func test_no_white_black_mod_in_status_mult() -> void:
	var b := RunBuild.make()
	for id: String in ["chernobog_s", "dazhbog_d", "duo_white_black"]:
		b.take(id)
	assert_bool(b.damage_mods(false).has("white_black")).is_false()
	assert_bool(_row("duo_white_black").has("dmg_mult")).is_false()
	var view := { "x": 100.0, "face": 1, "weight": 1.0, "kb_scale": 1.0, "gloomed": true, "blind": true }
	var plain := Hit.make(Hit.Kind.STRIKE, 10.0, 0.0, 0.0)
	var old := Hit.make(Hit.Kind.STRIKE, 10.0, 0.0, 0.0)
	old.mods = { "white_black": 1.5 }
	assert_float(DamageRules.status_mult(old, view, Tune.data)).is_equal(DamageRules.status_mult(plain, view, Tune.data))
