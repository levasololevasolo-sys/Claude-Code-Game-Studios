## Надлом (overhaul plan Б-1): BreakMeter and its Enemy hookup.
extends GdUnitTestSuite

func _tune() -> Dictionary:
	return { "break": {
		"parry": 0.35, "wall": 0.2, "slam": 0.15, "limb": 0.25, "flare_strong": 0.4, "flare": 0.15,
		"flare_strong_at": 1.5, "strike": 0.02, "projectile": 0.05, "nick": 0.1,
		"broken_time": 2.0, "broken_mult": 1.5, "stagger": 0.6, "idle_delay": 3.0, "decay": 0.1,
		"kinds": ["knight"] } }

func test_carries_bosses_elites_and_listed_kinds_only() -> void:
	assert_bool(BreakMeter.carries(true, "", "kikimora", _tune())).is_true()
	assert_bool(BreakMeter.carries(false, "blast", "crawler", _tune())).is_true()
	assert_bool(BreakMeter.carries(false, "", "knight", _tune())).is_true()
	assert_bool(BreakMeter.carries(false, "", "crawler", _tune())).is_false()

func test_fill_per_hit_kind() -> void:
	var m := BreakMeter.make(_tune())
	assert_float(m.fill_for(Hit.Kind.WALL)).is_equal(0.2)
	assert_float(m.fill_for(Hit.Kind.SLAM)).is_equal(0.15)
	assert_float(m.fill_for(Hit.Kind.STRIKE)).is_equal(0.02)
	assert_float(m.fill_for(Hit.Kind.PROJECTILE, 1.0, true)).is_equal(0.25)
	assert_float(m.fill_for(Hit.Kind.TICK)).is_equal(0.0)

func test_strong_flare_fills_more_than_a_plain_one() -> void:
	var m := BreakMeter.make(_tune())
	assert_float(m.fill_for(Hit.Kind.FLARE, 1.5)).is_equal(0.4)
	assert_float(m.fill_for(Hit.Kind.FLARE, 1.0)).is_equal(0.15)

func test_three_parries_fill_it_on_the_third() -> void:
	var m := BreakMeter.make(_tune())
	assert_bool(m.add(0.35)).is_false()
	assert_bool(m.add(0.35)).is_false()
	assert_bool(m.add(0.35)).is_true()
	assert_float(m.fill).is_equal(0.0)

func test_broken_state_multiplies_damage_and_runs_out() -> void:
	var m := BreakMeter.make(_tune())
	m.open()
	assert_float(m.mult()).is_equal(1.5)
	assert_bool(m.add(1.0)).is_false()
	m.tick(2.1)
	assert_bool(m.broken()).is_false()
	assert_float(m.mult()).is_equal(1.0)

func test_idle_meter_drains_only_after_the_delay() -> void:
	var m := BreakMeter.make(_tune())
	m.add(0.5)
	m.tick(2.0)
	assert_float(m.fill).is_equal_approx(0.5, 0.0001)
	m.tick(2.0)
	assert_float(m.fill).is_less(0.5)

func test_elite_breaks_after_three_parries_and_its_kill_is_a_finish() -> void:
	var e := auto_free(EnemyRoster.make("crawler")) as Enemy
	e.mark = "blast"
	add_child(e)
	var finished: Array = []
	var on_fin := func(x: Node2D) -> void: finished.append(x)
	Events.break_finished.connect(on_fin)
	for i in 3:
		e.parried(e.position.x - 50.0)
	assert_bool(e.break_meter().broken()).is_true()
	e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, e.position.x - 50.0, 0.0))
	Events.break_finished.disconnect(on_fin)
	assert_int(finished.size()).is_equal(1)

func test_ordinary_enemy_has_no_meter() -> void:
	var e := auto_free(EnemyRoster.make("crawler")) as Enemy
	add_child(e)
	assert_object(e.break_meter()).is_null()
