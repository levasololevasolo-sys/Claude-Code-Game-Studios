## «Гостинцы» (redesign-plan С-11): errands earn gifts, one is carried, it
## grows by rooms cleared and gives mods (GiftRules).
extends GdUnitTestSuite

const TBL := {
	"_cfg": { "rooms_per_level": 4, "max_level": 3 },
	"ball": { "giver": "bayun", "name": "Клубок", "errand": { "stat": "runs", "n": 2 }, "mods": { "light_base_mult": [1.1, 1.2, 1.3] } },
	"coal": { "giver": "chur", "name": "Уголёк", "errand": { "stat": "kills", "n": 10 }, "mods": { "c_cap_add": 15 } },
}

func _meta(runs: int = 0) -> MetaState:
	var m := MetaState.new()
	m.runs = runs
	return m

func test_errand_earns_the_gift() -> void:
	assert_bool(GiftRules.earned(_meta(1), "ball", TBL)).is_false()
	assert_bool(GiftRules.earned(_meta(2), "ball", TBL)).is_true()
	assert_array(GiftRules.progress(_meta(1), "ball", TBL)).is_equal([1, 2])

func test_kills_errand_sums_the_met_counter() -> void:
	var m := _meta()
	m.story["met"] = { "kikimora": 4, "wisp": 6 }
	assert_bool(GiftRules.earned(m, "coal", TBL)).is_true()

func test_only_an_earned_gift_is_carried() -> void:
	var m := _meta(0)
	assert_bool(GiftRules.choose(m, "ball", TBL)).is_false()
	m.runs = 2
	assert_bool(GiftRules.choose(m, "ball", TBL)).is_true()
	assert_str(GiftRules.carried(m, TBL)).is_equal("ball")
	assert_bool(GiftRules.choose(m, "ball", TBL)).is_true()
	assert_str(GiftRules.carried(m, TBL)).is_equal("")

func test_unknown_or_unearned_saved_gift_is_not_carried() -> void:
	var m := _meta(0)
	m.story["gift"] = "ball"
	assert_str(GiftRules.carried(m, TBL)).is_equal("")
	m.story["gift"] = "_cfg"
	assert_str(GiftRules.carried(m, TBL)).is_equal("")

func test_level_grows_every_four_rooms_up_to_three() -> void:
	var c: Dictionary = TBL._cfg
	assert_int(GiftRules.level(0, c)).is_equal(1)
	assert_int(GiftRules.level(3, c)).is_equal(1)
	assert_int(GiftRules.level(4, c)).is_equal(2)
	assert_int(GiftRules.level(8, c)).is_equal(3)
	assert_int(GiftRules.level(40, c)).is_equal(3)
	assert_bool(GiftRules.grew(4, c)).is_true()
	assert_bool(GiftRules.grew(5, c)).is_false()
	assert_bool(GiftRules.grew(12, c)).is_false()

func test_mods_follow_the_level() -> void:
	assert_float(float(GiftRules.mods("ball", 0, TBL).light_base_mult)).is_equal_approx(1.1, 0.0001)
	assert_float(float(GiftRules.mods("ball", 9, TBL).light_base_mult)).is_equal_approx(1.3, 0.0001)
	assert_float(float(GiftRules.mods("coal", 9, TBL).c_cap_add)).is_equal(15.0)
	assert_bool(GiftRules.mods("", 9, TBL).is_empty()).is_true()

func test_shipped_gifts_are_valid() -> void:
	var t := GiftRules.table()
	assert_int(GiftRules.ids(t).size()).is_greater_equal(6)
	var names: Dictionary = Tune.table("dialogue").get("names", {})
	for id in GiftRules.ids(t):
		var r := GiftRules.row(id, t)
		assert_bool(names.has(String(r.giver))).is_true()
		assert_int(int((r.errand as Dictionary).n)).is_greater(0)
		assert_bool(GiftRules.mods(id, 0, t).is_empty()).is_false()

func test_menu_rows_mark_the_carried_gift() -> void:
	var m := _meta(2)
	GiftRules.choose(m, "ball", TBL)
	var rows := Base.gift_rows(m, TBL)
	assert_str(String(rows[0].text)).starts_with("[с собой]")
	assert_bool(bool(rows[1].enabled)).is_false()

func test_ransom_stat_earns_gift() -> void:
	var m := _meta()
	m.story["ransom"] = { "gorazd": { "n": 1, "paid": 20 } }
	assert_int(GiftRules.stat(m, "ransom:gorazd")).is_equal(1)
	assert_int(GiftRules.stat(m, "ransom:milava")).is_equal(0)

func test_ransom_gifts_hidden_until_open() -> void:
	var t := GiftRules.table()
	var m := _meta()
	var hidden := GiftRules.visible_ids(m, t)
	for id in hidden:
		assert_bool(bool(GiftRules.row(id, t).get("ransom", false))).override_failure_message(id).is_false()
	m.wins = 1
	var shown := GiftRules.visible_ids(m, t)
	var ransom_ids: Array = GiftRules.ids(t).filter(func(id: String) -> bool: return bool(GiftRules.row(id, t).get("ransom", false)))
	assert_int(ransom_ids.size()).is_equal(5)
	assert_array(shown).is_equal(GiftRules.ids(t))
	assert_array(shown.slice(shown.size() - 5)).is_equal(ransom_ids)

func test_menu_rows_follow_visible_ids() -> void:
	var m := _meta()
	var t := GiftRules.table()
	assert_int(Base.gift_rows(m, t).size()).is_equal(GiftRules.visible_ids(m, t).size())
	assert_int(GiftRules.visible_ids(m, t).size()).is_equal(6)
