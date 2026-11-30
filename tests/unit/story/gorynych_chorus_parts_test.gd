## r4 ТЗ-WR-01: every Горыныч chorus line is a list of parts, one head each, with
## no «С:/Л:/П:» labels; the row's ru is the parts joined; a choice line keeps
## its buttons for the last part only (they are the row's options, shown after
## the last part by RunDirector._gor_choice).
extends GdUnitTestSuite

const LABELS := ["С: ", "Л: ", "П: "]
const HEADS := ["mid", "left", "right"]

func _rows(f: String, key: String) -> Array:
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/" + f))
	return (p as Dictionary).get(key, []) if p is Dictionary else (p as Array if p is Array else [])

func _gor_rows() -> Array:
	var out: Array = []
	for f: String in ["dialogue.json", "navi_boss_lines.json"]:
		var rows: Array = _rows(f, "boss_lines")
		if rows.is_empty():
			var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/" + f))
			if p is Array:
				rows = p
		for l: Variant in rows:
			if l is Dictionary and String((l as Dictionary).get("boss", "")) == "gorynych":
				out.append(l)
	return out

func test_there_are_gorynych_lines() -> void:
	assert_int(_gor_rows().size()).is_greater_equal(26)

func test_no_head_labels_left_in_data() -> void:
	for f: String in ["dialogue.json", "navi_boss_lines.json", "navi_scenes.json", "navi.json"]:
		var t := FileAccess.get_file_as_string("res://assets/data/" + f)
		for lab: String in LABELS:
			assert_bool(t.contains("\"" + lab) or t.contains(". " + lab) or t.contains("! " + lab) or t.contains("? " + lab) or t.contains("… " + lab)).override_failure_message("%s still has «%s»" % [f, lab]).is_false()

func test_every_line_has_parts_and_the_join_is_its_ru() -> void:
	for l: Dictionary in _gor_rows():
		var parts: Array = l.get("parts", [])
		assert_int(parts.size()).override_failure_message("%s has no parts" % l.id).is_greater(0)
		for p: Dictionary in parts:
			assert_array(HEADS).contains([String(p.get("head", ""))])
			assert_str(String(p.get("text", ""))).is_not_empty()
		assert_str(StoryRules.chorus_join(l)).override_failure_message(String(l.id)).is_equal(String(l.ru))

func test_choice_line_has_three_heads_and_its_options() -> void:
	var offer := {}
	for l: Dictionary in _gor_rows():
		if String(l.get("id", "")) == "gor_choice":
			offer = l
	assert_int((offer.get("parts", []) as Array).size()).is_equal(3)
	assert_int((offer.get("options", []) as Array).size()).is_equal(2)
	for p: Variant in offer.parts:
		assert_bool((p as Dictionary).has("options")).is_false()

func test_parts_carry_head_names_and_colours() -> void:
	var cfg := StoryRules.chorus_cfg()
	var parts := StoryRules.chorus_parts({ "parts": [{ "head": "left", "ru": "Помним." }] }, cfg)
	assert_int(parts.size()).is_equal(1)
	assert_str(String(parts[0].name)).is_equal("Левая голова")
	assert_str(String(parts[0].text)).is_equal("Помним.")
	assert_that(parts[0].colour).is_equal(Color("#C9A0A0"))
	assert_str(StoryRules.chorus_banner(parts[0])).is_equal("Левая голова: Помним.")
	assert_float(StoryRules.chorus_gap(cfg)).is_equal(1.6)

func test_line_without_parts_gives_none() -> void:
	assert_array(StoryRules.chorus_parts({ "ru": "x" }, StoryRules.chorus_cfg())).is_empty()

func test_offer_passes_the_parts_through() -> void:
	var m := MetaState.new()
	m.story.flags["won_4"] = true
	var o := StoryRules.gor_choice_offer(m, StoryRules.boss_bank(), 4)
	assert_int((o.get("parts", []) as Array).size()).is_equal(3)
