## Main line scenes (redesign Н-1, prologue-and-endings §2-5): which scenes a
## win plays (StoryRules.win_scenes), step conditions (StoryRules.step_ok),
## the scenes.json data of koschei_first, koschei_truth, bridge_whole, ending,
## epilogue_base, and Finale's pure helpers.
extends GdUnitTestSuite

const TRIG: Dictionary = { "truth_wins_min": 1, "ending_wins_min": 4 }

func test_first_win_plays_koschei_first_then_first_win() -> void:
	# Arrange / Act
	var ids := StoryRules.win_scenes(0, false, {}, TRIG)
	# Assert
	assert_array(ids).is_equal(["koschei_first", "first_win"])

func test_second_needle_win_plays_the_truth_once() -> void:
	assert_array(StoryRules.win_scenes(1, true, {}, TRIG)).is_equal(["koschei_truth"])
	assert_array(StoryRules.win_scenes(2, true, { "koschei_truth_seen": true }, TRIG)).is_empty()

func test_win_without_needle_after_the_first_plays_nothing() -> void:
	assert_array(StoryRules.win_scenes(6, false, {}, TRIG)).is_empty()

func test_fifth_needle_win_plays_the_true_end() -> void:
	var ids := StoryRules.win_scenes(4, true, { "koschei_truth_seen": true }, TRIG)
	assert_array(ids).is_equal(["bridge_whole"])

func test_true_end_comes_after_an_unseen_truth() -> void:
	assert_array(StoryRules.win_scenes(4, true, {}, TRIG)).is_equal(["koschei_truth", "bridge_whole"])

func test_true_end_never_plays_twice() -> void:
	assert_array(StoryRules.win_scenes(9, true, { "finale_seen": true, "koschei_truth_seen": true }, TRIG)).is_empty()

func test_step_without_if_always_plays() -> void:
	assert_bool(StoryRules.step_ok({ "who": "x" }, {})).is_true()

func test_step_if_checks_flags_and_needle() -> void:
	var st := { "if": { "flags_all": ["ending_crossed"], "flags_none": ["potap_forgiven"] } }
	assert_bool(StoryRules.step_ok(st, { "ending_crossed": true })).is_true()
	assert_bool(StoryRules.step_ok(st, { "ending_crossed": true, "potap_forgiven": true })).is_false()
	assert_bool(StoryRules.step_ok(st, {})).is_false()
	assert_bool(StoryRules.step_ok({ "if": { "needle": false } }, {}, true)).is_false()
	assert_bool(StoryRules.step_ok({ "if": { "needle": false } }, {}, false)).is_true()

func test_all_main_line_scenes_exist_with_steps() -> void:
	var t := Tune.table("scenes")
	for id: String in ["koschei_first", "first_win", "koschei_truth", "ending", "epilogue_base"]:
		assert_bool(t.has(id)).override_failure_message(id).is_true()
		assert_int((t[id].get("steps", []) as Array).size()).override_failure_message(id).is_greater(2)
	for part: String in ["chamber", "near", "pass", "near_after"]:
		assert_int((t.bridge_whole.get(part, []) as Array).size()).override_failure_message(part).is_greater(0)
	assert_array(t.bridge_whole.sets).contains(["finale_seen"])

func test_first_win_has_no_koschei_and_koschei_first_has_him() -> void:
	# The first-win scene is now act I's end on the bridge and at the outpost.
	var t := Tune.table("scenes")
	for st: Dictionary in t.first_win.steps:
		assert_str(String(st.get("who", ""))).is_not_equal("koschei")
	var whos: Array = (t.koschei_first.steps as Array).map(func(s: Dictionary) -> String: return String(s.get("who", "")))
	assert_array(whos).contains(["koschei", "old_man"])

func test_ending_choice_sets_exactly_one_branch() -> void:
	# Arrange: the choice step of the ending scene
	var steps: Array = Tune.table("scenes").ending.steps
	var choice: Dictionary = steps[0]
	assert_str(String(choice.get("choice", ""))).is_equal("ending")
	var m := MetaState.new()
	# Act: «Перейти мост»
	StoryRules.choose(m, "ending", String((choice.options as Array)[0].id))
	# Assert: cross steps play, stay steps do not
	var cross := 0
	var stay := 0
	for st: Dictionary in steps:
		if not st.has("if") or not StoryRules.step_ok(st, m.story.flags):
			continue
		var w: Dictionary = st["if"]
		if (w.get("flags_all", []) as Array).has("ending_crossed"):
			cross += 1
		if (w.get("flags_all", []) as Array).has("ending_stayed"):
			stay += 1
	assert_int(cross).is_greater(0)
	assert_int(stay).is_equal(0)

func test_epilogue_has_one_last_caption_per_branch() -> void:
	var steps: Array = Tune.table("scenes").epilogue_base.steps
	for flags: Dictionary in [{ "ending_crossed": true }, {}]:
		var n := 0
		for st: Dictionary in steps:
			if String(st.get("card", "x")) == "" and StoryRules.step_ok(st, flags):
				n += 1
		assert_int(n).is_equal(1)

func test_scene_hero_keys_have_hero_lines() -> void:
	var bank: Array = Tune.table("dialogue").get("hero_lines", [])
	var t := Tune.table("scenes")
	var lists: Array = [t.koschei_first.steps, t.first_win.steps, t.koschei_truth.steps, t.ending.steps, t.bridge_whole.pass]
	for l: Array in lists:
		for st: Dictionary in l:
			if st.has("hero"):
				assert_bool(StoryRules.hero_line(bank, String(st.hero), {}).is_empty()).override_failure_message(String(st.hero)).is_false()

func test_finale_mid_stop_is_reached_walking_left() -> void:
	assert_bool(Finale.past_mid(1500.0, 1400.0)).is_false()
	assert_bool(Finale.past_mid(1400.0, 1400.0)).is_true()

func test_finale_souls_walk_from_near_to_far_end() -> void:
	assert_float(Finale.soul_x(0, 0.0, 100.0, 2000.0, 40.0)).is_equal(100.0)
	assert_float(Finale.soul_x(0, 1.0, 100.0, 2000.0, 40.0)).is_equal(2000.0)
	assert_float(Finale.soul_x(3, 0.0, 100.0, 2000.0, 40.0)).is_less(100.0)
