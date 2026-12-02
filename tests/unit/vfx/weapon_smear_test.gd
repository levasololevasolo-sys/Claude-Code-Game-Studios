## WeaponSmear: the ribbon behind a swing (fix-plan P2-6).
extends GdUnitTestSuite

func test_ribbon_has_one_quad_per_pair() -> void:
	var dirs: Array = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
	var pts := WeaponSmear.ribbon(Vector2.ZERO, dirs, 10.0, 50.0)
	assert_int(pts.size()).is_equal(8)

func test_ribbon_corners_sit_on_inner_and_outer_radius() -> void:
	var pts := WeaponSmear.ribbon(Vector2(5, 5), [Vector2.RIGHT, Vector2.DOWN], 10.0, 50.0)
	assert_vector(pts[0]).is_equal(Vector2(15, 5))
	assert_vector(pts[1]).is_equal(Vector2(55, 5))
	assert_vector(pts[2]).is_equal(Vector2(5, 55))
	assert_vector(pts[3]).is_equal(Vector2(5, 15))

func test_single_direction_draws_nothing() -> void:
	assert_int(WeaponSmear.ribbon(Vector2.ZERO, [Vector2.RIGHT], 1.0, 2.0).size()).is_equal(0)

func test_fade_is_faint_on_the_weapon_top_behind_it_zero_at_the_tail() -> void:
	assert_float(WeaponSmear.fade(0, 5, 0.6, 0.5)).is_equal_approx(0.3, 0.0001)
	assert_float(WeaponSmear.fade(1, 5, 0.6, 0.5)).is_equal_approx(0.6, 0.0001)
	assert_float(WeaponSmear.fade(5, 5, 0.6, 0.5)).is_equal_approx(0.0, 0.0001)
