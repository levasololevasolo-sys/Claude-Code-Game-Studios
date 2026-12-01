extends GdUnitTestSuite

## LevelArt.underside: the ragged rock cone drawn under floating rock.

func test_underside_starts_and_ends_at_the_shape_bottom_corners() -> void:
	# Arrange
	var r := Rect2i(4, 2, 2, 5)
	# Act
	var pts := LevelArt.underside(r, 40.0, 7)
	# Assert
	assert_float(pts[0].x).is_equal(160.0)
	assert_float(pts[pts.size() - 1].x).is_equal(240.0)
	assert_float(pts[0].y).is_equal(278.0)

func test_underside_tapers_below_the_shape_within_its_width() -> void:
	var r := Rect2i(4, 2, 3, 2)
	var pts := LevelArt.underside(r, 40.0, 11)
	var deepest := 0.0
	for p: Vector2 in pts:
		assert_bool(p.x >= 160.0 - 12.0 and p.x <= 280.0 + 12.0).is_true()
		deepest = maxf(deepest, p.y)
	# depth = 0.8 x 120 px wide = 96 px under the bottom at y 160
	assert_float(deepest).is_equal_approx(256.0, 0.01)

func test_underside_is_deterministic_by_seed() -> void:
	var r := Rect2i(1, 1, 2, 3)
	assert_array(Array(LevelArt.underside(r, 40.0, 3))).is_equal(Array(LevelArt.underside(r, 40.0, 3)))
