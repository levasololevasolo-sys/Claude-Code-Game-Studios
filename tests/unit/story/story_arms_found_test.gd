## story.arms_found, the Перековка «found» gate (late-weapons-prices.md §3.4, AC 8.2).
extends GdUnitTestSuite

func test_note_weapon_counts_each_kind() -> void:
	var m := MetaState.new()
	var ev: Array = []
	var before := int(m.story.weapons_found)
	StoryRules.note_weapon(m, ev, "batog")
	StoryRules.note_weapon(m, ev, "batog")
	assert_int(int(m.story.arms_found.batog)).is_equal(2)
	assert_int(int(m.story.weapons_found)).is_equal(before + 2)

func test_old_save_has_empty_arms_found() -> void:
	assert_dict(MetaState.from_dict({ "story": {} }).story.arms_found).is_empty()

func test_arms_found_round_trips_as_int() -> void:
	var m := MetaState.new()
	StoryRules.note_weapon(m, [], "batog")
	StoryRules.note_weapon(m, [], "batog")
	var back := MetaState.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	assert_int(typeof(back.story.arms_found.batog)).is_equal(TYPE_INT)
	assert_int(int(back.story.arms_found.batog)).is_equal(2)
