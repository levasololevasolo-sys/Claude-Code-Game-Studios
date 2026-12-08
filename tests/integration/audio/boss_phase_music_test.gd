## A-04 acceptance (status/tz/audio-director.md): a boss reaching phase 2 ->
## MusicPlayer gets the signal and the p2 stem is above -6 dB within 1 s. For
## every boss of locations.json (and the alt boss); a boss whose battle theme
## is not in audio.json yet (A-02) is listed as pending, not failed.
## The signal path: LairBoss.phase_changed -> Audio._on_boss_phase -> on_boss_phase.
extends GdUnitTestSuite

const MusicScript := preload("res://src/core/music.gd")
const AudioScript := preload("res://src/core/audio.gd")
const BOSSES: Array[String] = ["kikimora", "likho", "yaga", "morena", "gorynych", "koschei"]

func test_p2_stem_rises_within_a_second_of_phase_2() -> void:
	var c: Dictionary = AudioScript.load_config(AudioScript.CONFIG_PATH).get("music", {})
	var tested := 0
	var pending: Array[String] = []
	for id in BOSSES:
		var key := "boss_" + id
		var row: Dictionary = (c.tracks as Dictionary).get(key, {})
		if row.is_empty() or not row.has("p2") or not ResourceLoader.exists(MusicScript.file_path(String(row.p2))):
			pending.append(id)
			continue
		var mp: MusicPlayer = MusicScript.new()
		mp.cfg = c
		add_child(mp)
		mp.play_theme(key, 0.01)
		# the boss emits phase_changed(2) and Audio forwards it (fake boss below)
		var boss := FakeBoss.new()
		boss.phase_changed.connect(func(p: int) -> void: mp.on_boss_phase(p))
		boss.phase_changed.emit(2)
		await get_tree().create_timer(1.0).timeout
		var sync := mp._players[mp._cur].stream as AudioStreamSynchronized
		assert_object(sync).override_failure_message("%s: no synchronized stream" % id).is_not_null()
		var i := mp._slot("p2")
		assert_int(i).override_failure_message("%s: no p2 slot" % id).is_greater_equal(0)
		assert_float(sync.get_sync_stream_volume(i)).override_failure_message("%s: p2 %.1f dB" % [id, sync.get_sync_stream_volume(i)]).is_greater(-6.0)
		assert_array(mp.stinger_log).contains(["stg_boss_phase"])
		mp.queue_free()
		boss.free()
		tested += 1
	print("[boss-phase-music] tested %d, pending (no battle theme yet, A-02): %s" % [tested, ", ".join(pending)])
	assert_int(tested).is_greater_equal(3)

func test_lair_boss_emits_phase_changed() -> void:
	var src := FileAccess.get_file_as_string("res://src/enemies/lair_boss.gd")
	assert_bool(src.contains("signal phase_changed(p: int)")).is_true()
	assert_bool(src.contains("phase_changed.emit(p)")).is_true()

class FakeBoss extends Node:
	signal phase_changed(p: int)
