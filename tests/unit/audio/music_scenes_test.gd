## Scene music, the bridge motif (audio-director TZ AU-01): scenes.json
## <scene>.music maps beats to themes; every theme named there ships with a
## track row, a keys row and its file; the beats of the prologue and the finale
## land on the themes of the TZ; the final boss's death leaves stg_run_win to
## the run summary, which ducks the finale instead of stopping it.
extends GdUnitTestSuite

const MusicScript := preload("res://src/core/music.gd")
const AudioScript := preload("res://src/core/audio.gd")
const DARK_AUDIO := "res://assets/data/dark_audio.json"

func _music() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH).get("music", {})

func _keys() -> Dictionary:
	var f := FileAccess.open(DARK_AUDIO, FileAccess.READ)
	return (JSON.parse_string(f.get_as_text()) as Dictionary).get("keys", {})

func _player() -> MusicPlayer:
	var m: MusicPlayer = auto_free(MusicScript.new())
	m.navi_cfg = { "bands": [] }
	add_child(m)
	m.cfg = _music()
	return m

func test_every_scene_theme_has_a_track_a_key_and_a_file() -> void:
	var tracks: Dictionary = _music().get("tracks", {})
	var keys := _keys()
	var n := 0
	for id: String in Tune.table("scenes"):
		var row: Variant = Tune.table("scenes")[id]
		if not row is Dictionary or not (row as Dictionary).get("music") is Dictionary:
			continue
		for b: String in (row as Dictionary).music:
			var key := String((row as Dictionary).music[b])
			if key in ["", "keep"]:
				continue
			n += 1
			assert_bool(tracks.has(key)).override_failure_message("%s.%s: no track %s" % [id, b, key]).is_true()
			assert_bool(keys.has(key)).override_failure_message("%s.%s: no keys row %s" % [id, b, key]).is_true()
			var file := String((tracks.get(key, {}) as Dictionary).get("file", ""))
			assert_bool(ResourceLoader.exists(MusicScript.file_path(file))).override_failure_message("%s: no file %s" % [key, file]).is_true()
	assert_int(n).is_greater(8)

func test_scene_theme_reads_the_beats_of_the_tz() -> void:
	var sc := Tune.table("scenes")
	assert_str(MusicScript.scene_theme(sc.prologue, "watch")).is_equal("story_bridge")
	assert_str(MusicScript.scene_theme(sc.prologue, "fall")).is_equal("boss_gorynych")
	assert_str(MusicScript.scene_theme(sc.prologue, "pass")).is_equal("")
	assert_str(MusicScript.scene_theme(sc.prologue, "ask")).is_equal("keep")
	assert_str(MusicScript.scene_theme(sc.prologue, "after")).is_equal("title")
	assert_str(MusicScript.scene_theme(sc.bridge_whole, "chamber")).is_equal("story_chamber")
	assert_str(MusicScript.scene_theme(sc.bridge_whole, "souls")).is_equal("finale")
	assert_str(MusicScript.scene_theme(sc.bridge_whole, "epilogue")).is_equal("base")
	assert_str(MusicScript.scene_theme(sc.koschei_first, "*")).is_equal("story_chamber")
	assert_str(MusicScript.scene_theme(sc.koschei_truth, "*")).is_equal("story_chamber")
	assert_str(MusicScript.scene_theme(sc.first_win, "*")).is_equal("base")

func test_scene_without_music_keeps_the_music() -> void:
	assert_str(MusicScript.scene_theme({}, "*")).is_equal("keep")
	assert_str(MusicScript.scene_theme({ "music": { "a": "base" } }, "b")).is_equal("keep")
	assert_float(MusicScript.scene_fade_of({}, "fall", 2.0)).is_equal(2.0)
	assert_float(MusicScript.scene_fade_of(Tune.table("scenes").prologue, "fall", 2.0)).is_equal(0.3)

func test_on_beat_follows_the_prologue() -> void:
	var m := _player()
	m.play_theme("title")
	m.on_beat("prologue", "watch")
	assert_str(m.current).is_equal("story_bridge")
	assert_str(m.scene).is_equal("prologue")
	m.on_beat("prologue", "ask")
	assert_str(m.current).is_equal("story_bridge")
	m.on_beat("prologue", "pass")
	assert_str(m.current).is_equal("")
	m.on_beat("prologue", "fall")
	assert_str(m.current).is_equal("boss_gorynych")
	m.on_beat("prologue", "after")
	assert_str(m.current).is_equal("title")
	m.on_title()
	assert_str(m.scene).is_equal("")

func test_finale_walks_from_the_chamber_to_the_base() -> void:
	var m := _player()
	for pair: Array in [["chamber", "story_chamber"], ["walk", "story_bridge"], ["souls", "finale"], ["ending", "finale"], ["epilogue", "base"]]:
		m.on_beat("bridge_whole", pair[0])
		assert_str(m.current).override_failure_message(pair[0]).is_equal(pair[1])

func test_final_boss_death_leaves_run_win_to_the_summary() -> void:
	var m := _player()
	m.play_theme("boss_koschei")
	m.on_boss_killed(String(m.cfg.get("final_boss", "koschei")))
	assert_bool(m.stinger_log.has("stg_run_win")).override_failure_message("run_win at the death").is_false()
	assert_str(m.current).is_equal("")
	m.on_scene("koschei_first")
	assert_str(m.current).is_equal("story_chamber")
	m.on_beat("bridge_whole", "souls")
	m.on_summary("win")
	assert_bool(m.stinger_log.has("stg_run_win")).is_true()
	# over the finale the stinger ducks the theme, it does not stop it
	assert_str(m.current).is_equal("finale")

func test_summary_of_a_death_plays_no_run_win() -> void:
	var m := _player()
	m.on_summary("dead")
	assert_bool(m.stinger_log.has("stg_run_win")).is_false()
