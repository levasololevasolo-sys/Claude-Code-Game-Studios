## «Узелок в дорогу» (ТЗ-ED-01): price from recent banked embers, one bundle a
## run, full refund on swap, untouched by a «Нить дня», the rune-level cap,
## old saves, the shipped data and the Подношение cap.
extends GdUnitTestSuite

const CFG := {
	"k": 0.30, "p_min": 150, "p_max": 1500, "window": 5,
	"items": {
		"flint": { "name": "Огниво", "fx": { "flare_charge_start": 40 } },
		"amulet": { "name": "Ладанка", "fx": { "hero_hp": 20 } },
		"whet": { "name": "Оселок", "fx": { "start_rune_level": 1 }, "fx_cap": { "start_rune_level": 2 } },
	},
}

func _meta(embers: int, won: bool = true) -> MetaState:
	var m := MetaState.new()
	m.embers = embers
	if won:
		m.extra[Legacy.SAVE_KEY] = { "clears": { "0": true } }
	return m

func test_price_follows_recent_bank_and_clamps() -> void:
	assert_int(RoadPack.price_of(0.0, CFG)).is_equal(150)
	assert_int(RoadPack.price_of(290.0, CFG)).is_equal(150)
	assert_int(RoadPack.price_of(1700.0, CFG)).is_equal(510)
	assert_int(RoadPack.price_of(6000.0, CFG)).is_equal(1500)

func test_no_runs_recorded_price_is_p_min() -> void:
	assert_int(RoadPack.price(_meta(0), CFG)).is_equal(150)

func test_note_banked_keeps_the_last_window_runs() -> void:
	# Arrange
	var m := _meta(0)
	# Act
	for v in [100, 1000, 2000, 2000, 2000, 2000, 2000]:
		RoadPack.note_banked(m, v, CFG)
	# Assert
	assert_int((RoadPack.econ(m).last_banked as Array).size()).is_equal(5)
	assert_float(RoadPack.recent(m)).is_equal_approx(2000.0, 0.001)
	assert_int(RoadPack.price(m, CFG)).is_equal(600)

func test_closed_before_the_first_win() -> void:
	var m := _meta(1000, false)
	assert_str(RoadPack.block(m, "flint", CFG)).is_equal("closed")
	assert_bool(RoadPack.buy(m, "flint", CFG)).is_false()
	assert_int(m.embers).is_equal(1000)

func test_buy_pays_and_packs_one_bundle() -> void:
	# Arrange
	var m := _meta(400)
	# Act
	var ok := RoadPack.buy(m, "flint", CFG)
	# Assert
	assert_bool(ok).is_true()
	assert_int(m.embers).is_equal(250)
	assert_str(RoadPack.packed(m)).is_equal("flint")
	assert_str(RoadPack.block(m, "flint", CFG)).is_equal("packed")
	assert_bool(RoadPack.buy(m, "flint", CFG)).is_false()
	assert_int(m.embers).is_equal(250)

func test_swap_refunds_the_old_bundle_in_full() -> void:
	# Arrange: packed at 150, the price is now 300 after a rich run
	var m := _meta(150)
	RoadPack.buy(m, "flint", CFG)
	RoadPack.note_banked(m, 1000, CFG)
	m.embers = 150
	# Act: 150 in the bank + 150 back = 300
	var ok := RoadPack.buy(m, "amulet", CFG)
	# Assert
	assert_bool(ok).is_true()
	assert_int(m.embers).is_equal(0)
	assert_str(RoadPack.packed(m)).is_equal("amulet")
	assert_int(int(RoadPack.econ(m).paid)).is_equal(300)

func test_short_bank_blocks_and_takes_nothing() -> void:
	var m := _meta(149)
	assert_str(RoadPack.block(m, "amulet", CFG)).is_equal("embers")
	assert_bool(RoadPack.buy(m, "amulet", CFG)).is_false()
	assert_int(m.embers).is_equal(149)

func test_refund_before_the_run_returns_everything() -> void:
	var m := _meta(200)
	RoadPack.buy(m, "whet", CFG)
	assert_int(RoadPack.refund(m)).is_equal(150)
	assert_int(m.embers).is_equal(200)
	assert_str(RoadPack.packed(m)).is_equal("")

func test_apply_adds_fx_and_spends_the_bundle() -> void:
	# Arrange
	var m := _meta(200)
	RoadPack.buy(m, "amulet", CFG)
	# Act
	var fx := RoadPack.apply(m, { "hero_hp": 15.0 }, CFG, false)
	# Assert
	assert_float(float(fx.hero_hp)).is_equal_approx(35.0, 0.001)
	assert_str(RoadPack.packed(m)).is_equal("")
	assert_int(m.embers).is_equal(50)

func test_daily_run_neither_uses_nor_spends_the_bundle() -> void:
	var m := _meta(200)
	RoadPack.buy(m, "flint", CFG)
	var fx := RoadPack.apply(m, {}, CFG, true)
	assert_bool(fx.has("flare_charge_start")).is_false()
	assert_str(RoadPack.packed(m)).is_equal("flint")

func test_whet_never_lifts_the_first_rune_past_level_3() -> void:
	# «Старая сила» already gives +2: the whetstone adds nothing past the cap
	var m := _meta(400)
	RoadPack.buy(m, "whet", CFG)
	var fx := RoadPack.apply(m, { "start_rune_level": 2.0 }, CFG, false)
	assert_float(float(fx.start_rune_level)).is_equal_approx(2.0, 0.001)
	# with +1 it reaches the cap
	RoadPack.buy(m, "whet", CFG)
	fx = RoadPack.apply(m, { "start_rune_level": 1.0 }, CFG, false)
	assert_float(float(fx.start_rune_level)).is_equal_approx(2.0, 0.001)

func test_old_save_without_econ_gets_defaults() -> void:
	var m := MetaState.from_dict({ "embers": 10, "extra": { "econ": "broken" } })
	var e := RoadPack.econ(m)
	assert_array(e.last_banked as Array).is_empty()
	assert_str(String(e.pack)).is_equal("")
	assert_int(int(e.paid)).is_equal(0)

func test_econ_survives_a_save_round_trip() -> void:
	var m := _meta(400)
	RoadPack.note_banked(m, 800, CFG)
	RoadPack.buy(m, "flint", CFG)
	var back := MetaState.from_dict(m.to_dict())
	assert_str(RoadPack.packed(back)).is_equal("flint")
	assert_float(RoadPack.recent(back)).is_equal_approx(800.0, 0.001)

func test_rows_mark_the_packed_bundle() -> void:
	var m := _meta(400)
	RoadPack.buy(m, "amulet", CFG)
	var rows := RoadPack.rows(m, CFG)
	assert_int(rows.size()).is_equal(3)
	assert_bool(bool(rows[1].taken)).is_true()
	assert_bool(bool(rows[0].taken)).is_false()

func test_shipped_data_has_three_bundles_with_known_fx() -> void:
	var rp := RoadPack.table()
	assert_array(RoadPack.ids(rp)).contains_exactly(["flint", "amulet", "whet"])
	for id in RoadPack.ids(rp):
		for k: String in RoadPack.item(id, rp).fx:
			assert_bool(k in ["flare_charge_start", "hero_hp", "start_rune_level"]).is_true()

func test_shipped_offering_stops_at_ten() -> void:
	var off: Dictionary = Tune.table("base").offering
	assert_float(ShopRules.offering_bonus(10, off)).is_equal_approx(0.10, 0.0001)
	assert_float(ShopRules.offering_bonus(11, off)).is_equal_approx(0.10, 0.0001)
	assert_bool(ShopRules.offering_full(9, off)).is_false()
	assert_bool(ShopRules.offering_full(10, off)).is_true()
	var m := MetaState.new()
	m.embers = 999999
	m.up["offer"] = 10
	assert_bool(ShopRules.make_offering(m, off)).is_false()
	assert_int(m.embers).is_equal(999999)
