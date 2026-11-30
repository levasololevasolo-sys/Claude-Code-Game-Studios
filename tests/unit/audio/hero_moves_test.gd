## Hero move sounds (design/audio/sfx-coverage.md § Hero moves, third pass):
## every weapon family has its own swing, the air dash and the double jump have
## their own sounds, a light landing is quieter than a heavy one, and every row
## has its files on disk.
extends GdUnitTestSuite

const AudioScript := preload("res://src/core/audio.gd")
const FAMILIES := ["stick", "blade", "spear", "staff", "sickles", "hammer"]

func _cfg() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH)

func test_every_family_has_its_own_swing() -> void:
	var cfg := _cfg()
	for fam: String in FAMILIES:
		assert_str(String(AudioScript.hero_sound_id(&"swing", 1.0, false, fam, cfg))).is_equal("swing_" + fam)

func test_swing_without_weapon_or_row_falls_back() -> void:
	var cfg := _cfg()
	assert_str(String(AudioScript.hero_sound_id(&"swing", 1.0, false, "", cfg))).is_equal("swing")
	assert_str(String(AudioScript.hero_sound_id(&"swing", 1.0, false, "lute", cfg))).is_equal("swing")

func test_dash_in_the_air_is_its_own_sound() -> void:
	var cfg := _cfg()
	assert_str(String(AudioScript.hero_sound_id(&"dash", 1.0, false, "blade", cfg))).is_equal("dash")
	assert_str(String(AudioScript.hero_sound_id(&"dash", 1.0, true, "blade", cfg))).is_equal("dash_air")
	assert_str(String(AudioScript.hero_sound_id(&"roll", 1.0, false, "blade", cfg))).is_equal("roll")

func test_double_jump_is_its_own_sound() -> void:
	var cfg := _cfg()
	assert_str(String(AudioScript.hero_sound_id(&"jump", 1.0, false, "", cfg))).is_equal("jump")
	assert_str(String(AudioScript.hero_sound_id(&"jump", 0.8, true, "", cfg))).is_equal("jump_air")

func test_landing_by_fall_power() -> void:
	var cfg := _cfg()
	var lo := float(cfg.land_min)
	var mid := float(cfg.land_light_max)
	assert_str(String(AudioScript.hero_sound_id(&"land", lo - 0.05, false, "", cfg))).is_equal("")
	assert_str(String(AudioScript.hero_sound_id(&"land", lo, false, "", cfg))).is_equal("land_light")
	assert_str(String(AudioScript.hero_sound_id(&"land", mid, false, "", cfg))).is_equal("land")

func test_light_landing_is_quieter() -> void:
	var s: Dictionary = _cfg().sounds
	assert_float(float(s.land_light.db)).is_less(float(s.land.db))
	assert_float(float(s.jump_air.db)).is_less_equal(float(s.jump.db))

func test_old_config_still_plays_plain_moves() -> void:
	var old := { "sounds": { "swing": {}, "dash": {}, "jump": {}, "land": {} }, "land_min": 0.35 }
	assert_str(String(AudioScript.hero_sound_id(&"swing", 1.0, false, "blade", old))).is_equal("swing")
	assert_str(String(AudioScript.hero_sound_id(&"dash", 1.0, true, "", old))).is_equal("dash")
	assert_str(String(AudioScript.hero_sound_id(&"jump", 0.8, true, "", old))).is_equal("jump")
	assert_str(String(AudioScript.hero_sound_id(&"land", 0.4, false, "", old))).is_equal("land")

func test_every_new_row_has_files_on_disk() -> void:
	var s: Dictionary = _cfg().sounds
	var ids: Array = ["dash_air", "jump_air", "land_light"]
	for fam: String in FAMILIES:
		ids.append("swing_" + fam)
	for id: String in ids:
		assert_bool(s.has(id)).override_failure_message("no row " + id).is_true()
		var files: Array = s[id].files
		for f: String in files:
			assert_bool(ResourceLoader.exists("res://assets/audio/sfx/%s.wav" % f)).override_failure_message("missing " + f).is_true()
