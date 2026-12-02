## UX review 2026-11-29: prompts show the key and pad glyphs; the last-used device is bright.
extends GdUnitTestSuite

func test_pad_button_press_is_a_pad() -> void:
	var e := InputEventJoypadButton.new()
	e.pressed = true
	assert_int(InputGlyph.device_of(e)).is_equal(1)

func test_key_press_is_the_keyboard() -> void:
	var e := InputEventKey.new()
	e.pressed = true
	assert_int(InputGlyph.device_of(e)).is_equal(0)

func test_small_stick_drift_says_nothing() -> void:
	var e := InputEventJoypadMotion.new()
	e.axis_value = 0.2
	assert_int(InputGlyph.device_of(e)).is_equal(-1)

func test_pushed_stick_is_a_pad() -> void:
	var e := InputEventJoypadMotion.new()
	e.axis_value = -0.8
	assert_int(InputGlyph.device_of(e)).is_equal(1)

func test_mouse_motion_says_nothing() -> void:
	assert_int(InputGlyph.device_of(InputEventMouseMotion.new())).is_equal(-1)

func test_prompt_is_wider_than_its_text() -> void:
	var f: Font = ThemeDB.fallback_font
	var tw := f.get_string_size("дальше", HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	assert_float(InputGlyph.prompt_w("E", "A", "дальше", 26)).is_greater(tw + 26.0 * 2.0)
