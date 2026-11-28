## Save round-trip (ADR-0003 § Validation Criteria): MetaState and RunState
## to_dict/from_dict, old files without new fields, RunRng states, RunBuild
## snapshot, and one write/read through SaveFile into user:// (temp + rename).
extends GdUnitTestSuite

const PATH := "user://test_run_save/save.json"

func after_test() -> void:
	var dir := DirAccess.open("user://test_run_save")
	if dir == null:
		return
	for f in dir.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_run_save/" + f))

func _run() -> RunState:
	var r := RunState.new()
	r.run_seed = 12345
	r.tier = 2
	r.room_k = 3
	r.stage = "haven"
	r.hp = 61.5
	r.embers = 87
	r.res = { "gears": 6, "cores": 1 }
	r.since_god = 1
	r.gap_need = 2
	r.reward = { "type": "god", "god": "perun" }
	r.build = RunBuild.from_arg("svarog_s:2,edge").to_dict()
	r.killed_by = "Трясинник"
	return r

func test_run_state_round_trip() -> void:
	var r := _run()
	assert_dict(RunState.from_dict(r.to_dict()).to_dict()).is_equal(r.to_dict())

func test_run_state_round_trip_through_json() -> void:
	var r := _run()
	var back: Dictionary = JSON.parse_string(JSON.stringify(r.to_dict()))
	assert_dict(RunState.from_dict(back).to_dict()).is_equal(r.to_dict())

func test_meta_round_trip_keeps_unknown_fields() -> void:
	var m := MetaState.from_dict({ "embers": 310, "runs": 4, "res": { "gears": 9 }, "bosses": { "kikimora": 2 }, "lanterns": { "brass": true } })
	var d := m.to_dict()
	assert_int(int(d.embers)).is_equal(310)
	assert_int(int(d.res.gears)).is_equal(9)
	assert_int(int(d.res.pearls)).is_equal(0)
	assert_dict(d.lanterns).is_equal({ "brass": true })
	assert_int(m.bosses_beaten()).is_equal(2)
	assert_dict(MetaState.from_dict(d).to_dict()).is_equal(d)

func test_old_file_without_fields_loads_defaults() -> void:
	var m := MetaState.from_dict({ "embers": 5 })
	assert_int(m.runs).is_equal(0)
	assert_dict(m.res).is_equal(MetaState.defaults().res)
	var r := RunState.from_dict({ "run_seed": 7 })
	assert_int(r.run_seed).is_equal(7)
	assert_int(r.gap_need).is_equal(1)
	assert_str(r.stage).is_equal("room")

func test_run_build_snapshot_round_trip() -> void:
	var b := RunBuild.from_arg("svarog_s:2,perun_d,edge:3,duo_storm")
	var c := RunBuild.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	assert_dict(c.to_dict()).is_equal(b.to_dict())
	assert_int(c.level("edge")).is_equal(3)
	assert_array(c.raisable()).is_equal(["kupala_s", "perun_d"])

func test_rng_states_continue_the_same_sequence() -> void:
	var a := RunRng.new(99)
	a.stream("doors").randi()
	a.stream("loot").randf()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(a.save_states()))
	var b := RunRng.new(99)
	b.load_states(saved)
	for i in 10:
		assert_int(b.stream("doors").randi()).is_equal(a.stream("doors").randi())
		assert_int(b.stream("loot").randi()).is_equal(a.stream("loot").randi())

func test_streams_are_independent() -> void:
	var a := RunRng.new(5)
	var b := RunRng.new(5)
	b.stream("loot").randi()
	assert_int(a.stream("doors").randi()).is_equal(b.stream("doors").randi())

func test_save_file_write_read_round_trip() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test_run_save"))
	var data := { "meta": MetaState.from_dict({ "embers": 42 }).to_dict(), "run": _run().to_dict() }
	assert_bool(SaveFile.write(PATH, data)).is_true()
	assert_bool(SaveFile.write(PATH, data)).is_true()
	assert_bool(FileAccess.file_exists("user://test_run_save/save.tmp")).is_false()
	var d := SaveFile.read(PATH)
	assert_int(int(d.version)).is_equal(SaveFile.VERSION)
	assert_int(MetaState.from_dict(d.meta).embers).is_equal(42)
	assert_dict(RunState.from_dict(d.run).to_dict()).is_equal(_run().to_dict())

func _put(text: String, path: String = PATH) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test_run_save"))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _bad_files() -> int:
	return Array(DirAccess.get_files_at("user://test_run_save")).filter(func(x: String) -> bool: return x.begins_with("save.bad.")).size()

func test_broken_file_quarantined_and_empty_without_backup() -> void:
	_put("{ not json")
	assert_dict(SaveFile.read(PATH)).is_empty()
	assert_int(_bad_files()).is_equal(1)
	assert_bool(FileAccess.file_exists(PATH)).is_false()

func test_broken_file_falls_back_to_backup() -> void:
	# Review P1-5: the previous save survives a broken write.
	var data := { "meta": MetaState.from_dict({ "embers": 42 }).to_dict(), "run": null }
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test_run_save"))
	assert_bool(SaveFile.write(PATH, data)).is_true()
	assert_bool(SaveFile.write(PATH, data)).is_true()
	assert_bool(FileAccess.file_exists(SaveFile.bak_path(PATH))).is_true()
	_put("{ not json")
	var d := SaveFile.read(PATH)
	assert_int(MetaState.from_dict(d.meta).embers).is_equal(42)

func test_newer_file_is_foreign_and_untouched() -> void:
	var text := JSON.stringify({ "version": SaveFile.VERSION + 1, "meta": { "embers": 9 } })
	_put(text)
	var d := SaveFile.read(PATH)
	assert_bool(bool(d.get("_foreign", false))).is_true()
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal(text)

func test_older_file_keeps_a_copy_once() -> void:
	_put(JSON.stringify({ "version": 3, "meta": { "embers": 5 } }))
	SaveFile.read(PATH)
	assert_bool(FileAccess.file_exists("user://test_run_save/save.v3.json")).is_true()

func test_read_without_side_effects_moves_nothing() -> void:
	_put("{ not json")
	assert_dict(SaveFile.read(PATH, false)).is_empty()
	assert_bool(FileAccess.file_exists(PATH)).is_true()
	assert_int(_bad_files()).is_equal(0)

func test_game_never_writes_over_a_newer_save() -> void:
	var text := JSON.stringify({ "version": SaveFile.VERSION + 1, "meta": { "embers": 9 } })
	_put(text)
	var g: Node = auto_free((load("res://src/core/game.gd") as GDScript).new())
	g.set("save_path", PATH)
	g.call("load_save")
	assert_bool(bool(g.get("save_locked"))).is_true()
	assert_bool(bool(g.call("write_save"))).is_false()
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal(text)
