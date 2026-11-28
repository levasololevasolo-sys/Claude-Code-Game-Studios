## Death dissolve of ordinary enemies (fix-plan P2-6): Enemy.dissolve_k.
extends GdUnitTestSuite

func test_starts_at_zero_and_ends_at_one() -> void:
	assert_float(Enemy.dissolve_k(0.0, 0.5)).is_equal_approx(0.0, 0.0001)
	assert_float(Enemy.dissolve_k(0.5, 0.5)).is_equal_approx(1.0, 0.0001)

func test_is_clamped_past_the_end() -> void:
	assert_float(Enemy.dissolve_k(3.0, 0.5)).is_equal_approx(1.0, 0.0001)

func test_holds_early_then_burns_fast() -> void:
	assert_float(Enemy.dissolve_k(0.1, 1.0)).is_less(0.1)
	assert_float(Enemy.dissolve_k(0.5, 1.0)).is_equal_approx(0.5, 0.0001)

func test_zero_duration_is_done() -> void:
	assert_float(Enemy.dissolve_k(0.0, 0.0)).is_equal_approx(1.0, 0.0001)

func test_killed_enemy_leaves_the_group_and_is_freed_after_the_dissolve() -> void:
	var e := auto_free(EnemyRoster.make("crawler")) as Enemy
	add_child(e)
	e.add_to_group("enemies")
	e.dead = true
	e._dead_tick(0.01)
	assert_bool(e.is_in_group("enemies")).is_false()
	assert_bool(e.is_queued_for_deletion()).is_false()
	e._dead_tick(Tune.f("death_dissolve"))
	assert_bool(e.is_queued_for_deletion()).is_true()
