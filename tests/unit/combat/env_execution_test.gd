## «Казнь средой» (redesign plan СВ-3, Б-11): EnvExecution's pure parts and its table.
extends GdUnitTestSuite

const ORDER: Array = ["thorns", "fire", "bog"]

func test_strip_dist_is_zero_on_the_strip_and_grows_off_its_ends() -> void:
	assert_float(EnvExecution.strip_dist(Vector2(50, 400), 0.0, 100.0, 400.0)).is_equal(0.0)
	assert_float(EnvExecution.strip_dist(Vector2(130, 400), 0.0, 100.0, 400.0)).is_equal(30.0)
	assert_float(EnvExecution.strip_dist(Vector2(-40, 400), 0.0, 100.0, 400.0)).is_equal(40.0)
	assert_float(EnvExecution.strip_dist(Vector2(50, 370), 0.0, 100.0, 400.0)).is_equal(30.0)

func test_pick_takes_the_nearest_within_the_radius() -> void:
	var c := [{ "type": "fire", "d": 90.0 }, { "type": "thorns", "d": 60.0 }, { "type": "bog", "d": 200.0 }]
	assert_str(String(EnvExecution.pick(c, 120.0, ORDER).type)).is_equal("thorns")

func test_pick_returns_nothing_when_all_are_far() -> void:
	var c := [{ "type": "fire", "d": 121.0 }, { "type": "bog", "d": 400.0 }]
	assert_bool(EnvExecution.pick(c, 120.0, ORDER).is_empty()).is_true()
	assert_bool(EnvExecution.pick([], 120.0, ORDER).is_empty()).is_true()

func test_pick_breaks_ties_by_order() -> void:
	var c := [{ "type": "bog", "d": 40.0 }, { "type": "fire", "d": 40.0 }]
	assert_str(String(EnvExecution.pick(c, 120.0, ORDER).type)).is_equal("fire")

func test_pick_ignores_types_out_of_the_order() -> void:
	var c := [{ "type": "ice", "d": 1.0 }, { "type": "bog", "d": 100.0 }]
	assert_str(String(EnvExecution.pick(c, 120.0, ORDER).type)).is_equal("bog")

func test_bosses_and_ice_copies_are_not_executed() -> void:
	assert_bool(EnvExecution.eligible(false, false)).is_true()
	assert_bool(EnvExecution.eligible(true, false)).is_false()
	assert_bool(EnvExecution.eligible(false, true)).is_false()

func test_ember_mult_reads_the_drowned_meta() -> void:
	var o := RefCounted.new()
	assert_float(EnvExecution.ember_mult(o)).is_equal(1.0)
	o.set_meta("ember_mult", 2.0)
	assert_float(EnvExecution.ember_mult(o)).is_equal(2.0)
	assert_float(EnvExecution.ember_mult(null)).is_equal(1.0)

func test_table_has_the_three_types_and_the_120px_radius() -> void:
	var c := EnvExecution.config()
	assert_float(float(c.radius)).is_equal(120.0)
	for id: String in ORDER:
		var row: Dictionary = (c.types as Dictionary).get(id, {})
		assert_str(String(row.get("title", ""))).is_not_empty()
	assert_float(float(c.types.bog.ember_mult)).is_equal(2.0)

func test_try_execute_skips_an_enemy_outside_a_world() -> void:
	var e: Enemy = auto_free(Crawler.new())
	assert_str(EnvExecution.try_execute(e)).is_equal("")
