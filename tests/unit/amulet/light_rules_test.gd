## «Свет — это правило» (status/tz creative-director CD-1, CD-2, CD-3, CD-7):
## the shipped radii and depth of darkness, the Flare light wave, the wind-up
## glow, «Глубина тьмы» and the unseen-hit rule (LightRules, AmuletRules).
extends GdUnitTestSuite

const WAVE := { "windup_r": 0.7, "r_room": 1400.0, "rise": 0.12, "hold": 0.6, "fall": 1.2, "dk_mult": 0.15,
	"pulse_amp": 0.06, "pulse_hz": 1.2 }

# ---------------- CD-1: radii and depth (shipped data) ----------------

func test_shipped_radii_are_210_375_540_600() -> void:
	var t := Tune.data
	assert_float(AmuletRules.light_min(t)).is_equal(185.0)
	assert_float(AmuletRules.light_radius(0.0, t)).is_equal_approx(210.0, 0.5)
	assert_float(AmuletRules.light_radius(50.0, t)).is_equal_approx(375.0, 0.5)
	assert_float(AmuletRules.light_radius(100.0, t)).is_equal_approx(540.0, 0.5)
	assert_float(AmuletRules.light_radius(150.0, t)).is_equal_approx(600.0, 0.5)

func test_empty_amulet_lights_a_third_of_the_screen_width() -> void:
	# camera_zoom 1.5 at 1920 px shows 1280 px of the world.
	var seen := 1920.0 / float(Tune.data.get("camera_zoom", 1.5))
	assert_float(2.0 * AmuletRules.light_radius(0.0, Tune.data) / seen).is_less(0.35)

func test_lamp_shape_core_is_full_light() -> void:
	var t := Tune.data
	var r := 210.0
	assert_float(AmuletRules.light_at(0.3 * r, r, t.light_full_frac, t.light_mid_frac, t.light_mid_level)).is_equal(1.0)
	assert_float(AmuletRules.light_at(0.7 * r, r, t.light_full_frac, t.light_mid_frac, t.light_mid_level)).is_equal_approx(0.8, 0.001)

func test_every_location_keeps_at_most_30_percent_outside_light() -> void:
	var locs := Tune.table("locations")
	var k := Tune.f("dark_tint_k")
	for id: String in locs:
		if id.begins_with("_"):
			continue
		var row: Dictionary = locs[id]
		var v: Dictionary = World.visuals_for({}, row.get("look", {}))
		var tint := LightRules.tint_k(Color(String(v.get("dark_tint", "#05080b"))), k)
		var keep := LightRules.keep_outside(float(row.darkness), tint, LightRules.night_hue(v.get("night_hue", [])))
		assert_float(keep).override_failure_message("location %s keeps %.2f" % [id, keep]).is_less_equal(0.30)

func test_location_darkness_is_the_rule_values() -> void:
	var locs := Tune.table("locations")
	var want := { "1": 0.78, "2": 0.84, "3": 0.82, "4": 0.84, "5": 0.88 }
	for id: String in want:
		assert_float(float((locs[id] as Dictionary).darkness)).is_equal_approx(float(want[id]), 0.001)

func test_dark_mutator_is_gone_and_novolunie_dims_the_light_base() -> void:
	var muts: Dictionary = Tune.table("mutators").get("mutators", {})
	assert_bool(muts.has("dark")).is_false()
	assert_bool(RoomMutators.IDS.has("dark")).is_false()
	var nov: Dictionary = {}
	for o: Dictionary in Tune.table("omens").get("omens", []):
		if String(o.get("id", "")) == "novolunie":
			nov = o
	assert_dict(nov).is_not_empty()
	assert_float(Omens.num(nov, "light_base_mult", 1.0)).is_equal(0.8)
	assert_float(Omens.num(nov, "dark_add", 0.0)).is_equal(0.0)
	assert_float(Omens.mut_w(nov, "dark")).is_equal(1.0)

func test_omen_light_scales_the_amulet_radius() -> void:
	var a := Amulet.make("ring", Tune.data, { "name": "Коло" })
	var r0 := a.light_radius()
	a.omen_light = 0.8
	assert_float(a.light_radius()).is_less(r0)

func test_tint_k_darkens_rgb_only() -> void:
	var c := LightRules.tint_k(Color(0.4, 0.2, 0.6, 1.0), 0.5)
	assert_float(c.r).is_equal_approx(0.2, 0.0001)
	assert_float(c.b).is_equal_approx(0.3, 0.0001)
	assert_float(c.a).is_equal(1.0)

# ---------------- CD-2: the Flare light wave ----------------

func test_wave_rises_to_the_room_holds_and_falls_back() -> void:
	var r := 210.0
	assert_vector(LightRules.wave(-1.0, r, WAVE)).is_equal(Vector2(r, 1.0))
	var mid_rise := LightRules.wave(0.06, r, WAVE)
	assert_float(mid_rise.x).is_equal_approx(lerpf(r, 1400.0, 0.5), 0.01)
	assert_vector(LightRules.wave(0.5, r, WAVE)).is_equal(Vector2(1400.0, 0.15))
	var fall := LightRules.wave(0.72 + 0.6, r, WAVE)
	assert_float(fall.x).is_between(r, 1400.0)
	assert_float(fall.y).is_between(0.15, 1.0)
	assert_vector(LightRules.wave(1.92, r, WAVE)).is_equal(Vector2(r, 1.0))

func test_wave_lasts_about_two_seconds_and_eases_out() -> void:
	assert_float(LightRules.wave_time(WAVE)).is_equal_approx(1.92, 0.001)
	# ease-out: past half the fall more than half the way back
	var half := LightRules.wave(0.72 + 0.6, 210.0, WAVE)
	assert_float(half.x).is_less(lerpf(1400.0, 210.0, 0.5))

func test_shipped_wave_matches_the_spec() -> void:
	var c := LightRules.wave_cfg(Tune.data)
	assert_float(float(c.r_room)).is_equal(1400.0)
	assert_float(float(c.hold)).is_equal(0.6)
	assert_float(float(c.dk_mult)).is_equal(0.15)
	assert_float(Tune.f("windup_dim")).is_equal(0.2)

func test_windup_breath_and_ready_pulse() -> void:
	assert_float(LightRules.windup_radius(300.0, WAVE)).is_equal_approx(210.0, 0.001)
	var hi := LightRules.ready_radius(540.0, 0.25 / 1.2, WAVE)
	assert_float(hi).is_equal_approx(540.0 * 1.06, 0.01)
	for i in 20:
		var r := LightRules.ready_radius(540.0, i * 0.05, WAVE)
		assert_float(r).is_between(540.0 * 0.94 - 0.01, 540.0 * 1.06 + 0.01)

# ---------------- CD-3: the wind-up glow and unseen hits ----------------

func test_windup_glow_covers_big_bodies() -> void:
	var t := Tune.data
	assert_float(LightRules.windup_glow_r(36.0, 70.0, t)).is_equal(120.0)
	assert_float(LightRules.windup_glow_r(200.0, 260.0, t)).is_equal_approx(234.0, 0.001)
	assert_float(Tune.f("windup_glow_a")).is_equal(0.75)

func test_unseen_hit_rule() -> void:
	assert_bool(LightRules.unseen(Hit.Kind.CONTACT, false, 0.0)).is_true()
	assert_bool(LightRules.unseen(Hit.Kind.STRIKE, false, 0.3)).is_false()
	assert_bool(LightRules.unseen(Hit.Kind.STRIKE, true, 0.0)).is_false()
	assert_bool(LightRules.unseen(Hit.Kind.PROJECTILE, false, 0.0)).is_false()

func test_floor_zone_tick_is_never_unseen() -> void:
	# a zone or status tick lands where the hero stands, inside his own light
	assert_bool(LightRules.unseen(Hit.Kind.TICK, false, 0.0)).is_false()

func test_nav_silhouette_is_dimmer() -> void:
	assert_float(float((Tune.data.nav_light as Dictionary).silhouette_a)).is_equal(0.3)

func test_rim_hierarchy_lit_dark_nav() -> void:
	var rest := { "col": Color.BLACK, "alpha": 0.8, "width": 2.4, "back": 0.34 }
	var edge := Color("#4f6d5c")
	var lit := DrawnEnemyVisual.light_rim("lit", rest, edge, 0.45)
	assert_float(float(lit.alpha)).is_equal(0.8)
	var dark := DrawnEnemyVisual.light_rim("dark", rest, edge, 0.45)
	assert_object(dark.col).is_equal(edge)
	assert_float(float(dark.alpha)).is_equal(0.45)
	assert_float(float(dark.back)).is_equal(0.0)
	var nav := DrawnEnemyVisual.light_rim("nav", rest, edge, 0.45)
	assert_float(float(nav.alpha)).is_equal(0.0)

# ---------------- CD-7: «Глубина тьмы» ----------------

func test_depth_steps_ease_but_never_switch_off() -> void:
	var acc := GameSettings.access_table()
	var rows := LightRules.depth_rows(acc)
	assert_int(rows.size()).is_equal(3)
	assert_float(LightRules.depth_dk(0.8, 0, acc, 0.95)).is_equal_approx(0.52, 0.0001)
	assert_float(LightRules.depth_r(210.0, 0, acc)).is_equal_approx(262.5, 0.001)
	assert_float(LightRules.depth_dk(0.8, 1, acc, 0.95)).is_equal_approx(0.8, 0.0001)
	assert_float(LightRules.depth_dk(0.8, 2, acc, 0.95)).is_equal_approx(0.864, 0.0001)
	assert_float(LightRules.depth_dk(0.88, 2, acc, 0.95)).is_equal(0.95)  # held under darkness_max

func test_dusk_still_shows_the_rule_in_the_swamp() -> void:
	var acc := GameSettings.access_table()
	var swamp: Dictionary = Tune.table("locations")["1"]
	var dk := LightRules.depth_dk(float(swamp.darkness), 0, acc, 0.95)
	var keep := LightRules.keep_outside(dk, LightRules.tint_k(Color("#202d46"), Tune.f("dark_tint_k")))
	assert_float(keep).is_less_equal(0.55)

func test_depth_setting_round_trips() -> void:
	var s: GameSettings = auto_free(GameSettings.new())
	assert_int(s.dark_depth_step).is_equal(1)
	s.dark_depth_step = 0
	var t: GameSettings = auto_free(GameSettings.new())
	t.from_config(s.to_config())
	assert_int(t.dark_depth_step).is_equal(0)
	t.reset_all()
	assert_int(t.dark_depth_step).is_equal(1)

func test_night_hue_white_when_absent_or_malformed() -> void:
	assert_object(LightRules.night_hue([])).is_equal(Color.WHITE)
	assert_object(LightRules.night_hue("blue")).is_equal(Color.WHITE)
	assert_object(LightRules.night_hue([0.9, 1.0, 1.4])).is_equal(Color(0.9, 1.0, 1.4, 1.0))

func test_white_night_hue_keeps_the_plain_multiply() -> void:
	var tint := Color(0.1, 0.1, 0.2)
	assert_float(LightRules.keep_outside(0.78, tint)).is_equal_approx(1.0 - 0.78 + 0.78 * tint.get_luminance(), 0.0001)

func test_every_night_hue_keeps_its_brightness_near_white() -> void:
	# A coloured night may shift hue, not lighten the dark (CD-1).
	var vis := Tune.table("visuals")
	for id: String in vis:
		var st: Variant = vis[id]
		if id.begins_with("_") or not st is Dictionary or not (st as Dictionary).has("night_hue"):
			continue
		var l := LightRules.night_hue(st.night_hue).get_luminance()
		assert_float(l).override_failure_message("%s night_hue luma %.2f" % [id, l]).is_between(0.9, 1.05)

# Owner 2026-11-30: moonlit surface, full darkness only underground.

func test_surface_mult_is_full_darkness_underground_and_tuned_on_the_surface() -> void:
	var m := Tune.f("surface_dark_mult")
	assert_float(Darkness.surface_mult(0.0, m)).is_equal(1.0)
	assert_float(Darkness.surface_mult(1.0, m)).is_equal_approx(m, 0.0001)
	assert_float(m).is_less(1.0)

func test_surface_blend_jumps_on_the_first_frame_then_fades() -> void:
	assert_float(Darkness.surface_blend(-1.0, true, 0.016, 0.8)).is_equal(1.0)
	assert_float(Darkness.surface_blend(-1.0, false, 0.016, 0.8)).is_equal(0.0)
	assert_float(Darkness.surface_blend(1.0, false, 0.4, 0.8)).is_equal_approx(0.5, 0.0001)
	assert_float(Darkness.surface_blend(0.9, true, 0.4, 0.8)).is_equal(1.0)

func test_open_sky_follows_the_sky_flag_else_band_zero() -> void:
	assert_bool(LevelFlow.open_sky({ "band": 0 })).is_true()
	assert_bool(LevelFlow.open_sky({ "band": 1 })).is_false()
	assert_bool(LevelFlow.open_sky({ "band": 0, "sky": false })).is_false()
	assert_bool(LevelFlow.open_sky({ "band": 2, "sky": true })).is_true()
