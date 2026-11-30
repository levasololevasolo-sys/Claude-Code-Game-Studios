## DO-02: the build stamp reads build_info.json and never crashes on a bad file.
extends GdUnitTestSuite

func after_test() -> void:
	Loc.set_lang("ru")
	BuildInfo.reset()

func test_missing_file_is_dev() -> void:
	var d := BuildInfo.read("user://no_such_build_info.json")
	assert_str(d.version).is_equal("dev")
	assert_str(d.sha).is_equal("dev")

func test_broken_json_is_dev() -> void:
	var d := BuildInfo.parse("{ not json")
	assert_str(d.version).is_equal("dev")
	assert_str(d.sha).is_equal("dev")
	assert_str(BuildInfo.parse("[1,2]").sha).is_equal("dev")

func test_correct_file_fields_are_read() -> void:
	var d := BuildInfo.parse('{"version":"0.1.0","sha":"052edd13","date":"2026-11-30T10:00:00Z","godot":"4.7.1"}')
	assert_str(d.version).is_equal("0.1.0")
	assert_str(d.sha).is_equal("052edd13")
	assert_str(d.date).is_equal("2026-11-30T10:00:00Z")
	assert_str(d.godot).is_equal("4.7.1")

func test_empty_field_is_dev() -> void:
	assert_str(BuildInfo.parse('{"version":"0.1.0","sha":""}').sha).is_equal("dev")

func test_label_text_ru_and_en() -> void:
	var d := BuildInfo.parse('{"version":"0.1.0","sha":"052edd13"}')
	assert_str(BuildInfo.label_text("ru", d)).is_equal("Сборка 0.1.0 · 052edd13")
	assert_str(BuildInfo.label_text("en", d)).is_equal("Build 0.1.0 · 052edd13")
	assert_str(Loc.lang).is_equal("ru")

func test_en_label_fits_24_chars_with_a_sha() -> void:
	var d := BuildInfo.parse('{"version":"0.1.0","sha":"052edd13"}')
	assert_int(BuildInfo.label_text("en", d).length()).is_less_equal(24)

func test_log_line() -> void:
	var d := BuildInfo.parse('{"version":"0.1.0","sha":"052edd13","date":"2026-11-30","godot":"4.7.1"}')
	assert_str(BuildInfo.log_line(d)).is_equal("[build] 0.1.0 052edd13 2026-11-30 godot 4.7.1")

func test_repository_file_is_the_dev_stamp() -> void:
	var d := BuildInfo.read()
	assert_str(d.sha).is_equal("dev")
	assert_str(d.version).is_equal("0.1.0")

func test_label_sits_bottom_right_and_ignores_the_mouse() -> void:
	var host := auto_free(Control.new()) as Control
	host.size = Vector2(1920, 1080)
	add_child(host)
	var l := BuildInfo.add_label(host)
	assert_float(l.anchor_left).is_equal(1.0)
	assert_float(l.anchor_top).is_equal(1.0)
	assert_int(l.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	assert_float(l.get_theme_color("font_color").a).is_equal_approx(0.6, 0.001)
