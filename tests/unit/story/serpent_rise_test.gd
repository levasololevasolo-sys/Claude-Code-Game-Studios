## Б6: the Змей rises frame by frame with the scene's share, then sways.
extends GdUnitTestSuite

func test_rise_share_picks_the_rising_frames() -> void:
	assert_int(SerpentRise.frame(0.0, 0.0, 3.0)).is_equal(0)
	assert_int(SerpentRise.frame(0.3, 0.0, 3.0)).is_equal(1)
	assert_int(SerpentRise.frame(0.99, 0.0, 3.0)).is_equal(SerpentRise.RISE - 1)

func test_risen_serpent_loops_the_sway_frames() -> void:
	var seen := {}
	for i in 12:
		var f := SerpentRise.frame(1.0, i * 0.1, 3.0)
		assert_int(f).is_between(SerpentRise.RISE, SerpentRise.FRAMES - 1)
		seen[f] = true
	assert_int(seen.size()).is_equal(SerpentRise.FRAMES - SerpentRise.RISE)

func test_painted_strip_is_shipped_on_the_cell_grid() -> void:
	var tex := SerpentRise.texture()
	assert_object(tex).is_not_null()
	assert_int(tex.get_width()).is_equal(int(SerpentRise.CELL.x) * SerpentRise.FRAMES)
	assert_int(tex.get_height()).is_equal(int(SerpentRise.CELL.y))
