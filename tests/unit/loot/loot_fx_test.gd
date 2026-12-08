## Loot motes: counts, split and the magnet (design/gdd/loot-and-chests.md §3.1).
extends GdUnitTestSuite

func _m() -> Dictionary:
	return Tune.table("loot").motes

func test_mote_count_by_amount_and_cap() -> void:
	assert_int(LootFx.mote_count(0, "embers", _m())).is_equal(0)
	assert_int(LootFx.mote_count(1, "embers", _m())).is_equal(1)
	assert_int(LootFx.mote_count(9, "embers", _m())).is_equal(3)
	assert_int(LootFx.mote_count(5000, "embers", _m())).is_equal(int(_m().max_motes.embers))
	assert_int(LootFx.mote_count(3, "res", _m())).is_equal(3)

func test_split_sums_to_the_amount() -> void:
	for amount in [1, 7, 18, 40, 133]:
		for n in [1, 3, 6, 14]:
			var parts := LootFx.split(amount, n)
			var s := 0
			for x in parts:
				s += x
			assert_int(s).is_equal(amount)
			assert_int(parts.size()).is_equal(n)

func test_magnet_reaches_the_hero() -> void:
	var p := Vector2(0, 0)
	var v := Vector2(300, -400)
	var hero := Vector2(500, -120)
	var reached := false
	for i in 120:
		v = LootFx.home_step(p, v, hero, 3200.0, 1500.0, 1.0 / 60.0)
		p += v / 60.0
		if p.distance_to(hero) < 30.0:
			reached = true
			break
	assert_bool(reached).is_true()

func test_popup_text() -> void:
	assert_str(LootFx.popup_text(12, "углей")).is_equal("+12 углей")
