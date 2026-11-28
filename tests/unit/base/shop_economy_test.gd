## Economy sinks and risk (fix-plan P1-6): death keep, «Крепкая сума»,
## Подношение Роду, Потап's weapons, Офеня's barter.
extends GdUnitTestSuite

const BASE := { "kapishe": { "purse": { "prices": [200, 500], "keep": [0.78, 0.85] } } }
const OFFER := { "embers": 500, "grow": 1.15, "bonus": 0.01, "bonus_cap": 0.25 }
const TRADE := { "give": 3, "embers": 60, "ids": ["gears", "bronze", "pearls"] }

func _meta(embers: int = 1000) -> MetaState:
	var m := MetaState.new()
	m.embers = embers
	m.res = { "gears": 10, "bronze": 0, "pearls": 0, "cores": 1 }
	return m

func test_death_keep_is_tuning_without_purse_and_rises_with_it() -> void:
	var m := _meta()
	assert_float(ShopRules.death_keep(m, BASE, 0.7)).is_equal(0.7)
	m.up["purse"] = 2
	assert_float(ShopRules.death_keep(m, BASE, 0.7)).is_equal(0.85)

func test_banked_embers_death_and_quit_lose_a_share_win_and_home_keep_all() -> void:
	assert_int(ShopRules.banked_embers(100, "dead", 0.7, 0.0)).is_equal(70)
	assert_int(ShopRules.banked_embers(100, "quit", 0.7, 0.0)).is_equal(70)
	assert_int(ShopRules.banked_embers(100, "win", 0.7, 0.0)).is_equal(100)
	assert_int(ShopRules.banked_embers(100, "home", 0.7, 0.1)).is_equal(110)

func test_offering_price_grows_15_percent_each_time() -> void:
	assert_int(ShopRules.offering_price(0, OFFER)).is_equal(500)
	assert_int(ShopRules.offering_price(1, OFFER)).is_equal(575)
	assert_int(ShopRules.offering_price(10, OFFER)).is_equal(roundi(500 * pow(1.15, 10)))

func test_offering_bonus_is_capped() -> void:
	assert_float(ShopRules.offering_bonus(3, OFFER)).is_equal_approx(0.03, 0.0001)
	assert_float(ShopRules.offering_bonus(100, OFFER)).is_equal(0.25)

func test_make_offering_pays_and_counts_and_fails_when_short() -> void:
	# Arrange
	var m := _meta(1100)
	# Act / Assert
	assert_bool(ShopRules.make_offering(m, OFFER)).is_true()
	assert_int(m.embers).is_equal(600)
	assert_int(int(m.up.offer)).is_equal(1)
	assert_bool(ShopRules.make_offering(m, OFFER)).is_true()
	assert_bool(ShopRules.make_offering(m, OFFER)).is_false()
	assert_int(int(m.up.offer)).is_equal(2)

func test_buy_weapon_pays_owns_and_takes_it_to_the_start() -> void:
	# Arrange
	var rows := { "spear": { "name": "Рогатина", "price": { "gears": 10 } }, "ringsword": { "price": {} } }
	var m := _meta()
	# Act
	var ok := ShopRules.buy_weapon(m, "spear", false, rows)
	# Assert
	assert_bool(ok).is_true()
	assert_int(int(m.res.gears)).is_equal(0)
	assert_bool(bool(m.weapons.get("spear", false))).is_true()
	assert_str(m.weapon).is_equal("spear")
	assert_bool(ShopRules.buy_weapon(m, "ringsword", false, rows)).is_false()

func test_buy_weapon_owned_is_free_and_a_sub_toggles() -> void:
	var rows := { "bow": { "price": { "gears": 8 } } }
	var m := _meta()
	assert_bool(ShopRules.buy_weapon(m, "bow", true, rows)).is_true()
	assert_str(m.sub).is_equal("bow")
	assert_bool(ShopRules.buy_weapon(m, "bow", true, rows)).is_true()
	assert_str(m.sub).is_equal("")
	assert_int(int(m.res.gears)).is_equal(2)

func test_bought_weapon_joins_the_drop_pool() -> void:
	var rows := { "spear": { "rar": "c", "price": { "gears": 10 } }, "blade": { "rar": "c", "price": {} } }
	var m := _meta()
	assert_array(LootRoller.pool(rows, m.weapons, []).c).not_contains(["spear"])
	ShopRules.buy_weapon(m, "spear", false, rows)
	assert_array(LootRoller.pool(rows, m.weapons, []).c).contains(["spear"])

func test_trade_three_of_one_and_60_embers_for_one_other() -> void:
	var m := _meta(100)
	assert_bool(ShopRules.trade(m, "gears", "pearls", TRADE)).is_true()
	assert_int(int(m.res.gears)).is_equal(7)
	assert_int(int(m.res.pearls)).is_equal(1)
	assert_int(m.embers).is_equal(40)
	assert_bool(ShopRules.trade(m, "gears", "pearls", TRADE)).is_false()
	assert_bool(ShopRules.trade(m, "gears", "gears", TRADE)).is_false()

func test_old_save_gets_purse_and_offer_zero() -> void:
	var m := MetaState.from_dict({ "up": { "reroll": 1 } })
	assert_int(int(m.up.get("purse", -1))).is_equal(0)
	assert_int(int(m.up.get("offer", -1))).is_equal(0)
	assert_int(int(m.up.reroll)).is_equal(1)

func test_weapon_prices_use_bank_resource_ids() -> void:
	var ok := ["gears", "bronze", "pearls", "cores", "embers"]
	for t: String in ["weapons", "subweapons"]:
		var rows: Dictionary = Tune.table(t)
		for id: String in rows:
			if rows[id] is Dictionary:
				for k: String in rows[id].get("price", {}):
					assert_bool(k in ok).override_failure_message("%s.%s price key %s" % [t, id, k]).is_true()

func test_shop_scroll_keeps_the_highlight_in_view() -> void:
	assert_int(ShopScreen.window(5, 8)).is_equal(5)
	assert_int(ShopScreen.window(14, 8)).is_equal(7)
	assert_int(ShopScreen.scroll_top(9, 0, 14, 8)).is_equal(3)
	assert_int(ShopScreen.scroll_top(1, 3, 14, 8)).is_equal(1)
	assert_int(ShopScreen.scroll_top(13, 0, 14, 8)).is_equal(7)
