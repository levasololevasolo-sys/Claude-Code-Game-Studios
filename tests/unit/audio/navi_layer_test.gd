## The Навь layer (audio-director TZ AU-02): by виток its band of navi.json
## audio.bands sets the level, transposed to the theme's key; виток 0 has none,
## the base and the story scenes fade it out.
extends GdUnitTestSuite

const MusicScript := preload("res://src/core/music.gd")
const AudioScript := preload("res://src/core/audio.gd")

class FakeRun extends RefCounted:
	var tier: int = 1

class FakeDirector extends Node:
	var run: FakeRun = FakeRun.new()
	func loc_row() -> Dictionary:
		return Tune.table("locations").get("1", {})

func _bands() -> Array:
	return (Navi.table().get("audio", {}) as Dictionary).get("bands", [])

func _player(level: int) -> MusicPlayer:
	var m: MusicPlayer = auto_free(MusicScript.new())
	m.navi_level = level
	add_child(m)
	m.cfg = AudioScript.load_config(AudioScript.CONFIG_PATH).get("music", {})
	return m

func test_navi_band_by_vitok() -> void:
	var b := _bands()
	assert_bool(MusicScript.navi_band(0, b).is_empty()).is_true()
	assert_float(float(MusicScript.navi_band(1, b).db)).is_equal(-26.0)
	assert_float(float(MusicScript.navi_band(3, b).db)).is_equal(-26.0)
	assert_float(float(MusicScript.navi_band(4, b).db)).is_equal(-22.0)
	assert_float(float(MusicScript.navi_band(8, b).db)).is_equal(-19.0)
	assert_float(float(MusicScript.navi_band(15, b).db)).is_equal(-16.0)
	assert_float(float(MusicScript.navi_band(15, b).drive)).is_equal(0.3)

func test_navi_pitch_nearest_octave() -> void:
	assert_float(MusicScript.navi_pitch(5.0)).is_equal_approx(pow(2.0, 5.0 / 12.0), 0.0001)
	assert_float(MusicScript.navi_pitch(-5.0)).is_equal_approx(pow(2.0, -5.0 / 12.0), 0.0001)
	assert_float(MusicScript.navi_pitch(0.0)).is_equal_approx(1.0, 0.0001)
	assert_float(MusicScript.navi_pitch(11.0)).is_equal_approx(pow(2.0, -1.0 / 12.0), 0.0001)

func test_layer_file_ships() -> void:
	var f := String((Navi.table().get("audio", {}) as Dictionary).get("file", ""))
	assert_bool(ResourceLoader.exists(MusicScript.file_path(f))).override_failure_message(f).is_true()

func test_vitok_0_has_no_layer() -> void:
	var m := _player(0)
	var d: FakeDirector = auto_free(FakeDirector.new())
	m.on_room("room", d)
	assert_bool(m.navi_on).is_false()

func test_layer_on_in_rooms_off_at_base_and_in_scenes() -> void:
	var m := _player(9)
	var d: FakeDirector = auto_free(FakeDirector.new())
	m.on_room("room", d)
	assert_bool(m.navi_on).is_true()
	assert_float(float(m.navi_row.db)).is_equal(-19.0)
	m.on_room("haven", d)
	assert_bool(m.navi_on).is_false()
	m.on_room("lair", d)
	assert_bool(m.navi_on).is_true()
	m.on_beat("koschei_first", "*")
	assert_bool(m.navi_on).is_false()
	m.on_room("room", d)
	m.on_base()
	assert_bool(m.navi_on).is_false()

func test_layer_bus_sends_into_music() -> void:
	MusicScript.ensure_navi_bus()
	var bi := AudioServer.get_bus_index(MusicScript.NAVI_BUS)
	if AudioServer.get_bus_index(MusicScript.MUSIC_BUS) < 0:
		return
	assert_int(bi).is_greater_equal(0)
	assert_str(String(AudioServer.get_bus_send(bi))).is_equal("Music")
	MusicScript.ensure_navi_bus()
	var n := 0
	for k in AudioServer.get_bus_effect_count(bi):
		if AudioServer.get_bus_effect(bi, k) is AudioEffectChorus:
			n += 1
	assert_int(n).is_equal(1)
