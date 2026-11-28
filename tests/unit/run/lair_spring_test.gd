## The spring (родник) before the lair heals once (bot review 2026-11-28: it was a
## glowing prop that did nothing; heroes met the boss at a median 34 of 100 hp).
extends GdUnitTestSuite

func test_spring_heal_gives_share_of_max() -> void:
	# Bylina heal multiplier is 1.0
	assert_float(RunDirector.spring_heal(100.0, 20.0, 0.3)).is_equal(30.0)

func test_spring_heal_never_overfills() -> void:
	assert_float(RunDirector.spring_heal(100.0, 90.0, 0.3)).is_equal(10.0)

func test_spring_heal_at_full_is_zero() -> void:
	assert_float(RunDirector.spring_heal(100.0, 100.0, 0.3)).is_equal(0.0)

func test_spring_near_inside_reach() -> void:
	assert_bool(LevelFlow.spring_near(Vector2(1030, 800), Vector2(1000, 800), 60.0)).is_true()

func test_spring_near_too_far_or_other_floor() -> void:
	assert_bool(LevelFlow.spring_near(Vector2(1100, 800), Vector2(1000, 800), 60.0)).is_false()
	assert_bool(LevelFlow.spring_near(Vector2(1000, 1000), Vector2(1000, 800), 60.0)).is_false()

func test_tuning_has_spring_heal() -> void:
	assert_float(float((Tune.data.get("level", {}) as Dictionary).get("spring_heal", -1.0))).is_greater(0.0)
