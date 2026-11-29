## UX-7 (ux-designer ТЗ) / BUG-0006: door plates are wide enough, stay inside the
## 64 px safe zone and do not overlap.
extends GdUnitTestSuite

const SCREEN: Vector2 = Vector2(1920, 1080)

func test_plate_is_at_least_min_width() -> void:
	var sz := Door.plate_size([100.0, 80.0] as Array[float], [20.0, 30.0] as Array[float])
	assert_float(sz.x).is_equal(Door.PLATE_MIN_W)
	assert_float(sz.y).is_equal(50.0 + Door.PAD.y * 2.0)
	sz = Door.plate_size([300.0] as Array[float], [30.0] as Array[float])
	assert_float(sz.x).is_equal(300.0 + Door.PAD.x * 2.0)

func test_door_at_the_edge_keeps_its_plate_in_the_safe_zone() -> void:
	var sz := Vector2(260, 90)
	var r := Door.plate_rect(20.0, 500.0, sz, SCREEN)
	assert_float(r.position.x).is_equal(Door.SAFE)
	r = Door.plate_rect(SCREEN.x - 20.0, 500.0, sz, SCREEN)
	assert_float(r.end.x).is_equal(SCREEN.x - Door.SAFE)
	r = Door.plate_rect(960.0, 30.0, sz, SCREEN)
	assert_float(r.position.y).is_equal(Door.SAFE)

func test_centre_plate_is_untouched() -> void:
	var r := Door.plate_rect(960.0, 500.0, Vector2(240, 90), SCREEN)
	assert_float(r.get_center().x).is_equal(960.0)
	assert_float(r.end.y).is_equal(500.0)

func test_overlapping_plates_stack_by_36() -> void:
	var a := Rect2(800, 400, 240, 90)
	var b := Rect2(900, 400, 240, 90)
	var c := Rect2(1400, 400, 240, 90)
	var dy := Door.separate([a, b, c] as Array[Rect2])
	assert_float(dy[0]).is_equal(0.0)
	assert_float(dy[1]).is_less(0.0)
	assert_float(fmod(absf(dy[1]), Door.STACK_STEP)).is_equal(0.0)
	assert_bool(Rect2(b.position + Vector2(0, dy[1]), b.size).intersects(a)).is_false()
	assert_float(dy[2]).is_equal(0.0)

func test_ui_state_hud_alpha() -> void:
	assert_float(UiState.hud_alpha(true)).is_equal(UiState.MODAL_HUD_ALPHA)
	assert_float(UiState.hud_alpha(false)).is_equal(1.0)
