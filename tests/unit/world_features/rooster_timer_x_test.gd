## UX-1 follow-up: «До третьих петухов» keeps clear of the weapon panel at 150 %
## text (RoosterHut.timer_x).
extends GdUnitTestSuite

func test_centre_when_panel_is_far() -> void:
	assert_float(RoosterHut.timer_x(960.0, 400.0, 500.0)).is_equal(960.0)

func test_pushed_right_past_a_wide_panel() -> void:
	var x := RoosterHut.timer_x(960.0, 500.0, 780.0)
	assert_float(x - 250.0).is_equal(780.0 + RoosterHut.TIMER_GAP)

func test_no_panel_keeps_centre() -> void:
	assert_float(RoosterHut.timer_x(960.0, 600.0, 0.0)).is_equal(960.0)
	assert_float(RoosterHut.panel_right(null)).is_equal(0.0)
