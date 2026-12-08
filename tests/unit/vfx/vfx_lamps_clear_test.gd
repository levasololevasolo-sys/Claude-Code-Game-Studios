## Owner bug 2026-12-08: a glow stump (VfxLamps) stood right over a cave chest.
## A lamp keeps KEEP_OFF px off every chest foot on its floor.
extends GdUnitTestSuite

func test_a_lamp_off_any_chest_stays() -> void:
	var chests: Array[Vector2] = [Vector2(1000, 400)]
	assert_float(VfxLamps.clear_x(600.0, Vector3(0, 2000, 400), chests)).is_equal(600.0)

func test_a_lamp_on_a_chest_moves_clear_of_it() -> void:
	var chests: Array[Vector2] = [Vector2(1000, 400)]
	var x := VfxLamps.clear_x(1020.0, Vector3(0, 2000, 400), chests)
	assert_float(absf(x - 1000.0)).is_greater_equal(VfxLamps.KEEP_OFF)

func test_a_chest_on_another_floor_does_not_count() -> void:
	var chests: Array[Vector2] = [Vector2(1000, 800)]
	assert_float(VfxLamps.clear_x(1000.0, Vector3(0, 2000, 400), chests)).is_equal(1000.0)

func test_no_room_on_a_short_floor_drops_the_lamp() -> void:
	var chests: Array[Vector2] = [Vector2(1000, 400)]
	assert_float(VfxLamps.clear_x(1000.0, Vector3(900, 1100, 400), chests)).is_equal(-1.0)
