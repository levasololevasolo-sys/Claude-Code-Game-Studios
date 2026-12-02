## The painted сорока hint (LevelFeatures.soroka_frame): her loop of sheet
## frames at SOROKA_FPS stays inside the sheet and starts standing.
extends GdUnitTestSuite

func test_loop_starts_standing() -> void:
	assert_int(LevelFeatures.soroka_frame(0.0)).is_equal(0)

func test_every_frame_of_the_loop_is_on_the_sheet() -> void:
	for f: int in LevelFeatures.SOROKA_LOOP:
		assert_bool(f >= 0 and f < LevelFeatures.SOROKA_N).is_true()

func test_loop_wraps_after_one_cycle() -> void:
	var cycle := LevelFeatures.SOROKA_LOOP.size() / LevelFeatures.SOROKA_FPS
	assert_int(LevelFeatures.soroka_frame(cycle + 0.01)).is_equal(LevelFeatures.soroka_frame(0.01))

func test_negative_time_is_the_first_frame() -> void:
	assert_int(LevelFeatures.soroka_frame(-3.0)).is_equal(0)
