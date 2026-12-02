## Found lore and the codex (fix-plan P1-14).
extends GdUnitTestSuite

func test_lore_pool_skips_read_and_other_places_and_respects_title() -> void:
	var lines := [
		{ "id": "a", "location": "swamp", "when": {} },
		{ "id": "b", "location": "swamp", "when": { "title_min": 3 } },
		{ "id": "c", "location": "forest", "when": {} },
		{ "id": "d", "location": "swamp", "when": { "title_max": 2 } },
	]
	var pool := StoryRules.lore_pool(lines, "swamp", { "a": true }, 0)
	assert_array(pool.map(func(l: Dictionary) -> String: return l.id)).is_equal(["d"])
	pool = StoryRules.lore_pool(lines, "swamp", {}, 3)
	assert_array(pool.map(func(l: Dictionary) -> String: return l.id)).is_equal(["a", "b"])

func test_every_lore_line_of_a_built_place_is_reachable_at_some_title() -> void:
	var dlg := Tune.table("dialogue")
	for t: String in ["1", "2", "3"]:
		var loc := String(dlg.locations[t])
		var all := {}
		for title in 5:
			for l: Dictionary in StoryRules.lore_pool(dlg.lore_lines, loc, {}, title):
				all[l.id] = true
		for l: Dictionary in dlg.lore_lines:
			if String(l.location) == loc:
				assert_bool(all.has(l.id)).override_failure_message("lore %s never offered" % l.id).is_true()

func test_threads_open_one_per_death_up_to_three() -> void:
	var m := MetaState.new()
	var data := Tune.table("dialogue")
	for i in 5:
		DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "bat" }, {}, data)
	assert_int(int(m.story.threads.swamp)).is_equal(3)

func test_codex_pages_open_what_was_met() -> void:
	# Arrange
	var m := MetaState.new()
	StoryRules.note_kill(m, "bat")
	StoryRules.note_kill(m, "bat")
	StoryRules.note_place(m, "swamp")
	m.story.gods_seen["perun"] = true
	var lore_id := String((Tune.table("dialogue").lore_lines as Array)[0].id)
	StoryRules.note_lore(m, lore_id)
	# Act
	var foes := CodexScreen.page("foes", m)
	var bat: Dictionary = foes.filter(func(e: Dictionary) -> bool: return e.title == String(Tune.table("enemies").bat.name))[0]
	# Assert
	assert_bool(bat.known).is_true()
	assert_str(String(bat.text)).contains("Повержено: 2")
	assert_int(CodexScreen.counts(CodexScreen.page("places", m)).x).is_equal(1)
	assert_int(CodexScreen.counts(CodexScreen.page("gods", m)).x).is_equal(1)
	assert_int(CodexScreen.counts(CodexScreen.page("letters", m)).x).is_equal(1)
	assert_int(CodexScreen.counts(CodexScreen.page("threads", m)).x).is_equal(0)

func test_every_weapon_kind_has_an_item_line() -> void:
	for t: String in ["weapons", "subweapons"]:
		for id: String in Tune.table(t):
			if not id.begins_with("_"):
				assert_str(WeaponDrop.item_line(id)).override_failure_message("no item line for %s" % id).is_not_empty()
