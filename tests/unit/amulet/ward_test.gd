## Ward «Оберег богов» (owner 2026-11-30: the darkness mechanic is gone): the
## ward radius under the room's Навь and Ash, its floor, enemy caps, the Flare's
## bonus on Навьи, and that nothing dims the screen any more.
extends GdUnitTestSuite

func test_radius_shrinks_with_navi_and_ash() -> void:
	assert_float(Ward.radius(400.0, 0.0, 0, 0.08, 1.0, 0.5)).is_equal(400.0)
	assert_float(Ward.radius(400.0, 0.15, 0, 0.08, 1.0, 0.5)).is_equal_approx(340.0, 0.001)
	assert_float(Ward.radius(400.0, 0.0, 2, 0.08, 1.0, 0.5)).is_equal_approx(336.0, 0.001)

func test_radius_never_below_the_floor() -> void:
	assert_float(Ward.radius(400.0, 1.0, 5, 0.08, 1.0, 0.5)).is_equal(200.0)
	assert_float(Ward.radius(400.0, -1.0, 0, 0.08, 1.0, 0.5)).is_equal(400.0)

func test_capped_takes_the_smallest_positive_cap() -> void:
	var caps: Array[float] = [0.0, 300.0, 250.0, -1.0]
	assert_float(Ward.capped(400.0, caps)).is_equal(250.0)
	var none: Array[float] = []
	assert_float(Ward.capped(400.0, none)).is_equal(400.0)

func test_flare_bonus_on_navi_not_bosses() -> void:
	var t := { "flare_nav_mult": 1.5 }
	assert_float(Flare.nav_mult(true, false, t)).is_equal(1.5)
	assert_float(Flare.nav_mult(true, true, t)).is_equal(1.0)
	assert_float(Flare.nav_mult(false, false, t)).is_equal(1.0)
	assert_float(Flare.nav_mult(true, false, {})).is_equal(1.0)

func test_shipped_tuning_has_the_ward_and_no_darkness() -> void:
	var w: Dictionary = Tune.data.get("ward", {})
	assert_bool(w.is_empty()).is_false()
	assert_float(float(w.navi_floor)).is_greater(0.0)
	assert_float(Tune.f("flare_nav_mult")).is_greater(1.0)
	for k: String in ["darkness", "darkness_max", "darkness_calm", "surface_dark_mult", "dark_tint_k", "darkness_color"]:
		assert_bool(Tune.data.has(k)).override_failure_message(k).is_false()

func test_ward_draws_nothing_without_a_world() -> void:
	var w: Ward = auto_free(Ward.new())
	w._ready()
	assert_int(w.z_index).is_equal(Ward.Z)
	assert_float(w.ring_k).is_equal(0.0)
