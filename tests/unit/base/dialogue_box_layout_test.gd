## DialogueBox layout (lobby + fonts fix 2026-11-30): the parchment starts right
## of the portrait frame, the name's room ends with the header tab, a choice
## box is tall enough for line, buttons and hint. Pure functions only.
extends GdUnitTestSuite

func test_without_a_portrait_the_panel_is_the_box() -> void:
	assert_object(DialogueBox.panel_for(DialogueBox.BOX, Rect2())).is_equal(DialogueBox.BOX)

func test_panel_starts_right_of_the_frame_art() -> void:
	var pr := Rect2(Vector2(DialogueBox.PORTRAIT.position.x, 650), DialogueBox.PORTRAIT.size)
	var pb := DialogueBox.panel_for(DialogueBox.BOX, pr)
	# the frame art is drawn 14 px outside the portrait rect
	assert_float(pb.position.x).is_greater_equal(pr.end.x + 14.0)
	assert_float(pb.end.x).is_equal(DialogueBox.BOX.end.x)
	assert_float(pb.position.y).is_equal(DialogueBox.BOX.position.y)

func test_frame_stays_on_screen_and_inside_the_box_column() -> void:
	assert_float(DialogueBox.PORTRAIT.position.x - 14.0).is_greater_equal(DialogueBox.BOX.position.x - 14.0)
	assert_float(DialogueBox.PORTRAIT.size.x / DialogueBox.PORTRAIT.size.y).is_equal_approx(NpcPortrait.FRAME_ASPECT, 0.001)

func test_name_room_ends_before_the_tab_end() -> void:
	var w := 1400.0
	var tab_end := DialogueBox.ART_MARGIN + (DialogueBox.TAB_END_SRC - DialogueBox.ART_MARGIN) * (w - 2.0 * DialogueBox.ART_MARGIN) / (DialogueBox.ART_W - 2.0 * DialogueBox.ART_MARGIN)
	var room := DialogueBox.name_room(w, DialogueBox.NAME_X_PAPER)
	assert_float(DialogueBox.NAME_X_PAPER + room).is_less(tab_end)
	assert_float(room).is_greater(200.0)

func test_name_room_shrinks_with_a_narrower_panel_but_never_below_the_floor() -> void:
	assert_float(DialogueBox.name_room(1100.0, 178.0)).is_less(DialogueBox.name_room(1400.0, 178.0))
	assert_float(DialogueBox.name_room(200.0, 178.0)).is_equal(80.0)

func test_choice_box_holds_line_buttons_and_hint() -> void:
	var h := DialogueBox.choice_box_h(130.0, 84.0, 98.0)
	assert_float(h).is_greater_equal(90.0 + 130.0 + 14.0 + 84.0 + 98.0)
	assert_float(DialogueBox.choice_box_h(10.0, 10.0, 10.0)).is_equal(DialogueBox.BOX.size.y)

func test_text_inset_clears_the_painted_rim() -> void:
	assert_float(DialogueBox.TEXT_X).is_greater_equal(50.0)

func test_plain_box_grows_for_a_long_line_at_150() -> void:
	assert_float(DialogueBox.line_box_h(130.0, 50.0)).is_equal(DialogueBox.BOX.size.y)
	assert_float(DialogueBox.line_box_h(150.0, 64.0)).is_equal(90.0 + 150.0 + 64.0)
