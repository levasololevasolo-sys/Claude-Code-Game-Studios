## GameSettings accessibility and display values (redesign-plan И-10 basics,
## И-14): defaults, pure helpers, the settings.cfg round trip.
extends GdUnitTestSuite

const TABLE := {
	"profiles": [{ "id": "none" }, { "id": "deutan", "threat": "#ffd21f" }],
	"game_speed": { "min": 60, "max": 100, "step": 5 },
	"reduce_motion_shake": 0.3,
	"low_vfx": { "grass_every_mult": 2.5, "particles_cap": 1 },
}

func test_numbers_off_by_default() -> void:
	var s: GameSettings = auto_free(GameSettings.new())
	assert_bool(s.numbers).is_false()
	assert_bool(s.reduce_motion).is_false()
	assert_float(s.game_speed).is_equal(1.0)

func test_profile_overrides_the_pick() -> void:
	assert_object(GameSettings.threat_of(2, 0, TABLE)).is_equal(GameSettings.THREATS[2])
	assert_object(GameSettings.threat_of(2, 1, TABLE)).is_equal(Color("#ffd21f"))
	# an out-of-range profile falls back to the pick
	assert_object(GameSettings.threat_of(0, 9, TABLE)).is_equal(GameSettings.THREATS[0])

func test_speed_is_clamped_and_snapped() -> void:
	assert_float(GameSettings.clamp_speed(0.3, TABLE)).is_equal_approx(0.6, 0.001)
	assert_float(GameSettings.clamp_speed(1.4, TABLE)).is_equal_approx(1.0, 0.001)
	assert_float(GameSettings.clamp_speed(0.82, TABLE)).is_equal_approx(0.8, 0.001)

func test_shake_mult_and_particle_cap() -> void:
	assert_float(GameSettings.shake_mult(false, TABLE)).is_equal(1.0)
	assert_float(GameSettings.shake_mult(true, TABLE)).is_equal_approx(0.3, 0.001)
	assert_int(GameSettings.particles_of(2, false, TABLE)).is_equal(2)
	assert_int(GameSettings.particles_of(2, true, TABLE)).is_equal(1)
	assert_int(GameSettings.particles_of(0, true, TABLE)).is_equal(0)

func test_low_grass_spreads_tufts() -> void:
	var g := Vfx.low_grass({ "every": [20, 40], "h": [1, 2] }, TABLE)
	assert_float(float(g.every[0])).is_equal_approx(50.0, 0.001)
	assert_float(float(g.every[1])).is_equal_approx(100.0, 0.001)

func test_round_trip() -> void:
	var s: GameSettings = auto_free(GameSettings.new())
	s.numbers = true
	s.cb_profile = 1
	s.game_speed = 0.7
	s.reduce_motion = true
	s.hc_windups = true
	s.low_vfx = true
	s.window_mode = 2
	s.vsync = false
	s.fps_cap = 60
	var cfg := ConfigFile.new()
	cfg.parse(s.to_config().encode_to_text())
	var r: GameSettings = auto_free(GameSettings.new())
	r.from_config(cfg)
	assert_bool(r.numbers).is_true()
	assert_int(r.cb_profile).is_equal(1)
	assert_float(r.game_speed).is_equal_approx(0.7, 0.001)
	assert_bool(r.reduce_motion and r.hc_windups and r.low_vfx).is_true()
	assert_int(r.window_mode).is_equal(2)
	assert_bool(r.vsync).is_false()
	assert_int(r.fps_cap).is_equal(60)
