## Rune rarity (redesign-plan С-3): weights per location, the scaling modes of
## the numbers, the rarity kept in the build and its save, and the shipped
## rune_rarity.json being sane.
extends GdUnitTestSuite

const TBL := {
	"order": ["simple", "light", "gold", "epic"],
	"tiers": {
		"simple": { "name": "Простая", "m": 1.0, "add": 0 },
		"light": { "name": "Светлая", "m": 1.2, "add": 0 },
		"gold": { "name": "Золотая", "m": 1.4, "add": 0 },
		"epic": { "name": "Былинная", "m": 1.7, "add": 1 },
	},
	"less_floor": 0.2,
	"rarity_w": { "1": [1, 0, 0, 0], "3": [0, 0, 0, 1] },
	"modes": { "amount": "scale", "heat": "bonus", "cd": "less", "jumps": "count" },
}

func test_weights_use_the_highest_listed_location_at_or_below() -> void:
	assert_array(RuneRarity.weights(1, TBL)).is_equal([1.0, 0.0, 0.0, 0.0])
	assert_array(RuneRarity.weights(2, TBL)).is_equal([1.0, 0.0, 0.0, 0.0])
	assert_array(RuneRarity.weights(5, TBL)).is_equal([0.0, 0.0, 0.0, 1.0])
	assert_array(RuneRarity.weights(0, TBL)).is_equal([1.0, 0.0, 0.0, 0.0])

func test_roll_follows_the_location_weights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		assert_str(RuneRarity.roll(rng, 1, TBL)).is_equal("simple")
		assert_str(RuneRarity.roll(rng, 4, TBL)).is_equal("epic")

func test_roll_offer_skips_duos_and_rest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var b := RunBuild.make()
	var ids: Array[String] = ["kupala_s", "duo_firestorm", "rest", "edge"]
	var r := RuneRarity.roll_offer(ids, b.slot_of, rng, 3, TBL)
	assert_array(r.keys()).contains_exactly_in_any_order(["kupala_s", "edge"])

func test_scale_modes() -> void:
	assert_float(RuneRarity.scale(2.0, "scale", "gold", TBL)).is_equal_approx(2.8, 0.0001)
	assert_float(RuneRarity.scale(1.3, "bonus", "gold", TBL)).is_equal_approx(1.42, 0.0001)
	assert_float(RuneRarity.scale(0.55, "less", "epic", TBL)).is_equal_approx(0.235, 0.0001)
	assert_float(RuneRarity.scale(0.35, "less", "epic", TBL)).is_equal_approx(0.2, 0.0001)  # floor
	assert_float(RuneRarity.scale(2.0, "count", "epic", TBL)).is_equal_approx(3.0, 0.0001)
	assert_float(RuneRarity.scale(2.0, "count", "gold", TBL)).is_equal_approx(2.0, 0.0001)
	assert_float(RuneRarity.scale(0.0, "count", "epic", TBL)).is_equal_approx(0.0, 0.0001)
	assert_float(RuneRarity.scale(5.0, "", "epic", TBL)).is_equal_approx(5.0, 0.0001)
	assert_float(RuneRarity.scale(5.0, "scale", "simple", TBL)).is_equal_approx(5.0, 0.0001)
	assert_float(RuneRarity.scale(5.0, "scale", "nope", TBL)).is_equal_approx(5.0, 0.0001)

func test_stack_status_amount_counts_units() -> void:
	assert_str(RuneRarity.mode_of("amount", { "status": "shock" }, TBL)).is_equal("count")
	assert_str(RuneRarity.mode_of("amount", { "status": "burn" }, TBL)).is_equal("scale")
	assert_str(RuneRarity.mode_of("radius", {}, TBL)).is_equal("")

func test_scaled_row_scales_arrays_only() -> void:
	var row := { "status": "burn", "amount": [1, 1.5, 2], "heat": [1.3, 1.45, 1.6], "r": 180 }
	var s := RuneRarity.scaled_row(row, "light", TBL)
	assert_float(float(s.amount[2])).is_equal_approx(2.4, 0.0001)
	assert_float(float(s.heat[0])).is_equal_approx(1.36, 0.0001)
	assert_int(int(s.r)).is_equal(180)
	assert_float(float(row.amount[2])).is_equal_approx(2.0, 0.0001)  # source untouched

func test_build_value_and_payload_use_the_rarity() -> void:
	var b := RunBuild.make()
	b.rarity_table = TBL
	b.take("kupala_p", "gold")
	b.take("kupala_s", "epic")
	assert_float(b.value("kupala_p", "heat")).is_equal_approx(1.42, 0.0001)
	var p := b.payload("strike", 1.0, { "burn_time": 3.0 })
	assert_float(float(p.burn)).is_equal_approx(3.0 * 1.7, 0.0001)
	b.take("perun_s", "epic")  # replaces kupala_s: its rarity goes with it
	assert_bool(b.rarity.has("kupala_s")).is_false()
	assert_int(int(b.payload("strike", 1.0, { "shock_stacks": 3 }).shock)).is_equal(2)  # 1 stack + 1

func test_simple_rarity_changes_nothing_and_is_not_stored() -> void:
	var b := RunBuild.make()
	b.rarity_table = TBL
	b.take("kupala_p", "simple")
	assert_bool(b.rarity.has("kupala_p")).is_false()
	assert_str(b.rarity_of("kupala_p")).is_equal("simple")
	assert_float(b.value("kupala_p", "heat")).is_equal_approx(1.3, 0.0001)

func test_rarity_survives_level_up_and_save() -> void:
	var b := RunBuild.make()
	b.take("kupala_p", "light")
	b.level_up("kupala_p")
	var back := RunBuild.from_dict(b.to_dict())
	assert_str(back.rarity_of("kupala_p")).is_equal("light")
	assert_int(back.level("kupala_p")).is_equal(2)

func test_shipped_table_has_four_tiers_rising_and_weights_per_location() -> void:
	var t := Tune.table("rune_rarity")
	var ids := RuneRarity.order(t)
	assert_array(ids).is_equal(["simple", "light", "gold", "epic"])
	var last := 0.0
	for id in ids:
		var m := float(RuneRarity.tier(id, t).get("m", 0.0))
		assert_bool(m >= last).is_true()
		last = m
		assert_str(RuneRarity.display_name(id, t)).is_not_empty()
	assert_float(float(RuneRarity.tier("simple", t).m)).is_equal_approx(1.0, 0.0001)
	for loc in range(1, 6):
		assert_int(RuneRarity.weights(loc, t).size()).is_equal(4)
	# deeper locations: Былинная no rarer
	assert_bool(RuneRarity.weights(5, t)[3] >= RuneRarity.weights(1, t)[3]).is_true()
