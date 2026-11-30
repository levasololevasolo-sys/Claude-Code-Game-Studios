## ТЗ-SN-01: a reskin (enemies.json "base") plays the states and deaths sounds of
## its base enemy, so the Л4–Л5 recolours no longer wind up in silence.
extends GdUnitTestSuite

const AudioScript := preload("res://src/core/audio.gd")
const ENEMIES := "res://assets/data/enemies.json"

func _cfg() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH)

func _skins() -> Dictionary:
	var out: Dictionary = {}
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES))
	for id: String in t:
		if t[id] is Dictionary and (t[id] as Dictionary).get("base") is String:
			out[id] = String(t[id].base)
	return out

func test_own_row_wins_over_the_base() -> void:
	var cfg := {"states": {"crawler": {"wind": "growl_small"}, "polkan": {"wind": "bite_snap"}}}
	assert_str(AudioScript.sound_kind(cfg, "states", "polkan", "crawler")).is_equal("polkan")

func test_reskin_without_row_uses_the_base() -> void:
	var cfg := {"states": {"crawler": {"wind": "growl_small"}}}
	assert_str(AudioScript.sound_kind(cfg, "states", "polkan", "crawler")).is_equal("crawler")
	assert_str(AudioScript.sound_kind(cfg, "states", "crawler", "")).is_equal("crawler")

func test_every_reskin_with_a_voiced_base_has_its_windups() -> void:
	var cfg := _cfg()
	var states: Dictionary = cfg.states
	var skins := _skins()
	assert_int(skins.size()).is_greater(0)
	for id: String in skins:
		var base: String = skins[id]
		if not states.has(base):
			continue
		var key := AudioScript.sound_kind(cfg, "states", id, base)
		for st: String in states[base]:
			assert_str(AudioScript.state_sound(cfg, key, st)).override_failure_message("%s %s silent" % [id, st]).is_not_empty()

func test_bases_are_one_level_deep() -> void:
	var skins := _skins()
	for id: String in skins:
		assert_bool(skins.has(skins[id])).override_failure_message("%s -> %s is a reskin too" % [id, skins[id]]).is_false()

func test_reskin_death_sound_follows_the_base() -> void:
	var cfg := _cfg()
	var skins := _skins()
	for id: String in skins:
		var base: String = skins[id]
		var key := AudioScript.sound_kind(cfg, "deaths", id, base)
		assert_str(AudioScript.death_sound(cfg, key, false)).is_equal(AudioScript.death_sound(cfg, base, false))

func test_skin_pitch_defaults_to_one() -> void:
	var cfg := _cfg()
	assert_float(AudioScript.skin_pitch(cfg, "polkan")).is_equal(0.85)
	assert_float(AudioScript.skin_pitch(cfg, "crawler")).is_equal(1.0)
	for id: String in (cfg.get("skin_pitch", {}) as Dictionary):
		assert_bool(_skins().has(id)).override_failure_message("skin_pitch %s is not a reskin" % id).is_true()
