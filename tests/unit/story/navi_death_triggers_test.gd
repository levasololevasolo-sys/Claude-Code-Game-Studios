## ТЗ N-1 (narrative-director, «Главная линия, которую двигает смерть»): the
## death keys of navi_scenes.json triggers (deaths_min / deaths_max,
## death_to_boss, death_streak_min, wins_max) and the six nd_* scenes.
extends GdUnitTestSuite

func _scenes() -> Dictionary:
	return Tune.table("navi_scenes")

func _meta(deaths: int, by: Dictionary = {}, streak: int = 0, wins: int = 0) -> MetaState:
	var m := MetaState.new()
	m.story["deaths"] = deaths
	m.story["deaths_by"] = by.duplicate()
	m.story["death_streak"] = streak
	m.wins = wins
	return m

func test_deaths_2_3_8_pick_no_scene_uzel_then_nedolya() -> void:
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", _meta(2))).is_equal("")
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", _meta(3))).is_equal("nd_d03_uzel")
	var m := _meta(8)
	NaviStory.mark_seen("nd_d03_uzel", {}, m)
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", m)).is_equal("nd_d08_nedolya")

func test_uzel_waits_for_three_and_ends_past_seven() -> void:
	# «Третий узел» must not play to a veteran with sixty deaths
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", _meta(8))).is_equal("nd_d08_nedolya")

func test_nedolya_needs_no_win() -> void:
	var m := _meta(8, {}, 0, 1)
	NaviStory.mark_seen("nd_d03_uzel", {}, m)
	assert_bool(NaviStory.scene_ready("nd_d08_nedolya", NaviStory.scenes(_scenes()).nd_d08_nedolya, "base_visit", m)).is_false()

func test_death_to_kikimora_2_none_3_sova() -> void:
	var m := _meta(2, { "kikimora": 2 })
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", m)).is_equal("")
	m = _meta(2, { "kikimora": 3 })
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", m)).is_equal("nd_kik3")

func test_death_to_boss_morena_and_koschei() -> void:
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", _meta(1, { "morena": 3 }))).is_equal("nd_mor3")
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", _meta(1, { "koschei": 2 }))).is_equal("nd_kos2")

func test_morena_dream_not_after_ne_seichas() -> void:
	var m := _meta(1, { "morena": 3 })
	m.story.flags["nv_s06_seen"] = true
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", m)).is_not_equal("nd_mor3")

func test_streak_5_before_first_win() -> void:
	var m := _meta(5, {}, 5)
	NaviStory.mark_seen("nd_d03_uzel", {}, m)
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", m)).is_equal("nd_streak5")
	m.wins = 1
	assert_str(NaviStory.next_scene(_scenes(), "base_visit", m)).is_equal("")

func test_death_ok_pure_keys() -> void:
	var st := { "deaths": -1, "deaths_by": { "likho": 1 }, "death_streak": 2 }
	assert_bool(NaviStory.death_ok({ "deaths_min": 1 }, st)).is_false()  # old save: -1 counts 0
	assert_bool(NaviStory.death_ok({ "death_to_boss": { "boss": "likho", "n_min": 1 } }, st)).is_true()
	assert_bool(NaviStory.death_ok({ "death_streak_min": 3 }, st)).is_false()
	assert_bool(NaviStory.death_ok({}, st)).is_true()

func test_ten_deaths_without_wins_show_at_least_three_scenes() -> void:
	# one base visit after each death, the boss killing on deaths 3, 6, 9
	var m := MetaState.new()
	var data := Tune.table("dialogue")
	var seen: Array[String] = []
	for i in 10:
		var killer := "kikimora" if i % 3 == 2 else "bat"
		DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": killer }, {}, data)
		StoryRules.record_run(m, "dead", { "tier": 1, "killer_id": killer, "bosses": 0 })
		var id := NaviStory.next_scene(_scenes(), "base_visit", m)
		if id != "":
			NaviStory.mark_seen(id, NaviStory.scenes(_scenes())[id], m)
			seen.append(id)
	assert_int(seen.size()).override_failure_message("seen %s" % [seen]).is_greater_equal(3)

func test_death_scenes_lines_short_and_four_to_seven_steps() -> void:
	var all := NaviStory.scenes(_scenes())
	var n := 0
	for id: String in all:
		if not id.begins_with("nd_"):
			continue
		n += 1
		var steps: Array = all[id].steps
		assert_int(steps.size()).is_between(4, 7)
		for s: Dictionary in steps:
			for k: String in ["ru", "cue", "sub"]:
				if s.has(k):
					assert_int(String(s[k]).length()).override_failure_message("%s: %s" % [id, s[k]]).is_less_equal(120)
	assert_int(n).is_equal(6)
