## Витки Нави core (design/gdd/navi-turns.md §4): opening витки on a win, the
## pick and descent, the numeric step, cumulative laws, behaviours, kinds,
## boss stages, and виток 0 as identity. Fixture tables, no file reads.
extends GdUnitTestSuite

const T := {
	"max": 3,
	"step": { "enemy_hp": 0.06, "enemy_dmg": 0.045, "windup": -0.05, "windup_floor": 0.9 },
	"levels": [
		{ "n": 1, "id": "a", "name": "Первый" },
		{ "n": 2, "id": "b", "name": "Второй" },
		{ "n": 3, "id": "c", "name": "Третий" },
	],
	"behaviours": { "hop": { "kinds": ["shishiga"], "from": 2 }, "spit": { "kinds": ["thrower", "shishiga"], "from": 1 } },
	"kinds": { "mud": { "base": "shishiga", "location": "swamp", "from": 2, "weight": 0.5 } },
	"elite": { "chance_per_level": 0.1, "double_from": 3 },
	"boss_stages": { "kikimora": [ { "from": 3, "id": "late" }, { "from": 1, "id": "early" } ] },
	"mini_bosses": { "leshy": { "hp_per_level": 0.1, "dmg_per_level": 0.05 } },
}

func after_test() -> void:
	Navi.level = 0

func test_new_save_starts_on_vitok_zero() -> void:
	var m := MetaState.new()
	assert_int(Navi.reached(m)).is_equal(0)
	assert_int(Navi.picked(m)).is_equal(0)

func test_a_win_opens_and_picks_the_next_vitok() -> void:
	var m := MetaState.new()
	assert_int(Navi.on_win(m, T)).is_equal(1)
	assert_int(Navi.on_win(m, T)).is_equal(2)
	assert_int(Navi.reached(m)).is_equal(2)
	assert_bool(m.story.flags.has("navi_2")).is_true()
	assert_int(Navi.wins_on(m, 1)).is_equal(1)

func test_the_cap_holds() -> void:
	var m := MetaState.new()
	for i in 6:
		Navi.on_win(m, T)
	assert_int(Navi.reached(m)).is_equal(3)
	assert_int(Navi.picked(m)).is_equal(3)
	assert_int(Navi.wins_on(m, 3)).is_equal(3)

func test_descent_and_a_win_below_the_top_does_not_jump() -> void:
	var m := MetaState.new()
	for i in 3:
		Navi.on_win(m, T)
	assert_int(Navi.pick(m, 1)).is_equal(1)
	assert_int(Navi.pick(m, 9)).is_equal(3)
	Navi.pick(m, 1)
	Navi.on_win(m, T)
	assert_int(Navi.picked(m)).is_equal(2)
	assert_int(Navi.reached(m)).is_equal(3)

func test_state_survives_the_save_round_trip() -> void:
	var m := MetaState.new()
	Navi.on_win(m, T)
	Navi.on_win(m, T)
	Navi.pick(m, 1)
	var back := MetaState.from_dict(m.to_dict())
	assert_int(Navi.reached(back)).is_equal(2)
	assert_int(Navi.picked(back)).is_equal(1)

func test_vitok_zero_is_identity() -> void:
	for k: String in ["enemy_hp", "enemy_dmg", "windup", "embers", "unknown"]:
		assert_float(Navi.mult_at(k, 0, T)).is_equal(1.0)
	assert_array(Navi.behaviours_for_at("shishiga", 0, T)).is_empty()
	assert_dict(Navi.kinds_at("swamp", 0, T)).is_empty()
	assert_array(Navi.boss_stages_at("kikimora", 0, T)).is_empty()
	assert_float(Navi.elite_mult_at(0, T)).is_equal(1.0)
	Navi.level = 0
	assert_float(Navi.mult("enemy_hp")).is_equal(1.0)

func test_step_multipliers_and_the_windup_floor() -> void:
	assert_float(Navi.mult_at("enemy_hp", 10, T)).is_equal_approx(1.6, 0.0001)
	assert_float(Navi.mult_at("enemy_dmg", 2, T)).is_equal_approx(1.09, 0.0001)
	assert_float(Navi.mult_at("windup", 1, T)).is_equal_approx(0.95, 0.0001)
	assert_float(Navi.mult_at("windup", 10, T)).is_equal_approx(0.9, 0.0001)

func test_laws_accumulate() -> void:
	assert_int(Navi.laws_at(2, T).size()).is_equal(2)
	assert_str(String(Navi.law_of(3, T).name)).is_equal("Третий")
	assert_str(Navi.title_of(2, T)).is_equal("Виток 2 · Второй")
	assert_str(Navi.title_of(0, T)).is_equal("Явь")

func test_behaviours_kinds_elites_by_vitok() -> void:
	assert_array(Navi.behaviours_for_at("shishiga", 1, T)).contains_exactly(["spit"])
	assert_array(Navi.behaviours_for_at("shishiga", 2, T)).contains_exactly_in_any_order(["spit", "hop"])
	assert_bool(Navi.behaviour_on_at("hop", 1, T)).is_false()
	assert_bool(Navi.behaviour_on_at("hop", 2, T)).is_true()
	assert_dict(Navi.kinds_at("swamp", 1, T)).is_empty()
	assert_float(float(Navi.kinds_at("swamp", 2, T).mud)).is_equal(0.5)
	assert_dict(Navi.kinds_at("forest", 3, T)).is_empty()
	assert_float(Navi.elite_mult_at(3, T)).is_equal_approx(1.3, 0.0001)
	assert_bool(Navi.double_marks_at(2, T)).is_false()
	assert_bool(Navi.double_marks_at(3, T)).is_true()

func test_boss_stages_open_in_order() -> void:
	assert_array(Navi.boss_stages_at("kikimora", 2, T).map(func(r: Dictionary) -> String: return r.id)).contains_exactly(["early"])
	assert_array(Navi.boss_stages_at("kikimora", 3, T).map(func(r: Dictionary) -> String: return r.id)).contains_exactly(["early", "late"])
	assert_array(Navi.boss_stages_at("likho", 3, T)).is_empty()

func test_mini_boss_scaling() -> void:
	var r := Navi.mini_mult_at("leshy", 4, T)
	assert_float(float(r.hp)).is_equal_approx(1.4, 0.0001)
	assert_float(float(r.dmg)).is_equal_approx(1.2, 0.0001)
	assert_float(float(Navi.mini_mult_at("viy", 4, T).hp)).is_equal(1.0)

func test_story_when_keys() -> void:
	var m := MetaState.new()
	Navi.state(m)
	m.wins = 2
	Navi.on_win(m, T)
	Navi.on_win(m, T)
	assert_bool(NaviStory.when_ok({ "navi_min": 2 }, m)).is_true()
	assert_bool(NaviStory.when_ok({ "navi_min": 3 }, m)).is_false()
	assert_bool(NaviStory.when_ok({ "navi_max": 1 }, m)).is_false()
	assert_bool(NaviStory.when_ok({ "wins_min": 2, "wins_max": 2 }, m)).is_true()
	assert_bool(NaviStory.when_ok({ "wins_min": 3 }, m)).is_false()
	Navi.pick(m, 0)
	assert_bool(NaviStory.when_ok({ "navi_reached_min": 2 }, m)).is_true()
	assert_bool(NaviStory.when_ok({ "navi_min": 1 }, m)).is_false()

func test_old_save_with_wins_opens_up_to_three() -> void:
	var m := MetaState.from_dict({ "wins": 5 })
	assert_int(Navi.reached(m)).is_equal(3)
	assert_int(Navi.picked(m)).is_equal(3)
	assert_int(Navi.reached(MetaState.from_dict({ "wins": 1 }))).is_equal(1)

func test_star_kinds_and_base_kinds() -> void:
	var t := { "behaviours": { "rage": { "kinds": ["*"], "not_kinds": ["bloat"], "from": 1 }, "_note": "x",
		"bite": { "kinds": ["wolf"], "from": 1 } } }
	assert_array(Navi.behaviours_for_at("yrka", 1, t, "wolf")).contains_exactly_in_any_order(["rage", "bite"])
	assert_array(Navi.behaviours_for_at("bloat", 1, t)).is_empty()

func test_scene_trigger_and_seen() -> void:
	var m := MetaState.new()
	m.wins = 1
	var t := { "scenes": {
		"s_win2": { "trigger": { "on": "base_visit", "win_n": 2 } },
		"s_win1": { "trigger": { "on": "base_visit", "win_n": 1 }, "sets": ["seen_one"] },
		"s_lair": { "trigger": { "on": "lair", "boss": "likho", "navi_min": 0 } } } }
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("s_win1")
	NaviStory.mark_seen("s_win1", t.scenes.s_win1, m)
	assert_bool(m.story.flags.has("seen_one")).is_true()
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("")
	assert_str(NaviStory.next_scene(t, "lair", m, "kikimora")).is_equal("")
	assert_str(NaviStory.next_scene(t, "lair", m, "likho")).is_equal("s_lair")
