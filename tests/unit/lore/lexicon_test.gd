## r4 ТЗ-WB-01: one in-world word per thing. lexicon.json lists the phrases that
## used to name two things at once («Нить Мокоши» as a revive, «Хозяин места»
## as a mini-boss); none of them may come back into assets/data outside the
## files the lexicon allows.
extends GdUnitTestSuite

const DATA_DIR := "res://assets/data/"
const LEXICON := "res://assets/data/lexicon.json"

func _lexicon() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEXICON))
	return parsed if parsed is Dictionary else {}

func test_lexicon_terms_have_ru_and_en() -> void:
	var lx := _lexicon()
	assert_bool(lx.is_empty()).is_false()
	for id: String in lx:
		if id.begins_with("_") or id == "forbidden":
			continue
		var row: Dictionary = lx[id]
		assert_str(String(row.get("ru", ""))).override_failure_message("%s has no ru" % id).is_not_empty()
		assert_str(String(row.get("en", ""))).override_failure_message("%s has no en" % id).is_not_empty()

func test_revive_and_warden_names_come_from_the_lexicon() -> void:
	assert_str(Lexicon.ru("knot_pryaha")).is_equal("Узелок Пряхи")
	assert_str(Lexicon.ru("warden")).is_equal("Сторож тропы")
	assert_str(Lexicon.ru("no_such_term", "x")).is_equal("x")
	assert_str(Lexicon.ru_in({ "a": { "ru": "б" } }, "a")).is_equal("б")

func test_forbidden_phrases_stay_out_of_data_files() -> void:
	var forbidden: Dictionary = _lexicon().get("forbidden", {})
	assert_int(forbidden.size()).is_greater(1)
	var bad: Array[String] = []
	for f: String in DirAccess.get_files_at(DATA_DIR):
		if not f.ends_with(".json") or f == "lexicon.json":
			continue
		var text := FileAccess.get_file_as_string(DATA_DIR + f)
		for phrase: String in forbidden:
			if phrase.begins_with("_"):
				continue
			if text.contains(phrase) and not f in (forbidden[phrase] as Array):
				bad.append("%s: «%s»" % [f, phrase])
	assert_array(bad).override_failure_message("old double-meaning words in data: %s" % ", ".join(bad)).is_empty()

func test_mokosh_thread_is_only_her_rune() -> void:
	var allowed: Array = (_lexicon().get("forbidden", {}) as Dictionary).get("Нить Мокоши", [])
	assert_array(allowed).contains(["runes.json"])
	var runes: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_DIR + "runes.json"))
	assert_str(String(((runes as Dictionary).get("mokosh_s", {}) as Dictionary).get("name", ""))).is_equal("Нить Мокоши")
