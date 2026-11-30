## Audit 2026-11-30, dead and doubled sound rows: the main menu no longer plays
## ui_move / ui_confirm itself (Audio's focus and button hooks already do, so
## each move and press sounded twice), and reward_take, a row nothing played,
## sounds when the Узел гибели is taken back.
extends GdUnitTestSuite

const AudioScript := preload("res://src/core/audio.gd")

func _src(path: String) -> String:
	return FileAccess.get_file_as_string(path)

func test_main_menu_leaves_focus_and_press_sounds_to_audio() -> void:
	var menu := _src("res://src/ui/main_menu.gd")
	assert_bool(menu.contains("&\"ui_move\"")).override_failure_message("main menu still plays ui_move").is_false()
	assert_bool(menu.contains("&\"ui_confirm\"")).override_failure_message("main menu still plays ui_confirm").is_false()
	var au := _src("res://src/core/audio.gd")
	assert_bool(au.contains("gui_focus_changed.connect")).is_true()
	assert_bool(au.contains("&\"ui_confirm_gold\"")).is_true()

func test_reward_take_is_played_by_the_soul_knot() -> void:
	var cfg := AudioScript.load_config(AudioScript.CONFIG_PATH)
	assert_bool((cfg.get("sounds", {}) as Dictionary).has("reward_take")).is_true()
	var au := _src("res://src/core/audio.gd")
	assert_bool(au.contains("\"SoulKnot\"") and au.contains("&\"reward_take\"")).is_true()
	var k: SoulKnot = auto_free(SoulKnot.new())
	assert_bool(k.has_signal("picked")).is_true()
