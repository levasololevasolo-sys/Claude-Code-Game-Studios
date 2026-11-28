## M1 Б-5: traps hurt walking enemies in their active strip.
extends GdUnitTestSuite

func test_in_strip_takes_a_body_standing_on_the_strip() -> void:
	# Arrange: strip x 100..180 on floor y 500, reach 50, body half width 10
	# Act / Assert
	assert_bool(Trap.in_strip(140.0, 500.0, 10.0, 100.0, 80.0, 500.0, 50.0)).is_true()

func test_in_strip_misses_a_body_beside_the_strip() -> void:
	assert_bool(Trap.in_strip(200.0, 500.0, 10.0, 100.0, 80.0, 500.0, 50.0)).is_false()

func test_in_strip_misses_a_body_jumping_over_it() -> void:
	assert_bool(Trap.in_strip(140.0, 420.0, 10.0, 100.0, 80.0, 500.0, 50.0)).is_false()

func test_enemy_hit_is_stronger_than_the_hero_hit() -> void:
	# The knock-into-spikes play pays more than walking into them yourself.
	assert_float(Tune.f("trap_enemy_mult")).is_greater(1.0)
