## Review P0-8: the run summary names the nearest armor goal.
extends GdUnitTestSuite

func _cfg() -> Dictionary:
	return Tune.table("armor")

func test_rich_bank_can_buy_now() -> void:
	var m := MetaState.new()
	m.embers = 100000
	m.res[String(_cfg().get("hearts_res", "cores"))] = 100000
	for s: String in _cfg().slots:
		m.res[String(_cfg().slots[s].res1)] = 100000
		m.res[String(_cfg().slots[s].res)] = 100000
	assert_str(ShopRules.next_goal(m, _cfg())).starts_with("Можно купить у Потапа")

func test_empty_bank_names_what_is_missing() -> void:
	var m := MetaState.new()
	m.embers = 0
	var goal := ShopRules.next_goal(m, _cfg())
	assert_str(goal).contains("Не хватает")
	# review r2 D3: the stock and the price are named, not a bare shortfall
	assert_str(goal).contains("есть 0 из ")
