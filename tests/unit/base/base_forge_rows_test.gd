## Перековка shelf in Потап's rack (late-weapons-prices.md §3.9, F2, AC 8.2).
extends GdUnitTestSuite

func test_weapon_ids_lists_forge_after_catalog() -> void:
	var ids := Base.weapon_ids()
	assert_int(ids.size()).is_equal(13 + 16)
	var seen_sub := false
	for slot: bool in [false, true]:
		var seen_late := false
		for it: Dictionary in ids:
			if bool(it.sub) != slot:
				continue
			if bool(it.late):
				seen_late = true
			else:
				assert_bool(seen_late).override_failure_message("catalog %s after the forge shelf" % it.id).is_false()
	for it: Dictionary in ids:
		if bool(it.sub):
			seen_sub = true
		else:
			assert_bool(seen_sub).override_failure_message("main %s after a sub" % it.id).is_false()

func test_price_sum_weights_cinder_gold() -> void:
	var w := Tune.table("weapons")
	assert_int(Base._price_sum(w.batog)).is_equal(40)
	assert_int(Base._price_sum(w.perunsword)).is_equal(125)
	assert_int(Base._price_sum(w.marascythe)).is_equal(205)
	assert_int(Base._price_sum(w.chekan)).is_equal(30)

func test_forge_row_hides_an_unfound_kind() -> void:
	var m := MetaState.new()
	var forge := ShopRules.forge_cfg(Tune.table("base"))
	var r := Base.forge_row(m, "marascythe", false, Tune.table("weapons").marascythe, forge, false)
	assert_str(String(r.text)).is_equal("??? — легендарное")
	assert_bool(bool(r.enabled)).is_false()
	assert_str(String(r.note)).is_equal("Сначала найди в забеге")
	assert_bool((r.price as Array).is_empty()).is_false()
	m.story.arms_found = { "marascythe": 1 }
	r = Base.forge_row(m, "marascythe", false, Tune.table("weapons").marascythe, forge, false)
	assert_str(String(r.text)).is_equal("Коса Мары")
	assert_str(String(r.note)).is_equal("Сначала одолей: Кощей Бессмертный")
	assert_str(String(r.sub)).ends_with(" · на старте ★")
