## Own resources of locations 4-5 (LD-5, story bible §2.6): Калинов мост drops
## cinder, Кощеево царство gold; armor tier 4 takes them, Офеня trades them,
## and save 4 -> 5 moves the bridge / Koschei share of an old bank over.
extends GdUnitTestSuite

const TRADE := { "give": 3, "embers": 60, "ids": ["gears", "bronze", "pearls"] }
const LATE := { "give": 1, "embers": 20, "ids": ["cinder", "gold"] }

func _armor() -> Dictionary:
	return Tune.table("armor")

func _meta() -> MetaState:
	var m := MetaState.new()
	m.embers = 1000
	m.res = MetaState.defaults().res.duplicate()
	return m

func test_locations_4_and_5_drop_their_own_resource() -> void:
	var locs := Tune.table("locations")
	assert_str(String(locs["4"].res)).is_equal("cinder")
	assert_str(String(locs["5"].res)).is_equal("gold")
	assert_str(RunDirector.res_name("cinder")).is_equal("калёный камень")
	assert_str(RunDirector.res_name("gold")).is_equal("Кощеево злато")

func test_every_location_resource_is_a_bank_key() -> void:
	var bank: Dictionary = MetaState.defaults().res
	var locs := Tune.table("locations")
	for id: String in locs:
		if locs[id] is Dictionary:
			assert_bool(bank.has(String(locs[id].res))).override_failure_message("loc %s res %s" % [id, locs[id].res]).is_true()

func test_tiers_below_late_pay_only_their_own_resource() -> void:
	var cfg := _armor()
	for t in range(1, int(cfg.late.tier)):
		var res: Dictionary = ShopRules.armor_price("head", t, cfg).res
		assert_bool(res.has("gold")).is_false()
		assert_bool(res.has("cinder")).is_false()

func test_tier_4_swaps_part_of_the_slot_resource_for_the_late_one() -> void:
	var cfg := _armor()
	var n := int(cfg.late.n)
	var full := roundi(float(cfg.r1) * pow(float(cfg.gr), 3) * float(cfg.cost_scale))
	var head: Dictionary = ShopRules.armor_price("head", 4, cfg).res
	assert_int(int(head.gold)).is_equal(n)
	assert_int(int(head.pearls)).is_equal(full - n)
	var torso: Dictionary = ShopRules.armor_price("torso", 4, cfg).res
	assert_int(int(torso.cinder)).is_equal(n)
	assert_int(int(torso.gears)).is_equal(full - n)

func test_full_set_needs_as_many_resources_as_before() -> void:
	var cfg := _armor()
	var sum := 0
	var plain := 0
	for slot: String in cfg.slots:
		for t in range(1, int(cfg.max_tier) + 1):
			var res: Dictionary = ShopRules.armor_price(slot, t, cfg).res
			for k: String in res:
				if k != String(cfg.hearts_res):
					sum += int(res[k])
			plain += roundi(float(cfg.r1) * pow(float(cfg.gr), t - 1) * float(cfg.cost_scale))
	assert_int(sum).is_equal(plain)

func test_offenya_trades_late_one_for_one_but_never_into_it() -> void:
	var m := _meta()
	m.res.cinder = 2
	var pairs := Base.trade_offers(m, TRADE, LATE)
	var late_rows := pairs.filter(func(p: Array) -> bool: return p[0] == "cinder")
	assert_int(late_rows.size()).is_equal(3)
	assert_bool(pairs.any(func(p: Array) -> bool: return p[0] == "gold")).is_false()
	assert_bool(pairs.any(func(p: Array) -> bool: return p[1] == "cinder" or p[1] == "gold")).is_false()
	var lc: Dictionary = late_rows[0][2]
	assert_bool(ShopRules.trade(m, "cinder", "pearls", lc)).is_true()
	assert_int(int(m.res.cinder)).is_equal(1)
	assert_int(int(m.res.pearls)).is_equal(1)
	assert_int(m.embers).is_equal(980)
	assert_bool(ShopRules.trade(m, "gears", "cinder", lc)).is_false()

func test_plain_barter_still_refuses_late_resources() -> void:
	var m := _meta()
	m.res.gold = 5
	assert_bool(ShopRules.trade(m, "gold", "gears", TRADE)).is_false()
	assert_int(int(m.res.gold)).is_equal(5)

func test_save_4_to_5_moves_the_share_of_each_clear() -> void:
	var v4 := { "version": 4, "meta": { "res": { "gears": 100, "pearls": 30, "bronze": 7 },
		"bosses": { "gorynych": 2, "koschei": 1, "kikimora": 5 } }, "run": null }
	var d := SaveFile.migrate(v4)
	assert_int(int(d.version)).is_equal(SaveFile.VERSION)
	assert_int(int(d.meta.res.cinder)).is_equal(2 * SaveFile.LATE_SHARE)
	assert_int(int(d.meta.res.gears)).is_equal(100 - 2 * SaveFile.LATE_SHARE)
	assert_int(int(d.meta.res.gold)).is_equal(30)  # never more than the bank held
	assert_int(int(d.meta.res.pearls)).is_equal(0)
	assert_int(int(d.meta.res.bronze)).is_equal(7)

func test_save_4_without_late_clears_only_gains_zero_keys() -> void:
	var d := SaveFile.migrate({ "version": 4, "meta": { "res": { "gears": 9 }, "bosses": { "kikimora": 1 } } })
	assert_int(int(d.meta.res.gears)).is_equal(9)
	assert_int(int(d.meta.res.cinder)).is_equal(0)
	var m := MetaState.from_dict(d.meta)
	assert_int(int(m.res.gold)).is_equal(0)

func test_save_5_is_not_moved_again() -> void:
	var d := SaveFile.migrate({ "version": 5, "meta": { "res": { "gears": 100, "cinder": 3 }, "bosses": { "gorynych": 4 } } })
	assert_int(int(d.meta.res.gears)).is_equal(100)
	assert_int(int(d.meta.res.cinder)).is_equal(3)

func test_save_4_to_5_survives_a_broken_meta() -> void:
	for meta: Variant in [null, "x", [], { "res": "x", "bosses": "y" }]:
		var d := SaveFile.migrate({ "version": 4, "meta": meta })
		assert_int(int(d.version)).is_equal(SaveFile.VERSION)
		assert_bool(d.meta is Dictionary).is_true()
