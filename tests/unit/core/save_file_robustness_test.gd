## SaveFile robustness (QA-08, qa-lead ТЗ 29.11): an empty file, JSON cut off
## mid-write, fields of a foreign type, versions 1/2/3 -> 4, version 99, a
## temp file without its main file. The game never stops on a save, a broken
## slot reads as «повреждён» (or «восстановлен из резервной копии» when a copy
## is used), the backup is kept. Fixtures: tests/fixtures/saves/ (one per case).
## File I/O is the system under test here: every case works in its own folder
## under user://qa08_test/ and removes it afterwards.
extends GdUnitTestSuite

const FIX: String = "res://tests/fixtures/saves/"
const ROOT: String = "user://qa08_test"

var _dir: String = ""

func before_test() -> void:
	_dir = ROOT.path_join(str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(_dir)

func after_test() -> void:
	_rm(ROOT)

func _rm(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm(path.path_join(sub))
	DirAccess.remove_absolute(path)

## Copies fixture `name` to <case dir>/<as_file>; returns the slot path.
func _put(name: String, as_file: String = "slot_1.json") -> String:
	var dst := _dir.path_join(as_file)
	var f := FileAccess.open(dst, FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(FIX + name))
	f.close()
	return _dir.path_join("slot_1.json")

func _slot() -> String:
	return _dir.path_join("slot_1.json")

func _files() -> PackedStringArray:
	return DirAccess.get_files_at(_dir)

# ---------------- broken main file ----------------

func test_empty_file_without_backup_is_corrupt_and_reads_empty() -> void:
	var p := _put("empty.json")
	assert_str(SaveFile.status(p)).is_equal("corrupt")
	assert_dict(SaveFile.read(p, false)).is_empty()

func test_truncated_json_without_backup_is_corrupt() -> void:
	var p := _put("truncated.json")
	assert_str(SaveFile.status(p)).is_equal("corrupt")
	assert_dict(SaveFile.read(p, false)).is_empty()

func test_meta_not_an_object_counts_as_broken() -> void:
	var p := _put("meta_not_object.json")
	assert_str(SaveFile.status(p)).is_equal("corrupt")

func test_truncated_file_with_backup_reads_the_backup_and_keeps_the_broken_one() -> void:
	var p := _put("truncated.json")
	_put("good_v4.json", "slot_1.bak.json")
	assert_str(SaveFile.status(p)).is_equal("restored")
	var d := SaveFile.read(p)
	assert_int(int(d.meta.embers)).is_equal(340)
	var bad := Array(_files()).filter(func(f: String) -> bool: return f.begins_with("slot_1.bad."))
	assert_int(bad.size()).is_equal(1)
	assert_bool(FileAccess.file_exists(SaveFile.bak_path(p))).is_true()

func test_menu_read_of_a_broken_file_moves_nothing() -> void:
	var p := _put("empty.json")
	_put("good_v4.json", "slot_1.bak.json")
	SaveFile.read(p, false)
	assert_bool(FileAccess.file_exists(p)).is_true()
	assert_int(_files().size()).is_equal(2)

# ---------------- cut-off write ----------------

func test_temp_file_without_main_file_is_read() -> void:
	_put("good_v4.json", "slot_1.tmp")
	var p := _slot()
	assert_str(SaveFile.status(p)).is_equal("restored")
	assert_int(int(SaveFile.read(p, false).meta.runs)).is_equal(12)

func test_nothing_at_all_is_missing() -> void:
	assert_str(SaveFile.status(_slot())).is_equal("missing")
	assert_dict(SaveFile.read(_slot(), false)).is_empty()

func test_write_keeps_the_previous_file_as_backup() -> void:
	var p := _slot()
	assert_bool(SaveFile.write(p, { "meta": { "embers": 1 } })).is_true()
	assert_bool(SaveFile.write(p, { "meta": { "embers": 2 } })).is_true()
	assert_int(int(SaveFile.read(p, false).meta.embers)).is_equal(2)
	var bak: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveFile.bak_path(p)))
	assert_int(int(bak.meta.embers)).is_equal(1)
	assert_bool(FileAccess.file_exists(p.get_basename() + ".tmp")).is_false()

# ---------------- foreign field types ----------------

func test_fields_of_a_foreign_type_go_back_to_defaults() -> void:
	var p := _put("wrong_types.json")
	var d := SaveFile.read(p, false)
	assert_int(int(d.meta.embers)).is_equal(0)
	assert_int(int(d.meta.runs)).is_equal(0)
	assert_int(int(d.meta.wins)).is_equal(3)
	assert_int(int(d.meta.res.gears)).is_equal(0)
	assert_int(int(d.meta.res.bronze)).is_equal(5)
	assert_str(String(d.meta.weapon)).is_equal("stick")
	assert_bool(d.has("run")).is_false()
	assert_array(d._repaired).contains(["meta.embers", "meta.runs", "meta.res.gears", "meta.weapon", "run"])

func test_repaired_meta_loads_into_meta_state() -> void:
	var d := SaveFile.read(_put("wrong_types.json"), false)
	var m := MetaState.from_dict(d.meta)
	assert_int(m.wins).is_equal(3)
	assert_int(m.embers).is_equal(0)

func test_version_of_a_foreign_type_reads_as_oldest_and_migrates() -> void:
	var d := SaveFile.read(_put("version_garbage.json"), false)
	assert_int(int(d.version)).is_equal(SaveFile.VERSION)
	assert_int(int(d.meta.embers)).is_equal(10)

# ---------------- versions ----------------

func test_version_1_migrates_to_current() -> void:
	var d := SaveFile.read(_put("v1.json"), false)
	assert_int(int(d.version)).is_equal(SaveFile.VERSION)
	assert_bool(d.meta.has("armor")).is_true()
	assert_bool(d.meta.has("difficulty")).is_true()
	assert_int(int(d.meta.embers)).is_equal(120)

func test_version_2_migrates_and_fills_the_run_story_fields() -> void:
	var d := SaveFile.read(_put("v2.json"), false)
	assert_int(int(d.version)).is_equal(SaveFile.VERSION)
	assert_bool(d.run.has("story_ev")).is_true()
	assert_bool(bool(d.meta.story.flags.get("prologue_seen", false))).is_true()

func test_version_3_migrates_and_keeps_a_copy_of_the_old_file() -> void:
	var p := _put("v3.json")
	var d := SaveFile.read(p)
	assert_int(int(d.version)).is_equal(SaveFile.VERSION)
	assert_str(String(d.meta.difficulty)).is_equal(Difficulty.DEFAULT)
	assert_bool(FileAccess.file_exists(p.get_basename() + ".v3.json")).is_true()

func test_version_99_is_foreign_and_left_untouched() -> void:
	var p := _put("v99.json")
	var before := FileAccess.get_file_as_string(p)
	var d := SaveFile.read(p)
	assert_bool(bool(d.get("_foreign", false))).is_true()
	assert_str(SaveFile.status(p)).is_equal("foreign")
	assert_str(FileAccess.get_file_as_string(p)).is_equal(before)
	assert_int(_files().size()).is_equal(1)

# ---------------- what the menu says ----------------

func test_menu_line_of_a_broken_slot_says_damaged() -> void:
	assert_str(MainMenu.slot_line(2, { "broken": true })).is_equal("Слот 2 · повреждён")
	assert_bool(MainMenu.playable({ "broken": true })).is_false()

func test_menu_line_of_a_restored_slot_says_restored_and_is_playable() -> void:
	var s := { "runs": 1, "wins": 0, "embers": 3, "difficulty": "", "run_on": false, "restored": true }
	assert_str(MainMenu.slot_line(3, s)).is_equal("Слот 3 · восстановлен из резервной копии")
	assert_bool(MainMenu.playable(s)).is_true()
