## «До третьих петухов» (redesign-plan У-9): RoosterHut pure rules and data.
extends GdUnitTestSuite

const CFG: Dictionary = { "deadline_base": 150.0, "deadline_per_tier": 15.0, "deadline_min": 150.0, "deadline_max": 210.0, "udal_mult": 2.0, "udal_time": 6.0 }

func test_deadline_grows_by_tier_inside_two_thirty_to_three_thirty() -> void:
	assert_float(RoosterHut.deadline_for(1, CFG)).is_equal(150.0)
	assert_float(RoosterHut.deadline_for(3, CFG)).is_equal(180.0)
	assert_float(RoosterHut.deadline_for(9, CFG)).is_equal(210.0)

func test_tuning_deadlines_stay_in_the_plan_window() -> void:
	var c: Dictionary = Tune.data.rooster
	for tier in range(1, 6):
		assert_float(RoosterHut.deadline_for(tier, c)).is_between(150.0, 210.0)

func test_three_crows_at_thirds_of_the_deadline() -> void:
	assert_int(RoosterHut.crows_due(0.0, 180.0)).is_equal(0)
	assert_int(RoosterHut.crows_due(59.9, 180.0)).is_equal(0)
	assert_int(RoosterHut.crows_due(60.0, 180.0)).is_equal(1)
	assert_int(RoosterHut.crows_due(120.0, 180.0)).is_equal(2)
	assert_int(RoosterHut.crows_due(180.0, 180.0)).is_equal(3)
	assert_int(RoosterHut.crows_due(999.0, 180.0)).is_equal(3)

func test_in_time_only_before_the_third_crow() -> void:
	assert_bool(RoosterHut.is_in_time(179.9, 180.0)).is_true()
	assert_bool(RoosterHut.is_in_time(180.0, 180.0)).is_false()

func test_udal_doubles_for_a_while_after_a_crow() -> void:
	assert_float(RoosterHut.udal_mult(-1.0, CFG)).is_equal(1.0)
	assert_float(RoosterHut.udal_mult(0.0, CFG)).is_equal(2.0)
	assert_float(RoosterHut.udal_mult(5.9, CFG)).is_equal(2.0)
	assert_float(RoosterHut.udal_mult(6.0, CFG)).is_equal(1.0)

func test_clock_reads_minutes_and_seconds() -> void:
	assert_str(RoosterHut.clock(134.2)).is_equal("2:15")
	assert_str(RoosterHut.clock(-3.0)).is_equal("0:00")
