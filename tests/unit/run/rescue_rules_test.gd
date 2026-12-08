## Найденные NPC (rescue.json, owner 2026-12-01): who stands in the yard of a
## new save, where each NPC is met, the fallback, the arrival news, the old
## save migration, and that the base only gates them in a real run.
## Reads the shipped rescue.json and base.json for the data checks.
extends GdUnitTestSuite

func _tbl() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rescue.json"))

func _base() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/base.json"))

func _meta(runs: int = 0) -> MetaState:
	var m := MetaState.new()
	m.runs = runs
	return m

func after_test() -> void:
	RescueRules.enforce = false

func test_every_npc_row_is_a_base_station_with_art_text_and_one_option() -> void:
	var t := _tbl()
	var ids: Array = []
	for row: Dictionary in _base().stations:
		ids.append(String(row.id))
	for id: String in t.npcs:
		var r: Dictionary = t.npcs[id]
		assert_bool(id in ids).override_failure_message("%s is no base station" % id).is_true()
		assert_bool(id in (t.order as Array)).override_failure_message("%s not in order" % id).is_true()
		assert_str(String(r.land)).is_not_empty()
		assert_int(int(r.room)).is_between(1, 3)
		assert_str(String(r.text)).is_not_empty()
		assert_str(String((r.art as Dictionary).npc)).is_equal(id)
		assert_int((r.options as Array).size()).is_equal(1)

func test_new_save_starts_with_only_the_pryakha_kapishe_and_tree() -> void:
	RescueRules.enforce = true
	var m := _meta(0)
	var open: Array = []
	for row: Dictionary in Base.station_rows():
		if Base.station_open(row, m):
			open.append(String(row.id))
	assert_bool("dolya" in open).is_true()
	assert_bool("chur" in open).is_true()
	assert_bool("gate" in open).is_true()
	for id in ["potap", "sova", "bayun", "ofenya", "prorok", "morena"]:
		assert_bool(id in open).override_failure_message("%s stands in a new yard" % id).is_false()

func test_checks_and_tests_see_every_npc_as_before() -> void:
	RescueRules.enforce = false
	var m := _meta(0)
	for row: Dictionary in Base.station_rows():
		if String(row.id) in ["potap", "sova", "bayun"]:
			assert_bool(Base.station_open(row, m)).is_true()

func test_found_flag_opens_the_station() -> void:
	RescueRules.enforce = true
	var m := _meta(1)
	var potap := {}
	for row: Dictionary in Base.station_rows():
		if String(row.id) == "potap":
			potap = row
	assert_bool(Base.station_open(potap, m)).is_false()
	RescueRules.mark_found("potap", m.story, _tbl())
	assert_bool(Base.station_open(potap, m)).is_true()

func test_pryakha_and_kapishe_are_never_met_in_a_run() -> void:
	var t := _tbl()
	assert_bool(RescueRules.is_rescued_npc("dolya", t)).is_false()
	assert_bool(RescueRules.is_rescued_npc("chur", t)).is_false()
	assert_bool(RescueRules.found("dolya", {}, 0, t)).is_true()

func test_due_by_land_and_room() -> void:
	var t := _tbl()
	assert_str(RescueRules.due("swamp", 1, {}, 0, [], t)).is_equal("")
	assert_str(RescueRules.due("swamp", 2, {}, 0, [], t)).is_equal("potap")
	# Потап found: the next shrine of the swamp has the cat
	assert_str(RescueRules.due("swamp", 3, { "found_potap": true }, 0, [], t)).is_equal("bayun")
	# a skipped shrine: both are due at room 3, one at a time in order
	assert_str(RescueRules.due("swamp", 3, {}, 0, [], t)).is_equal("potap")
	assert_str(RescueRules.due("swamp", 3, {}, 0, ["potap"], t)).is_equal("bayun")
	assert_str(RescueRules.due("forest", 1, {}, 0, [], t)).is_equal("prorok")
	assert_str(RescueRules.due("forest", 2, { "found_prorok": true }, 0, [], t)).is_equal("sova")
	assert_str(RescueRules.due("frost", 1, {}, 0, [], t)).is_equal("ofenya")
	assert_str(RescueRules.due("bridge", 3, {}, 0, [], t)).is_equal("")

func test_fallback_brings_them_on_their_own() -> void:
	var t := _tbl()
	var fb := int(t.npcs.sova.fallback_runs)
	assert_int(fb).is_greater(0)
	assert_bool(RescueRules.found("sova", {}, fb - 1, t)).is_false()
	assert_bool(RescueRules.found("sova", {}, fb, t)).is_true()
	assert_str(RescueRules.due("forest", 2, { "found_prorok": true }, fb, [], t)).is_equal("")
	# the Пророк has none: he waits after the first boss, at the forest's first shrine
	assert_bool(RescueRules.found("prorok", {}, 99, t)).is_false()

func test_mark_found_queues_the_npcs_own_first_line_event() -> void:
	var m := _meta(1)
	assert_bool(RescueRules.mark_found("potap", m.story, _tbl())).is_true()
	assert_bool(RescueRules.mark_found("potap", m.story, _tbl())).is_false()
	assert_bool(m.story.flags.has("found_potap")).is_true()
	assert_array(m.story.fresh).is_equal([{ "event": "first_visit", "npc": "potap" }])
	RescueRules.mark_found("ofenya", m.story, _tbl())
	assert_dict(m.story.fresh[1]).is_equal({ "event": "boss_beaten", "n": 1, "npc": "ofenya" })

func test_arrival_event_is_taken_only_by_that_npcs_line() -> void:
	var m := _meta(2)
	m.story.visits = 3
	RescueRules.mark_found("potap", m.story, _tbl())
	var ev := DialogueRules.events_of(m)
	var potap := { "id": "potap_first", "npc": "potap", "when": { "event": "first_visit" } }
	var sova := { "id": "sova_first", "npc": "sova", "when": { "event": "first_visit" } }
	assert_int(DialogueRules.match_event(potap, ev, m)).is_equal(0)
	assert_int(DialogueRules.match_event(sova, ev, m)).is_equal(-1)

func test_ofenya_first_answers_his_late_arrival() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/dialogue.json"))
	var line := {}
	for l: Dictionary in d.lines:
		if String(l.id) == "ofenya_first":
			line = l
	var m := _meta(9)
	m.story.visits = 9
	RescueRules.mark_found("ofenya", m.story, _tbl())
	assert_int(DialogueRules.match_event(line, DialogueRules.events_of(m), m)).is_greater_equal(0)

func test_settle_new_save_keeps_the_yard_empty() -> void:
	var m := _meta(0)
	assert_array(RescueRules.settle(m, _tbl())).is_empty()
	assert_bool(m.story.flags.has(RescueRules.SAVE_FLAG)).is_true()
	assert_bool(m.story.flags.has("found_potap")).is_false()

func test_settle_old_save_finds_everyone_quietly() -> void:
	var m := _meta(6)
	assert_array(RescueRules.settle(m, _tbl())).is_empty()
	for id: String in _tbl().npcs:
		assert_bool(m.story.flags.has("found_" + id)).is_true()
	assert_array(m.story.get("fresh", [])).is_empty()

func test_settle_brings_the_fallback_ones_with_news() -> void:
	var t := _tbl()
	var m := _meta(0)
	RescueRules.settle(m, t)
	m.runs = int(t.npcs.potap.fallback_runs)
	assert_array(RescueRules.settle(m, t)).contains(["potap"])
	assert_bool(m.story.flags.has("found_potap")).is_true()
	assert_bool(m.story.flags.has("found_ofenya")).is_false()
