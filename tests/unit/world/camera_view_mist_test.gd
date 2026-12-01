## Visual uplift (owner 2026-12-01, approved mock-up): the camera comes closer
## in rooms and stands a little further back in boss fights, and a mist veil
## rises from the floor in front of the painted backdrop.
extends GdUnitTestSuite

func test_rooms_use_the_closer_view_zoom() -> void:
	# Arrange: the tuning row the owner approved.
	var want := Tune.f("camera_view_zoom")
	# Act / Assert: no boss fight -> the room view zoom, closer than the art scale.
	assert_float(World.target_view_zoom(false)).is_equal_approx(want, 0.0001)
	assert_float(want).is_greater(1.0)

func test_boss_fight_stands_further_back_than_a_room() -> void:
	assert_float(World.target_view_zoom(true)).is_less(World.target_view_zoom(false))

func test_boss_fight_view_is_a_little_wider_than_the_old_camera() -> void:
	# «чуть дальше»: at most 25% wider than the pre-uplift view (zoom × 1.0).
	assert_float(World.target_view_zoom(true)).is_between(0.8, 1.0)

func test_no_enemies_is_no_boss_fight() -> void:
	assert_bool(World.boss_awake([])).is_false()

func test_mist_style_keys_override_the_global_ones() -> void:
	var cfg := Backdrop.mist_cfg({ "h": 560.0, "a": 0.58 }, { "a": 0.2 })
	assert_float(float(cfg.h)).is_equal_approx(560.0, 0.0001)
	assert_float(float(cfg.a)).is_equal_approx(0.2, 0.0001)

func test_mist_is_clear_at_the_top_and_dense_at_the_floor() -> void:
	var t := Backdrop.mist_texture(Color(0.3, 0.4, 0.7), 0.5)
	assert_float(t.gradient.sample(0.0).a).is_equal_approx(0.0, 0.001)
	assert_float(t.gradient.sample(1.0).a).is_equal_approx(0.5, 0.001)

func test_every_location_style_gets_mist() -> void:
	var cfg := Backdrop.mist_cfg(Tune.table("visuals").get("mist", {}), {})
	assert_float(float(cfg.get("a", 0.0))).is_greater(0.0)
