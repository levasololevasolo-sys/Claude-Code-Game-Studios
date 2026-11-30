## Route doors (TZ GD-01 / LD-4): the next_loc door of every swap-slot
## location reads fully in English through the shipped strings.csv: the
## «Дальше: %s» label and the «Хозяин: %s» / «Добыча: %s» sign lines.
extends GdUnitTestSuite

const CYR := "[Ѐ-ӿ]"

func after_test() -> void:
	Loc.reset()
	Loc.lang = "ru"
	TranslationServer.set_locale("ru")

func _has_cyr(s: String) -> bool:
	var rx := RegEx.new()
	rx.compile(CYR)
	return rx.search(s) != null

func test_route_door_lines_translate_to_english_without_cyrillic() -> void:
	# Arrange: the shipped table, English
	var built := Loc.build(Loc.read_csv(Loc.CSV_PATH), "en")
	var locs: Dictionary = Tune.table("locations")
	for k: String in ["2", "3"]:
		var info := RunDirector.route_door(k, locs, {}, {})
		var label := "Дальше: %s" % String(info.arg)
		# Act
		var texts: Array = [label]
		texts.append_array(info.lines)
		# Assert
		assert_int((info.lines as Array).size()).is_equal(2)
		for txt: Variant in texts:
			var en := Loc.lookup(String(txt), "en", built.table, built.templates)
			assert_bool(_has_cyr(en)).override_failure_message("untranslated: %s -> %s" % [txt, en]).is_false()

func test_route_door_lines_keep_russian_source() -> void:
	# Arrange / Act
	var info := RunDirector.route_door("2", Tune.table("locations"), {}, {})
	# Assert: Russian is the source text drawn under "ru"
	assert_str(String(info.lines[0])).starts_with("Хозяин: ")
	assert_str(String(info.lines[1])).starts_with("Добыча: ")
