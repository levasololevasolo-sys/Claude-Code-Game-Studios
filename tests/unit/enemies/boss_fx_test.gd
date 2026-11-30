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
