## «Сердечная треба» (ТЗ-ED-03 §10): the convex price, light / unlight refunds,
## the run-start apply, «Нить дня», old saves, rows and the shipped data.
extends GdUnitTestSuite

func _cfg(s: int = 1, extra_item: bool = false) -> Dictionary:
	var items := {
		"boss": { "name": "Месть хозяину", "fx": { "boss_dmg": 0.10 } },
		"haven": { "name": "Тёплое сердце", "fx": { "haven_heal": 0.10 } },
		"hunger": { "name": "Голодное сердце", "fx": { "kill_charge": 2 } },
		"seer": { "name": "Вещее сердце", "fx": { "rerolls": 1 } },
	}
	if extra_item:
		items["fifth"] = { "name": "Пятое", "fx": { "rerolls": 1 } }
	return { "res": "cores", "b": 1, "s": s, "max_lit": 4, "items": items }

func _meta(cores: int, won: bool = true) -> MetaState:
	var m := MetaState.new()
	m.res = MetaState.defaults().res.duplicate()
	m.res.cores = cores
	if won:
		m.extra[Legacy.SAVE_KEY] = { "clears": { "0": true } }
	return m

func test_step_and_total_prices_are_convex() -> void:
	var c := _cfg()
	for i in 4:
		assert_int(HeartTreba.step_price(i, c)).is_equal(i + 1)
	assert_int(HeartTreba.step_price(4, c)).is_equal(-1)
	assert_array([0, 1, 2, 3, 4].map(func(n: int) -> int: return HeartTreba.total_price(n, c))).is_equal([0, 1, 3, 6, 10])
	assert_int(HeartTreba.total_price(4, _cfg(2))).is_equal(16)

func test_closed_before_the_first_win() -> void:
	var m := _meta(10, false)
	assert_bool(HeartTreba.open(m)).is_false()
	assert_str(HeartTreba.block(m, "boss", _cfg())).is_equal("closed")

func test_light_three_then_short_for_the_fourth() -> void:
	# Arrange
	var m := _meta(7)
	var c := _cfg()
	# Act
	HeartTreba.light(m, "boss", c)
	HeartTreba.light(m, "seer", c)
	HeartTreba.light(m, "haven", c)
	# Assert
	assert_int(int(m.res.cores)).is_equal(1)
	assert_array(HeartTreba.state(m, c).lit as Array).is_equal(["boss", "seer", "haven"])
	assert_int(int(HeartTreba.state(m, c).paid)).is_equal(6)
	assert_str(HeartTreba.block(m, "hunger", c)).is_equal("cores")

func test_unlight_refunds_the_last_step() -> void:
	var m := _meta(7)
	var c := _cfg()
	for id in ["boss", "seer", "haven"]:
		HeartTreba.light(m, id, c)
	assert_int(HeartTreba.unlight(m, "boss", c)).is_equal(3)
	assert_int(int(m.res.cores)).is_equal(4)
	assert_array(HeartTreba.state(m, c).lit as Array).is_equal(["seer", "haven"])
	assert_int(int(HeartTreba.state(m, c).paid)).is_equal(3)
	# putting everything out returns every heart
	HeartTreba.unlight(m, "seer", c)
	HeartTreba.unlight(m, "haven", c)
	assert_int(int(m.res.cores)).is_equal(7)
	assert_int(int(HeartTreba.state(m, c).paid)).is_equal(0)

func test_lit_treba_cannot_be_lit_twice() -> void:
	var m := _meta(10)
	var c := _cfg()
	HeartTreba.light(m, "seer", c)
	assert_str(HeartTreba.block(m, "seer", c)).is_equal("lit")
	assert_bool(HeartTreba.light(m, "seer", c)).is_false()
	assert_int(int(m.res.cores)).is_equal(9)

func test_max_lit_blocks_a_fifth() -> void:
	var m := _meta(20)
	var c := _cfg(1, true)
	for id in ["boss", "haven", "hunger", "seer"]:
		assert_bool(HeartTreba.light(m, id, c)).is_true()
	assert_str(HeartTreba.block(m, "fifth", c)).is_equal("max")
	assert_int(int(m.res.cores)).is_equal(10)

func test_apply_adds_fx_and_spends() -> void:
	var m := _meta(10)
	var c := _cfg()
	HeartTreba.light(m, "boss", c)
	HeartTreba.light(m, "hunger", c)
	var fx := HeartTreba.apply(m, { "boss_dmg": 0.1 }, c, false)
	assert_float(float(fx.boss_dmg)).is_equal_approx(0.2, 0.0001)
	assert_float(float(fx.kill_charge)).is_equal_approx(2.0, 0.0001)
	assert_array(HeartTreba.state(m, c).lit as Array).is_empty()
	assert_int(int(HeartTreba.state(m, c).paid)).is_equal(0)

func test_daily_run_neither_uses_nor_spends() -> void:
	var m := _meta(10)
	var c := _cfg()
	HeartTreba.light(m, "seer", c)
	var fx := HeartTreba.apply(m, {}, c, true)
	assert_bool(fx.has("rerolls")).is_false()
	assert_array(HeartTreba.state(m, c).lit as Array).is_equal(["seer"])
	assert_int(int(HeartTreba.state(m, c).paid)).is_equal(1)

func test_old_and_broken_saves_are_normalized() -> void:
	var c := _cfg()
	var m := _meta(0)
	m.extra["econ"] = { "last_banked": [100] }
	assert_array(HeartTreba.state(m, c).lit as Array).is_empty()
	assert_array(RoadPack.econ(m).last_banked as Array).is_equal([100])
	m.extra["econ"] = { "treba": { "lit": "x", "paid": -3 } }
	var s := HeartTreba.state(m, c)
	assert_array(s.lit as Array).is_empty()
	assert_int(int(s.paid)).is_equal(0)
	m.extra["econ"] = { "treba": { "lit": ["boss", "boss", "nope"], "paid": 1 } }
	assert_array(HeartTreba.state(m, c).lit as Array).is_equal(["boss"])

func test_zero_hearts_rows_are_all_closed() -> void:
	var rows := HeartTreba.rows(_meta(0), _cfg())
	assert_int(rows.size()).is_equal(4)
	for r: Dictionary in rows:
		assert_bool(bool(r.enabled)).is_false()
		assert_str(String(r.note)).contains("0 из 1")

func test_road_pack_and_treba_stack_in_one_fx() -> void:
	var m := _meta(10)
	m.embers = 500
	var rp := { "k": 0.3, "p_min": 150, "p_max": 1500, "window": 5,
		"items": { "whet": { "fx": { "start_rune_level": 1 }, "fx_cap": { "start_rune_level": 2 } } } }
	RoadPack.buy(m, "whet", rp)
	HeartTreba.light(m, "seer", _cfg())
	var fx := RoadPack.apply(m, { "start_rune_level": 2.0 }, rp, false)
	fx = HeartTreba.apply(m, fx, _cfg(), false)
	assert_float(float(fx.start_rune_level)).is_equal_approx(2.0, 0.0001)
	assert_float(float(fx.rerolls)).is_equal_approx(1.0, 0.0001)

func test_shipped_trebas_use_keys_the_code_reads() -> void:
	var tb := HeartTreba.table()
	assert_array(HeartTreba.ids(tb)).contains_exactly(["boss", "haven", "hunger", "seer"])
	assert_str(HeartTreba.res(tb)).is_equal("cores")
	for id in HeartTreba.ids(tb):
		for k: String in HeartTreba.item(id, tb).fx:
			assert_bool(k in ["boss_dmg", "haven_heal", "kill_charge", "rerolls"]).is_true()
