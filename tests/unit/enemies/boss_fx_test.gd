## BossFx: phase spans and frame picks of the painted boss effects (FX_ORDER.md).
extends GdUnitTestSuite

const ROW: Dictionary = { "frames": 10, "phases": [["fall", 3], ["hit", 4], ["end", 3]] }

func test_span_finds_each_phase_in_order() -> void:
	assert_that(BossFx.span(ROW, "fall")).is_equal(Vector2i(0, 3))
	assert_that(BossFx.span(ROW, "hit")).is_equal(Vector2i(3, 4))
	assert_that(BossFx.span(ROW, "end")).is_equal(Vector2i(7, 3))

func test_span_of_unknown_or_empty_phase_is_the_whole_strip() -> void:
	assert_that(BossFx.span(ROW, "")).is_equal(Vector2i(0, 10))
	assert_that(BossFx.span(ROW, "nope")).is_equal(Vector2i(0, 10))

func test_frame_k_stays_inside_its_phase() -> void:
	assert_int(BossFx.frame_k(ROW, "hit", 0.0)).is_equal(3)
	assert_int(BossFx.frame_k(ROW, "hit", 1.0)).is_equal(6)
	assert_int(BossFx.frame_k(ROW, "hit", 2.0)).is_equal(6)

func test_frame_loop_wraps_inside_its_phase() -> void:
	assert_int(BossFx.frame_loop(ROW, "end", 0.0, 10.0)).is_equal(7)
	assert_int(BossFx.frame_loop(ROW, "end", 0.35, 10.0)).is_equal(7)
	assert_int(BossFx.frame_loop(ROW, "end", 0.25, 10.0)).is_equal(9)

func test_every_registered_strip_loads_with_its_frame_count() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BossFx.JSON_PATH))
	var n := 0
	for boss: String in d:
		if boss.begins_with("_"):
			continue
		for fx_name: String in d[boss]:
			var r := BossFx.row(boss, fx_name)
			var tex := BossFx.texture(r)
			assert_object(tex).is_not_null()
			var cell: Array = r.cell
			assert_int(tex.get_width()).is_equal(int(cell[0]) * int(r.frames))
			var sum := 0
			for pair: Array in r.phases:
				sum += int(pair[1])
			assert_bool(sum == 0 or sum == int(r.frames)).is_true()
			n += 1
	assert_int(n).is_greater(20)

func test_envelope_pops_settles_and_dissolves() -> void:
	# Arrange / Act
	var start := BossFx.envelope(0.0)
	var peak := BossFx.envelope(0.25)
	var mid := BossFx.envelope(0.55)
	var late := BossFx.envelope(0.8)
	var end := BossFx.envelope(1.0)
	# Assert: starts small and solid, overshoots, settles to 1, then fades to nothing
	assert_float(start.x).is_equal_approx(0.8, 0.001)
	assert_float(start.y).is_equal(1.0)
	assert_float(peak.x).is_greater(1.0)
	assert_float(mid.x).is_equal_approx(1.0, 0.001)
	assert_float(mid.y).is_equal(1.0)
	assert_float(late.y).is_between(0.05, 0.95)
	assert_float(end.y).is_equal_approx(0.0, 0.001)

func test_every_impact_row_names_a_known_kind_and_a_size() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BossFx.JSON_PATH))
	var n := 0
	for boss: String in d:
		if boss.begins_with("_"):
			continue
		for fx_name: String in d[boss]:
			var imp: Dictionary = (d[boss][fx_name] as Dictionary).get("impact", {})
			if imp.is_empty():
				continue
			n += 1
			assert_bool(String(imp.get("kind", "")) in ["fire", "ice", "dark", "water", "dust", "bone"]).is_true()
			assert_float(float(imp.get("size", 0.0))).is_greater(0.0)
	assert_int(n).is_greater(10)

func test_shot_height_never_below_the_rule_minimum() -> void:
	var cfg := { "min_h": 80.0 }
	assert_float(BossFx.shot_height(56.0, cfg)).is_equal(80.0)
	assert_float(BossFx.shot_height(120.0, cfg)).is_equal(120.0)

func test_trail_points_run_back_along_the_flight_and_none_when_still() -> void:
	var pts := BossFx.trail_points(Vector2(100, 50), Vector2(200, 0), 3, 0.05)
	assert_int(pts.size()).is_equal(3)
	assert_vector(pts[0]).is_equal(Vector2(90, 50))
	assert_vector(pts[2]).is_equal(Vector2(70, 50))
	assert_int(BossFx.trail_points(Vector2(100, 50), Vector2.ZERO, 3, 0.05).size()).is_equal(0)
