## Movement and per-body strikes (fix-plan P1-15): vertical hit boxes per body,
## the double jump numbers.
extends GdUnitTestSuite

const AT := Vector2(500, 600)

func test_default_up_and_down_boxes_are_unchanged() -> void:
	assert_object(Player.vertical_box("up", "", AT, 1, 100.0)).is_equal(Rect2(486, 436, 80, 168))
	assert_object(Player.vertical_box("down", "", AT, 1, 100.0)).is_equal(Rect2(460, 580, 80, 120))

func test_spear_poke_is_narrower_and_taller_than_default() -> void:
	var d := Player.vertical_box("up", "", AT, 1, 100.0)
	var p := Player.vertical_box("up", "poke", AT, 1, 100.0)
	assert_float(p.size.x).is_less(d.size.x)
	assert_float(p.position.y).is_less(d.position.y)

func test_spear_dive_reaches_forward_on_the_facing_side() -> void:
	var r := Player.vertical_box("down", "dive", AT, 1, 100.0)
	var l := Player.vertical_box("down", "dive", AT, -1, 100.0)
	assert_float(r.position.x).is_greater_equal(AT.x)
	assert_float(l.end.x).is_less_equal(AT.x)

func test_hammer_slam_and_staff_sweep_are_wide() -> void:
	assert_float(Player.vertical_box("down", "slam", AT, 1, 100.0).size.x).is_equal(140.0)
	assert_float(Player.vertical_box("up", "sweep", AT, 1, 100.0).size.x).is_equal(180.0)

func test_bodies_name_known_vertical_modes() -> void:
	var ok_down := ["pogo", "dive", "slam"]
	var ok_up := ["poke", "sweep"]
	var bodies := Tune.table("weapon_bodies")
	for id: String in bodies:
		if id.begins_with("_"):
			continue
		assert_bool(String(bodies[id].get("down", "pogo")) in ok_down).is_true()
		if bodies[id].has("up"):
			assert_bool(String(bodies[id].up) in ok_up).is_true()
	assert_str(String(bodies.spear.down)).is_equal("dive")
	assert_str(String(bodies.hammer.down)).is_equal("slam")

func test_double_jump_is_on_and_lower_than_the_first() -> void:
	assert_int(int(Tune.f("air_jumps"))).is_equal(1)
	assert_float(Tune.f("air_jump_mult")).is_less(1.0)
	# the second jump alone rises at least 2 cells (a ledge the first jump missed)
	var rise := pow(Tune.f("jump_speed") * Tune.f("air_jump_mult"), 2) / (2.0 * Tune.f("gravity"))
	assert_float(rise).is_greater(2.0 * Tune.f("cell"))
