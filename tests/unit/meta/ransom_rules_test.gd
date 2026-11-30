## Ransom of the captives (design/gdd/ransom-captives.md §8.1): opening, the
## rising price, refusals, the flag, «Последнее даром», old saves, shipped data.
extends GdUnitTestSuite

const TBL := {
	"unlock_wins": 1,
	"prices": [20, 25, 30, 35, 40],
	"captives": [
		{ "id": "gorazd", "name": "Горазд", "who": "подмастерье", "gift": "gorazd_anvil", "codex": "г" },
		{ "id": "milava", "name": "Милава", "who": "лучница", "gift": "milava_string", "codex": "м" },
		{ "id": "ratibor", "name": "Ратибор", "who": "сотник", "gift": "ratibor_horn", "codex": "р" },
		{ "id": "budimir", "name": "Будимир", "who": "гусляр", "gift": "budimir_gusli", "codex": "б" },
		{ "id": "nezhdan", "name": "Неждан", "who": "ополченец", "gift": "nezhdan_charm", "codex": "н" },
	],
}

func _meta(wins: int, gold: int) -> MetaState:
	var m := MetaState.new()
	m.res = MetaState.defaults().res.duplicate()
	m.wins = wins
	m.res.gold = gold
	return m

func test_closed_before_first_win_blocks_ransom() -> void:
	var m := _meta(0, 100)
	assert_str(RansomRules.block(m, "gorazd", TBL)).is_equal("closed")
	assert_bool(RansomRules.pay(m, "gorazd", TBL)).is_false()
	assert_int(int(m.res.gold)).is_equal(100)

func test_price_rises_with_count_not_captive() -> void:
	var m := _meta(1, 500)
	assert_bool(RansomRules.pay(m, "nezhdan", TBL)).is_true()
	assert_bool(RansomRules.pay(m, "gorazd", TBL)).is_true()
	assert_int(int(m.res.gold)).is_equal(500 - 20 - 25)
	assert_int(int(m.story.ransom.nezhdan.paid)).is_equal(20)
	assert_int(int(m.story.ransom.gorazd.paid)).is_equal(25)
	assert_int(int(m.story.ransom.gorazd.n)).is_equal(2)

func test_short_bank_changes_nothing() -> void:
	var m := _meta(1, 19)
	assert_str(RansomRules.block(m, "gorazd", TBL)).is_equal("gold")
	assert_bool(RansomRules.pay(m, "gorazd", TBL)).is_false()
	assert_int(int(m.res.gold)).is_equal(19)
	assert_bool(m.story.has("ransom")).is_false()
	assert_bool(m.story.flags.has("ransom_gorazd")).is_false()

func test_exact_gold_is_enough() -> void:
	var m := _meta(1, 20)
	assert_bool(RansomRules.pay(m, "gorazd", TBL)).is_true()
	assert_int(int(m.res.gold)).is_equal(0)

func test_ransom_twice_is_refused() -> void:
	var m := _meta(1, 100)
	assert_bool(RansomRules.pay(m, "gorazd", TBL)).is_true()
	assert_bool(RansomRules.pay(m, "gorazd", TBL)).is_false()
	assert_str(RansomRules.block(m, "gorazd", TBL)).is_equal("done")
	assert_int(int(m.res.gold)).is_equal(80)

func test_all_five_cost_150_and_price_ends() -> void:
	var m := _meta(1, 1000)
	for id in RansomRules.ids(TBL):
		assert_bool(RansomRules.pay(m, id, TBL)).is_true()
	assert_int(int(m.res.gold)).is_equal(850)
	assert_int(RansomRules.price(m, TBL)).is_equal(-1)
	assert_int(RansomRules.count(m)).is_equal(5)

func test_unknown_id_is_refused() -> void:
	assert_str(RansomRules.block(_meta(1, 100), "ivan", TBL)).is_equal("unknown")

func test_pay_sets_flag() -> void:
	var m := _meta(1, 100)
	RansomRules.pay(m, "milava", TBL)
	assert_bool(bool(m.story.flags.get("ransom_milava", false))).is_true()

func test_free_rest_frees_remaining_for_nothing() -> void:
	var m := _meta(1, 27)
	RansomRules.pay(m, "ratibor", TBL)
	var freed := RansomRules.free_rest(m, TBL)
	assert_int(freed.size()).is_equal(4)
	assert_int(int(m.res.gold)).is_equal(7)
	for id: String in freed:
		assert_int(int(m.story.ransom[id].paid)).is_equal(0)
		assert_bool(m.story.flags.has("ransom_" + id)).is_true()
	assert_bool(m.story.flags.has("ransom_free")).is_true()
	assert_array(RansomRules.free_rest(m, TBL)).is_empty()

func test_free_rest_closed_does_nothing() -> void:
	var m := _meta(0, 0)
	assert_array(RansomRules.free_rest(m, TBL)).is_empty()
	assert_bool(m.story.flags.has("ransom_free")).is_false()

func test_old_save_without_key_reads_empty() -> void:
	var m := MetaState.from_dict({ "wins": 2 })
	assert_int(RansomRules.count(m)).is_equal(0)
	assert_bool(RansomRules.open(m, TBL)).is_true()

func test_codex_entries_follow_ransom_order() -> void:
	var m := _meta(1, 500)
	RansomRules.pay(m, "nezhdan", TBL)
	RansomRules.pay(m, "gorazd", TBL)
	var e := RansomRules.codex_entries(m, TBL)
	assert_int(e.size()).is_equal(2)
	assert_str(String(e[0].title)).is_equal("Неждан")
	assert_str(String(e[1].title)).is_equal("Горазд")
	assert_bool(CodexScreen.shown_tabs(_meta(1, 0)).has("polon")).is_false()
	assert_bool(CodexScreen.shown_tabs(m).has("polon")).is_true()

func test_menu_rows_show_price_and_ransomed() -> void:
	var m := _meta(1, 22)
	RansomRules.pay(m, "gorazd", TBL)
	var rows := Base.ransom_rows(m, TBL)
	assert_int(rows.size()).is_equal(5)
	assert_str(String(rows[0].text)).is_equal("Горазд — выкуплен")
	assert_bool(bool(rows[1].enabled)).is_false()
	assert_str(String(rows[1].note)).is_equal("Не хватает злата: есть 2 из 25")
	assert_str(String(rows[1].sub)).contains("отдать: Кощеево злато 25")

func test_shipped_table_is_consistent() -> void:
	var t := RansomRules.table()
	var ids := RansomRules.ids(t)
	assert_int(ids.size()).is_equal(5)
	assert_int((t.prices as Array).size()).is_greater_equal(ids.size())
	var gt := GiftRules.table()
	var scenes: Dictionary = Tune.table("navi_scenes").scenes
	for id in ids:
		var g := GiftRules.row(String(RansomRules.captive(id, t).gift), gt)
		assert_bool(g.is_empty()).override_failure_message(id).is_false()
		assert_str(String((g.errand as Dictionary).stat)).is_equal("ransom:" + id)
		assert_bool(bool(g.get("ransom", false))).is_true()
		var sc: Dictionary = scenes.get("rs_" + id, {})
		assert_bool(sc.is_empty()).override_failure_message("scene " + id).is_false()
		assert_array((sc.trigger as Dictionary).flags_all).is_equal(["ransom_" + id])

func test_scene_lines_fit_box() -> void:
	var scenes: Dictionary = Tune.table("navi_scenes").scenes
	for id: String in scenes:
		if not id.begins_with("rs_"):
			continue
		for st: Dictionary in scenes[id].steps:
			for k in ["ru", "cue"]:
				if st.has(k):
					assert_int(String(st[k]).length()).override_failure_message("%s %s" % [id, st[k]]).is_less_equal(120)
