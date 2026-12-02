## Location and boss themes (audio-director TZ A-01, A-02; design/audio/music.md):
## every tier 1-5 has its own location theme with a `keys` row in dark_audio.json
## (tiers 4-5 no longer play the swamp), every one of the six bosses has its
## battle theme, and the lair of the alt boss (Баба Яга) plays hers, not Likho's.
extends GdUnitTestSuite

const MusicScript := preload("res://src/core/music.gd")
const AudioScript := preload("res://src/core/audio.gd")
const DARK_AUDIO := "res://assets/data/dark_audio.json"
const BOSSES: Array[String] = ["kikimora", "likho", "morena", "gorynych", "koschei", "yaga"]

## Stand-in for RunDirector: the run's tier and loc_row() (the lair holder this run).
class FakeRun extends RefCounted:
	var tier: int = 1

class FakeDirector extends Node:
	var run: FakeRun = FakeRun.new()
	var row: Dictionary = {}
	func loc_row() -> Dictionary:
		return row

func _music() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH).get("music", {})

func _keys() -> Dictionary:
	var f := FileAccess.open(DARK_AUDIO, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text())
	return (d as Dictionary).get("keys", {})

func _loc(tier: int) -> Dictionary:
	return Tune.table("locations").get(str(tier), {})

func test_every_tier_has_its_location_theme_in_tracks_and_keys() -> void:
	var tracks: Dictionary = _music().get("tracks", {})
	var keys := _keys()
	for tier in range(1, 6):
		var theme := MusicScript.loc_theme(_loc(tier))
		assert_bool(tracks.has(theme)).override_failure_message("tier %d: no track %s" % [tier, theme]).is_true()
		assert_bool((tracks.get(theme, {}) as Dictionary).has("cave")) \
			.override_failure_message("tier %d: %s has no cave stem" % [tier, theme]).is_true()
		assert_bool(keys.has(theme)).override_failure_message("tier %d: no keys row %s" % [tier, theme]).is_true()
		if tier >= 4:
			assert_str(theme).override_failure_message("tier %d still plays the swamp" % tier).is_not_equal("swamp")

func test_tiers_4_and_5_themes() -> void:
	assert_str(MusicScript.loc_theme(_loc(4))).is_equal("bridge")
	assert_str(MusicScript.loc_theme(_loc(5))).is_equal("koschei")

func test_loc_theme_falls_back_to_lib() -> void:
	assert_str(MusicScript.loc_theme({ "lib": "forest" })).is_equal("forest")
	assert_str(MusicScript.loc_theme({ "lib": "swamp", "music": "bridge" })).is_equal("bridge")
	assert_str(MusicScript.loc_theme({})).is_equal("swamp")

func test_every_boss_has_its_battle_theme() -> void:
	var cfg := _music()
	var keys := _keys()
	for b: String in BOSSES:
		assert_str(MusicScript.theme_for("lair", "swamp", b, false, cfg)).override_failure_message(b).is_equal("boss_" + b)
		assert_bool(keys.has("boss_" + b)).override_failure_message("no keys row boss_%s" % b).is_true()
		# A-08: db is set per file from its measured LUFS (loudness_report.py
		# --music-db), so it differs by boss; it only has to be a sane level.
		assert_bool((cfg.tracks["boss_" + b] as Dictionary).has("db")).override_failure_message("no db boss_%s" % b).is_true()
		assert_float(float((cfg.tracks["boss_" + b] as Dictionary).get("db", 0.0))).is_between(-14.0, -6.0)

func test_every_new_file_is_shipped() -> void:
	for f: String in ["mus_bridge", "mus_bridge_cave", "mus_koschei", "mus_koschei_cave",
			"mus_boss_gorynych", "mus_boss_koschei", "mus_boss_yaga"]:
		assert_bool(ResourceLoader.exists(MusicScript.file_path(f))).override_failure_message(f).is_true()

func test_lair_boss_picks_the_alt_boss_with_a_theme() -> void:
	var cfg := _music()
	var loc := _loc(2)
	var alt := loc.duplicate()
	alt.merge(loc.alt_boss as Dictionary, true)
	assert_str(MusicScript.lair_boss(loc, loc, cfg)).is_equal("likho")
	assert_str(MusicScript.lair_boss(loc, alt, cfg)).is_equal("yaga")
	# an alt boss without a theme falls back to the location boss
	assert_str(MusicScript.lair_boss(loc, { "boss": "nobody" }, cfg)).is_equal("likho")

func test_on_room_yaga_lair_plays_boss_yaga() -> void:
	var m: MusicPlayer = auto_free(MusicScript.new())
	add_child(m)
	m.cfg = _music()
	var d: FakeDirector = auto_free(FakeDirector.new())
	d.run.tier = 2
	var loc := _loc(2)
	d.row = loc.duplicate()
	d.row.merge(loc.alt_boss as Dictionary, true)
	m.on_room("lair", d)
	assert_str(m.current).is_equal("boss_yaga")
	d.row = loc
	m.on_room("lair", d)
	assert_str(m.current).is_equal("boss_likho")

func test_on_room_tiers_4_5_and_their_lairs() -> void:
	var m: MusicPlayer = auto_free(MusicScript.new())
	add_child(m)
	m.cfg = _music()
	var d: FakeDirector = auto_free(FakeDirector.new())
	for tier: int in [4, 5]:
		d.run.tier = tier
		d.row = _loc(tier)
		m.on_room("room", d)
		assert_str(m.current).is_equal(["", "", "", "", "bridge", "koschei"][tier])
		m.on_room("lair", d)
		assert_str(m.current).is_equal("boss_" + String(_loc(tier).boss))
		m.on_boss_killed()
		assert_str(m.current).is_equal(["", "", "", "", "bridge", "koschei"][tier])

## «Тема 6» (audit 2026-11-30): the final boss's death stops the theme (the
## victory scenes bring their own, AU-01), and the location's underground stem
## must not come back under them.
func test_final_boss_death_leaves_the_victory_silent() -> void:
	var m: MusicPlayer = auto_free(MusicScript.new())
	add_child(m)
	m.cfg = _music()
	var d: FakeDirector = auto_free(FakeDirector.new())
	d.run.tier = 5
	d.row = _loc(5)
	m.on_room("lair", d)
	assert_str(m.current).is_equal("boss_koschei")
	m.on_boss_killed(String(m.cfg.get("final_boss", "koschei")))
	assert_str(m.current).is_not_equal("koschei")
	assert_bool(m.under).override_failure_message("cave stem back under the win").is_false()
