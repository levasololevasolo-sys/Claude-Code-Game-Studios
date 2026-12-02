## Fair deaths (review P0-2): a walking body does not hurt by touch, a charge
## does; out of a world an enemy counts as on screen (shooters keep firing in tests).
extends GdUnitTestSuite

func _crawler(state: String) -> Enemy:
	var e: Enemy = auto_free(EnemyRoster.make("crawler"))
	e.setup()
	e.st = state
	return e

func test_walking_body_is_passive_touch() -> void:
	assert_bool(_crawler("walk").passive_touch()).is_true()

func test_charge_is_not_passive_touch() -> void:
	assert_bool(_crawler("charge").passive_touch()).is_false()

func test_idle_touch_multiplier_is_zero_by_default() -> void:
	assert_float(Tune.f("contact_idle_mult")).is_equal(0.0)

func test_enemy_outside_world_counts_as_in_view() -> void:
	assert_bool(_crawler("walk").in_view()).is_true()

func test_edge_point_clamps_to_the_side_of_an_offscreen_enemy() -> void:
	var r := Rect2(0, 0, 1920, 1080)
	var a := OffscreenWarn.edge_point(r, Vector2(2600, 540), 34.0)
	assert_float(a.x).is_equal(1920.0 - 34.0)
	assert_float(a.y).is_equal(540.0)
	assert_float(a.z).is_equal_approx(0.0, 0.001)
