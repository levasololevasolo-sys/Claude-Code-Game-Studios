## SaveSlots.delete_save / delete_slot (QA-05 follow-up): deleting a slot also
## removes its slot_N.bak.json, so the slot reads "missing" instead of being
## restored from the backup (menu_check could not run twice). Files live under
## user://slots_delete_test/ only.
extends GdUnitTestSuite

const ROOT: String = "user://slots_delete_test"

func before_test() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)

func after_test() -> void:
	for f in DirAccess.get_files_at(ROOT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT.path_join(f)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT))

func test_save_files_lists_backup_and_temp() -> void:
	var p := ROOT.path_join("slot_3.json")
	assert_array(Array(SaveSlots.save_files(p))).contains_exactly([p, ROOT.path_join("slot_3.bak.json"), ROOT.path_join("slot_3.tmp")])

func test_slot_path_files_match_save_file_backup() -> void:
	assert_str(SaveSlots.save_files(SaveSlots.slot_path(2))[1]).is_equal(SaveFile.bak_path(SaveSlots.slot_path(2)))

func test_delete_removes_save_and_backup() -> void:
	var p := ROOT.path_join("slot_1.json")
	var meta := MetaState.new()
	assert_bool(SaveFile.write(p, { "version": SaveFile.VERSION, "meta": meta.to_dict() })).is_true()
	assert_bool(SaveFile.write(p, { "version": SaveFile.VERSION, "meta": meta.to_dict() })).is_true()
	assert_bool(FileAccess.file_exists(SaveFile.bak_path(p))).is_true()
	SaveSlots.delete_save(p)
	assert_bool(FileAccess.file_exists(p)).is_false()
	assert_bool(FileAccess.file_exists(SaveFile.bak_path(p))).is_false()
	assert_str(SaveFile.status(p)).is_equal("missing")
