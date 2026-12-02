## In-world labels (owner 2026-12-02): the MSDF font, the wooden board layout and
## the burnt-in colour of a door's lines (WorldText).
extends GdUnitTestSuite

func test_world_font_is_a_distance_field_copy() -> void:
	var f := WorldText.font() as FontFile
	assert_object(f).is_not_null()
	assert_bool(f.multichannel_signed_distance_field).is_true()
	# the widest outline must fit inside the field (range >= 2 x outline)
	assert_int(f.msdf_pixel_range).is_greater_equal(WorldText.OUTLINES[0] * 2)
	# the game's own text font stays a plain raster font for the HUD
	assert_bool((UiFont.get_font() as FontFile).multichannel_signed_distance_field).is_false()

func test_world_font_has_cyrillic() -> void:
	assert_bool(WorldText.font().has_char("Ж".unicode_at(0))).is_true()

func test_board_rect_wraps_text_with_padding() -> void:
	var r := WorldText.board_rect(100.0, -50.0, Vector2(200, 30))
	assert_float(r.size.x).is_equal(200.0 + WorldText.BOARD_PAD.x * 2.0)
	assert_float(r.end.y).is_equal(-50.0)
	assert_float(r.get_center().x).is_equal(100.0)

func test_board_rect_never_smaller_than_the_nine_slice() -> void:
	var r := WorldText.board_rect(0.0, 0.0, Vector2(4, 4))
	assert_bool(r.size.x >= WorldText.board_min().x and r.size.y >= WorldText.board_min().y).is_true()

func test_grey_line_burns_in_plain_ink() -> void:
	assert_that(WorldText.on_wood(Color(1, 1, 1, 0.5))).is_equal(Color(WorldText.CARVED, 0.5))

func test_coloured_line_stays_dark_on_wood() -> void:
	var c := WorldText.on_wood(Color("#4f8fe0"))
	assert_float(c.v).is_less(0.35)
	assert_float(c.a).is_equal(1.0)

func test_label_below_the_hud_band_stays_put() -> void:
	var xf := Transform2D(0.0, Vector2(2, 2), 0.0, Vector2(0, 100))
	assert_float(WorldText.push_below(xf, Vector2(0, 200), 250.0)).is_equal(0.0)

func test_label_in_the_hud_band_moves_down_by_local_units() -> void:
	# screen y = 100 + 2 * 20 = 140; 110 px short of the band = 55 local px at zoom 2
	var xf := Transform2D(0.0, Vector2(2, 2), 0.0, Vector2(0, 100))
	assert_float(WorldText.push_below(xf, Vector2(0, 20), 250.0)).is_equal(55.0)
