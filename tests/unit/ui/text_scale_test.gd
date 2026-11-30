## UX-1: the text scale — UiFont.px rounding, the allowed steps, the setting
## saved and read back, a broken value snapping to the nearest step.
extends GdUnitTestSuite

var _was: float

func before_test() -> void:
	_was = GameSettings.text_mult

func after_test() -> void:
	GameSettings.text_mult = _was

func test_px_at_rounds_base_times_scale() -> void:
	assert_int(UiFont.px_at(22, 1.0)).is_equal(22)
	assert_int(UiFont.px_at(22, 1.15)).is_equal(25)
	assert_int(UiFont.px_at(22, 1.3)).is_equal(29)
	assert_int(UiFont.px_at(22, 1.5)).is_equal(33)

func test_px_follows_the_applied_multiplier() -> void:
	GameSettings.text_mult = 1.5
	assert_int(UiFont.px(18)).is_equal(27)
	GameSettings.text_mult = 1.0
	assert_int(UiFont.px(18)).is_equal(18)

func test_clamp_snaps_to_the_four_steps() -> void:
	assert_float(GameSettings.clamp_text_scale(1.0)).is_equal(1.0)
	assert_float(GameSettings.clamp_text_scale(1.2)).is_equal(1.15)
	assert_float(GameSettings.clamp_text_scale(9.0)).is_equal(1.5)
	assert_float(GameSettings.clamp_text_scale(0.1)).is_equal(1.0)

func test_text_scale_round_trips_through_the_config() -> void:
	var s := GameSettings.new()
	s.text_scale = 1.3
	var cfg := s.to_config()
	var s2 := GameSettings.new()
	s2.from_config(cfg)
	assert_float(s2.text_scale).is_equal_approx(1.3, 0.001)
	s.free()
	s2.free()

func test_default_is_100_percent() -> void:
	var s := GameSettings.new()
	assert_float(s.text_scale).is_equal(1.0)
	s.free()

func test_fit_never_goes_under_the_floor() -> void:
	GameSettings.text_mult = 1.5
	var f := UiFont.get_font()
	var fs := UiFont.fit(f, "Очень длинное название руны, которое не влезет", 50.0, 34)
	assert_int(fs).is_equal(18)
	assert_int(UiFont.fit(f, "Да", 500.0, 34)).is_equal(51)
