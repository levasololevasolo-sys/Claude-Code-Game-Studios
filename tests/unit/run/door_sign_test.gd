## Door sign (route pass 2026-11-30): the sign draws above the over-everything layer (Ward.Z) and
## wraps a line wider than Door.SIGN_W instead of running into the next door.
extends GdUnitTestSuite

func test_sign_z_is_above_the_ward_layer() -> void:
	assert_int(Door.SIGN_Z).is_greater(Ward.Z)

func test_wrap_keeps_short_line_whole() -> void:
	# Arrange
	var font: Font = ThemeDB.fallback_font
	# Act
	var out := Door.wrap(font, "Дальше: Тёмный бор", 15, Door.SIGN_W)
	# Assert
	assert_int(out.size()).is_equal(1)
	assert_str(out[0]).is_equal("Дальше: Тёмный бор")

func test_wrap_splits_long_line_within_width() -> void:
	# Arrange
	var font: Font = ThemeDB.fallback_font
	var text := "На заставу с добычей (E дважды) и ещё немного слов сверху"
	# Act
	var out := Door.wrap(font, text, 15, Door.SIGN_W)
	# Assert: several lines, each within the box, no word lost
	assert_int(out.size()).is_greater(1)
	for l in out:
		assert_float(font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x).is_less_equal(Door.SIGN_W)
	assert_str(" ".join(out)).is_equal(text)

func test_wrap_empty_text_gives_one_empty_line() -> void:
	assert_int(Door.wrap(ThemeDB.fallback_font, "", 15, Door.SIGN_W).size()).is_equal(1)
