## LocCheck (redesign-plan Т-12): the validator finds rows with no English,
## placeholder mismatches, STALE rows and text keys missing from the table.
extends GdUnitTestSuite

func _rows() -> Array:
	return [
		PackedStringArray(["key", "ru", "en", "context"]),
		PackedStringArray(["DLG_A", "Ждан вернулся.", "Zhdan is back.", "dialogue.json"]),
		PackedStringArray(["DLG_B", "Ещё не переведено", "", "dialogue.json"]),
		PackedStringArray(["gd:1", "%d душ из %d", "%d souls", "run_summary"]),
		PackedStringArray(["gd:2", "Привет, {hero}", "Hail, {name}", "base"]),
		PackedStringArray(["gd:3", "Урон %d%%", "Damage %d%%", "rune"]),
		PackedStringArray(["DLG_C", "Новый текст", "Old text", "STALE dialogue.json"]),
	]

func test_missing_lists_untranslated_keys() -> void:
	assert_array(Array(LocCheck.missing(_rows()))).contains_exactly(["DLG_B"])

func test_placeholder_mismatch_is_reported() -> void:
	assert_array(Array(LocCheck.bad_placeholders(_rows()))).contains_exactly(["gd:1", "gd:2"])

func test_stale_rows_are_reported() -> void:
	assert_array(Array(LocCheck.stale(_rows()))).contains_exactly(["DLG_C"])

func test_unknown_keys() -> void:
	assert_array(Array(LocCheck.unknown_keys(_rows(), ["DLG_A", "DLG_Z"]))).contains_exactly(["DLG_Z"])

func test_coverage_share() -> void:
	assert_float(LocCheck.coverage(_rows())).is_equal_approx(5.0 / 6.0, 0.0001)
	assert_float(LocCheck.coverage([PackedStringArray(["key", "ru", "en"])])).is_equal(1.0)

func test_missing_column_reports_nothing() -> void:
	assert_array(Array(LocCheck.missing([PackedStringArray(["key", "ru"])], "en"))).is_empty()
