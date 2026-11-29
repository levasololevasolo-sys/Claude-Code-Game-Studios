## Story through death (fix-plan P1-13): Доля's chain moves on boss events,
## Потап's confession waits for the first win, the death-pull line.
extends GdUnitTestSuite

const POOL := [
	{ "id": "p1", "ru": "plain" },
	{ "id": "p2", "ru": "plain2" },
	{ "id": "s1", "location": "swamp", "ru": "swamp" },
	{ "id": "k1", "killer": "kikimora", "ru": "kik" },
]

func _rules() -> DialogueRules:
	return DialogueRules.make(Tune.table("dialogue"))

func _said(m: MetaState, ids: Array) -> void:
	for id: String in ids:
		m.story.said[id] = true

func test_death_pull_line_prefers_killer_then_location_then_plain() -> void:
	assert_str(String(StoryRules.death_pull_line(POOL, "swamp", "kikimora", 0).id)).is_equal("k1")
	assert_str(String(StoryRules.death_pull_line(POOL, "swamp", "bat", 0).id)).is_equal("s1")
	assert_str(String(StoryRules.death_pull_line(POOL, "forest", "bat", 1).id)).is_equal("p2")
	assert_dict(StoryRules.death_pull_line([], "x", "y", 0)).is_empty()

func test_real_pool_has_a_line_for_every_built_boss_and_location() -> void:
	var dlg := Tune.table("dialogue")
	for t: String in ["1", "2", "3"]:
		var loc := String(dlg.locations[t])
		var boss := String(Tune.table("locations")[t].boss)
		assert_str(String(StoryRules.death_pull_line(dlg.death_pull_lines, loc, boss, 0).get("killer", ""))).is_equal(boss)
		assert_str(String(StoryRules.death_pull_line(dlg.death_pull_lines, loc, "nobody", 0).get("location", ""))).is_equal(loc)

func test_lift_waits_for_the_thread_then_eases_in() -> void:
	assert_float(DeathPull.lift_at(0.3, 2.6, 260.0)).is_equal(0.0)
	assert_float(DeathPull.lift_at(2.6, 2.6, 260.0)).is_equal_approx(260.0, 0.001)
	assert_float(DeathPull.lift_at(1.56, 2.6, 260.0)).is_equal_approx(65.0, 0.5)

func test_dolya_chain_3_answers_a_beaten_boss_not_the_run_count() -> void:
	# Arrange: chain 2 said, many runs, no boss this time
	var m := MetaState.new()
	m.runs = 9
	_said(m, ["dolya_first_death", "dolya_chain_2"])
	m.story.fresh = [{ "event": "death", "location": "swamp", "killer": "bat" }]
	var r := _rules()
	# Act / Assert: no boss yet
	assert_str(String(r.pick_visit(["dolya"], m).get("dolya", {}).get("id", ""))).is_not_equal("dolya_chain_3")
	m.story.fresh = [{ "event": "boss_beaten", "boss": "kikimora", "n": 1 }]
	assert_str(String(r.pick_visit(["dolya"], m).get("dolya", {}).get("id", ""))).is_equal("dolya_chain_3")

func test_potap_confession_needs_the_first_win() -> void:
	var m := MetaState.new()
	m.runs = 30
	_said(m, ["dolya_low"])
	var r := _rules()
	assert_str(String(r.pick_visit(["potap"], m).get("potap", {}).get("id", ""))).is_not_equal("potap_confess")
	DialogueRules.record_run(m, "win", { "tier": 3 }, {}, Tune.table("dialogue"))
	assert_bool(m.story.flags.has("won_1")).is_true()
	# review3 canon r1 #48: not before Баюн's tale of the fall is told
	assert_str(String(r.pick_visit(["potap"], m).get("potap", {}).get("id", ""))).is_not_equal("potap_confess")
	m.story.flags["fall_told"] = true
	assert_str(String(r.pick_visit(["potap"], m).get("potap", {}).get("id", ""))).is_equal("potap_confess")

func test_first_win_scene_has_no_koschei_until_his_land_is_built() -> void:
	for st: Dictionary in Tune.table("scenes").first_win.steps:
		assert_str(String(st.get("who", ""))).is_not_equal("koschei")
