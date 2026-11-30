## Unit tests for the redrawn hero (design/art/hero-v2-order.md): the new look
## replaces the old sheets only as a complete set (owner report 2026-11-30: the
## hero changed look between animations), per-frame grip data, the new moves
## picked only when the visual has their sheet, and the finisher poses.
extends GdUnitTestSuite

func _state() -> Dictionary:
	return { "dead": false, "flare_t": 0.0, "flare_dur": 1.0, "dash_t": 0.0, "dash_dur": 1.0, "rolling": false,
		"atk_t": 0.0, "atk_dur": 1.0, "atk_dir": "side", "combo": 1, "on_floor": true, "vx": 0.0, "vy": 0.0,
		"parry": "", "parry_t": 0.0, "parry_window": 0.18, "spin_t": 0.0, "charging": false,
		"throw_t": 0.0, "throw_dur": 0.25, "land": 0.0, "pose": "", "pose_k": 0.0 }

func _complete_meta() -> Dictionary:
	var anims := {}
	for n in HeroSprite.V2_REQUIRED:
		anims[n] = { "frames": 1, "hand": [[0, 0]] }
	return { "complete": true, "anims": anims }

func test_use_v2_complete_set_is_shown() -> void:
	# Arrange
	var meta := _complete_meta()
	# Act / Assert
	assert_bool(HeroSprite.use_v2(meta, PackedStringArray())).is_true()

func test_use_v2_missing_sheet_keeps_the_old_look() -> void:
	var meta := _complete_meta()
	(meta.anims as Dictionary).erase("strike_3")
	assert_bool(HeroSprite.use_v2(meta, PackedStringArray())).is_false()

func test_use_v2_unflagged_set_keeps_the_old_look() -> void:
	var meta := _complete_meta()
	meta.complete = false
	assert_bool(HeroSprite.use_v2(meta, PackedStringArray())).is_false()

func test_use_v2_grip_rows_short_of_the_frames_keep_the_old_look() -> void:
	var meta := _complete_meta()
	meta.anims.run = { "frames": 8, "hand": [[0, 0]] }
	assert_bool(HeroSprite.use_v2(meta, PackedStringArray())).is_false()

func test_choose_throw_in_the_air_or_running_keeps_the_move_pose() -> void:
	var s := _state()
	s.throw_t = 0.1
	s.on_floor = false
	s.vy = 50.0
	assert_str(String(HeroVisual.choose(s, 0.0, { "throw": 1 }).anim)).is_equal("fall")
	s.on_floor = true
	s.vx = 200.0
	assert_str(String(HeroVisual.choose(s, 0.0, { "throw": 1 }).anim)).is_equal("run")

func test_use_v2_no_metadata_keeps_the_old_look() -> void:
	assert_bool(HeroSprite.use_v2({}, PackedStringArray())).is_false()

func test_use_v2_old_look_flag_wins() -> void:
	assert_bool(HeroSprite.use_v2(_complete_meta(), PackedStringArray(["--hero-look=old"]))).is_false()

func test_v2_required_matches_the_order_list() -> void:
	# poses.py REQUIRED and the order list the same 15 sheets
	assert_int(HeroSprite.V2_REQUIRED.size()).is_equal(15)
	assert_bool(HeroSprite.V2_REQUIRED.has("parry")).is_true()

func test_frame_value_reads_and_clamps_the_frame() -> void:
	var row := { "grip_a": [0.1, 0.2, 0.3] }
	assert_float(float(HeroSprite.frame_value(row, "grip_a", 1, NAN))).is_equal_approx(0.2, 0.0001)
	assert_float(float(HeroSprite.frame_value(row, "grip_a", 9, NAN))).is_equal_approx(0.3, 0.0001)
	assert_float(float(HeroSprite.frame_value(row, "grip_a", -2, NAN))).is_equal_approx(0.1, 0.0001)

func test_frame_value_missing_list_gives_the_fallback() -> void:
	assert_bool(HeroSprite.frame_value({}, "weapon", 0, true)).is_true()
	assert_bool(is_nan(float(HeroSprite.frame_value({ "grip_a": [] }, "grip_a", 0, NAN)))).is_true()

func test_choose_new_moves_fall_through_without_their_sheets() -> void:
	# Arrange: the old look has none of the new sheets
	var s := _state()
	s.charging = true
	s.spin_t = 0.3
	s.throw_t = 0.1
	s.land = 0.8
	s.pose = "fin_raise"
	# Act / Assert: as before the redraw
	assert_str(String(HeroVisual.choose(s).anim)).is_equal("idle")

func test_choose_land_charge_throw_with_their_sheets() -> void:
	var avail := { "land": 1, "charge": 1, "throw": 1, "spin": 1, "fin_raise": 1 }
	var s := _state()
	s.land = 0.8
	var p := HeroVisual.choose(s, 0.0, avail)
	assert_str(String(p.anim)).is_equal("land")
	assert_float(float(p.k)).is_equal_approx(0.2, 0.0001)
	s.land = 0.0
	s.charging = true
	assert_str(String(HeroVisual.choose(s, 0.0, avail).anim)).is_equal("charge")
	s.charging = false
	s.throw_t = 0.125
	p = HeroVisual.choose(s, 0.0, avail)
	assert_str(String(p.anim)).is_equal("throw")
	assert_float(float(p.k)).is_equal_approx(0.5, 0.0001)

func test_choose_spin_beats_a_strike_and_pose_beats_flare() -> void:
	var avail := { "spin": 1, "fin_thrust": 1 }
	var s := _state()
	s.spin_t = 0.2
	s.atk_t = 0.1
	assert_str(String(HeroVisual.choose(s, 0.0, avail).anim)).is_equal("spin")
	s.pose = "fin_thrust"
	s.pose_k = 0.4
	s.flare_t = 0.1
	var p := HeroVisual.choose(s, 0.0, avail)
	assert_str(String(p.anim)).is_equal("fin_thrust")
	assert_float(float(p.k)).is_equal_approx(0.4, 0.0001)

func test_choose_death_beats_a_scripted_pose() -> void:
	var s := _state()
	s.dead = true
	s.pose = "fin_raise"
	assert_str(String(HeroVisual.choose(s, 0.0, { "fin_raise": 1 }).anim)).is_equal("death")

func test_choose_running_hero_does_not_land() -> void:
	var s := _state()
	s.land = 0.8
	s.vx = 200.0
	assert_str(String(HeroVisual.choose(s, 0.0, { "land": 1 }).anim)).is_equal("run")

func test_finisher_pose_thrusts_round_a_strike_and_raises_otherwise() -> void:
	var beats := { "prop": 0.5, "strike": 2.0, "burst": 2.3 }
	assert_str(String(BossFinisher.finisher_pose(false, 2.0, beats).anim)).is_equal("")
	var raise := BossFinisher.finisher_pose(true, 0.8, beats)
	assert_str(String(raise.anim)).is_equal("fin_raise")
	assert_float(float(raise.k)).is_equal_approx(0.5, 0.0001)
	var thrust := BossFinisher.finisher_pose(true, 2.1, beats)
	assert_str(String(thrust.anim)).is_equal("fin_thrust")
	assert_float(float(thrust.k)).is_equal_approx(0.5, 0.0001)
	assert_str(String(BossFinisher.finisher_pose(true, 2.6, beats).anim)).is_equal("fin_raise")

func test_shipped_v2_sheets_are_complete_when_present() -> void:
	# A partial redrawn set must never be shipped as complete (the mixed look).
	if not FileAccess.file_exists(HeroSprite.V2_JSON):
		return
	var meta := HeroSprite.load_meta(HeroSprite.V2_JSON)
	var anims: Dictionary = meta.get("anims", {})
	for n: String in anims:
		var row: Dictionary = anims[n]
		for key in ["hand", "grip_a", "far", "far_a", "layer", "weapon"]:
			assert_int((row.get(key, []) as Array).size()).override_failure_message("%s.%s" % [n, key]).is_equal(int(row.frames))
		assert_bool(ResourceLoader.exists(HeroSprite.V2_DIR + "hero_%s.png" % n)).override_failure_message("sheet %s" % n).is_true()
	if bool(meta.get("complete", false)):
		assert_bool(HeroSprite.use_v2(meta, PackedStringArray())).is_true()

func test_set_all_tiers_in_the_new_look_records_the_armour_tier() -> void:
	# Arrange: one look for every tier until the redrawn tier sets exist, but
	# the bought armour tier is still what the hero wears (base check)
	var hs: HeroSprite = auto_free(HeroSprite.new())
	hs.look_v2 = true
	# Act
	hs.set_all_tiers(5)
	# Assert
	assert_int(hs.tier).is_equal(5)
