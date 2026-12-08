## r4 ТЗ-UX-12: one name per rune slot on every screen. build_slots.json is the
## only source; the HUD bar, the rune card and «Сборка» read RunBuild.SLOT_LABEL.
extends GdUnitTestSuite

const SLOTS := ["strike", "dash", "flare", "aura", "passive", "duo", "legend", "rest"]

func test_every_slot_has_a_name_from_build_slots() -> void:
	for s: String in SLOTS:
		assert_str(String(RunBuild.SLOT_LABEL.get(s, ""))).override_failure_message("slot %s has no name" % s).is_not_empty()

func test_aura_slot_is_siyanie() -> void:
	assert_str(String(RunBuild.SLOT_LABEL["aura"])).is_equal("Сияние")

func test_slot_labels_from_reads_only_rows_with_ru() -> void:
	var got := RunBuild.slot_labels_from({ "slots": { "aura": { "text": "slot.aura", "ru": "Сияние" }, "bad": 3 } })
	assert_dict(got).is_equal({ "aura": "Сияние" })
	assert_dict(RunBuild.slot_labels_from(null)).is_empty()

func test_build_bar_has_no_second_dictionary() -> void:
	var bar: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/build_bar.json"))
	assert_bool((bar as Dictionary).has("labels")).is_false()

func test_no_other_file_spells_the_aura_slot() -> void:
	var bad: Array[String] = []
	for f: String in DirAccess.get_files_at("res://assets/data/"):
		if f.ends_with(".json") and f != "build_slots.json":
			var t := FileAccess.get_file_as_string("res://assets/data/" + f)
			if t.contains("\"Аура\"") or t.contains("\"Сияние\""):
				bad.append(f)
	_scan_gd("res://src/", bad)
	assert_array(bad).override_failure_message("slot name spelled outside build_slots.json: %s" % ", ".join(bad)).is_empty()

func _scan_gd(dir: String, bad: Array[String]) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		_scan_gd(dir + d + "/", bad)
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			var t := FileAccess.get_file_as_string(dir + f)
			if t.contains("\"Аура\"") or t.contains("\"Сияние\""):
				bad.append(dir + f)
