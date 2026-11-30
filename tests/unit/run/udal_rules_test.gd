## Удаль (redesign-plan Б-6): the no-hit kill streak, its steps, the rooster
## ×2 window and the reset on a hit.
extends GdUnitTestSuite

const C := { "enabled": true, "steps": [5, 10, 20], "charge_hits": [2, 4, 8], "embers": [5, 12, 30] }

func test_steps_pay_once_each_at_5_10_20() -> void:
	var st := UdalRules.fresh()
	var paid: Array[int] = []
	for k in 20:
		paid.append_array(UdalRules.add_kill(st, 1.0, C))
	assert_array(paid).is_equal([0, 1, 2])
	assert_array(UdalRules.add_kill(st, 1.0, C)).is_empty()

func test_crow_window_counts_double() -> void:
	var st := UdalRules.fresh()
	for k in 2:
		UdalRules.add_kill(st, 2.0, C)
	assert_array(UdalRules.add_kill(st, 2.0, C)).is_equal([0])
	assert_float(float(st.n)).is_equal(6.0)

func test_hurt_resets_and_steps_can_pay_again() -> void:
	var st := UdalRules.fresh()
	for k in 5:
		UdalRules.add_kill(st, 1.0, C)
	UdalRules.hurt(st)
	assert_float(float(st.n)).is_equal(0.0)
	assert_str(UdalRules.hud(st, C, 1.0)).is_equal("")
	for k in 4:
		UdalRules.add_kill(st, 1.0, C)
	assert_array(UdalRules.add_kill(st, 1.0, C)).is_equal([0])

func test_rewards_and_hud_line() -> void:
	assert_float(UdalRules.charge_of(1, C, 10.0)).is_equal(40.0)
	assert_int(UdalRules.embers_of(2, C)).is_equal(30)
	assert_int(UdalRules.embers_of(9, C)).is_equal(0)
	var st := { "n": 7.0, "got": [0] }
	assert_str(UdalRules.hud(st, C, 1.0)).is_equal("Удаль 7/10")
	assert_str(UdalRules.hud(st, C, 2.0)).is_equal("Удаль 7/10 ×2")
	assert_str(UdalRules.hud({ "n": 25.0, "got": [0, 1, 2] }, C, 1.0)).is_equal("Удаль 25")

func test_shipped_tuning_has_the_plan_steps() -> void:
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var steps: Array = (UdalRules.cfg(t).steps as Array).map(func(v: Variant) -> int: return int(v))
	assert_array(steps).is_equal([5, 10, 20])

func test_off_by_default_counts_nothing_and_shows_nothing() -> void:
	var off := UdalRules.cfg({})
	var st := UdalRules.fresh()
	var paid: Array[int] = []
	for k in 20:
		paid.append_array(UdalRules.add_kill(st, 2.0, off))
	assert_array(paid).is_empty()
	assert_float(float(st.n)).is_equal(0.0)
	assert_str(UdalRules.hud({ "n": 7.0, "got": [0] }, off, 2.0)).is_equal("")

func test_shipped_tuning_has_udal_off() -> void:
	assert_bool(UdalRules.enabled(UdalRules.cfg(Tune.data))).is_false()
