## Music layers (status/tz/audio-director.md A-03..A-08, src/core/music.gd):
## stem levels by fight x depth, the p2 level by boss phase, stinger quantizing,
## the stinger table (every id has a file, every event a hook), the haven theme,
## stems the length of their theme, the darkness filter plateau.
extends GdUnitTestSuite

const MusicScript := preload("res://src/core/music.gd")
const AudioScript := preload("res://src/core/audio.gd")
const DarkScript := preload("res://src/amulet/dark_audio.gd")

const CFG := { "fight_db": 0.0, "p2_db": 0.0, "p3_boost": 2.0 }
const SILENT := -60.0

func _music() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH).get("music", {})

# ---- A-03: stem levels ----

func test_stem_levels_surface_no_fight() -> void:
	var lv := MusicScript.stem_levels(false, false, CFG)
	assert_float(lv.file).is_equal(0.0)
	assert_float(lv.cave).is_equal(SILENT)
	assert_float(lv.fight).is_equal(SILENT)

func test_stem_levels_surface_fight() -> void:
	var lv := MusicScript.stem_levels(true, false, CFG)
	assert_float(lv.file).is_equal(0.0)
	assert_float(lv.cave).is_equal(SILENT)
	assert_float(lv.fight).is_equal(0.0)

func test_stem_levels_cave_no_fight() -> void:
	var lv := MusicScript.stem_levels(false, true, CFG)
	assert_float(lv.file).is_equal(SILENT)
	assert_float(lv.cave).is_equal(0.0)
	assert_float(lv.fight).is_equal(SILENT)

func test_stem_levels_cave_fight_is_independent_of_depth() -> void:
	var lv := MusicScript.stem_levels(true, true, { "fight_db": -2.0 })
	assert_float(lv.cave).is_equal(0.0)
	assert_float(lv.fight).is_equal(-2.0)

func test_stem_slots_skip_missing_files() -> void:
	var row := { "file": "a", "cave": "b", "fight": "c" }
	assert_array(MusicScript.stem_slots(row, ["file", "cave", "fight"])).is_equal(["file", "cave", "fight"])
	assert_array(MusicScript.stem_slots(row, ["file", "fight"])).is_equal(["file", "fight"])
	assert_array(MusicScript.stem_slots({ "file": "x", "p2": "y" }, ["file", "p2"])).is_equal(["file", "p2"])

# ---- A-04: boss phase ----

func test_p2_level_by_phase() -> void:
	assert_float(MusicScript.p2_level(1, CFG)).is_equal(SILENT)
	assert_float(MusicScript.p2_level(2, CFG)).is_equal(0.0)
	assert_float(MusicScript.p2_level(3, CFG)).is_equal(2.0)

# ---- A-06: quantizing ----

func test_quant_delay_beat_bar_none() -> void:
	# 60 bpm: a beat is 1 s, a bar 4 s
	assert_float(MusicScript.quant_delay(0.25, 60.0, "beat")).is_equal_approx(0.75, 0.0001)
	assert_float(MusicScript.quant_delay(1.0, 60.0, "beat")).is_equal(0.0)
	assert_float(MusicScript.quant_delay(5.0, 60.0, "bar")).is_equal_approx(3.0, 0.0001)
	assert_float(MusicScript.quant_delay(5.0, 60.0, "none")).is_equal(0.0)
	assert_float(MusicScript.quant_delay(-1.0, 60.0, "beat")).is_equal(0.0)

func test_duck_level_clamps() -> void:
	assert_float(MusicScript.duck_level({ "duck_db": -4.0 })).is_equal(-4.0)
	assert_float(MusicScript.duck_level({ "duck_db": -90.0 })).is_equal(SILENT)
	assert_float(MusicScript.duck_level({})).is_equal(0.0)

func test_rune_legend_rule() -> void:
	var c := { "rune_rarities": ["epic"], "rune_slots": ["legend", "duo"] }
	assert_bool(MusicScript.rune_is_legend(c, "epic", "strike")).is_true()
	assert_bool(MusicScript.rune_is_legend(c, "simple", "legend")).is_true()
	assert_bool(MusicScript.rune_is_legend(c, "gold", "strike")).is_false()

# ---- A-06: the stinger table ----

func test_every_stinger_has_a_file_and_fields() -> void:
	var st: Dictionary = _music().get("stingers", {})
	assert_int(st.size()).is_greater_equal(8)
	for id: String in st:
		var row: Dictionary = st[id]
		assert_bool(ResourceLoader.exists(MusicScript.file_path(String(row.get("file", id))))).override_failure_message("no file for %s" % id).is_true()
		assert_bool(["beat", "bar", "none"].has(String(row.get("quant", "")))).override_failure_message("quant of %s" % id).is_true()
		assert_bool(row.has("duck_db")).override_failure_message("duck_db of %s" % id).is_true()

func test_every_event_has_a_stinger_and_a_hook() -> void:
	var c := _music()
	var src := FileAccess.get_file_as_string("res://src/core/audio.gd") + FileAccess.get_file_as_string("res://src/core/music.gd")
	for ev: String in MusicScript.EVENTS:
		var id := MusicScript.stinger_for(c, ev)
		assert_bool(MusicScript.stinger_row(c, id).is_empty()).override_failure_message("event %s -> no stinger" % ev).is_false()
	var mp: Node = auto_free(MusicScript.new())
	for m: String in ["on_room_clear", "on_boss_down", "on_hero_death", "on_rune_legend", "on_run_win", "on_miniboss_woke", "on_miniboss_died", "on_boss_phase", "on_fight_start", "on_doors_opened", "hush"]:
		assert_bool(mp.has_method(m)).override_failure_message("no %s" % m).is_true()
	# the subscriptions in Audio
	for call: String in ["music.on_doors_opened()", "music.on_hero_death()", "music.on_boss_killed(", "music.on_boss_phase(p)", "music.on_miniboss_woke()", "music.on_miniboss_died()", "music.on_rune_legend()", "music.on_fight_start()"]:
		assert_bool(src.contains(call)).override_failure_message("no hook %s" % call).is_true()
	# on_boss_killed plays boss_down; run_win waits for the run summary (AU-01 rule 8)
	assert_bool(src.contains("func on_run_win()") and src.contains("on_boss_down()") and src.contains("func on_summary(")).is_true()

func test_lair_boss_has_the_phase_signal() -> void:
	var b: Node = auto_free(LairBoss.new())
	assert_bool(b.has_signal("phase_changed")).is_true()

# ---- A-05: haven ----

func test_haven_plays_its_own_theme() -> void:
	var c := _music()
	assert_str(MusicScript.theme_for("haven", "swamp", "kikimora", false, c)).is_equal("haven")
	assert_bool(ResourceLoader.exists(MusicScript.file_path(String(c.tracks.haven.file)))).is_true()
	var k := DarkScript.key_for(DarkScript.load_config(DarkScript.CONFIG_PATH), "haven")
	assert_int(int(k.root)).is_equal(2)
	assert_float(float(k.bpm)).is_equal(64.0)

# ---- stems match their theme to the sample (AudioStreamSynchronized) ----

func test_layer_stems_match_their_theme_length() -> void:
	var tracks: Dictionary = _music().get("tracks", {})
	var n := 0
	for k: String in tracks:
		var row: Dictionary = tracks[k]
		var a := load(MusicScript.file_path(String(row.file))) as AudioStream
		for f: String in ["fight", "p2"]:
			if not row.has(f) or not ResourceLoader.exists(MusicScript.file_path(String(row[f]))):
				continue
			var b := load(MusicScript.file_path(String(row[f]))) as AudioStream
			assert_float(absf(a.get_length() - b.get_length())).override_failure_message("%s %s" % [k, f]).is_less(0.001)
			n += 1
	assert_int(n).is_greater_equal(6)

# ---- A-07: darkness filter ----

func test_dark_filter_plateau() -> void:
	var f: Dictionary = DarkScript.load_config(DarkScript.CONFIG_PATH).get("filter", {})
	assert_float(DarkScript.cutoff_for(0.0, f)).is_equal_approx(1600.0, 0.5)
	assert_float(DarkScript.cutoff_for(100.0, f)).is_equal_approx(20000.0, 0.5)
	assert_float(DarkScript.cutoff_for(75.0, f)).is_equal_approx(6000.0, 0.5)
	assert_float(DarkScript.cutoff_for(80.0, f)).is_greater(6000.0)
	assert_float(float(f.amb_ratio)).is_equal(0.85)

func test_mix_block_has_the_bus_effects() -> void:
	var m: Dictionary = AudioScript.load_config(AudioScript.CONFIG_PATH).get("mix", {})
	assert_str(String(m.music_comp.sidechain)).is_equal("SFX")
	assert_float(float(m.master_limiter.ceiling_db)).is_equal(-1.0)
	MusicScript.ensure_mix(m)
	var mi := AudioServer.get_bus_index(&"Music")
	var last := AudioServer.get_bus_effect(mi, AudioServer.get_bus_effect_count(mi) - 1)
	assert_bool(last is AudioEffectCompressor).is_true()
	var ml := AudioServer.get_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	assert_bool(ml is AudioEffectHardLimiter).is_true()
	# idempotent
	var before := AudioServer.get_bus_effect_count(mi)
	MusicScript.ensure_mix(m)
	assert_int(AudioServer.get_bus_effect_count(mi)).is_equal(before)

# ---- third pass (thread «Доделать звук»): every theme has its layer, every location its bed ----

func test_every_location_theme_has_a_fight_stem_and_every_boss_a_p2() -> void:
	var tracks: Dictionary = _music().get("tracks", {})
	for k: String in tracks:
		# no stems: the menu, the base, the rest stop and the story scene themes (AU-01)
		if k in ["title", "base", "haven", "story_bridge", "story_chamber", "finale"]:
			continue
		var f := "p2" if k.begins_with("boss_") else "fight"
		var row: Dictionary = tracks[k]
		assert_bool(row.has(f)).override_failure_message("%s has no %s" % [k, f]).is_true()
		assert_bool(ResourceLoader.exists(MusicScript.file_path(String(row.get(f, ""))))).override_failure_message("%s %s file" % [k, f]).is_true()

func test_every_location_lib_has_its_own_ambient_bed() -> void:
	var cfg := AudioScript.load_config(AudioScript.CONFIG_PATH)
	var locs := Tune.table("locations")
	var beds := {}
	for tier: String in locs:
		if not (locs[tier] is Dictionary):
			continue
		var lib := String((locs[tier] as Dictionary).get("lib", ""))
		if lib == "":
			continue
		var id := AudioScript.lookup(cfg, "ambient", lib)
		assert_str(id).override_failure_message("no ambient for %s" % lib).is_equal("amb_" + lib)
		var row: Dictionary = cfg.get("sounds", {}).get(id, {})
		assert_bool(bool(row.get("loop", false))).override_failure_message("%s is not a loop" % id).is_true()
		assert_bool(ResourceLoader.exists(AudioScript.file_path(String((row.get("files", [""]) as Array)[0])))).override_failure_message("%s file" % id).is_true()
		beds[id] = true
	assert_int(beds.size()).is_greater_equal(5)

func test_every_location_lib_has_its_own_footsteps() -> void:
	var cfg := AudioScript.load_config(AudioScript.CONFIG_PATH)
	assert_str(AudioScript.lookup(cfg, "surfaces", "bridge")).is_equal("step_stone")
	assert_str(AudioScript.lookup(cfg, "surfaces", "koschei")).is_equal("step_bone")
	for id: String in ["step_stone", "step_bone"]:
		var files: Array = (cfg.get("sounds", {}).get(id, {}) as Dictionary).get("files", [])
		assert_int(files.size()).is_equal(3)
		for f: String in files:
			assert_bool(ResourceLoader.exists(AudioScript.file_path(f))).override_failure_message("no %s" % f).is_true()
