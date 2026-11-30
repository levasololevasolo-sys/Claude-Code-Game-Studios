## DarkAudio (redesign-plan З-4, З-6, З-7, З-11): filter by charge, ladder in
## the mode, beat quantize, presence pick, motif gods, rarity stings, every
## configured clip shipped, the Amb bus and filters in the layout, the setting.
extends GdUnitTestSuite

const F := { "lo": 900.0, "hi": 20000.0, "full": 100.0, "curve": "log" }

func _cfg() -> Dictionary:
	return DarkAudio.load_config(DarkAudio.CONFIG_PATH)

func test_config_loads() -> void:
	var c := _cfg()
	assert_bool(c.is_empty()).is_false()
	for k: String in ["filter", "dawn", "presence", "ladder", "keys", "rarity", "files"]:
		assert_bool(c.has(k)).override_failure_message(k).is_true()

func test_cutoff_ends_and_clamp() -> void:
	assert_float(DarkAudio.cutoff_for(0.0, F)).is_equal_approx(900.0, 0.01)
	assert_float(DarkAudio.cutoff_for(100.0, F)).is_equal_approx(20000.0, 0.5)
	assert_float(DarkAudio.cutoff_for(150.0, F)).is_equal_approx(20000.0, 0.5)
	assert_float(DarkAudio.cutoff_for(-5.0, F)).is_equal_approx(900.0, 0.01)

func test_cutoff_log_midpoint_is_geometric_and_linear_is_lerp() -> void:
	assert_float(DarkAudio.cutoff_for(50.0, F)).is_equal_approx(sqrt(900.0 * 20000.0), 1.0)
	var lin := F.duplicate()
	lin.curve = "linear"
	assert_float(DarkAudio.cutoff_for(50.0, lin)).is_equal_approx(10450.0, 0.5)

func test_smooth_moves_toward_target_without_overshoot() -> void:
	var v := DarkAudio.smooth(900.0, 20000.0, 0.3, 0.3)
	assert_float(v).is_greater(900.0)
	assert_float(v).is_less(20000.0)
	assert_float(DarkAudio.smooth(900.0, 20000.0, 0.1, 0.0)).is_equal(20000.0)

func test_ladder_steps_walk_the_mode() -> void:
	var minor := [0, 2, 3, 5, 7]
	assert_int(DarkAudio.ladder_step(19.9, 20.0)).is_equal(0)
	assert_int(DarkAudio.ladder_step(20.0, 20.0)).is_equal(1)
	assert_int(DarkAudio.ladder_semis(0, minor)).is_equal(0)
	assert_int(DarkAudio.ladder_semis(2, minor)).is_equal(3)
	assert_int(DarkAudio.ladder_semis(5, minor)).is_equal(12)
	assert_int(DarkAudio.ladder_semis(6, minor)).is_equal(14)
	assert_int(DarkAudio.ladder_semis(3, [])).is_equal(0)
	assert_float(DarkAudio.pitch_of(12.0)).is_equal_approx(2.0, 0.0001)

func test_key_for_known_and_unknown_track() -> void:
	var c := _cfg()
	var sw := DarkAudio.key_for(c, "swamp")
	assert_int(int(sw.root)).is_equal(2)
	assert_str(String(sw.mode)).is_equal("minor")
	assert_str(String(DarkAudio.key_for(c, "base").mode)).is_equal("major")
	var none := DarkAudio.key_for(c, "")
	assert_int(int(none.root)).is_equal(0)

func test_quantize_delay_window() -> void:
	# 60 bpm: beat = 1 s.
	assert_float(DarkAudio.quantize_delay(0.9, 60.0, 0.12)).is_equal_approx(0.1, 0.0001)
	assert_float(DarkAudio.quantize_delay(0.5, 60.0, 0.12)).is_equal(0.0)
	assert_float(DarkAudio.quantize_delay(2.0, 60.0, 0.12)).is_equal(0.0)
	assert_float(DarkAudio.quantize_delay(-1.0, 60.0, 0.12)).is_equal(0.0)
	assert_float(DarkAudio.quantize_delay(0.9, 0.0, 0.12)).is_equal(0.0)

func test_pick_presence_unlit_near_nearest_first_limited() -> void:
	var cands := [{ "d": 300.0, "lit": false }, { "d": 100.0, "lit": true }, { "d": 450.0, "lit": false },
		{ "d": 200.0, "lit": false }, { "d": 600.0, "lit": false }]
	assert_array(DarkAudio.pick_presence(cands, 500.0, 2)).is_equal([3, 0])
	assert_array(DarkAudio.pick_presence(cands, 500.0, 5)).is_equal([3, 0, 2])
	assert_array(DarkAudio.pick_presence([], 500.0, 2)).is_empty()

func test_motif_gods_single_duo_none() -> void:
	assert_array(DarkAudio.motif_gods({ "god": "perun" })).is_equal(["perun"])
	assert_array(DarkAudio.motif_gods({ "slot": "duo", "gods": ["kupala", "perun"] })).is_equal(["kupala", "perun"])
	assert_array(DarkAudio.motif_gods({ "slot": "rest" })).is_empty()

func test_rarity_rows() -> void:
	var c := _cfg()
	assert_str(String(DarkAudio.rarity_row(c, "", "strike").file)).is_equal("loot/rune_simple")
	assert_str(String(DarkAudio.rarity_row(c, "gold", "dash").file)).is_equal("loot/rune_gold")
	assert_str(String(DarkAudio.rarity_row(c, "", "duo").file)).is_equal("loot/rune_epic")

func test_every_rarity_of_the_game_has_a_sting() -> void:
	var c := _cfg()
	for r: Variant in (Tune.table("rune_rarity") as Dictionary).get("order", []):
		assert_bool((c.rarity as Dictionary).has(String(r))).override_failure_message(String(r)).is_true()

func test_every_god_has_motif_and_flare_clip() -> void:
	var c := _cfg()
	for g: String in Tune.table("gods"):
		if g.begins_with("_"):
			continue
		for k: String in ["god", "flare"]:
			var p := DarkAudio.SFX_DIR + (String(c.files[k]) % g) + ".wav"
			assert_bool(FileAccess.file_exists(p)).override_failure_message(p).is_true()

func test_presence_ladder_and_loot_clips_exist() -> void:
	var c := _cfg()
	var files: Array[String] = [String(c.files.ladder), String(c.files.full_minor), String(c.files.full_major)]
	for k: String in ["breath", "growl", "rustle", "drip"]:
		files.append(String(c.files.presence) % k)
	for kind: String in (c.presence.kinds as Dictionary):
		files.append(String(c.files.presence) % DarkAudio.presence_kind(c, kind))
	for r: String in ["simple", "light", "gold", "epic"]:
		files.append(String(c.rarity[r].file))
	for f in files:
		assert_bool(FileAccess.file_exists(DarkAudio.SFX_DIR + f + ".wav")).override_failure_message(f).is_true()

func test_presence_kinds_are_real_enemies() -> void:
	var c := _cfg()
	var enemies: Dictionary = Tune.table("enemies")
	for kind: String in (c.presence.kinds as Dictionary):
		assert_bool(enemies.has(kind)).override_failure_message(kind).is_true()

func test_layout_has_amb_bus_into_music_and_filters() -> void:
	DarkAudio.ensure_buses()
	var amb := AudioServer.get_bus_index(DarkAudio.AMB_BUS)
	assert_int(amb).is_greater_equal(0)
	assert_str(String(AudioServer.get_bus_send(amb))).is_equal("Music")
	assert_int(DarkAudio._effect(amb, "AudioEffectLowPassFilter")).is_greater_equal(0)
	var mi := AudioServer.get_bus_index(&"Music")
	assert_int(DarkAudio._effect(mi, "AudioEffectLowPassFilter")).is_greater_equal(0)
	assert_int(DarkAudio._effect(mi, "AudioEffectReverb")).is_greater_equal(0)
	# Telegraph buses stay unfiltered.
	assert_int(DarkAudio._effect(AudioServer.get_bus_index(&"SFX"), "AudioEffectLowPassFilter")).is_equal(-1)

func test_dark_filter_setting_round_trips() -> void:
	var s: GameSettings = auto_free(GameSettings.new())
	assert_bool(s.dark_filter).is_true()
	s.dark_filter = false
	var t: GameSettings = auto_free(GameSettings.new())
	t.from_config(s.to_config())
	assert_bool(t.dark_filter).is_false()
	t.reset_all()
	assert_bool(t.dark_filter).is_true()

# ---- presence voices never jump between enemies (the constant crackle in dark rooms) ----

func test_assign_slots_keeps_a_voice_on_its_enemy() -> void:
	# the nearer enemy swapped order: both voices keep what they had
	assert_array(DarkAudio.assign_slots([10, 20], [20, 10])).is_equal([10, 20])
	# one left the dark: its voice is freed, the other stays
	assert_array(DarkAudio.assign_slots([10, 20], [20])).is_equal([-1, 20])
	# a newcomer takes only a free voice
	assert_array(DarkAudio.assign_slots([-1, 20], [30, 20])).is_equal([30, 20])
	assert_array(DarkAudio.assign_slots([-1, -1], [])).is_equal([-1, -1])

func test_fade_db_moves_without_a_jump() -> void:
	var db := DarkAudio.SILENT_DB
	var steps := 0
	while db < -24.0 - 0.01 and steps < 100:
		var next := DarkAudio.fade_db(db, -24.0, 0.05, 0.35)
		assert_float(next).is_greater_equal(db)
		db = next
		steps += 1
	assert_int(steps).is_between(4, 20)
	assert_float(DarkAudio.fade_db(-24.0, DarkAudio.SILENT_DB, 1.0, 0.35)).is_equal(DarkAudio.SILENT_DB)
