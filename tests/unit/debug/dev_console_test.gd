## Developer console (overhaul plan Т-9): parsing and the commands that need
## no world.
extends GdUnitTestSuite

func test_parse_splits_words_and_drops_extra_spaces() -> void:
	var a := DevConsole.parse("  spawn   crawler  3 ")
	assert_array(Array(a)).is_equal(["spawn", "crawler", "3"])

func test_parse_empty_line_is_empty() -> void:
	assert_int(DevConsole.parse("   ").size()).is_equal(0)

func test_unknown_command_points_to_help() -> void:
	var dc := auto_free(DevConsole.new()) as DevConsole
	assert_str(dc.run("fly")).contains("help")

func test_help_lists_reload_and_spawn() -> void:
	var dc := auto_free(DevConsole.new()) as DevConsole
	assert_str(dc.run("help")).contains("reload").contains("spawn")

func test_reload_rereads_tuning() -> void:
	var dc := auto_free(DevConsole.new()) as DevConsole
	Tune.data["player_hp"] = -1.0
	dc.run("reload")
	assert_float(Tune.f("player_hp")).is_greater(0.0)
