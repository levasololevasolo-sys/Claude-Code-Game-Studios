## A closing game starts no new sound (CheckExit sets `closed` on the Audio
## autoload and its music): a delayed cue that fires on the way out — a
## quantized stinger, a theme change — must not leave a playback at exit, which
## the scenario runner reports as a leak («resources still in use at exit»).
extends GdUnitTestSuite

const MusicScript := preload("res://src/core/music.gd")
const AudioScript := preload("res://src/core/audio.gd")

func _player() -> MusicPlayer:
	var m: MusicPlayer = auto_free(MusicScript.new())
	m.navi_cfg = { "bands": [] }
	add_child(m)
	m.cfg = AudioScript.load_config(AudioScript.CONFIG_PATH).get("music", {})
	return m

func _a_theme(m: MusicPlayer) -> String:
	for k: String in (m.cfg.get("tracks", {}) as Dictionary):
		return k
	return ""

func test_closed_music_starts_no_theme() -> void:
	var m := _player()
	var key := _a_theme(m)
	assert_str(key).is_not_empty()
	m.closed = true
	m.play_theme(key)
	assert_str(m.current).is_not_equal(key)

func test_open_music_starts_the_theme() -> void:
	var m := _player()
	var key := _a_theme(m)
	m.play_theme(key)
	assert_str(m.current).is_equal(key)
