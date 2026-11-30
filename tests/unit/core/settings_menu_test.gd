## GameSettings values of the full settings menu (design/ux/settings.md):
## strength sliders, post-processing passes, display, pad, hints; the
## settings.cfg round trip, the migration of format-1 toggles, clamping,
## per-tab resets and the pure helpers.
extends GdUnitTestSuite

const TABLE := {
	"reduce_motion_shake": 0.3,
	"resolutions": ["1280x720", "1920x1080", "2560x1440", "bad", "100x100"],
}

func _s() -> GameSettings:
	return auto_free(GameSettings.new())

func _trip(s: GameSettings) -> GameSettings:
	var cfg := ConfigFile.new()
	cfg.parse(s.to_config().encode_to_text())
	var r := _s()
	r.from_config(cfg)
	return r

func test_defaults() -> void:
	var s := _s()
	assert_float(s.shake_amount).is_equal(1.0)
	assert_float(s.flash_amount).is_equal(1.0)
	assert_float(s.hitstop).is_equal(1.0)
	assert_float(s.deadzone).is_equal_approx(0.3, 0.001)
	assert_float(s.vibration).is_equal(1.0)
	assert_bool(s.post_bloom and s.post_grade and s.post_vignette and s.post_grain).is_true()
	assert_bool(s.tutorial and s.prompts and s.hurt_edge and s.bg_audio).is_true()
	assert_bool(s.show_fps).is_false()
	assert_int(s.window_mode).is_equal(0)
	assert_object(s.resolution).is_equal(GameSettings.DEFAULT_RES)
	assert_array(GameSettings.BUSES).contains(["Master", "Music", "SFX", "Amb", "UI"])
	assert_array(GameSettings.BUSES).not_contains(["Theme"])

func test_every_new_value_round_trips() -> void:
	var s := _s()
	s.shake_amount = 0.4
	s.flash_amount = 0.6
	s.hitstop = 0.7
	s.hurt_edge = false
	s.tutorial = false
	s.prompts = false
	s.bg_audio = false
	s.deadzone = 0.15
	s.vibration = 0.5
	s.post_bloom = false
	s.post_grain = false
	s.brightness = 1.2
	s.show_fps = true
	s.window_mode = 1
	s.resolution = Vector2i(2560, 1440)
	s.fps_cap = 240
	s.volumes["Amb"] = 0.35
	var r := _trip(s)
	assert_float(r.shake_amount).is_equal_approx(0.4, 0.001)
	assert_float(r.flash_amount).is_equal_approx(0.6, 0.001)
	assert_float(r.hitstop).is_equal_approx(0.7, 0.001)
	assert_bool(r.hurt_edge or r.tutorial or r.prompts or r.bg_audio).is_false()
	assert_float(r.deadzone).is_equal_approx(0.15, 0.001)
	assert_float(r.vibration).is_equal_approx(0.5, 0.001)
	assert_bool(r.post_bloom or r.post_grain).is_false()
	assert_bool(r.post_grade and r.post_vignette).is_true()
	assert_float(r.brightness).is_equal_approx(1.2, 0.001)
	assert_bool(r.show_fps).is_true()
	assert_int(r.window_mode).is_equal(1)
	assert_object(r.resolution).is_equal(Vector2i(2560, 1440))
	assert_int(r.fps_cap).is_equal(240)
	assert_float(float(r.volumes.Amb)).is_equal_approx(0.35, 0.001)

func test_format_1_toggles_migrate() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("screen", "shake", false)
	cfg.set_value("screen", "flash", false)
	cfg.set_value("display", "fullscreen", true)
	var r := _s()
	r.from_config(cfg)
	assert_float(r.shake_amount).is_equal(0.0)
	assert_float(r.flash_amount).is_equal_approx(GameSettings.flash_min(), 0.001)
	assert_int(r.window_mode).is_equal(1)

func test_broken_values_are_clamped() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("screen", "shake_k", 9.0)
	cfg.set_value("screen", "flash_k", -1.0)
	cfg.set_value("screen", "hitstop_k", 0.0)
	cfg.set_value("pad", "deadzone", 2.0)
	cfg.set_value("pad", "vibration", -3.0)
	cfg.set_value("post", "brightness", 5.0)
	cfg.set_value("display", "window_mode", 7)
	cfg.set_value("display", "resolution", "huge")
	var r := _s()
	r.from_config(cfg)
	assert_float(r.shake_amount).is_equal(1.0)
	assert_float(r.flash_amount).is_equal_approx(GameSettings.flash_min(), 0.001)
	assert_float(r.hitstop).is_equal(0.5)
	assert_float(r.deadzone).is_equal_approx(0.6, 0.001)
	assert_float(r.vibration).is_equal(0.0)
	assert_float(r.brightness).is_equal_approx(1.3, 0.001)
	assert_int(r.window_mode).is_equal(GameSettings.WINDOW_MODES.size() - 1)
	assert_object(r.resolution).is_equal(GameSettings.DEFAULT_RES)

func test_apply_copies_to_the_static_flags() -> void:
	var s := _s()
	s.shake_amount = 0.0
	s.flash_amount = 0.5
	s.hitstop = 0.6
	s.prompts = false
	s.post_vignette = false
	s.apply()
	assert_bool(GameSettings.shake_on).is_false()
	assert_float(GameSettings.flash_k).is_equal_approx(0.5, 0.001)
	assert_bool(GameSettings.flash_on).is_false()
	assert_float(GameSettings.hitstop_k).is_equal_approx(0.6, 0.001)
	assert_str(GameSettings.prompt("E — взять")).is_equal("")
	assert_bool(GameSettings.post_vignette_on).is_false()
	s.reset_all()
	s.apply()
	assert_bool(GameSettings.shake_on and GameSettings.prompts_on and GameSettings.post_vignette_on).is_true()

func test_shake_mult_folds_the_strength() -> void:
	assert_float(GameSettings.shake_mult(false, TABLE, 0.5)).is_equal_approx(0.5, 0.001)
	assert_float(GameSettings.shake_mult(true, TABLE, 0.5)).is_equal_approx(0.15, 0.001)
	assert_float(GameSettings.shake_mult(false, TABLE, 0.0)).is_equal(0.0)

func test_tab_resets_touch_only_their_tab() -> void:
	var s := _s()
	s.volumes["Music"] = 0.2
	s.post_bloom = false
	s.shake_amount = 0.3
	s.text_scale = 1.5
	s.deadzone = 0.5
	s.reset_graphics()
	assert_bool(s.post_bloom).is_true()
	assert_float(float(s.volumes.Music)).is_equal_approx(0.2, 0.001)
	s.reset_sound()
	assert_float(float(s.volumes.Music)).is_equal(1.0)
	assert_float(s.shake_amount).is_equal_approx(0.3, 0.001)
	s.reset_effects()
	assert_float(s.shake_amount).is_equal(1.0)
	assert_float(s.text_scale).is_equal(1.5)
	s.reset_access()
	assert_float(s.text_scale).is_equal(1.0)
	s.reset_pad()
	assert_float(s.deadzone).is_equal_approx(0.3, 0.001)

func test_resolutions_fit_the_screen_and_parse() -> void:
	assert_object(GameSettings.parse_res("1920x1080", Vector2i.ZERO)).is_equal(Vector2i(1920, 1080))
	assert_object(GameSettings.parse_res("x", Vector2i(1, 1))).is_equal(Vector2i(1, 1))
	var fit := GameSettings.resolutions_for(TABLE, Vector2i(1920, 1080))
	assert_array(fit).is_equal([Vector2i(1280, 720), Vector2i(1920, 1080)])
	assert_int(GameSettings.resolutions_for(TABLE, Vector2i.ZERO).size()).is_equal(3)
	assert_int(GameSettings.resolutions_for({ "resolutions": ["9999x9999"] }, Vector2i(800, 600)).size()).is_equal(1)

func test_rumble_scales_and_clamps() -> void:
	var row := { "weak": 0.5, "strong": 0.8 }
	assert_object(GameSettings.rumble_of(row, 0.5)).is_equal(Vector2(0.25, 0.4))
	assert_object(GameSettings.rumble_of(row, 0.0)).is_equal(Vector2.ZERO)
	assert_object(GameSettings.rumble_of({ "weak": 2.0 }, 1.0)).is_equal(Vector2(1.0, 0.0))

func test_deadzone_reaches_the_input_map() -> void:
	var s := _s()
	s.deadzone = 0.45
	s.apply_input()
	assert_float(InputMap.action_get_deadzone("move_left")).is_equal_approx(0.45, 0.001)
	s.deadzone = 0.3
	s.apply_input()

func test_post_strengths_follow_the_toggles() -> void:
	var base := { "glow": 0.7, "tone": 0.18, "sat": 0.9, "vignette": 0.3, "grain": 0.04 }
	var on := PostFx.strengths(base, true, true, true, true, 1.0)
	assert_float(float(on.glow)).is_equal_approx(0.7, 0.001)
	assert_bool(PostFx.needed(on)).is_true()
	var off := PostFx.strengths(base, false, false, false, false, 1.0)
	assert_float(float(off.glow) + float(off.tone) + float(off.vignette) + float(off.grain)).is_equal(0.0)
	assert_float(float(off.sat)).is_equal(1.0)
	assert_bool(PostFx.needed(off)).is_false()
	assert_bool(PostFx.needed(PostFx.strengths(base, false, false, false, false, 1.1))).is_true()

func test_revert_text_counts_down() -> void:
	assert_str(SettingsScreen.revert_text(9.2)).contains("10")
	assert_str(SettingsScreen.revert_text(-1.0)).contains("0")
